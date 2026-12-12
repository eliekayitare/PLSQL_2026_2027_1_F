SET SERVEROUTPUT ON;
-- ============================================================================
-- INSY 8311: Database Development with PL/SQL - Final Project
-- Project: Rwanda Farm Rainfall Risk Advisor
-- Author: IRADUKUNDA Diane (20251SEN123) - Group F
-- File: 03_triggers_and_rules.sql
-- Purpose: Enforces automated Drought/Flood alerting (Compound Trigger),
--          Role/District security rules, and immutable Audit Logging.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. COMPOUND TRIGGER: AUTOMATED DROUGHT & FLOOD ALERTS (Rules 4 & 5)
--    Uses a Compound Trigger to avoid ORA-04091 (mutating table error)
--    when querying RAINFALL_RECORDS across N consecutive dekad periods.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_check_rainfall_risk
FOR INSERT ON rainfall_records
COMPOUND TRIGGER

    TYPE t_rec_info IS RECORD (
        record_id        rainfall_records.record_id%TYPE,
        district_id      rainfall_records.district_id%TYPE,
        period_date      rainfall_records.period_date%TYPE,
        rainfall_mm      rainfall_records.rainfall_mm%TYPE,
        anomaly_pct      rainfall_records.anomaly_pct%TYPE
    );
    TYPE t_rec_tab IS TABLE OF t_rec_info INDEX BY PLS_INTEGER;
    g_new_rows t_rec_tab;

    AFTER EACH ROW IS
        v_idx PLS_INTEGER := g_new_rows.COUNT + 1;
    BEGIN
        g_new_rows(v_idx).record_id   := :NEW.record_id;
        g_new_rows(v_idx).district_id := :NEW.district_id;
        g_new_rows(v_idx).period_date := :NEW.period_date;
        g_new_rows(v_idx).rainfall_mm := :NEW.rainfall_mm;
        g_new_rows(v_idx).anomaly_pct := :NEW.anomaly_pct;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_drought_pct    thresholds.drought_anomaly_pct%TYPE;
        v_consec_n       thresholds.consecutive_periods_n%TYPE;
        v_heavy_mm       thresholds.heavy_rain_mm%TYPE;
        v_heavy_pct      thresholds.heavy_rain_anomaly_pct%TYPE;
        v_dry_streak     NUMBER;
        v_recent_cnt     NUMBER;
        v_already_open   NUMBER;
        v_dist_name      districts.district_name%TYPE;
    BEGIN
        IF g_new_rows.COUNT = 0 THEN
            RETURN;
        END IF;

        -- Load active national thresholds
        SELECT drought_anomaly_pct, consecutive_periods_n, heavy_rain_mm, heavy_rain_anomaly_pct
        INTO v_drought_pct, v_consec_n, v_heavy_mm, v_heavy_pct
        FROM thresholds
        WHERE parameter_name = 'NATIONAL_DEFAULT_THRESHOLDS';

        FOR i IN 1 .. g_new_rows.COUNT LOOP
            SELECT district_name INTO v_dist_name
            FROM districts
            WHERE district_id = g_new_rows(i).district_id;

            -- A. FLOOD-RISK CHECK (Rule 5: Single dekad exceeds heavy rain threshold)
            IF g_new_rows(i).rainfall_mm >= v_heavy_mm
               OR g_new_rows(i).anomaly_pct >= v_heavy_pct THEN
                INSERT INTO alerts (
                    alert_id, district_id, record_id, period_date, alert_type,
                    severity, trigger_metric, threshold_used, consecutive_count, alert_message
                ) VALUES (
                    seq_alert_id.NEXTVAL,
                    g_new_rows(i).district_id,
                    g_new_rows(i).record_id,
                    g_new_rows(i).period_date,
                    'FLOOD_RISK',
                    CASE WHEN g_new_rows(i).rainfall_mm >= v_heavy_mm * 1.3 THEN 'CRITICAL' ELSE 'HIGH' END,
                    g_new_rows(i).rainfall_mm,
                    v_heavy_mm,
                    1,
                    'Heavy rainfall alert in ' || v_dist_name || ': ' ||
                    ROUND(g_new_rows(i).rainfall_mm, 1) || ' mm (' ||
                    ROUND(g_new_rows(i).anomaly_pct, 1) || '% of normal). Advise drainage & flood protection.'
                );
            END IF;

            -- B. CONSECUTIVE DROUGHT CHECK (Rule 4: N consecutive dekads <= drought threshold)
            IF g_new_rows(i).anomaly_pct <= v_drought_pct THEN
                SELECT COUNT(*),
                       SUM(CASE WHEN anomaly_pct <= v_drought_pct THEN 1 ELSE 0 END)
                INTO v_recent_cnt, v_dry_streak
                FROM (
                    SELECT anomaly_pct
                    FROM rainfall_records
                    WHERE district_id = g_new_rows(i).district_id
                      AND period_date <= g_new_rows(i).period_date
                    ORDER BY period_date DESC
                )
                WHERE ROWNUM <= v_consec_n;

                IF v_recent_cnt = v_consec_n AND v_dry_streak = v_consec_n THEN
                    -- Prevent duplicate drought alert on the exact same period_date
                    SELECT COUNT(*) INTO v_already_open
                    FROM alerts
                    WHERE district_id = g_new_rows(i).district_id
                      AND period_date = g_new_rows(i).period_date
                      AND alert_type  = 'DROUGHT';

                    IF v_already_open = 0 THEN
                        INSERT INTO alerts (
                            alert_id, district_id, record_id, period_date, alert_type,
                            severity, trigger_metric, threshold_used, consecutive_count, alert_message
                        ) VALUES (
                            seq_alert_id.NEXTVAL,
                            g_new_rows(i).district_id,
                            g_new_rows(i).record_id,
                            g_new_rows(i).period_date,
                            'DROUGHT',
                            CASE WHEN g_new_rows(i).anomaly_pct <= 50 THEN 'CRITICAL' ELSE 'HIGH' END,
                            g_new_rows(i).anomaly_pct,
                            v_drought_pct,
                            v_consec_n,
                            'Drought spell alert in ' || v_dist_name || ': ' || v_consec_n ||
                            ' consecutive dekads below ' || v_drought_pct || '% normal rainfall (latest: ' ||
                            ROUND(g_new_rows(i).anomaly_pct, 1) || '%). Advise moisture conservation.'
                        );
                    END IF;
                END IF;
            END IF;
        END LOOP;

        g_new_rows.DELETE;
    END AFTER STATEMENT;
END trg_check_rainfall_risk;
/

-- ----------------------------------------------------------------------------
-- 2. SECURITY TRIGGER: EXTENSION OFFICER ADVISORY AUTHORIZATION (Rules 1 & 3)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_enforce_advisory_security
BEFORE INSERT OR UPDATE ON advisories
FOR EACH ROW
DECLARE
    v_is_active   users.is_active%TYPE;
    v_role_name   roles.role_name%TYPE;
    v_assigned    NUMBER;
BEGIN
    SELECT u.is_active, r.role_name
    INTO v_is_active, v_role_name
    FROM users u
    JOIN roles r ON u.role_id = r.role_id
    WHERE u.user_id = :NEW.officer_id;

    -- Rule 1: Only active accounts can perform actions
    IF v_is_active != 'Y' THEN
        RAISE_APPLICATION_ERROR(-20001, 'Rule 1 Violation: Account ' || :NEW.officer_id || ' is inactive.');
    END IF;

    -- Rule 3a: Only Extension Officers can publish advisories
    IF v_role_name != 'EXTENSION_OFFICER' THEN
        RAISE_APPLICATION_ERROR(-20002, 'Rule 3 Violation: Only Extension Officers can publish advisories.');
    END IF;

    -- Rule 3b: Officer must be assigned to the target district
    SELECT COUNT(*) INTO v_assigned
    FROM officer_districts
    WHERE officer_id  = :NEW.officer_id
      AND district_id = :NEW.district_id;

    IF v_assigned = 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Rule 3 Violation: Extension Officer ' || :NEW.officer_id ||
                                        ' is not assigned to district ' || :NEW.district_id || '.');
    END IF;

    -- Automatically mark linked alert as ADVISORY_ISSUED
    IF INSERTING AND :NEW.alert_id IS NOT NULL THEN
        UPDATE alerts
        SET status = 'ADVISORY_ISSUED'
        WHERE alert_id = :NEW.alert_id;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20004, 'Invalid officer_id: ' || :NEW.officer_id);
END trg_enforce_advisory_security;
/

-- ----------------------------------------------------------------------------
-- 3. SECURITY TRIGGER: FARMER DISTRICT SCOPE & ACTIVE ACCOUNT (Rules 1 & 2)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_enforce_question_security
BEFORE INSERT ON farmer_questions
FOR EACH ROW
DECLARE
    v_is_active        users.is_active%TYPE;
    v_role_name        roles.role_name%TYPE;
    v_user_district_id users.district_id%TYPE;
BEGIN
    SELECT u.is_active, r.role_name, u.district_id
    INTO v_is_active, v_role_name, v_user_district_id
    FROM users u
    JOIN roles r ON u.role_id = r.role_id
    WHERE u.user_id = :NEW.user_id;

    IF v_is_active != 'Y' THEN
        RAISE_APPLICATION_ERROR(-20005, 'Rule 1 Violation: Inactive user cannot submit questions.');
    END IF;

    IF v_role_name = 'FARMER' AND NVL(v_user_district_id, -1) != :NEW.district_id THEN
        RAISE_APPLICATION_ERROR(-20006, 'Rule 2 Violation: Farmers can only query their registered district.');
    END IF;
END trg_enforce_question_security;
/

-- ----------------------------------------------------------------------------
-- 4. AUDIT TRAIL TRIGGERS (Rule 7: Thresholds, Advisories, and User Status)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_thresholds
AFTER INSERT OR UPDATE OR DELETE ON thresholds
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'THRESHOLDS', TO_CHAR(:NEW.threshold_id), 'INSERT', 'ALL', NULL,
                'drought_pct=' || :NEW.drought_anomaly_pct || ', n=' || :NEW.consecutive_periods_n ||
                ', heavy_mm=' || :NEW.heavy_rain_mm);
    ELSIF UPDATING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'THRESHOLDS', TO_CHAR(:NEW.threshold_id), 'UPDATE', 'THRESHOLD_PARAMS',
                'drought_pct=' || :OLD.drought_anomaly_pct || ', n=' || :OLD.consecutive_periods_n || ', heavy_mm=' || :OLD.heavy_rain_mm,
                'drought_pct=' || :NEW.drought_anomaly_pct || ', n=' || :NEW.consecutive_periods_n || ', heavy_mm=' || :NEW.heavy_rain_mm);
    ELSIF DELETING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'THRESHOLDS', TO_CHAR(:OLD.threshold_id), 'DELETE', 'ALL', :OLD.parameter_name, NULL);
    END IF;
END trg_audit_thresholds;
/

CREATE OR REPLACE TRIGGER trg_audit_advisories
AFTER INSERT OR UPDATE OR DELETE ON advisories
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'ADVISORIES', TO_CHAR(:NEW.advisory_id), 'INSERT', 'ADVISORY_PUBLISHED', NULL,
                'Officer=' || :NEW.officer_id || ', District=' || :NEW.district_id || ', Channel=' || :NEW.dissemination_channel);
    ELSIF UPDATING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'ADVISORIES', TO_CHAR(:NEW.advisory_id), 'UPDATE', 'RECOMMENDED_ACTION',
                SUBSTR(:OLD.recommended_action, 1, 200), SUBSTR(:NEW.recommended_action, 1, 200));
    ELSIF DELETING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'ADVISORIES', TO_CHAR(:OLD.advisory_id), 'DELETE', 'ALL', :OLD.advisory_title, NULL);
    END IF;
END trg_audit_advisories;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OF is_active, role_id, district_id OR DELETE ON users
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'USERS', TO_CHAR(:NEW.user_id), 'INSERT', 'ACCOUNT_CREATED', NULL,
                :NEW.full_name || ' (is_active=' || :NEW.is_active || ')');
    ELSIF UPDATING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'USERS', TO_CHAR(:NEW.user_id), 'UPDATE', 'STATUS_OR_ROLE',
                'active=' || :OLD.is_active || ', role=' || :OLD.role_id || ', dist=' || :OLD.district_id,
                'active=' || :NEW.is_active || ', role=' || :NEW.role_id || ', dist=' || :NEW.district_id);
    ELSIF DELETING THEN
        INSERT INTO audit_log (audit_id, table_name, record_pk, action_type, column_changed, old_value, new_value)
        VALUES (seq_audit_id.NEXTVAL, 'USERS', TO_CHAR(:OLD.user_id), 'DELETE', 'ACCOUNT_DELETED', :OLD.full_name, NULL);
    END IF;
END trg_audit_users;
/