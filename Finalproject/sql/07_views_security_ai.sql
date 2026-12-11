-- ============================================================================
-- File: 07_views_security_ai.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Analytical views (PII-masked), least-privilege AI_READER grants,
--          and pure PL/SQL Natural-Language AI Query Interface
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 1. View: Student Progress & Readiness Summary (Masks National ID)
CREATE OR REPLACE VIEW vw_student_progress_summary AS
SELECT e.enrollment_id,
       s.full_name AS student_name,
       s.gender,
       FLOOR(MONTHS_BETWEEN(TRUNC(SYSDATE), s.date_of_birth) / 12) AS age_years,
       cp.package_name,
       cp.transmission_type,
       e.completed_hours,
       e.required_hours,
       ROUND((e.completed_hours / e.required_hours) * 100, 1) AS completion_pct,
       e.total_fee,
       e.amount_paid,
       e.tuition_balance,
       e.status AS enrollment_status,
       NVL(pp.predicted_pass_prob, 0) AS predicted_pass_prob,
       NVL(pp.risk_level, 'PENDING') AS risk_level
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN course_packages cp ON cp.package_id = e.package_id
LEFT JOIN pass_predictions pp ON pp.enrollment_id = e.enrollment_id;

-- 2. View: UK DVSA Historical Pass Rates by Age Group & Gender (122,400 rows)
CREATE OR REPLACE VIEW vw_dvsa_pass_rates_by_age_gender AS
SELECT age_group,
       gender,
       COUNT(*) AS record_count,
       SUM(tests_conducted) AS total_tests_conducted,
       SUM(tests_passed) AS total_tests_passed,
       ROUND(SUM(tests_passed) / NULLIF(SUM(tests_conducted), 0) * 100, 2) AS weighted_pass_rate_pct
FROM hist_gov_driving_tests
GROUP BY age_group, gender;

-- 3. View: UK DVSA Test Center Performance Ranking
CREATE OR REPLACE VIEW vw_dvsa_test_center_ranking AS
SELECT test_center,
       SUM(tests_conducted) AS total_conducted,
       SUM(tests_passed) AS total_passed,
       ROUND(SUM(tests_passed) / NULLIF(SUM(tests_conducted), 0) * 100, 2) AS pass_rate_pct,
       RANK() OVER (ORDER BY SUM(tests_passed) / NULLIF(SUM(tests_conducted), 0) DESC) AS center_rank
FROM hist_gov_driving_tests
GROUP BY test_center;

-- 4. View: Fleet Compliance & Maintenance Readiness
CREATE OR REPLACE VIEW vw_fleet_compliance_status AS
SELECT vehicle_id,
       plate_number,
       make_model,
       transmission_type,
       status,
       insurance_expiry,
       TRUNC(insurance_expiry - TRUNC(SYSDATE)) AS days_to_insurance_expiry,
       inspection_expiry,
       TRUNC(inspection_expiry - TRUNC(SYSDATE)) AS days_to_inspection_expiry,
       CASE
           WHEN status <> 'AVAILABLE' THEN 'GROUNDED (' || status || ')'
           WHEN insurance_expiry < TRUNC(SYSDATE) OR inspection_expiry < TRUNC(SYSDATE) THEN 'EXPIRED_COMPLIANCE'
           WHEN insurance_expiry <= TRUNC(SYSDATE) + 14 OR inspection_expiry <= TRUNC(SYSDATE) + 14 THEN 'EXPIRING_SOON'
           ELSE 'COMPLIANT'
       END AS compliance_state
FROM vehicles;

-- 5. Least-Privilege Security Grants for AI_READER (Read-Only on Safe Views & Analytics)
GRANT SELECT ON vw_student_progress_summary TO ai_reader;
GRANT SELECT ON vw_dvsa_pass_rates_by_age_gender TO ai_reader;
GRANT SELECT ON vw_dvsa_test_center_ranking TO ai_reader;
GRANT SELECT ON vw_fleet_compliance_status TO ai_reader;
GRANT SELECT ON hist_gov_driving_tests TO ai_reader;
GRANT SELECT ON alerts TO ai_reader;
GRANT SELECT ON pass_predictions TO ai_reader;

-- 6. Pure PL/SQL Natural-Language Query Interface (PKG_DSMS_AI_ASSISTANT)
CREATE OR REPLACE PACKAGE pkg_dsms_ai_assistant AS
    PROCEDURE ask_dsms(p_question IN VARCHAR2);
END pkg_dsms_ai_assistant;
/
CREATE OR REPLACE PACKAGE BODY pkg_dsms_ai_assistant AS
    PROCEDURE ask_dsms(p_question IN VARCHAR2) IS
        v_q VARCHAR2(500) := LOWER(TRIM(p_question));
        v_found BOOLEAN := FALSE;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('AI ASSISTANT QUESTION: "' || p_question || '"');
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');

        -- 1. Student progress ("How far is my progress?")
        IF INSTR(v_q, 'progress') > 0 OR INSTR(v_q, 'hours') > 0 OR INSTR(v_q, 'student') > 0 THEN
            FOR r IN (
                SELECT student_name, completed_hours, required_hours, completion_pct, risk_level
                FROM vw_student_progress_summary
                ORDER BY completion_pct DESC NULLS LAST
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> ' || r.student_name || ': ' || r.completed_hours || '/' || r.required_hours || ' hrs (' || ROUND(NVL(r.completion_pct, 0), 1) || '%) | Risk: ' || r.risk_level);
            END LOOP;

        -- 2. Teacher / Instructor success rates ("Who are the good teachers and their success rate?")
        ELSIF INSTR(v_q, 'teacher') > 0 OR INSTR(v_q, 'instructor') > 0 OR INSTR(v_q, 'success') > 0 THEN
            FOR r IN (
                SELECT i.instructor_id,
                       u.full_name,
                       i.license_number,
                       i.specialization,
                       COUNT(m.mock_test_id) AS total_mocks,
                       SUM(CASE WHEN UPPER(m.result) = 'PASS' THEN 1 ELSE 0 END) AS passed_mocks,
                       ROUND(AVG(m.score), 1) AS avg_score
                FROM instructors i
                JOIN app_users u ON u.user_id = i.user_id
                LEFT JOIN mock_tests m ON i.instructor_id = m.instructor_id
                GROUP BY i.instructor_id, u.full_name, i.license_number, i.specialization
                ORDER BY avg_score DESC NULLS LAST
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> ' || r.full_name || ' (' || r.license_number || ', ' || r.specialization || '): Avg Mock = ' || NVL(TO_CHAR(r.avg_score), 'N/A') || '% | Passed ' || r.passed_mocks || '/' || r.total_mocks);
            END LOOP;

        -- 3. UK DVSA Pass Rates by Age & Gender
        ELSIF INSTR(v_q, 'dvsa') > 0 OR INSTR(v_q, 'age') > 0 OR INSTR(v_q, 'gender') > 0 OR INSTR(v_q, 'pass rate') > 0 THEN
            FOR r IN (
                SELECT age_group, gender, weighted_pass_rate_pct
                FROM vw_dvsa_pass_rates_by_age_gender
                ORDER BY weighted_pass_rate_pct DESC NULLS LAST
                FETCH FIRST 6 ROWS ONLY
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> Cohort ' || r.age_group || ' (' || r.gender || '): ' || ROUND(NVL(r.weighted_pass_rate_pct, 0), 2) || '% pass rate');
            END LOOP;

        -- 4. High-Risk Students
        ELSIF INSTR(v_q, 'risk') > 0 OR INSTR(v_q, 'predict') > 0 THEN
            FOR r IN (
                SELECT enrollment_id, ROUND(predicted_pass_prob, 1) AS prob, risk_level
                FROM pass_predictions
                ORDER BY predicted_pass_prob ASC NULLS LAST
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> Enrollment #' || r.enrollment_id || ': ' || r.prob || '% pass probability (' || r.risk_level || ')');
            END LOOP;

        -- 5. Fleet Compliance
        ELSIF INSTR(v_q, 'fleet') > 0 OR INSTR(v_q, 'vehicle') > 0 OR INSTR(v_q, 'car') > 0 OR INSTR(v_q, 'insurance') > 0 THEN
            FOR r IN (
                SELECT plate_number, make_model, compliance_state, days_to_insurance_expiry
                FROM vw_fleet_compliance_status
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> Vehicle ' || r.plate_number || ' (' || r.make_model || '): ' || r.compliance_state || ' (Ins days: ' || r.days_to_insurance_expiry || ')');
            END LOOP;

        -- 6. Tuition Revenue
        ELSIF INSTR(v_q, 'revenue') > 0 OR INSTR(v_q, 'tuition') > 0 OR INSTR(v_q, 'payment') > 0 THEN
            FOR r IN (
                SELECT (SELECT COUNT(*) FROM payments) AS cnt,
                       (SELECT NVL(SUM(amount), 0) FROM payments) AS paid,
                       (SELECT NVL(SUM(tuition_balance), 0) FROM enrollments) AS bal
                FROM dual
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> Payments Logged: ' || r.cnt || ' | Collected: ' || r.paid || ' RWF | Unpaid Balance: ' || r.bal || ' RWF');
            END LOOP;
        END IF;

        IF NOT v_found THEN
            DBMS_OUTPUT.PUT_LINE('Supported Natural-Language Prompts: student progress, good teachers/instructors, DVSA pass rates by age/gender, high-risk students, fleet compliance, or tuition revenue.');
        END IF;
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
    END ask_dsms;
END pkg_dsms_ai_assistant;
/

GRANT EXECUTE ON pkg_dsms_ai_assistant TO ai_reader;

-- Verify views and AI assistant package compiled cleanly
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name LIKE 'VW_%' OR object_name = 'PKG_DSMS_AI_ASSISTANT'
ORDER BY object_type, object_name;

-- Test Natural-Language AI Queries
BEGIN
  PKG_DSMS_AI_ASSISTANT.ask_dsms('How far is my progress?');
  PKG_DSMS_AI_ASSISTANT.ask_dsms('Who are the good teachers and their success rate?');
  PKG_DSMS_AI_ASSISTANT.ask_dsms('What are the DVSA pass rates by age and gender?');
  PKG_DSMS_AI_ASSISTANT.ask_dsms('Which students are high-risk?');
END;
/