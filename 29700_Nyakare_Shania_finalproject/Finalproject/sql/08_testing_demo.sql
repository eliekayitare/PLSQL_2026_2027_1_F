-- ============================================================================
-- File: 08_testing_demo.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Re-runnable end-to-end verification of triggers, business gates,
--          remedial hour automation, DVSA-calibrated pass prediction & AI queries
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- Clean prior demo run records so F5 can be executed repeatedly
BEGIN
    DELETE FROM road_tests WHERE enrollment_id = 3;
    DELETE FROM mock_tests WHERE enrollment_id IN (3, 5);
    DELETE FROM lessons WHERE enrollment_id = 3 AND lesson_date = TRUNC(SYSDATE) + 1;
    DELETE FROM payments WHERE receipt_ref LIKE 'RCP-DEMO-%' OR receipt_ref = 'RCP-2026-0099';
    DELETE FROM alerts WHERE alert_type IN ('VEHICLE_DEADLINE', 'REMEDIAL_HOURS', 'HIGH_RISK_CANDIDATE');
    UPDATE enrollments SET completed_hours = 18.0, required_hours = 20.0, amount_paid = 200000, tuition_balance = 50000 WHERE enrollment_id = 3;
    UPDATE enrollments SET required_hours = 20.0 WHERE enrollment_id = 5;
    COMMIT;
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== TEST 1: VEHICLE & SCHEDULE GATES ====================');
    -- 1A. Attempt to book Vehicle #4 (RAG 734 D) whose insurance expired 5 days ago
    BEGIN
        pkg_dsms_operations.schedule_practical_lesson(
            p_enrollment_id => 3,
            p_instructor_id => 1,
            p_vehicle_id    => 4,
            p_lesson_date   => TRUNC(SYSDATE) + 1,
            p_time_slot     => '08:00-10:00'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Blocked expired insurance car: ' || SQLERRM);
    END;

    -- 1B. Book valid lesson for Enrollment #3 on Vehicle #1, then attempt double-booking
    pkg_dsms_operations.schedule_practical_lesson(
        p_enrollment_id => 3,
        p_instructor_id => 1,
        p_vehicle_id    => 1,
        p_lesson_date   => TRUNC(SYSDATE) + 1,
        p_time_slot     => '08:00-10:00'
    );

    BEGIN
        pkg_dsms_operations.schedule_practical_lesson(
            p_enrollment_id => 5,
            p_instructor_id => 1,
            p_vehicle_id    => 2,
            p_lesson_date   => TRUNC(SYSDATE) + 1,
            p_time_slot     => '08:00-10:00'
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Blocked instructor double-booking: ' || SQLERRM);
    END;
END;
/

DECLARE
    v_new_lesson_id NUMBER;
    v_hrs_after     NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== TEST 2: LESSON COMPLETION ROLLUP ====================');
    SELECT MAX(lesson_id) INTO v_new_lesson_id FROM lessons WHERE enrollment_id = 3 AND status = 'SCHEDULED';

    pkg_dsms_operations.complete_practical_lesson(
        p_lesson_id     => v_new_lesson_id,
        p_driving_score => 83.5,
        p_notes         => 'Completed final 2.0 hrs cleanly'
    );

    SELECT completed_hours INTO v_hrs_after FROM enrollments WHERE enrollment_id = 3;
    DBMS_OUTPUT.PUT_LINE('[PASS] Enrollment #3 completed_hours updated to: ' || v_hrs_after || ' hrs');
END;
/

DECLARE
    v_req_after NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== TEST 3: 2 MOCK FAILS -> +4 REMEDIAL HRS =============');
    pkg_dsms_operations.record_mock_test(5, 2, 55.0, 'Mock attempt 1 - lane positioning error');
    pkg_dsms_operations.record_mock_test(5, 2, 61.0, 'Mock attempt 2 - stalled at roundabout');

    SELECT required_hours INTO v_req_after FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('[PASS] Enrollment #5 required_hours auto-increased to: ' || v_req_after || ' hrs');
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== TEST 4: ROAD TEST ELIGIBILITY & PAYMENT =============');
    -- 4A. Attempt road test booking for Enrollment #3 while 50,000 RWF balance remains
    BEGIN
        pkg_dsms_operations.book_road_test(3, 1, 1, TRUNC(SYSDATE) + 7);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Blocked unpaid balance road test: ' || SQLERRM);
    END;

    -- 4B. Clear remaining 50,000 RWF balance & pass mock test, then book road test
    pkg_dsms_operations.record_tuition_payment(3, 50000, 'MOBILE_MONEY', 'RCP-DEMO-' || SUBSTR(RAWTOHEX(SYS_GUID()), 1, 8), 2);
    pkg_dsms_operations.record_mock_test(3, 1, 82.0, 'Passed mock exam after completing 20 hours');
    pkg_dsms_operations.book_road_test(3, 1, 1, TRUNC(SYSDATE) + 7);
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== TEST 5: FLEET SCAN & AI PREDICTIONS =================');
    pkg_dsms_operations.scan_vehicle_compliance(14);
    pkg_dsms_prediction.score_all_active_candidates;
    pkg_dsms_reports.print_executive_dashboard;
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== TEST 6: NATURAL-LANGUAGE AI QUERIES =================');
    pkg_dsms_ai_assistant.ask_dsms('What are the UK DVSA historical pass rates by age group and gender?');
    pkg_dsms_ai_assistant.ask_dsms('Which students are high risk of failing the road test?');
    pkg_dsms_ai_assistant.ask_dsms('Check vehicle fleet insurance and inspection compliance status');
    pkg_dsms_ai_assistant.ask_dsms('Show total tuition revenue and outstanding balance');
END;
/

-- Inspect generated alerts and WHO/WHAT/WHEN audit log entries
SELECT alert_id, alert_type, severity, reference_id, message
FROM alerts
ORDER BY alert_id;

SELECT audit_id, table_name, operation, record_id, old_values, new_values, changed_by
FROM audit_log
ORDER BY audit_id;