-- ============================================================================
-- KU_WAD Operational PL/SQL Objects: Triggers & Core Package
-- ============================================================================

-- 1. ALERT TRIGGER
CREATE OR REPLACE TRIGGER waste_reports_alert
AFTER INSERT OR UPDATE OF severity_level, waste_category, status ON waste_reports
FOR EACH ROW
WHEN (
    (NEW.severity_level >= 4 OR NEW.waste_category = 'BLOCKED_DRAINAGE')
    AND NVL(NEW.status, 'OPEN') <> 'RESOLVED'
)
DECLARE
    v_alert_msg VARCHAR2(400);
BEGIN
    v_alert_msg := 'Urgent report #' || :NEW.report_id ||
                   ' in cell #' || :NEW.cell_id ||
                   ' [' || :NEW.waste_category || ', severity=' || :NEW.severity_level || ']';

    INSERT INTO alert_logs (
        report_id, cell_id, alert_type, alert_message, created_at
    ) VALUES (
        :NEW.report_id,
        :NEW.cell_id,
        CASE WHEN :NEW.severity_level = 5 OR :NEW.waste_category = 'BLOCKED_DRAINAGE'
             THEN 'CRITICAL' ELSE 'HIGH' END,
        v_alert_msg,
        SYSTIMESTAMP
    );
EXCEPTION
    WHEN OTHERS THEN
        NULL;
END waste_reports_alert;
/

-- 2. AUDIT TRIGGER
CREATE OR REPLACE TRIGGER collection_tasks_audit
AFTER INSERT OR UPDATE OR DELETE ON collection_tasks
FOR EACH ROW
DECLARE
    v_action VARCHAR2(20);
    v_label  VARCHAR2(120);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
        v_label  := USER || ' | task#' || :NEW.task_id || ' (rep#' || :NEW.report_id || ', ' || :NEW.task_status || ')';
    ELSIF UPDATING THEN
        v_action := 'UPDATE';
        v_label  := USER || ' | task#' || :NEW.task_id || ' (' || :OLD.task_status || '->' || :NEW.task_status || ', ' || NVL(TO_CHAR(:NEW.collected_kg), '0') || 'kg)';
    ELSE
        v_action := 'DELETE';
        v_label  := USER || ' | task#' || :OLD.task_id || ' (rep#' || :OLD.report_id || ')';
    END IF;

    INSERT INTO audit_logs (
        table_name, action_type, app_user_label, changed_at
    ) VALUES (
        'COLLECTION_TASKS',
        v_action,
        SUBSTR(v_label, 1, 120),
        SYSTIMESTAMP
    );
END collection_tasks_audit;
/

-- 3. PACKAGE SPECIFICATION
CREATE OR REPLACE PACKAGE kuwad_core AS
    PROCEDURE submit_report (
        p_cell_id        IN  waste_reports.cell_id%TYPE,
        p_reporter_name  IN  waste_reports.reporter_name%TYPE,
        p_reporter_phone IN  waste_reports.reporter_phone%TYPE,
        p_waste_category IN  waste_reports.waste_category%TYPE,
        p_severity_level IN  waste_reports.severity_level%TYPE,
        p_description    IN  waste_reports.description%TYPE,
        p_report_id      OUT waste_reports.report_id%TYPE
    );

    PROCEDURE assign_task (
        p_report_id      IN  collection_tasks.report_id%TYPE,
        p_officer_id     IN  collection_tasks.assigned_officer%TYPE,
        p_task_id        OUT collection_tasks.task_id%TYPE
    );

    PROCEDURE complete_task (
        p_task_id        IN  collection_tasks.task_id%TYPE,
        p_collected_kg   IN  collection_tasks.collected_kg%TYPE
    );

    FUNCTION calc_cell_risk_score (
        p_cell_id        IN  cells.cell_id%TYPE
    ) RETURN NUMBER;
END kuwad_core;
/

-- 4. PACKAGE BODY
CREATE OR REPLACE PACKAGE BODY kuwad_core AS

    PROCEDURE submit_report (
        p_cell_id        IN  waste_reports.cell_id%TYPE,
        p_reporter_name  IN  waste_reports.reporter_name%TYPE,
        p_reporter_phone IN  waste_reports.reporter_phone%TYPE,
        p_waste_category IN  waste_reports.waste_category%TYPE,
        p_severity_level IN  waste_reports.severity_level%TYPE,
        p_description    IN  waste_reports.description%TYPE,
        p_report_id      OUT waste_reports.report_id%TYPE
    ) IS
        v_cnt NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_cnt FROM cells WHERE cell_id = p_cell_id;
        IF v_cnt = 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Cell ID ' || p_cell_id || ' does not exist');
        END IF;

        IF p_severity_level NOT BETWEEN 1 AND 5 THEN
            RAISE_APPLICATION_ERROR(-20002, 'Severity level must be between 1 and 5');
        END IF;

        INSERT INTO waste_reports (
            cell_id, reporter_name, reporter_phone,
            waste_category, severity_level, status, description
        ) VALUES (
            p_cell_id, p_reporter_name, p_reporter_phone,
            p_waste_category, p_severity_level, 'OPEN', p_description
        )
        RETURNING report_id INTO p_report_id;

        COMMIT;
    END submit_report;

    PROCEDURE assign_task (
        p_report_id      IN  collection_tasks.report_id%TYPE,
        p_officer_id     IN  collection_tasks.assigned_officer%TYPE,
        p_task_id        OUT collection_tasks.task_id%TYPE
    ) IS
        v_rep_cnt    NUMBER;
        v_officer_ok NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_rep_cnt
        FROM waste_reports
        WHERE report_id = p_report_id;

        IF v_rep_cnt = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Report ID ' || p_report_id || ' not found');
        END IF;

        SELECT COUNT(*) INTO v_officer_ok
        FROM users
        WHERE user_id = p_officer_id
          AND role = 'OFFICER'
          AND NVL(is_active, 'Y') = 'Y';

        IF v_officer_ok = 0 THEN
            RAISE_APPLICATION_ERROR(-20004, 'User ID ' || p_officer_id || ' is not an active OFFICER.');
        END IF;

        INSERT INTO collection_tasks (
            report_id, assigned_officer, collected_kg, task_status
        ) VALUES (
            p_report_id, p_officer_id, 0, 'ASSIGNED'
        )
        RETURNING task_id INTO p_task_id;

        UPDATE waste_reports
        SET status = 'IN_PROGRESS'
        WHERE report_id = p_report_id
          AND status = 'OPEN';

        COMMIT;
    END assign_task;

    PROCEDURE complete_task (
        p_task_id        IN  collection_tasks.task_id%TYPE,
        p_collected_kg   IN  collection_tasks.collected_kg%TYPE
    ) IS
        v_report_id collection_tasks.report_id%TYPE;
    BEGIN
        IF p_collected_kg < 0 THEN
            RAISE_APPLICATION_ERROR(-20005, 'Collected weight (kg) cannot be negative.');
        END IF;

        UPDATE collection_tasks
        SET collected_kg = p_collected_kg,
            task_status  = 'COMPLETED'
        WHERE task_id = p_task_id
        RETURNING report_id INTO v_report_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20006, 'Task ID ' || p_task_id || ' not found.');
        END IF;

        UPDATE waste_reports
        SET status = 'RESOLVED'
        WHERE report_id = v_report_id;

        COMMIT;
    END complete_task;

    FUNCTION calc_cell_risk_score (
        p_cell_id IN cells.cell_id%TYPE
    ) RETURN NUMBER IS
        v_open_severity_sum NUMBER := 0;
        v_drainage_cnt      NUMBER := 0;
        v_score             NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(severity_level), 0),
               NVL(SUM(CASE WHEN waste_category = 'BLOCKED_DRAINAGE' THEN 1 ELSE 0 END), 0)
        INTO v_open_severity_sum, v_drainage_cnt
        FROM waste_reports
        WHERE cell_id = p_cell_id
          AND NVL(status, 'OPEN') <> 'RESOLVED';

        v_score := v_open_severity_sum + (v_drainage_cnt * 5);
        RETURN v_score;
    END calc_cell_risk_score;

END kuwad_core;
/

