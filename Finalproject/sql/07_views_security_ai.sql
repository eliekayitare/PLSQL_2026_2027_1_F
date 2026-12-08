-- ============================================================================
-- File: 07_views_security_ai.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Analytical views (PII-masked), least-privilege AI_READER grants,
--          and pure PL/SQL Natural-Language AI Query Interface
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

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
        v_q VARCHAR2(500) := UPPER(TRIM(p_question));
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('AI ASSISTANT QUESTION: "' || p_question || '"');
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');

        IF v_q LIKE '%DVSA%' OR v_q LIKE '%AGE%' OR v_q LIKE '%GENDER%' OR v_q LIKE '%HISTORICAL%' THEN
            DBMS_OUTPUT.PUT_LINE('[Generated SQL -> SELECT * FROM VW_DVSA_PASS_RATES_BY_AGE_GENDER ORDER BY age_group, gender]');
            FOR r IN (
                SELECT age_group, gender, total_tests_conducted, weighted_pass_rate_pct
                FROM vw_dvsa_pass_rates_by_age_gender
                ORDER BY age_group, gender
            ) LOOP
                DBMS_OUTPUT.PUT_LINE('  Age Group: ' || RPAD(r.age_group, 8) || ' | Gender: ' || RPAD(r.gender, 7) ||
                                     ' | Tests: ' || LPAD(TO_CHAR(r.total_tests_conducted, '9,999,990'), 10) ||
                                     ' | Pass Rate: ' || r.weighted_pass_rate_pct || '%');
            END LOOP;

        ELSIF v_q LIKE '%RISK%' OR v_q LIKE '%FAIL%' OR v_q LIKE '%PREDICT%' OR v_q LIKE '%STUDENT%' THEN
            DBMS_OUTPUT.PUT_LINE('[Generated SQL -> SELECT * FROM VW_STUDENT_PROGRESS_SUMMARY ORDER BY predicted_pass_prob ASC]');
            FOR r IN (
                SELECT student_name, completed_hours, required_hours, predicted_pass_prob, risk_level
                FROM vw_student_progress_summary
                ORDER BY predicted_pass_prob ASC
            ) LOOP
                DBMS_OUTPUT.PUT_LINE('  Student: ' || RPAD(r.student_name, 22) ||
                                     ' | Hrs: ' || r.completed_hours || '/' || r.required_hours ||
                                     ' | Pass Prob: ' || LPAD(r.predicted_pass_prob, 5) || '%' ||
                                     ' | Tier: ' || r.risk_level);
            END LOOP;

        ELSIF v_q LIKE '%VEHICLE%' OR v_q LIKE '%CAR%' OR v_q LIKE '%FLEET%' OR v_q LIKE '%INSURANCE%' THEN
            DBMS_OUTPUT.PUT_LINE('[Generated SQL -> SELECT * FROM VW_FLEET_COMPLIANCE_STATUS]');
            FOR r IN (
                SELECT plate_number, make_model, compliance_state, days_to_insurance_expiry, days_to_inspection_expiry
                FROM vw_fleet_compliance_status
                ORDER BY vehicle_id
            ) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.plate_number, 10) || ' | ' || RPAD(r.make_model, 22) ||
                                     ' | State: ' || RPAD(r.compliance_state, 20) ||
                                     ' | Ins Days: ' || r.days_to_insurance_expiry ||
                                     ' | Insp Days: ' || r.days_to_inspection_expiry);
            END LOOP;

        ELSIF v_q LIKE '%REVENUE%' OR v_q LIKE '%TUITION%' OR v_q LIKE '%BALANCE%' OR v_q LIKE '%PAYMENT%' THEN
            DBMS_OUTPUT.PUT_LINE('[Generated SQL -> SELECT SUM(amount_paid), SUM(tuition_balance) FROM VW_STUDENT_PROGRESS_SUMMARY]');
            FOR r IN (
                SELECT COUNT(*) AS cnt, SUM(total_fee) AS tot_fee, SUM(amount_paid) AS paid, SUM(tuition_balance) AS bal
                FROM vw_student_progress_summary
            ) LOOP
                DBMS_OUTPUT.PUT_LINE('  Enrollments: ' || r.cnt || ' | Total Billed: ' || r.tot_fee ||
                                     ' RWF | Collected: ' || r.paid || ' RWF | Outstanding: ' || r.bal || ' RWF');
            END LOOP;

        ELSE
            DBMS_OUTPUT.PUT_LINE('Supported Natural-Language Prompts: DVSA pass rates by age/gender, high-risk students, fleet compliance, or tuition revenue.');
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