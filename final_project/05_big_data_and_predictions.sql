
-- KU_WAD Big Data Staging Pipeline & Predictive Baseline Analytics


-- 1. EXTEND PACKAGE SPECIFICATION WITH STAGING BATCH PROCESSOR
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

    PROCEDURE process_staging_batch (
        p_loaded_cnt     OUT NUMBER,
        p_rejected_cnt   OUT NUMBER
    );
END kuwad_core;
/

-- 2. EXTEND PACKAGE BODY WITH VALIDATED PROCESS_STAGING_BATCH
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

    PROCEDURE process_staging_batch (
        p_loaded_cnt     OUT NUMBER,
        p_rejected_cnt   OUT NUMBER
    ) IS
        v_cell_exists NUMBER;
        v_valid_cat   BOOLEAN;
        v_valid_sev   BOOLEAN;
        v_reason      VARCHAR2(250);
    BEGIN
        p_loaded_cnt   := 0;
        p_rejected_cnt := 0;

        FOR rec IN (
            SELECT stg_id, cell_id, waste_category, severity_level
            FROM stg_waste_reports
            WHERE NVL(loaded_flag, 'N') = 'N'
            ORDER BY stg_id
        ) LOOP
            SELECT COUNT(*) INTO v_cell_exists
            FROM cells
            WHERE cell_id = rec.cell_id;

            v_valid_cat := rec.waste_category IN (
                'MISSED_PICKUP',
                'OVERFLOWING_BIN',
                'ILLEGAL_DUMPING',
                'BLOCKED_DRAINAGE'
            );

            v_valid_sev := rec.severity_level BETWEEN 1 AND 5;

            IF v_cell_exists = 0 OR NOT v_valid_cat OR NOT v_valid_sev THEN
                v_reason := 'stg_id=' || rec.stg_id || '; ';
                IF v_cell_exists = 0 THEN
                    v_reason := v_reason || 'Invalid cell_id: ' || NVL(TO_CHAR(rec.cell_id), 'NULL') || '; ';
                END IF;
                IF NOT v_valid_cat THEN
                    v_reason := v_reason || 'Invalid waste_category: ' || NVL(rec.waste_category, 'NULL') || '; ';
                END IF;
                IF NOT v_valid_sev THEN
                    v_reason := v_reason || 'Invalid severity_level: ' || NVL(TO_CHAR(rec.severity_level), 'NULL');
                END IF;

                INSERT INTO rejected_waste_reports (
                    cell_id, severity_level, rejection_reason, rejected_at
                ) VALUES (
                    rec.cell_id,
                    rec.severity_level,
                    SUBSTR(v_reason, 1, 250),
                    SYSTIMESTAMP
                );

                UPDATE stg_waste_reports
                SET loaded_flag = 'R'
                WHERE stg_id = rec.stg_id;

                p_rejected_cnt := p_rejected_cnt + 1;
            ELSE
                INSERT INTO waste_reports (
                    cell_id, reporter_name, reporter_phone,
                    waste_category, severity_level, status, description
                ) VALUES (
                    rec.cell_id, 'STG_BATCH_' || rec.stg_id, 'N/A',
                    rec.waste_category, rec.severity_level, 'OPEN',
                    'Batch ingested from staging ID #' || rec.stg_id
                );

                UPDATE stg_waste_reports
                SET loaded_flag = 'Y'
                WHERE stg_id = rec.stg_id;

                p_loaded_cnt := p_loaded_cnt + 1;
            END IF;
        END LOOP;

        COMMIT;
    END process_staging_batch;

END kuwad_core;
/

-- 3. PREDICTIONS + EICV7 HOUSEHOLD BASELINES VIEW
CREATE OR REPLACE VIEW vw_forecast_vs_baselines AS
WITH district_eicv7 AS (
    SELECT
        district_name,
        COUNT(*) AS surveyed_hh_count,
        SUM(CASE WHEN UPPER(NVL(pit_emptied_flag, 'NO')) IN ('YES', 'Y', '1', 'TRUE')
                 THEN 1 ELSE 0 END) AS pit_emptied_hh_count
    FROM eicv7_hh_baselines
    GROUP BY district_name
)
SELECT
    wp.prediction_id,
    wp.forecast_month,
    wp.model_name,
    wp.predicted_qty_kg,
    d.province_name,
    d.district_name,
    s.sector_name,
    c.cell_id,
    c.cell_name,
    c.est_households,
    c.drainage_risk,
    NVL(e.surveyed_hh_count, 0)     AS district_surveyed_hh,
    NVL(e.pit_emptied_hh_count, 0)  AS district_pit_emptied_hh
FROM waste_predictions wp
JOIN cells c
    ON wp.cell_id = c.cell_id
JOIN sectors s
    ON c.sector_id = s.sector_id
JOIN districts d
    ON s.district_id = d.district_id
LEFT JOIN district_eicv7 e
    ON UPPER(TRIM(d.district_name)) = UPPER(TRIM(e.district_name));