-- =====================================================
-- FILE   : 06_triggers.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: Automatic business-rule triggers (6+ triggers) and
--          history/audit triggers in PL/SQL.
-- Run as : LECTURER (after 05_security_and_rules_pkg.sql)
-- =====================================================

-- -----------------------------------------------------
-- Trigger 1: Validate emission values, auto-calculate CO2 per capita
--            when missing (if population > 0), and auto-flag PENDING
--            when CO2 per capita exceeds OUTLIER_LIMIT_PER_CAPITA.
-- -----------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cyd_validate_and_status
BEFORE INSERT OR UPDATE ON country_yearly_data
FOR EACH ROW
DECLARE
    v_outlier_limit NUMBER;
BEGIN
    IF :NEW.data_year IS NULL OR :NEW.data_year < 1750 OR :NEW.data_year > 2100 THEN
        RAISE_APPLICATION_ERROR(-20005, 'Invalid year (' || NVL(TO_CHAR(:NEW.data_year), 'NULL') || '): must be between 1750 and 2100.');
    END IF;

    IF :NEW.co2 IS NULL OR :NEW.co2 < 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'Invalid CO2 value: CO2 cannot be NULL or negative.');
    END IF;

    -- Auto-calculate CO2 per capita (tonnes/person) if not provided and population > 0
    -- Note: OWID CO2 is in million tonnes, so (co2 * 1,000,000) / population = tonnes/person
    IF :NEW.co2_per_capita IS NULL AND :NEW.population IS NOT NULL AND :NEW.population > 0 THEN
        :NEW.co2_per_capita := ROUND((:NEW.co2 * 1000000) / :NEW.population, 6);
    END IF;

    -- Only re-evaluate outlier PENDING status on INSERT or when co2_per_capita changes
    IF INSERTING OR (UPDATING AND NVL(:NEW.co2_per_capita, -1) <> NVL(:OLD.co2_per_capita, -1)) THEN
        v_outlier_limit := pkg_security.fn_get_setting('OUTLIER_LIMIT_PER_CAPITA');
        IF :NEW.co2_per_capita IS NOT NULL AND :NEW.co2_per_capita > v_outlier_limit THEN
            :NEW.data_status := 'PENDING';
        ELSIF :NEW.data_status IS NULL THEN
            :NEW.data_status := 'VALID';
        END IF;
    END IF;
END;
/

-- -----------------------------------------------------
-- Trigger 2 (Compound Trigger):
--   a) Auto-insert into OUTLIER_FLAGS when data_status = 'PENDING'
--   b) Auto-generate ALERTS when YoY CO2 per capita rises above
--      ALERT_LIMIT_PERCENT (safe from ORA-04091 mutating table)
-- -----------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cyd_flag_and_alert
FOR INSERT OR UPDATE ON country_yearly_data
COMPOUND TRIGGER

    TYPE t_row_rec IS RECORD (
        iso_code       VARCHAR2(3),
        data_year      NUMBER(4),
        co2_per_capita NUMBER
    );
    TYPE t_row_tab IS TABLE OF t_row_rec INDEX BY PLS_INTEGER;
    g_rows t_row_tab;

    BEFORE STATEMENT IS
    BEGIN
        g_rows.DELETE;
    END BEFORE STATEMENT;

    AFTER EACH ROW IS
        v_outlier_limit NUMBER;
        v_idx           PLS_INTEGER;
    BEGIN
        IF NOT pkg_security.g_bulk_load_mode THEN
            IF :NEW.data_status = 'PENDING' AND :NEW.co2_per_capita IS NOT NULL THEN
                IF INSERTING OR NVL(:NEW.co2_per_capita, -1) <> NVL(:OLD.co2_per_capita, -1) THEN
                    v_outlier_limit := pkg_security.fn_get_setting('OUTLIER_LIMIT_PER_CAPITA');
                    MERGE INTO outlier_flags f
                    USING (SELECT :NEW.data_id AS data_id FROM dual) s
                    ON (f.data_id = s.data_id)
                    WHEN NOT MATCHED THEN
                        INSERT (data_id, co2_per_capita, limit_used, review_status)
                        VALUES (:NEW.data_id, :NEW.co2_per_capita, v_outlier_limit, 'PENDING');
                END IF;
            END IF;

            IF :NEW.co2_per_capita IS NOT NULL THEN
                IF INSERTING OR NVL(:NEW.co2_per_capita, -1) <> NVL(:OLD.co2_per_capita, -1) THEN
                    v_idx := g_rows.COUNT + 1;
                    g_rows(v_idx).iso_code       := :NEW.iso_code;
                    g_rows(v_idx).data_year      := :NEW.data_year;
                    g_rows(v_idx).co2_per_capita := :NEW.co2_per_capita;
                END IF;
            END IF;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_alert_limit NUMBER;
        v_prev_pc     NUMBER;
        v_pct_change  NUMBER;
        v_iso         VARCHAR2(3);
        v_year        NUMBER(4);
        v_curr_pc     NUMBER;
    BEGIN
        IF NOT pkg_security.g_bulk_load_mode AND g_rows.COUNT > 0 THEN
            v_alert_limit := pkg_security.fn_get_setting('ALERT_LIMIT_PERCENT');

            FOR i IN 1 .. g_rows.COUNT LOOP
                v_iso     := g_rows(i).iso_code;
                v_year    := g_rows(i).data_year;
                v_curr_pc := g_rows(i).co2_per_capita;

                BEGIN
                    SELECT co2_per_capita
                    INTO v_prev_pc
                    FROM country_yearly_data
                    WHERE iso_code = v_iso
                      AND data_year = v_year - 1
                      AND co2_per_capita IS NOT NULL;

                    IF v_prev_pc > 0 THEN
                        v_pct_change := ROUND(((v_curr_pc - v_prev_pc) / v_prev_pc) * 100, 2);
                        IF v_pct_change > v_alert_limit THEN
                            MERGE INTO alerts a
                            USING (SELECT v_iso AS iso_code, v_year AS data_year FROM dual) s
                            ON (a.iso_code = s.iso_code AND a.data_year = s.data_year)
                            WHEN MATCHED THEN
                                UPDATE SET a.previous_value = v_prev_pc,
                                           a.current_value  = v_curr_pc,
                                           a.change_percent = v_pct_change,
                                           a.limit_used     = v_alert_limit
                            WHEN NOT MATCHED THEN
                                INSERT (iso_code, data_year, previous_value, current_value, change_percent, limit_used)
                                VALUES (v_iso, v_year, v_prev_pc,
                                        v_curr_pc, v_pct_change, v_alert_limit);
                        END IF;
                    END IF;
                EXCEPTION
                    WHEN NO_DATA_FOUND THEN
                        NULL;
                END;
            END LOOP;
        END IF;

        g_rows.DELETE;
    END AFTER STATEMENT;

END trg_cyd_flag_and_alert;
/

-- -----------------------------------------------------
-- Trigger 3: Auto-stamp review timestamp, sync COUNTRY_YEARLY_DATA
--            status when an Analyst approves/rejects an outlier, and audit.
-- -----------------------------------------------------
CREATE OR REPLACE TRIGGER trg_outlier_review_before
BEFORE UPDATE OF review_status ON outlier_flags
FOR EACH ROW
BEGIN
    IF :NEW.review_status NOT IN ('PENDING', 'APPROVED', 'REJECTED') THEN
        RAISE_APPLICATION_ERROR(-20009, 'Review status must be PENDING, APPROVED, or REJECTED.');
    END IF;

    IF :NEW.review_status <> 'PENDING' THEN
        IF :NEW.reviewed_by IS NULL THEN
            RAISE_APPLICATION_ERROR(-20009, 'reviewed_by is required when approving or rejecting an outlier.');
        END IF;
        :NEW.reviewed_at := SYSDATE;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_outlier_review_after
AFTER UPDATE OF review_status ON outlier_flags
FOR EACH ROW
BEGIN
    IF :NEW.review_status = 'APPROVED' THEN
        UPDATE country_yearly_data
        SET data_status = 'VALID'
        WHERE data_id = :NEW.data_id;
    ELSIF :NEW.review_status = 'REJECTED' THEN
        UPDATE country_yearly_data
        SET data_status = 'PENDING'
        WHERE data_id = :NEW.data_id;
    END IF;

    INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
    VALUES (
        'OUTLIER_FLAGS',
        'UPDATE',
        'FLAG_ID=' || :NEW.flag_id,
        'STATUS=' || :OLD.review_status,
        'STATUS=' || :NEW.review_status || '; NOTE=' || NVL(:NEW.decision_note, '-'),
        pkg_security.fn_get_actor
    );
END;
/

-- -----------------------------------------------------
-- Trigger 4: Auto-generate a predictive alert in ALERTS when
--            the chosen prediction exceeds ALERT_LIMIT_PERCENT
--            over the latest historical year.
-- -----------------------------------------------------
CREATE OR REPLACE TRIGGER trg_pred_exceed_limit_alert
AFTER INSERT OR UPDATE ON predictions
FOR EACH ROW
WHEN (NEW.is_chosen = 'Y')
DECLARE
    v_alert_limit NUMBER;
    v_last_pc     NUMBER;
    v_pct_change  NUMBER;
BEGIN
    v_alert_limit := pkg_security.fn_get_setting('ALERT_LIMIT_PERCENT');

    BEGIN
        SELECT co2_per_capita
        INTO v_last_pc
        FROM (
            SELECT co2_per_capita
            FROM country_yearly_data
            WHERE iso_code = :NEW.iso_code
              AND data_year < :NEW.target_year
              AND co2_per_capita IS NOT NULL
              AND data_status = 'VALID'
            ORDER BY data_year DESC
        )
        WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_last_pc := NULL;
    END;

    IF v_last_pc IS NOT NULL AND v_last_pc > 0 THEN
        v_pct_change := ROUND(((:NEW.predicted_value - v_last_pc) / v_last_pc) * 100, 2);
        IF v_pct_change > v_alert_limit THEN
            MERGE INTO alerts a
            USING (SELECT :NEW.iso_code AS iso_code, :NEW.target_year AS data_year FROM dual) s
            ON (a.iso_code = s.iso_code AND a.data_year = s.data_year)
            WHEN MATCHED THEN
                UPDATE SET a.previous_value = v_last_pc,
                           a.current_value  = :NEW.predicted_value,
                           a.change_percent = v_pct_change,
                           a.limit_used     = v_alert_limit
            WHEN NOT MATCHED THEN
                INSERT (iso_code, data_year, previous_value, current_value, change_percent, limit_used)
                VALUES (:NEW.iso_code, :NEW.target_year, v_last_pc, :NEW.predicted_value,
                        v_pct_change, v_alert_limit);
        END IF;
    END IF;
END;
/

-- -----------------------------------------------------
-- Trigger 5: Block deletion of historical / audit records
--            and log DELETE_BLOCKED via autonomous transaction.
-- -----------------------------------------------------
CREATE OR REPLACE TRIGGER trg_block_delete_cyd
BEFORE DELETE ON country_yearly_data
FOR EACH ROW
BEGIN
    pkg_security.log_audit_autonomous(
        'COUNTRY_YEARLY_DATA',
        'DELETE_BLOCKED',
        'DATA_ID=' || :OLD.data_id,
        'ISO=' || :OLD.iso_code || ',YEAR=' || :OLD.data_year || ',CO2=' || :OLD.co2,
        'BLOCKED'
    );
    RAISE_APPLICATION_ERROR(-20008, 'Delete blocked: historical emission records cannot be deleted.');
END;
/

CREATE OR REPLACE TRIGGER trg_block_delete_audit
BEFORE DELETE ON audit_log
FOR EACH ROW
BEGIN
    pkg_security.log_audit_autonomous(
        'AUDIT_LOG',
        'DELETE_BLOCKED',
        'LOG_ID=' || :OLD.log_id,
        'TABLE=' || :OLD.table_name || ',ACTION=' || :OLD.action_type,
        'BLOCKED'
    );
    RAISE_APPLICATION_ERROR(-20008, 'Delete blocked: audit log history cannot be deleted.');
END;
/

-- -----------------------------------------------------
-- Trigger 6 (History / Audit Triggers):
--   Track changes to APP_USERS (including ROLE_CHANGE),
--   SETTINGS, and manual changes to COUNTRY_YEARLY_DATA.
-- -----------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_app_users
AFTER INSERT OR UPDATE ON app_users
FOR EACH ROW
DECLARE
    v_action VARCHAR2(20);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
        INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
        VALUES (
            'APP_USERS',
            v_action,
            'USER_ID=' || :NEW.user_id,
            NULL,
            'USER=' || :NEW.db_username || ',ROLE_ID=' || :NEW.role_id || ',STATUS=' || :NEW.account_status,
            pkg_security.fn_get_actor
        );
    ELSE
        IF :OLD.role_id <> :NEW.role_id THEN
            v_action := 'ROLE_CHANGE';
        ELSE
            v_action := 'UPDATE';
        END IF;

        INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
        VALUES (
            'APP_USERS',
            v_action,
            'USER_ID=' || :NEW.user_id,
            'USER=' || :OLD.db_username || ',ROLE_ID=' || :OLD.role_id || ',STATUS=' || :OLD.account_status,
            'USER=' || :NEW.db_username || ',ROLE_ID=' || :NEW.role_id || ',STATUS=' || :NEW.account_status,
            pkg_security.fn_get_actor
        );
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_settings
AFTER UPDATE ON settings
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
    VALUES (
        'SETTINGS',
        'UPDATE',
        :NEW.setting_name,
        'VALUE=' || :OLD.setting_value,
        'VALUE=' || :NEW.setting_value,
        pkg_security.fn_get_actor
    );
END;
/

CREATE OR REPLACE TRIGGER trg_audit_cyd
AFTER INSERT OR UPDATE ON country_yearly_data
FOR EACH ROW
BEGIN
    IF NOT pkg_security.g_bulk_load_mode THEN
        IF INSERTING THEN
            INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
            VALUES (
                'COUNTRY_YEARLY_DATA',
                'INSERT',
                :NEW.iso_code || '-' || :NEW.data_year,
                NULL,
                'CO2=' || :NEW.co2 || ',PC=' || NVL(TO_CHAR(:NEW.co2_per_capita), 'NULL') || ',STATUS=' || :NEW.data_status,
                pkg_security.fn_get_actor
            );
        ELSE
            INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
            VALUES (
                'COUNTRY_YEARLY_DATA',
                'UPDATE',
                :NEW.iso_code || '-' || :NEW.data_year,
                'CO2=' || :OLD.co2 || ',PC=' || NVL(TO_CHAR(:OLD.co2_per_capita), 'NULL') || ',STATUS=' || :OLD.data_status,
                'CO2=' || :NEW.co2 || ',PC=' || NVL(TO_CHAR(:NEW.co2_per_capita), 'NULL') || ',STATUS=' || :NEW.data_status,
                pkg_security.fn_get_actor
            );
        END IF;
    END IF;
END;
/
