SET SERVEROUTPUT ON
/*
 * File:      08_triggers.sql
 * Purpose:   Implement triggers TR1 through TR7 for automatic status updates,
 *            alert creation, immutable audit logging, and WPdx import protection.
 * Run Order: 08 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

-- TR1: AFTER INSERT on MAINTENANCE_REQUEST -> set reported_status_id to NON_FUNCTIONAL
CREATE OR REPLACE TRIGGER trg_mr_after_ins
    AFTER INSERT ON maintenance_request
    FOR EACH ROW
BEGIN
    pkg_points.sync_reported_status(:NEW.point_id, 'NON_FUNCTIONAL');
END;
/

-- TR2: AFTER UPDATE of reported_status_id on WATER_POINT -> create STATUS_NON_FUNCTIONAL alert
CREATE OR REPLACE TRIGGER trg_wp_after_upd_status
    AFTER UPDATE OF reported_status_id ON water_point
    FOR EACH ROW
DECLARE
    v_new_code functionality_status.code%TYPE;
BEGIN
    IF :NEW.reported_status_id IS NOT NULL
       AND NVL(:OLD.reported_status_id, -1) <> :NEW.reported_status_id THEN
        SELECT code
          INTO v_new_code
          FROM functionality_status
         WHERE status_id = :NEW.reported_status_id;

        IF v_new_code = 'NON_FUNCTIONAL' THEN
            INSERT INTO alert (point_id, alert_type, message, is_resolved)
            VALUES (
                :NEW.point_id,
                'STATUS_NON_FUNCTIONAL',
                'Water point reported status changed to NON_FUNCTIONAL.',
                'N'
            );
        END IF;
    END IF;
END;
/

-- TR3: AFTER UPDATE of status on MAINTENANCE_REQUEST -> restore FUNCTIONAL if no other open request
-- Implemented as a Compound Trigger to avoid ORA-04091 mutating-table errors.
CREATE OR REPLACE TRIGGER trg_mr_after_upd_closed
    FOR UPDATE OF status ON maintenance_request
    COMPOUND TRIGGER

    TYPE t_point_id_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_closed_points t_point_id_tab;

    BEFORE STATEMENT IS
    BEGIN
        v_closed_points.DELETE;
    END BEFORE STATEMENT;

    AFTER EACH ROW IS
    BEGIN
        IF :NEW.status = 'CLOSED' AND :OLD.status <> 'CLOSED' THEN
            v_closed_points(v_closed_points.COUNT + 1) := :NEW.point_id;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_pid      NUMBER;
        v_open_cnt NUMBER;
    BEGIN
        FOR i IN 1 .. v_closed_points.COUNT LOOP
            v_pid := v_closed_points(i);
            v_open_cnt := pkg_requests.f_open_request_count(v_pid);
            IF v_open_cnt = 0 THEN
                pkg_points.sync_reported_status(v_pid, 'FUNCTIONAL');
            END IF;
        END LOOP;
    END AFTER STATEMENT;
END trg_mr_after_upd_closed;
/

-- TR4: AFTER INSERT on PREDICTION when risk_score >= 0.70 -> create PREDICTED_RISK alert
CREATE OR REPLACE TRIGGER trg_pred_after_ins
    AFTER INSERT ON prediction
    FOR EACH ROW
    WHEN (NEW.risk_score >= 0.70)
BEGIN
    INSERT INTO alert (point_id, alert_type, message, is_resolved)
    VALUES (
        :NEW.point_id,
        'PREDICTED_RISK',
        'High predicted non-functional risk (' || TRIM(TO_CHAR(:NEW.risk_score, '0.0000')) ||
        ') from ' || :NEW.model_name || '.',
        'N'
    );
END;
/

-- TR5a: Audit trigger on WATER_POINT
CREATE OR REPLACE TRIGGER trg_wp_audit
    AFTER INSERT OR UPDATE OR DELETE ON water_point
    FOR EACH ROW
DECLARE
    v_action VARCHAR2(10);
    v_rec_id NUMBER;
    v_old    VARCHAR2(4000);
    v_new    VARCHAR2(4000);
    v_reason VARCHAR2(300);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
        v_rec_id := :NEW.point_id;
    ELSIF UPDATING THEN
        v_action := 'UPDATE';
        v_rec_id := :NEW.point_id;
        v_old := 'imp_status=' || :OLD.imported_status_id ||
                 '|rep_status=' || NVL(TO_CHAR(:OLD.reported_status_id), 'NULL') ||
                 '|district=' || :OLD.district_id ||
                 '|origin=' || :OLD.data_origin;
    ELSE
        v_action := 'DELETE';
        v_rec_id := :OLD.point_id;
        v_old := 'source_code=' || :OLD.source_code || '|origin=' || :OLD.data_origin;
    END IF;

    IF INSERTING OR UPDATING THEN
        v_reason := pkg_points.f_last_status_reason;
        v_new := 'source_code=' || :NEW.source_code ||
                 '|imp_status=' || :NEW.imported_status_id ||
                 '|rep_status=' || NVL(TO_CHAR(:NEW.reported_status_id), 'NULL') ||
                 '|origin=' || :NEW.data_origin ||
                 CASE WHEN v_reason IS NOT NULL THEN '|reason=' || v_reason ELSE '' END;
    END IF;

    INSERT INTO audit_log (
        table_name, record_id, action, old_value, new_value, app_user_id, db_user, changed_at
    ) VALUES (
        'WATER_POINT', v_rec_id, v_action, v_old, v_new, pkg_security.f_current_user_id, USER, SYSTIMESTAMP
    );
END;
/

-- TR5b: Audit trigger on MAINTENANCE_REQUEST
CREATE OR REPLACE TRIGGER trg_mr_audit
    AFTER INSERT OR UPDATE OR DELETE ON maintenance_request
    FOR EACH ROW
DECLARE
    v_action VARCHAR2(10);
    v_rec_id NUMBER;
    v_old    VARCHAR2(4000);
    v_new    VARCHAR2(4000);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
        v_rec_id := :NEW.request_id;
    ELSIF UPDATING THEN
        v_action := 'UPDATE';
        v_rec_id := :NEW.request_id;
        v_old := 'point_id=' || :OLD.point_id || '|status=' || :OLD.status;
    ELSE
        v_action := 'DELETE';
        v_rec_id := :OLD.request_id;
        v_old := 'point_id=' || :OLD.point_id || '|status=' || :OLD.status;
    END IF;

    IF INSERTING OR UPDATING THEN
        v_new := 'point_id=' || :NEW.point_id || '|status=' || :NEW.status || '|origin=' || :NEW.data_origin;
    END IF;

    INSERT INTO audit_log (
        table_name, record_id, action, old_value, new_value, app_user_id, db_user, changed_at
    ) VALUES (
        'MAINTENANCE_REQUEST', v_rec_id, v_action, v_old, v_new, pkg_security.f_current_user_id, USER, SYSTIMESTAMP
    );
END;
/

-- TR5c: Audit trigger on APP_USER (never logs password_hash or email)
CREATE OR REPLACE TRIGGER trg_au_audit
    AFTER INSERT OR UPDATE OR DELETE ON app_user
    FOR EACH ROW
DECLARE
    v_action VARCHAR2(10);
    v_rec_id NUMBER;
    v_old    VARCHAR2(4000);
    v_new    VARCHAR2(4000);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
        v_rec_id := :NEW.user_id;
    ELSIF UPDATING THEN
        v_action := 'UPDATE';
        v_rec_id := :NEW.user_id;
        v_old := 'role_id=' || :OLD.role_id ||
                 '|district_id=' || NVL(TO_CHAR(:OLD.district_id), 'NULL') ||
                 '|is_active=' || :OLD.is_active;
    ELSE
        v_action := 'DELETE';
        v_rec_id := :OLD.user_id;
        v_old := 'role_id=' || :OLD.role_id || '|is_active=' || :OLD.is_active;
    END IF;

    IF INSERTING OR UPDATING THEN
        v_new := 'role_id=' || :NEW.role_id ||
                 '|district_id=' || NVL(TO_CHAR(:NEW.district_id), 'NULL') ||
                 '|is_active=' || :NEW.is_active ||
                 '|origin=' || :NEW.data_origin;
    END IF;

    INSERT INTO audit_log (
        table_name, record_id, action, old_value, new_value, app_user_id, db_user, changed_at
    ) VALUES (
        'APP_USER', v_rec_id, v_action, v_old, v_new, pkg_security.f_current_user_id, USER, SYSTIMESTAMP
    );
END;
/

-- TR6: BEFORE UPDATE or DELETE on AUDIT_LOG -> immutable
CREATE OR REPLACE TRIGGER trg_audit_immutable
    BEFORE UPDATE OR DELETE ON audit_log
    FOR EACH ROW
BEGIN
    pkg_errors.raise_error(pkg_errors.c_audit_immutable);
END;
/

-- TR7: BEFORE UPDATE or DELETE on WATER_POINT where data_origin = 'WPDX_IMPORT'
CREATE OR REPLACE TRIGGER trg_wp_protect_import
    BEFORE UPDATE OR DELETE ON water_point
    FOR EACH ROW
BEGIN
    IF :OLD.data_origin = 'WPDX_IMPORT' AND NOT pkg_load.is_loading THEN
        IF DELETING THEN
            pkg_errors.raise_error(pkg_errors.c_imported_row_locked);
        END IF;

        IF NOT pkg_points.is_status_sync_active THEN
            pkg_errors.raise_error(pkg_errors.c_imported_row_locked);
        END IF;

        IF UPDATING('SOURCE_CODE')
           OR UPDATING('SOURCE_ID')
           OR UPDATING('DISTRICT_ID')
           OR UPDATING('TYPE_ID')
           OR UPDATING('IMPORTED_STATUS_ID')
           OR UPDATING('POINT_NAME')
           OR UPDATING('INSTALL_YEAR')
           OR UPDATING('LATITUDE')
           OR UPDATING('LONGITUDE')
           OR UPDATING('DATA_ORIGIN')
           OR UPDATING('REPORT_DATE')
           OR UPDATING('CREATED_AT') THEN
            pkg_errors.raise_error(pkg_errors.c_imported_row_locked);
        END IF;
    END IF;
END;
/

SELECT trigger_name, table_name, triggering_event, status
FROM user_triggers
ORDER BY trigger_name;
