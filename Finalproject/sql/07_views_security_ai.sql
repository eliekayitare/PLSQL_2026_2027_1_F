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

-- 2. View: UK DVSA Historical Pass Rates by Age Group & Gender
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

        -- 1. Coaching Advice & Recommendations ("What advise can you give a high risk student?")
        IF INSTR(v_q, 'advise') > 0 OR INSTR(v_q, 'advice') > 0 OR INSTR(v_q, 'tip') > 0 OR INSTR(v_q, 'improve') > 0 OR INSTR(v_q, 'recommend') > 0 OR INSTR(v_q, 'prepare') > 0 THEN
            v_found := TRUE;
            DBMS_OUTPUT.PUT_LINE('=== DSMS COACHING & ROAD-TEST READINESS ADVICE ===');
            DBMS_OUTPUT.PUT_LINE(' 1. Complete All Required & Remedial Hours: Ensure 100% of logged hours (plus any +4h remedial hours after 2 failed mocks) are finished before booking.');
            DBMS_OUTPUT.PUT_LINE(' 2. Target >= 75% on Mock Exams: Schedule focused 2-hour practical sessions on weak maneuvers (parallel parking, hill starts, roundabouts) before attempting the road test.');
            DBMS_OUTPUT.PUT_LINE(' 3. Train With Top-Rated Instructors: Pair high-risk learners with instructors holding the highest mock pass averages.');
            DBMS_OUTPUT.PUT_LINE(' 4. Clear Tuition Balance Early: Road-test scheduling requires full tuition settlement.');
            DBMS_OUTPUT.PUT_LINE('--- CURRENT HIGH-RISK STUDENTS NEEDING THIS INTERVENTION ---');
            FOR r IN (
                SELECT student_name, completed_hours, required_hours, predicted_pass_prob, tuition_balance
                FROM vw_student_progress_summary
                WHERE risk_level = 'HIGH_RISK'
                ORDER BY predicted_pass_prob ASC
            ) LOOP
                DBMS_OUTPUT.PUT_LINE(' -> ' || r.student_name || ': ' || r.completed_hours || '/' || r.required_hours || ' hrs | Pass Prob: ' || ROUND(r.predicted_pass_prob, 1) || '% | Balance Due: ' || TO_CHAR(r.tuition_balance, 'FM999,999,990') || ' RWF');
            END LOOP;

        -- 2. Executive Summary / Management Report ("Give me a summary report" / "Overall status")
        ELSIF INSTR(v_q, 'summary') > 0 OR INSTR(v_q, 'report') > 0 OR INSTR(v_q, 'overview') > 0 OR INSTR(v_q, 'dashboard') > 0 OR INSTR(v_q, 'status') > 0 THEN
            FOR r IN (
                SELECT (SELECT COUNT(*) FROM students) AS total_students,
                       (SELECT COUNT(*) FROM enrollments WHERE status = 'ACTIVE') AS active_enr,
                       (SELECT COUNT(*) FROM instructors) AS total_instructors,
                       (SELECT COUNT(*) FROM vehicles WHERE status = 'AVAILABLE') AS avail_cars,
                       (SELECT COUNT(*) FROM vehicles) AS total_cars,
                       (SELECT COUNT(*) FROM lessons WHERE status = 'COMPLETED') AS completed_lessons,
                       (SELECT COUNT(*) FROM alerts WHERE is_resolved = 'N') AS open_alerts,
                       (SELECT NVL(SUM(amount), 0) FROM payments) AS total_collected,
                       (SELECT NVL(SUM(tuition_balance), 0) FROM enrollments) AS total_balance,
                       (SELECT COUNT(*) FROM hist_gov_driving_tests) AS dvsa_rows
                FROM dual
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE('=== DSMS EXECUTIVE SUMMARY REPORT ===');
                DBMS_OUTPUT.PUT_LINE(' -> Students & Enrollments : ' || r.total_students || ' registered (' || r.active_enr || ' active enrollments)');
                DBMS_OUTPUT.PUT_LINE(' -> Teaching Staff & Fleet : ' || r.total_instructors || ' instructors | ' || r.avail_cars || '/' || r.total_cars || ' vehicles ready');
                DBMS_OUTPUT.PUT_LINE(' -> Practical Lessons Done : ' || r.completed_lessons || ' completed sessions');
                DBMS_OUTPUT.PUT_LINE(' -> Tuition Financials     : ' || TO_CHAR(r.total_collected, 'FM999,999,990') || ' RWF collected | ' || TO_CHAR(r.total_balance, 'FM999,999,990') || ' RWF pending');
                DBMS_OUTPUT.PUT_LINE(' -> Open System Alerts     : ' || r.open_alerts || ' unresolved alerts requiring attention');
                DBMS_OUTPUT.PUT_LINE(' -> DVSA Analytics Dataset : ' || TO_CHAR(r.dvsa_rows, 'FM999,999,990') || ' historical test records loaded');
            END LOOP;

        -- 3. Teacher / Instructor performance ("Who are the best teachers?" / "Instructor stats")
        ELSIF INSTR(v_q, 'teacher') > 0 OR INSTR(v_q, 'instructor') > 0 OR INSTR(v_q, 'staff') > 0 OR INSTR(v_q, 'best') > 0 THEN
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

        -- 4. High-Risk Students & Pass Predictions ("Which students are high risk?" / "Who is ready?")
        ELSIF INSTR(v_q, 'risk') > 0 OR INSTR(v_q, 'predict') > 0 OR INSTR(v_q, 'ready') > 0 OR INSTR(v_q, 'remedial') > 0 THEN
            FOR r IN (
                SELECT s.full_name,
                       e.enrollment_id,
                       ROUND(pp.predicted_pass_prob, 1) AS prob,
                       pp.risk_level,
                       e.completed_hours || '/' || e.required_hours AS hrs
                FROM pass_predictions pp
                JOIN enrollments e ON e.enrollment_id = pp.enrollment_id
                JOIN students s ON s.student_id = e.student_id
                ORDER BY pp.predicted_pass_prob ASC NULLS LAST
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> ' || r.full_name || ' (Enr #' || r.enrollment_id || ', ' || r.hrs || ' hrs): ' || r.prob || '% pass probability [' || r.risk_level || ']');
            END LOOP;

        -- 5. Mock & Road Exams ("Show exam results" / "Who passed or failed?")
        ELSIF INSTR(v_q, 'exam') > 0 OR INSTR(v_q, 'test') > 0 OR INSTR(v_q, 'mock') > 0 OR INSTR(v_q, 'road') > 0 OR INSTR(v_q, 'fail') > 0 THEN
            DBMS_OUTPUT.PUT_LINE('--- RECENT MOCK EXAMS ---');
            FOR r IN (
                SELECT s.full_name, m.score, m.result, TO_CHAR(m.test_date, 'YYYY-MM-DD') AS dt
                FROM mock_tests m
                JOIN enrollments e ON e.enrollment_id = m.enrollment_id
                JOIN students s ON s.student_id = e.student_id
                ORDER BY m.test_date DESC
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> [MOCK ' || r.dt || '] ' || r.full_name || ': ' || r.score || '% (' || r.result || ')');
            END LOOP;
            DBMS_OUTPUT.PUT_LINE('--- NATIONAL ROAD TESTS ---');
            FOR r IN (
                SELECT s.full_name, rt.attempt_number, rt.status, rt.test_center, TO_CHAR(rt.test_date, 'YYYY-MM-DD') AS dt
                FROM road_tests rt
                JOIN enrollments e ON e.enrollment_id = rt.enrollment_id
                JOIN students s ON s.student_id = e.student_id
                ORDER BY rt.test_date DESC
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> [ROAD ' || r.dt || '] ' || r.full_name || ' (Attempt #' || r.attempt_number || ' at ' || r.test_center || '): ' || r.status);
            END LOOP;

        -- 6. System Alerts ("What alerts or warnings are open?")
        ELSIF INSTR(v_q, 'alert') > 0 OR INSTR(v_q, 'warning') > 0 OR INSTR(v_q, 'issue') > 0 OR INSTR(v_q, 'problem') > 0 THEN
            FOR r IN (
                SELECT alert_type, severity, message, is_resolved
                FROM alerts
                ORDER BY CASE severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END, created_at DESC
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> [' || r.severity || ' | ' || r.alert_type || '] ' || r.message || ' (Resolved: ' || r.is_resolved || ')');
            END LOOP;

        -- 7. Fleet Compliance & Vehicles ("How are the cars?" / "Any expired insurance?")
        ELSIF INSTR(v_q, 'fleet') > 0 OR INSTR(v_q, 'vehicle') > 0 OR INSTR(v_q, 'car') > 0 OR INSTR(v_q, 'insurance') > 0 OR INSTR(v_q, 'inspection') > 0 OR INSTR(v_q, 'repair') > 0 THEN
            FOR r IN (
                SELECT plate_number, make_model, transmission_type, compliance_state, days_to_insurance_expiry, days_to_inspection_expiry
                FROM vw_fleet_compliance_status
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> ' || r.plate_number || ' (' || r.make_model || ', ' || r.transmission_type || '): ' || r.compliance_state || ' | Ins: ' || r.days_to_insurance_expiry || 'd, Insp: ' || r.days_to_inspection_expiry || 'd');
            END LOOP;

        -- 8. Tuition Revenue & Unpaid Balances ("How much revenue?" / "Who owes tuition?")
        ELSIF INSTR(v_q, 'revenue') > 0 OR INSTR(v_q, 'tuition') > 0 OR INSTR(v_q, 'payment') > 0 OR INSTR(v_q, 'money') > 0 OR INSTR(v_q, 'balance') > 0 OR INSTR(v_q, 'fee') > 0 THEN
            FOR r IN (
                SELECT (SELECT COUNT(*) FROM payments) AS cnt,
                       (SELECT NVL(SUM(amount), 0) FROM payments) AS paid,
                       (SELECT NVL(SUM(tuition_balance), 0) FROM enrollments) AS bal
                FROM dual
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> Total Payments: ' || r.cnt || ' | Collected: ' || TO_CHAR(r.paid, 'FM999,999,990') || ' RWF | Unpaid Balance: ' || TO_CHAR(r.bal, 'FM999,999,990') || ' RWF');
            END LOOP;
            FOR r IN (
                SELECT student_name, amount_paid, total_fee, tuition_balance
                FROM vw_student_progress_summary
                WHERE tuition_balance > 0
                ORDER BY tuition_balance DESC
            ) LOOP
                DBMS_OUTPUT.PUT_LINE('    * Balance Due - ' || r.student_name || ': Paid ' || TO_CHAR(r.amount_paid, 'FM999,999,990') || '/' || TO_CHAR(r.total_fee, 'FM999,999,990') || ' RWF (Owes ' || TO_CHAR(r.tuition_balance, 'FM999,999,990') || ' RWF)');
            END LOOP;

        -- 9. Course Packages ("What packages or prices do you offer?")
        ELSIF INSTR(v_q, 'package') > 0 OR INSTR(v_q, 'course') > 0 OR INSTR(v_q, 'price') > 0 OR INSTR(v_q, 'offer') > 0 THEN
            FOR r IN (
                SELECT package_code, package_name, transmission_type, base_required_hours, tuition_fee
                FROM course_packages
                WHERE is_active = 'Y'
                ORDER BY tuition_fee ASC
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> [' || r.package_code || '] ' || r.package_name || ' (' || r.transmission_type || '): ' || r.base_required_hours || ' hrs — ' || TO_CHAR(r.tuition_fee, 'FM999,999,990') || ' RWF');
            END LOOP;

        -- 10. UK DVSA Top Test Centers ("Which test centers have the highest pass rate?")
        ELSIF INSTR(v_q, 'center') > 0 OR INSTR(v_q, 'centre') > 0 OR INSTR(v_q, 'location') > 0 THEN
            FOR r IN (
                SELECT center_rank, test_center, total_conducted, pass_rate_pct
                FROM vw_dvsa_test_center_ranking
                FETCH FIRST 5 ROWS ONLY
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> Rank #' || r.center_rank || ' ' || r.test_center || ': ' || r.pass_rate_pct || '% pass rate (' || TO_CHAR(r.total_conducted, 'FM999,999,990') || ' tests)');
            END LOOP;

        -- 11. UK DVSA Pass Rates by Age & Gender ("What are the DVSA pass rates by age and gender?")
        ELSIF INSTR(v_q, 'dvsa') > 0 OR INSTR(v_q, 'age') > 0 OR INSTR(v_q, 'gender') > 0 OR INSTR(v_q, 'pass rate') > 0 OR INSTR(v_q, 'benchmark') > 0 THEN
            FOR r IN (
                SELECT age_group, gender, weighted_pass_rate_pct
                FROM vw_dvsa_pass_rates_by_age_gender
                ORDER BY weighted_pass_rate_pct DESC NULLS LAST
                FETCH FIRST 6 ROWS ONLY
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> Cohort ' || r.age_group || ' (' || r.gender || '): ' || ROUND(NVL(r.weighted_pass_rate_pct, 0), 2) || '% pass rate');
            END LOOP;

        -- 12. Student Progress & Lessons ("How far is student progress?" / "Who is enrolled?")
        ELSIF INSTR(v_q, 'progress') > 0 OR INSTR(v_q, 'hours') > 0 OR INSTR(v_q, 'student') > 0 OR INSTR(v_q, 'lesson') > 0 OR INSTR(v_q, 'enroll') > 0 THEN
            FOR r IN (
                SELECT student_name, package_name, completed_hours, required_hours, completion_pct, risk_level
                FROM vw_student_progress_summary
                ORDER BY completion_pct DESC NULLS LAST
            ) LOOP
                v_found := TRUE;
                DBMS_OUTPUT.PUT_LINE(' -> ' || r.student_name || ' (' || r.package_name || '): ' || r.completed_hours || '/' || r.required_hours || ' hrs (' || ROUND(NVL(r.completion_pct, 0), 1) || '%) | Risk: ' || r.risk_level);
            END LOOP;
        END IF;

        IF NOT v_found THEN
            DBMS_OUTPUT.PUT_LINE('I can answer driving school questions about:');
            DBMS_OUTPUT.PUT_LINE(' 1. Coaching Advice ("What advise can you give a high risk student?")');
            DBMS_OUTPUT.PUT_LINE(' 2. Executive Summary Report ("Give me a summary report")');
            DBMS_OUTPUT.PUT_LINE(' 3. Student Progress & Hours ("How far is student progress?")');
            DBMS_OUTPUT.PUT_LINE(' 4. Instructor Performance ("Who are the best teachers?")');
            DBMS_OUTPUT.PUT_LINE(' 5. Mock & Road Exam Results ("Show exam results")');
            DBMS_OUTPUT.PUT_LINE(' 6. High-Risk Predictions ("Which students are high risk?")');
            DBMS_OUTPUT.PUT_LINE(' 7. Fleet & Vehicle Compliance ("Check fleet insurance status")');
            DBMS_OUTPUT.PUT_LINE(' 8. Tuition Revenue & Balances ("Show tuition revenue and balances")');
            DBMS_OUTPUT.PUT_LINE(' 9. Open System Alerts ("What alerts are active?")');
            DBMS_OUTPUT.PUT_LINE(' 10. Course Packages & Fees ("What courses do you offer?")');
            DBMS_OUTPUT.PUT_LINE(' 11. UK DVSA Benchmarks ("DVSA pass rates by age/gender" or "Top test centers")');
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
  PKG_DSMS_AI_ASSISTANT.ask_dsms('What advise can you give a high risk student?');
  PKG_DSMS_AI_ASSISTANT.ask_dsms('Give me a summary report');
  PKG_DSMS_AI_ASSISTANT.ask_dsms('Who are the best teachers?');
END;
/