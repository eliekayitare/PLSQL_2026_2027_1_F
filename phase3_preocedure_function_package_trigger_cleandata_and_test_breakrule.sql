--==========================================================================================
--@@@@@@@@@@@@@@@@@@@@@  step 6 BREAK A BUSINESS RULE ON PURPOSE  @@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
--==========================================================================================
-- first create procedures/functions/triggers

CREATE SEQUENCE seq_patient_id START WITH 1000 INCREMENT BY 1;
--CREATE SEQUENCE seq_record_id START WITH 1 INCREMENT BY 1;
CREATE SEQUENCE seq_prediction_id START WITH 1 INCREMENT BY 1;
CREATE SEQUENCE seq_alert_id START WITH 1 INCREMENT BY 1;
--CREATE SEQUENCE seq_reject_id START WITH 1 INCREMENT BY 1;
CREATE SEQUENCE seq_audit_id START WITH 1 INCREMENT BY 1;


CREATE OR REPLACE PACKAGE pkg_errors AS
e_invalid_age  EXCEPTION;
PRAGMA EXCEPTION_INIT(e_invalid_age, -20001);
e_invalid_bp   EXCEPTION;
PRAGMA EXCEPTION_INIT(e_invalid_bp, -20002);
e_invalid_bmi    EXCEPTION;
PRAGMA EXCEPTION_INIT(e_invalid_bmi, -20003);
e_duplicate_daily   EXCEPTION;
PRAGMA EXCEPTION_INIT(e_duplicate_daily, -20004);
END pkg_errors;
/

-- Function 1: Convert Days to Years
CREATE OR REPLACE FUNCTION fn_get_age_years(p_age_days IN NUMBER) RETURN NUMBER IS
BEGIN
RETURN ROUND(p_age_days / 365.25, 1);
END;
/

-- Function 2: Calculate BMI
CREATE OR REPLACE FUNCTION fn_calculate_bmi(p_weight IN NUMBER, p_height IN NUMBER) RETURN NUMBER IS
v_bmi NUMBER;
BEGIN
IF p_height <= 0 THEN RETURN 0; END IF;
v_bmi := p_weight / POWER(p_height / 100, 2);
RETURN ROUND(v_bmi, 2);
END;
/

-- Function 3: Clinical CVD Risk Calculator (0-100%)
CREATE OR REPLACE FUNCTION fn_calculate_cvd_risk (
p_age_years  IN NUMBER,
p_gender_id  IN NUMBER,
p_ap_hi  IN NUMBER,
p_ap_lo  IN NUMBER,
p_chol  IN NUMBER,
p_smoke  IN NUMBER
) RETURN NUMBER IS
v_risk_score NUMBER := 0;
BEGIN
IF p_age_years >= 70 THEN v_risk_score := v_risk_score + 12;
ELSIF p_age_years >= 60 THEN v_risk_score := v_risk_score + 9;
ELSIF p_age_years >= 50 THEN v_risk_score := v_risk_score + 6;
ELSIF p_age_years >= 40 THEN v_risk_score := v_risk_score + 3;
END IF;

IF p_gender_id = 1 THEN v_risk_score := v_risk_score + 4; END IF;

IF p_ap_hi >= 160 OR p_ap_lo >= 100 THEN v_risk_score := v_risk_score + 5;
ELSIF p_ap_hi >= 140 OR p_ap_lo >= 90 THEN v_risk_score := v_risk_score + 3;
ELSIF p_ap_hi >= 120 THEN v_risk_score := v_risk_score + 1;
END IF;

IF p_chol = 3 THEN v_risk_score := v_risk_score + 4;
ELSIF p_chol = 2 THEN v_risk_score := v_risk_score + 2;
END IF;

IF p_smoke = 1 THEN v_risk_score := v_risk_score + 4; END IF;

v_risk_score := ROUND((v_risk_score / 29) * 100, 2);
RETURN v_risk_score;
END;
/

--4

-- Trigger 1: Enforce Business Rules on Health Records
CREATE OR REPLACE TRIGGER trg_enforce_health_rules
BEFORE INSERT OR UPDATE ON HEALTH_RECORDS
FOR EACH ROW
DECLARE
v_age_days NUMBER;
v_weight   NUMBER;
v_height   NUMBER;
v_bmi   NUMBER;
BEGIN
    -- Rule: Systolic must be > Diastolic and within safe range
IF :NEW.ap_hi <= :NEW.ap_lo OR :NEW.ap_hi > 250 OR :NEW.ap_lo < 40 THEN
RAISE_APPLICATION_ERROR(-20002, 'CLINICAL ERROR: Invalid Blood Pressure reading. Systolic must be > Diastolic and within normal ranges.');
END IF;

    -- Rule: Age must be >= 18
SELECT age_days, weight_kg, height_cm INTO v_age_days, v_weight, v_height
FROM PATIENTS WHERE patient_id = :NEW.patient_id;
    
IF v_age_days < 6570 THEN
RAISE_APPLICATION_ERROR(-20001, 'CLINICAL ERROR: Patient must be an adult (18+) for this cardiovascular system.');
END IF;

    -- Rule: BMI must be physiologically possible
v_bmi := fn_calculate_bmi(v_weight, v_height);
IF v_bmi > 60 OR v_bmi < 10 THEN
RAISE_APPLICATION_ERROR(-20003, 'CLINICAL ERROR: BMI of ' || v_bmi || ' is impossible.');
END IF;
END;
/

-- Trigger 2: Automated Triage & Alert Generation
CREATE OR REPLACE TRIGGER trg_auto_triage
AFTER INSERT ON HEALTH_RECORDS
FOR EACH ROW
DECLARE
v_age_years   NUMBER;
v_gender_id   NUMBER;
v_risk_score  NUMBER;
v_risk_level  NUMBER;
BEGIN
SELECT ROUND(age_days / 365.25), gender_id INTO v_age_years, v_gender_id
FROM PATIENTS WHERE patient_id = :NEW.patient_id;

v_risk_score := fn_calculate_cvd_risk(v_age_years, v_gender_id, :NEW.ap_hi, :NEW.ap_lo, :NEW.cholesterol_id, :NEW.smoke);

IF v_risk_score >= 70 THEN v_risk_level := 3;
ELSIF v_risk_score >= 40 THEN v_risk_level := 2;
ELSE v_risk_level := 1;
END IF;

INSERT INTO PREDICTIONS (prediction_id, patient_id, model_id, risk_score, risk_level_id, prediction_date)
VALUES (seq_prediction_id.NEXTVAL, :NEW.patient_id, 1, v_risk_score, v_risk_level, SYSTIMESTAMP);

IF v_risk_score >= 70 OR :NEW.ap_hi >= 180 THEN
INSERT INTO ALERTS (alert_id, patient_id, record_id, alert_type, message, severity, is_resolved)
VALUES (seq_alert_id.NEXTVAL, :NEW.patient_id, :NEW.record_id, 'URGENT_TRIAGE', 
'CRITICAL: Risk is ' || v_risk_score || '%. Immediate cardiology consult.', 'CRITICAL', 0);
END IF;
END;
/

-- Trigger 3: Audit Trail (History of Changes)
CREATE OR REPLACE TRIGGER trg_audit_patients
AFTER UPDATE ON PATIENTS
FOR EACH ROW
BEGIN
INSERT INTO AUDIT_LOG (log_id, user_id, table_name, action_type, record_id, action_timestamp, old_value, new_value)
VALUES (seq_audit_id.NEXTVAL, 1, 'PATIENTS', 'UPDATE', :NEW.patient_id, SYSTIMESTAMP, 
'Old Weight: ' || :OLD.weight_kg, 'New Weight: ' || :NEW.weight_kg);
END;
/

--5

-- Procedure 1: Register a new Patient (WITH CLEAR ERROR HANDLING)
CREATE OR REPLACE PROCEDURE pr_register_patient (
p_national_id IN VARCHAR2,p_age_days  IN NUMBER,p_gender_id  IN NUMBER,
p_height  IN NUMBER,p_weight  IN NUMBER,p_patient_id  OUT NUMBER) IS
BEGIN
IF p_age_days < 6570 THEN
RAISE pkg_errors.e_invalid_age;
END IF;
p_patient_id := seq_patient_id.NEXTVAL;
INSERT INTO PATIENTS (patient_id, national_id, age_days, gender_id, height_cm, weight_kg)
VALUES (p_patient_id, p_national_id, p_age_days, p_gender_id, p_height, p_weight);
COMMIT;
DBMS_OUTPUT.PUT_LINE('SUCCESS: Patient registered with ID ' || p_patient_id);
EXCEPTION
WHEN pkg_errors.e_invalid_age THEN
DBMS_OUTPUT.PUT_LINE('ERROR: Patient is under 18 years old. Registration denied.');
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

-- Procedure 2: Add Health Assessment (Triggers the calculations)
CREATE OR REPLACE PROCEDURE pr_add_assessment (
p_patient_id IN NUMBER,
p_ap_hi  IN NUMBER,
p_ap_lo  IN NUMBER,
p_chol  IN NUMBER,
p_gluc   IN NUMBER,
p_smoke  IN NUMBER,
p_alco  IN NUMBER,
p_active  IN NUMBER) IS
v_record_id NUMBER := seq_record_id.NEXTVAL;
BEGIN
INSERT INTO HEALTH_RECORDS (record_id, patient_id, assessment_date, ap_hi, ap_lo, cholesterol_id, gluc_id, smoke, alco, active)
VALUES (v_record_id, p_patient_id, SYSDATE, p_ap_hi, p_ap_lo, p_chol, p_gluc, p_smoke, p_alco, p_active);
    
COMMIT;
DBMS_OUTPUT.PUT_LINE('SUCCESS: Assessment added. Triggers calculated risk and generated alerts if needed.');
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('DATABASE RULE ENFORCED: ' || SQLERRM);
END;
/

--6
CREATE OR REPLACE PROCEDURE pr_generate_risk_report IS
    -- 1. Define the Explicit Cursor
CURSOR c_high_risk IS
SELECT p.patient_id, p.age_days, pr.risk_score, a.message FROM PATIENTS p
JOIN PREDICTIONS pr ON p.patient_id = pr.patient_id LEFT JOIN ALERTS a ON p.patient_id = a.patient_id AND a.severity = 'CRITICAL'
WHERE pr.risk_level_id = 3 ORDER BY pr.risk_score DESC;
        
v_age_years NUMBER;
BEGIN
DBMS_OUTPUT.PUT_LINE('=========================================');
DBMS_OUTPUT.PUT_LINE('      CRITICAL RISK PATIENT REPORT       ');
DBMS_OUTPUT.PUT_LINE('=========================================');
    
    -- 2. Open, Fetch, and Close the Cursor
FOR r IN c_high_risk LOOP
v_age_years := ROUND(r.age_days / 365.25);
DBMS_OUTPUT.PUT_LINE('Patient ID: ' || r.patient_id || ' | Age: ' || v_age_years || 
' | Risk Score: ' || r.risk_score || '%');
IF r.message IS NOT NULL THEN
DBMS_OUTPUT.PUT_LINE('   -> ALERT: ' || r.message);
END IF;
END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('=========================================');
END;
/

--7
CREATE OR REPLACE PACKAGE pkg_bulk_operations AS
PROCEDURE bulk_calculate_risk_scores;
END pkg_bulk_operations;
/

CREATE OR REPLACE PACKAGE BODY pkg_bulk_operations AS

PROCEDURE bulk_calculate_risk_scores IS
        -- Define collection types
TYPE t_patient_ids IS TABLE OF NUMBER;
TYPE t_risk_scores IS TABLE OF NUMBER;
v_patient_ids t_patient_ids;
v_risk_scores t_risk_scores;
v_age_years   NUMBER;
BEGIN
        -- 1. BULK COLLECT: Fetch all patient IDs into memory at once
SELECT patient_id BULK COLLECT INTO v_patient_ids FROM PATIENTS;
        -- Initialize the scores array
v_risk_scores := t_risk_scores();
        
        -- Loop through the in-memory array to calculate scores
FOR i IN 1 .. v_patient_ids.COUNT LOOP
SELECT ROUND(age_days / 365.25) INTO v_age_years FROM PATIENTS WHERE patient_id = v_patient_ids(i);
             -- Add to the array
v_risk_scores.EXTEND;
v_risk_scores(i) := fn_calculate_cvd_risk(v_age_years, 1, 120, 80, 1, 0); -- Dummy values for demo
END LOOP;
    -- 2. FORALL: Insert all predictions in ONE single database operation
FORALL i IN 1 .. v_patient_ids.COUNT
INSERT INTO PREDICTIONS (prediction_id, patient_id, model_id, risk_score, risk_level_id, prediction_date)
VALUES (seq_prediction_id.NEXTVAL, v_patient_ids(i), 1, v_risk_scores(i), 1, SYSTIMESTAMP);
COMMIT;
DBMS_OUTPUT.PUT_LINE('SUCCESS: Bulk calculated and inserted ' || v_patient_ids.COUNT || ' risk scores instantly.');
END bulk_calculate_risk_scores;

END pkg_bulk_operations;
/

--8

--//////////////////////////////////// CLEAN THE DATA ///////////////////////////////

CREATE OR REPLACE PACKAGE pkg_etl_clean AS
    PROCEDURE clean_and_load_data;
END pkg_etl_clean;
/

CREATE OR REPLACE PACKAGE BODY pkg_etl_clean AS

PROCEDURE clean_and_load_data IS
TYPE t_num_array IS TABLE OF NUMBER;
v_ids  t_num_array := t_num_array();
v_ages  t_num_array := t_num_array();
v_genders t_num_array := t_num_array();
v_heights t_num_array := t_num_array();
v_weights t_num_array := t_num_array();
v_ap_hi  t_num_array := t_num_array();
v_ap_lo  t_num_array := t_num_array();
v_chol  t_num_array := t_num_array();
v_gluc  t_num_array := t_num_array();
v_smoke   t_num_array := t_num_array();
v_alco   t_num_array := t_num_array();
v_active  t_num_array := t_num_array();
v_cardio  t_num_array := t_num_array();

v_total   NUMBER := 0;
v_loaded   NUMBER := 0;
v_rejected   NUMBER := 0;
v_batch_id   NUMBER;
v_bmi  NUMBER;

BEGIN
SELECT NVL(MAX(batch_id), 0) + 1
INTO v_batch_id
FROM LOAD_BATCHES;
INSERT INTO LOAD_BATCHES (batch_id, file_name, load_start_time, status)
VALUES (v_batch_id, 'cardio_cleaning_process', SYSTIMESTAMP, 'IN_PROGRESS');
COMMIT;

DBMS_OUTPUT.PUT_LINE('Starting data cleaning... Please wait.');

FOR r IN (SELECT raw_data FROM STG_CARDIO) LOOP
v_total := v_total + 1;
BEGIN
DECLARE
v_l_id  NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 1));
v_l_age  NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 2));
v_l_gender NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 3));
v_l_height NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 4));
v_l_weight NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 5));
v_l_hi  NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 6));
v_l_lo  NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 7));
v_l_chol   NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 8));
v_l_gluc   NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 9));
v_l_smoke  NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 10));
v_l_alco   NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 11));
v_l_active NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 12));
v_l_cardio NUMBER := TO_NUMBER(REGEXP_SUBSTR(r.raw_data, '[^;]+', 1, 13));

BEGIN
    -- Calculate BMI to check the clinical rule
IF v_l_height > 0 THEN
v_bmi := v_l_weight / POWER(v_l_height / 100, 2);
ELSE
v_bmi := 0;
END IF;

  -- 2. APPLY BUSINESS RULES (Data Cleaning) - ADDED BMI CHECK
IF v_l_age < 6570 OR v_l_hi < 60 OR v_l_hi > 250 OR v_l_lo < 40 OR v_l_lo > 150 OR v_l_hi <= v_l_lo 
                       OR v_l_height < 100 OR v_l_height > 250 OR v_l_weight < 30 OR v_l_weight > 300
                       OR v_bmi > 60 OR v_bmi < 10 THEN
                        
                        INSERT INTO REJECTED_ROWS (reject_id, batch_id, raw_data, rejection_reason)
                        VALUES (seq_reject_id.NEXTVAL, v_batch_id, r.raw_data, 
                                'Clinical Rejection: Invalid BMI (' || ROUND(v_bmi, 2) || ') or Outlier Data');
                        v_rejected := v_rejected + 1;
                    ELSE
                        v_loaded := v_loaded + 1;
                        
                        v_ids.EXTEND;
                        v_ages.EXTEND;
                        v_genders.EXTEND;
                        v_heights.EXTEND;
                        v_weights.EXTEND;
                        v_ap_hi.EXTEND;
                        v_ap_lo.EXTEND;
                        v_chol.EXTEND;
                        v_gluc.EXTEND;
                        v_smoke.EXTEND;
                        v_alco.EXTEND;
                        v_active.EXTEND;
                        v_cardio.EXTEND;
                        
                        v_ids(v_loaded)     := v_l_id;
                        v_ages(v_loaded)    := v_l_age;
                        v_genders(v_loaded) := v_l_gender;
                        v_heights(v_loaded) := v_l_height;
                        v_weights(v_loaded) := v_l_weight;
                        v_ap_hi(v_loaded)   := v_l_hi;
                        v_ap_lo(v_loaded)   := v_l_lo;
                        v_chol(v_loaded)    := v_l_chol;
                        v_gluc(v_loaded)    := v_l_gluc;
                        v_smoke(v_loaded)   := v_l_smoke;
                        v_alco(v_loaded)    := v_l_alco;
                        v_active(v_loaded)  := v_l_active;
                        v_cardio(v_loaded)  := v_l_cardio;
                    END IF;
EXCEPTION
WHEN OTHERS THEN
INSERT INTO REJECTED_ROWS (reject_id, batch_id, raw_data, rejection_reason)
VALUES (seq_reject_id.NEXTVAL, v_batch_id, r.raw_data, 'Parsing Error');
v_rejected := v_rejected + 1;
END;
EXCEPTION
WHEN OTHERS THEN NULL;
END;
            
IF MOD(v_total, 10000) = 0 THEN COMMIT; END IF;
END LOOP;

DBMS_OUTPUT.PUT_LINE('Inserting ' || v_loaded || ' clean rows into main tables...');
        
IF v_loaded > 0 THEN
FORALL i IN 1 .. v_loaded
INSERT INTO PATIENTS (patient_id, age_days, gender_id, height_cm, weight_kg)
VALUES (v_ids(i), v_ages(i), v_genders(i), v_heights(i), v_weights(i));
                
FORALL i IN 1 .. v_loaded
INSERT INTO HEALTH_RECORDS (record_id, patient_id, assessment_date, ap_hi, ap_lo, 
cholesterol_id, gluc_id, smoke, alco, active, cardio_target)
VALUES (seq_record_id.NEXTVAL, v_ids(i), SYSDATE, v_ap_hi(i), v_ap_lo(i), 
v_chol(i), v_gluc(i), v_smoke(i), v_alco(i), v_active(i), v_cardio(i));
END IF;

UPDATE LOAD_BATCHES 
SET load_end_time = SYSTIMESTAMP, status = 'COMPLETED'
WHERE batch_id = v_batch_id;
COMMIT;

DBMS_OUTPUT.PUT_LINE('=============================================');
DBMS_OUTPUT.PUT_LINE('           DATA CLEANING REPORT              ');
DBMS_OUTPUT.PUT_LINE('=============================================');
DBMS_OUTPUT.PUT_LINE('Total Raw Rows Processed : ' || v_total);
DBMS_OUTPUT.PUT_LINE('Rows Successfully Loaded : ' || v_loaded);
DBMS_OUTPUT.PUT_LINE('Rows Rejected (Bad Data) : ' || v_rejected);
DBMS_OUTPUT.PUT_LINE('=============================================');

END clean_and_load_data;

END pkg_etl_clean;
/
-- Insert the valid genders into the lookup table
INSERT INTO GENDERS (gender_id, gender_name) VALUES (1, 'Male');
INSERT INTO GENDERS (gender_id, gender_name) VALUES (2, 'Female');
COMMIT;
-- Insert valid cholesterol levels
INSERT INTO CHOLESTEROL_LEVELS (level_id, level_name) VALUES (1, 'Normal');
INSERT INTO CHOLESTEROL_LEVELS (level_id, level_name) VALUES (2, 'Above Normal');
INSERT INTO CHOLESTEROL_LEVELS (level_id, level_name) VALUES (3, 'Well Above Normal');

-- Insert valid glucose levels
INSERT INTO GLUCOSE_LEVELS (level_id, level_name) VALUES (1, 'Normal');
INSERT INTO GLUCOSE_LEVELS (level_id, level_name) VALUES (2, 'Above Normal');
INSERT INTO GLUCOSE_LEVELS (level_id, level_name) VALUES (3, 'Well Above Normal');

-- Also insert Risk Levels and Prediction Models for the triggers later
INSERT INTO RISK_LEVELS (risk_level_id, level_name, min_score, max_score) VALUES (1, 'Low', 0, 39);
INSERT INTO PREDICTION_MODELS (model_id, model_name, algorithm_type) VALUES (1, 'Framingham Risk Score', 'Rule-Based');

COMMIT;

-- 1. Clear the rejected rows for batch 2
DELETE FROM REJECTED_ROWS WHERE batch_id = 2;

-- 2. Now delete the batch itself
DELETE FROM LOAD_BATCHES WHERE batch_id = 2;

COMMIT;

-- Clear all child tables first (due to foreign keys)
TRUNCATE TABLE ALERTS;
TRUNCATE TABLE PREDICTIONS;
TRUNCATE TABLE HEALTH_RECORDS;
TRUNCATE TABLE REJECTED_ROWS;
TRUNCATE TABLE LOAD_BATCHES;

-- Now clear the parent table
TRUNCATE TABLE PATIENTS;

COMMIT;

set serveroutput on;
EXEC pkg_etl_clean.clean_and_load_data;

--===========================================================================================================================================
--==========================BREAK THE RULE ON PURPOSE 1 try ========================================================================================
set serveroutput on;
BEGIN
pr_add_assessment(p_patient_id => 1000,p_ap_hi => 80,   -- INVALID: Lower than diastolic
p_ap_lo  => 120,p_chol   => 1,p_gluc  => 1,p_smoke  => 0,
p_alco  => 0,p_active  => 1);
END;
/

DECLARE
v_new_id NUMBER;
BEGIN
pr_register_patient(p_national_id => '1198580088888888',p_age_days  => 3000, -- 8 years old
p_gender_id  => 2,p_height  => 130,p_weight => 30,p_patient_id  => v_new_id);
END;
/

--=======================================================================================
CREATE OR REPLACE PACKAGE pkg_doctor AS
PROCEDURE submit_assessment(
p_user_id   IN NUMBER,p_patient_id IN NUMBER,p_ap_hi  IN NUMBER,
p_ap_lo  IN NUMBER);
END pkg_doctor;
/

CREATE OR REPLACE PACKAGE BODY pkg_doctor AS

PROCEDURE submit_assessment(p_user_id   IN NUMBER,p_patient_id IN NUMBER,
p_ap_hi   IN NUMBER,p_ap_lo  IN NUMBER) IS 
v_is_active  NUMBER;
v_role_name  VARCHAR2(50);
v_pat_exists NUMBER;
BEGIN
    -- RULE 1: Check BP Valid (Systolic > Diastolic)
IF p_ap_hi <= p_ap_lo OR p_ap_hi > 250 OR p_ap_lo < 40 THEN
RAISE_APPLICATION_ERROR(-20011, 'BP must be valid (Systolic > Diastolic). Rule 1');
END IF;

        -- RULE 2: Check if Patient Exists (Foreign Key check)
SELECT COUNT(*) INTO v_pat_exists FROM PATIENTS WHERE patient_id = p_patient_id;
IF v_pat_exists = 0 THEN
RAISE_APPLICATION_ERROR(-20015, 'Patient ID ' || p_patient_id || ' does not exist. Rule 2');
END IF;

        -- RULE 3: Check User Security (Role and Active Status)
BEGIN
SELECT u.is_active, r.role_name INTO v_is_active, v_role_name
FROM APP_USERS u
JOIN ROLES r ON u.role_id = r.role_id
WHERE u.user_id = p_user_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RAISE_APPLICATION_ERROR(-20018, 'User ID ' || p_user_id || ' not found.');
END;

IF v_is_active = 0 THEN
RAISE_APPLICATION_ERROR(-20001, 'Your account is inactive. Contact the admin.');
END IF;
IF v_role_name != 'DOCTOR' THEN
RAISE_APPLICATION_ERROR(-20002, 'Role ' || v_role_name || ' cannot SUBMIT_ASSESSMENT.');
END IF;

        -- IF ALL RULES PASS: Insert the data
INSERT INTO HEALTH_RECORDS (record_id, patient_id, assessment_date, ap_hi, ap_lo, 
cholesterol_id, gluc_id, smoke, alco, active) VALUES (
seq_record_id.NEXTVAL, p_patient_id, SYSDATE, p_ap_hi, p_ap_lo, 1, 1, 0, 0, 1);
        
DBMS_OUTPUT.PUT_LINE('Assessment saved for patient ' || p_patient_id || '. Status: SUCCESS.');

END submit_assessment;

END pkg_doctor;
/

--####################################################################################################
SET SERVEROUTPUT ON;

-- 1. Create Roles
INSERT INTO ROLES (role_id, role_name) VALUES (1, 'DOCTOR');
INSERT INTO ROLES (role_id, role_name) VALUES (2, 'NURSE');
INSERT INTO ROLES (role_id, role_name) VALUES (3, 'ADMIN');
COMMIT;

-- 2. Create Users
-- User 1: Active Doctor (Should pass)
INSERT INTO APP_USERS (user_id, username, password_hash, role_id, is_active) 
VALUES (1, 'dr_kayitare', 'hashed_pass', 1, 1);

-- User 2: Active Nurse (Should fail)
INSERT INTO APP_USERS (user_id, username, password_hash, role_id, is_active) 
VALUES (2, 'nurse_aline', 'hashed_pass', 2, 1);

-- User 3: Inactive Doctor (Should fail)
INSERT INTO APP_USERS (user_id, username, password_hash, role_id, is_active) 
VALUES (3, 'dr_inactive', 'hashed_pass', 1, 0);
COMMIT;

SET SERVEROUTPUT ON;
--==================================================================================================
-- BREAKING THE RULE ON PURPOSE TO SE THE OUTCOME 
BEGIN
    -- 1. Break Rule 1: Bad Blood Pressure
BEGIN
pkg_doctor.submit_assessment(p_user_id => 1, p_patient_id => 1000, p_ap_hi => 80, 
p_ap_lo => 120);
EXCEPTION WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
-- 2. Break Rule 2: Ghost Patient (888888)
BEGIN
pkg_doctor.submit_assessment(p_user_id => 1, p_patient_id => 888888, p_ap_hi => 120,
p_ap_lo => 80);
EXCEPTION WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
-- 3. Break Rule 3: User 2 is a NURSE
BEGIN
pkg_doctor.submit_assessment(p_user_id => 2, p_patient_id => 1000, p_ap_hi => 120,
p_ap_lo => 80);
EXCEPTION WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
-- 4. SUCCESS: Valid Doctor, Valid Patient, Valid BP
BEGIN
pkg_doctor.submit_assessment(p_user_id => 1, p_patient_id => 1000, p_ap_hi => 120, 
p_ap_lo => 80);
EXCEPTION WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
END;
/


--INSERT INTO RISK_LEVELS
--    (RISK_LEVEL_ID, LEVEL_NAME, MIN_SCORE, MAX_SCORE)
--VALUES
--    (2, 'Moderate', 40, 69);
--
--INSERT INTO RISK_LEVELS
--    (RISK_LEVEL_ID, LEVEL_NAME, MIN_SCORE, MAX_SCORE)
--VALUES
--    (3, 'High', 70, 100);
--
--COMMIT;
