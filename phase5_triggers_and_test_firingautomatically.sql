
SET SERVEROUTPUT ON;

-- ============================================================
-- 1. AUDIT PATIENT CHANGES (INSERT, UPDATE, DELETE)
-- ============================================================

CREATE OR REPLACE TRIGGER trg_audit_patients
AFTER INSERT OR UPDATE OF weight_kg, height_cm OR DELETE
ON patients
FOR EACH ROW
DECLARE
    v_user NUMBER;
BEGIN
    v_user := TO_NUMBER(
        SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
        DEFAULT NULL ON CONVERSION ERROR
    );

    IF v_user IS NULL THEN
        RAISE_APPLICATION_ERROR(
            -20012,
            'Patient audit blocked: CLIENT_IDENTIFIER is missing or invalid.'
        );
    END IF;

    IF INSERTING THEN

        INSERT INTO audit_log (
            log_id, user_id, table_name, action_type, record_id,
            action_timestamp, old_value, new_value
        )
        VALUES (
            seq_audit_id.NEXTVAL,
            v_user,
            'PATIENTS',
            'INSERT',
            :NEW.patient_id,
            SYSTIMESTAMP,
            NULL,
            'Weight: ' || NVL(TO_CHAR(:NEW.weight_kg), 'NULL') ||
            ', Height: ' || NVL(TO_CHAR(:NEW.height_cm), 'NULL')
        );

        DBMS_OUTPUT.PUT_LINE(
            'Patient insert succeeded for ID ' || :NEW.patient_id || '.'
        );

    ELSIF UPDATING THEN

        IF NVL(:OLD.weight_kg, -1) <> NVL(:NEW.weight_kg, -1) THEN

            INSERT INTO audit_log (
                log_id, user_id, table_name, action_type, record_id,
                action_timestamp, old_value, new_value
            )
            VALUES (
                seq_audit_id.NEXTVAL,
                v_user,
                'PATIENTS',
                'UPDATE',
                :NEW.patient_id,
                SYSTIMESTAMP,
                'Old Weight: ' || NVL(TO_CHAR(:OLD.weight_kg), 'NULL'),
                'New Weight: ' || NVL(TO_CHAR(:NEW.weight_kg), 'NULL')
            );

            DBMS_OUTPUT.PUT_LINE(
                'Patient weight update succeeded for ID ' || :NEW.patient_id || '.'
            );
        END IF;

        IF NVL(:OLD.height_cm, -1) <> NVL(:NEW.height_cm, -1) THEN

            INSERT INTO audit_log (
                log_id, user_id, table_name, action_type, record_id,
                action_timestamp, old_value, new_value
            )
            VALUES (
                seq_audit_id.NEXTVAL,
                v_user,
                'PATIENTS',
                'UPDATE',
                :NEW.patient_id,
                SYSTIMESTAMP,
                'Old Height: ' || NVL(TO_CHAR(:OLD.height_cm), 'NULL'),
                'New Height: ' || NVL(TO_CHAR(:NEW.height_cm), 'NULL')
            );

            DBMS_OUTPUT.PUT_LINE(
                'Patient height update succeeded for ID ' || :NEW.patient_id || '.'
            );
        END IF;

    ELSIF DELETING THEN

        INSERT INTO audit_log (
            log_id, user_id, table_name, action_type, record_id,
            action_timestamp, old_value, new_value
        )
        VALUES (
            seq_audit_id.NEXTVAL,
            v_user,
            'PATIENTS',
            'DELETE',
            :OLD.patient_id,
            SYSTIMESTAMP,
            'Weight: ' || NVL(TO_CHAR(:OLD.weight_kg), 'NULL') ||
            ', Height: ' || NVL(TO_CHAR(:OLD.height_cm), 'NULL'),
            NULL
        );

        DBMS_OUTPUT.PUT_LINE(
            'Patient delete succeeded for ID ' || :OLD.patient_id || '.'
        );

    END IF;
END trg_audit_patients;
/

SHOW ERRORS TRIGGER trg_audit_patients;


-- ============================================================
-- 2. AUTOMATIC RISK ASSESSMENT AND URGENT ALERTS
-- ============================================================

CREATE OR REPLACE TRIGGER trg_auto_triage
AFTER INSERT ON health_records
FOR EACH ROW
DECLARE
    v_age_years  NUMBER;
    v_gender_id  NUMBER;
    v_risk_score NUMBER;
    v_risk_level NUMBER;
    v_high_level NUMBER;
    v_model_id   NUMBER;
BEGIN

    SELECT TRUNC(age_days / 365.25), gender_id
    INTO v_age_years, v_gender_id
    FROM patients
    WHERE patient_id = :NEW.patient_id;

    v_risk_score := fn_calculate_cvd_risk(
        v_age_years,
        v_gender_id,
        :NEW.ap_hi,
        :NEW.ap_lo,
        :NEW.cholesterol_id,
        :NEW.smoke
    );

    SELECT MIN(risk_level_id)
    INTO v_risk_level
    FROM risk_levels
    WHERE v_risk_score BETWEEN min_score AND max_score;

    SELECT MAX(risk_level_id)
    INTO v_high_level
    FROM risk_levels;

    SELECT MIN(model_id)
    INTO v_model_id
    FROM prediction_models;

    IF v_risk_level IS NULL OR v_model_id IS NULL THEN
        RAISE_APPLICATION_ERROR(
            -20020,
            'Health record insert failed: missing risk level or model.'
        );
    END IF;

    INSERT INTO predictions (
        prediction_id,
        patient_id,
        model_id,
        risk_score,
        risk_level_id,
        prediction_date
    )
    VALUES (
        seq_prediction_id.NEXTVAL,
        :NEW.patient_id,
        v_model_id,
        v_risk_score,
        v_risk_level,
        SYSTIMESTAMP
    );

    IF v_risk_level = v_high_level OR :NEW.ap_hi >= 180 THEN

        INSERT INTO alerts (
            alert_id,
            patient_id,
            record_id,
            alert_type,
            message,
            severity,
            is_resolved,
            created_at
        )
        VALUES (
            seq_alert_id.NEXTVAL,
            :NEW.patient_id,
            :NEW.record_id,
            'URGENT_TRIAGE',
            'CRITICAL: risk score ' || v_risk_score ||
            ', BP ' || :NEW.ap_hi || '/' || :NEW.ap_lo ||
            '. Immediate cardiology consult.',
            'CRITICAL',
            0,
            SYSTIMESTAMP
        );

        DBMS_OUTPUT.PUT_LINE(
            'Triage succeeded with urgent alert for patient ' ||
            :NEW.patient_id || '.'
        );

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Triage succeeded for patient ' || :NEW.patient_id || '.'
        );

    END IF;
END trg_auto_triage;
/

SHOW ERRORS TRIGGER trg_auto_triage;


-- ============================================================
-- 3. ENFORCE HEALTH RULES
-- ============================================================

CREATE OR REPLACE TRIGGER trg_enforce_health_rules
BEFORE INSERT OR UPDATE ON health_records
FOR EACH ROW
DECLARE
    v_age_days NUMBER;
    v_weight   NUMBER;
    v_height   NUMBER;
    v_bmi      NUMBER;
BEGIN

    IF :NEW.ap_hi IS NULL
       OR :NEW.ap_lo IS NULL
       OR :NEW.ap_hi <= :NEW.ap_lo
       OR :NEW.ap_hi > 250
       OR :NEW.ap_lo < 40
    THEN
        RAISE_APPLICATION_ERROR(
            -20002,
            'Health record blocked: invalid BP ' ||
            NVL(TO_CHAR(:NEW.ap_hi), 'NULL') || '/' ||
            NVL(TO_CHAR(:NEW.ap_lo), 'NULL') || '.'
        );
    END IF;

    SELECT age_days, weight_kg, height_cm
    INTO v_age_days, v_weight, v_height
    FROM patients
    WHERE patient_id = :NEW.patient_id;

    IF v_age_days < 6570 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'Health record blocked: patient ' ||
            :NEW.patient_id || ' is under 18.'
        );
    END IF;

    IF v_height IS NULL OR v_height <= 0 OR v_weight IS NULL THEN
        RAISE_APPLICATION_ERROR(
            -20004,
            'Health record blocked: missing height or weight for patient ' ||
            :NEW.patient_id || '.'
        );
    END IF;

    v_bmi := fn_calculate_bmi(v_weight, v_height);

    IF v_bmi > 60 OR v_bmi < 10 THEN
        RAISE_APPLICATION_ERROR(
            -20003,
            'Health record blocked: BMI ' || v_bmi || ' is out of range.'
        );
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Health rules passed for patient ' || :NEW.patient_id || '.'
    );

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(
            -20005,
            'Health record blocked: patient ' ||
            :NEW.patient_id || ' not found.'
        );
END trg_enforce_health_rules;
/

SHOW ERRORS TRIGGER trg_enforce_health_rules;


-- ============================================================
-- 4. AUTOMATIC BLOOD PRESSURE CATEGORY
-- ============================================================

CREATE OR REPLACE TRIGGER trg_hr_set_bp_category
BEFORE INSERT OR UPDATE OF ap_hi, ap_lo, bp_category_id
ON health_records
FOR EACH ROW
DECLARE
    v_cat_id   bp_categories.category_id%TYPE;
    v_cat_name bp_categories.category_name%TYPE;
BEGIN

    SELECT MAX(category_id)
    INTO v_cat_id
    FROM bp_categories
    WHERE :NEW.ap_hi BETWEEN min_systolic AND max_systolic
       OR :NEW.ap_lo BETWEEN min_diastolic AND max_diastolic;

    IF v_cat_id IS NULL THEN
        RAISE_APPLICATION_ERROR(
            -20021,
            'BP category blocked: no matching BP category found.'
        );
    END IF;

    :NEW.bp_category_id := v_cat_id;

    SELECT category_name
    INTO v_cat_name
    FROM bp_categories
    WHERE category_id = v_cat_id;

    DBMS_OUTPUT.PUT_LINE(
        'BP category ' || v_cat_name || ' set.'
    );

END trg_hr_set_bp_category;
/

SHOW ERRORS TRIGGER trg_hr_set_bp_category;


-- ============================================================
-- 5. BLOCK INACTIVE AI USERS
-- ============================================================

CREATE OR REPLACE TRIGGER trg_ai_log_active_user
BEFORE INSERT ON ai_query_log
FOR EACH ROW
DECLARE
    v_active app_users.is_active%TYPE;
BEGIN

    SELECT is_active
    INTO v_active
    FROM app_users
    WHERE user_id = :NEW.user_id;

    IF v_active <> 1 THEN
        RAISE_APPLICATION_ERROR(
            -20010,
            'AI query blocked: user ' || :NEW.user_id || ' is inactive.'
        );
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'AI query allowed for user ' || :NEW.user_id || '.'
    );

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(
            -20011,
            'AI query blocked: user ' || :NEW.user_id || ' not found.'
        );
END trg_ai_log_active_user;
/

SHOW ERRORS TRIGGER trg_ai_log_active_user;


-- ============================================================
-- 6. VERIFY ALL FIVE TRIGGERS
-- ============================================================

SELECT
    trigger_name,
    status,
    triggering_event,
    table_name
FROM user_triggers
WHERE trigger_name IN (
    'TRG_AUDIT_PATIENTS',
    'TRG_AUTO_TRIAGE',
    'TRG_ENFORCE_HEALTH_RULES',
    'TRG_HR_SET_BP_CATEGORY',
    'TRG_AI_LOG_ACTIVE_USER'
)
ORDER BY trigger_name;

--=======================test 1=========================
SET SERVEROUTPUT ON;

EXEC DBMS_SESSION.SET_IDENTIFIER('1');

INSERT INTO HEALTH_RECORDS (
    record_id, patient_id, assessment_date, ap_hi, ap_lo,
    cholesterol_id, gluc_id, smoke, alco, active, cardio_target
)
VALUES (
    seq_record_id.NEXTVAL,
    1, SYSDATE, 190, 125, 1, 1, 0, 0, 1, 1
);

ROLLBACK;
--====================test 2=========================
BEGIN
    INSERT INTO HEALTH_RECORDS (
        RECORD_ID,
        PATIENT_ID,
        ASSESSMENT_DATE,
        AP_HI,
        AP_LO,
        CHOLESTEROL_ID,
        GLUC_ID,
        SMOKE,
        ALCO,
        ACTIVE
    )
    VALUES (
        SEQ_RECORD_ID.NEXTVAL,
        1,
        SYSDATE,
        80,
        120,
        1,
        1,
        0,
        0,
        1
    );
END;
/
ROLLBACK;


