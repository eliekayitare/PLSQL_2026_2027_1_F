-- ===========================================
-- SCRIPT  : 06_integration_test.sql
-- Purpose : Phase 5.1 - tests P1 to P15 in one transaction, then ROLLBACK
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
SET SERVEROUTPUT ON;
SET AUTOCOMMIT OFF;

-- -------------------------------------------
-- BEFORE: starting point
-- -------------------------------------------
SELECT COUNT(*) AS enrollments_before FROM enrollments;    
SELECT COUNT(*) AS log_rows_before    FROM registrar_log;  
-- -------------------------------------------
-- TESTS P1 - P12 (one transaction)
-- -------------------------------------------
DECLARE
    v_msg          VARCHAR2(400);   -- message from each procedure
    v_enr_id       NUMBER;          -- enrollment created in P1
    v_old_gpa      NUMBER;          -- P10
    v_new_gpa      NUMBER;          -- P10
    v_score_before NUMBER;          -- P9
    v_score_after  NUMBER;          -- P9
    v_log_start    NUMBER;          -- log rows before the tests
    v_log_end      NUMBER;          -- log rows after the tests
BEGIN
    -- starting with clean counters
    registrar_pkg.reset_session;
    SELECT COUNT(*) INTO v_log_start FROM registrar_log;

    -- test conditions
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

    DBMS_OUTPUT.PUT_LINE('========== INTEGRATION TEST ==========');
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1  : ' || v_msg);
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2  : ' || v_msg);
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3  : ' || v_msg);
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4  : ' || v_msg);
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5  : ' || v_msg);
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6  : ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('P7  : seats_left(103) = ' || reg_util_pkg.seats_left(103)
    || ', seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));
    SELECT enrollment_id INTO v_enr_id
    FROM enrollments
    WHERE student_id = 1010 AND course_id = 103;
    registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8  : ' || v_msg || '  (enrollment ' || v_enr_id || ')');
    SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
    registrar_pkg.record_score(5, 105, v_msg);
    SELECT score INTO v_score_after  FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('P9  : ' || v_msg || '  (score before ' || v_score_before || ', after ' || v_score_after || ')');
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10 : ' || TO_CHAR(v_old_gpa, 'FM0.00')
    || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- P11: tuition
    DBMS_OUTPUT.PUT_LINE('P11 : 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
    || ', 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    -- log rows written by the test (expected 9)
    SELECT COUNT(*) INTO v_log_end FROM registrar_log;
    DBMS_OUTPUT.PUT_LINE('Log rows written by the test: ' || (v_log_end - v_log_start));

    -- P12: session summary
    DBMS_OUTPUT.PUT_LINE('P12 :');
    registrar_pkg.print_session_summary;
END;
/
-- -------------------------------------------
-- UNDO everything (R9: the caller decides)
-- -------------------------------------------
ROLLBACK;
-- -------------------------------------------
-- README Q3: summary AFTER rollback, BEFORE reset
-- -------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('After ROLLBACK (before reset):');
    registrar_pkg.print_session_summary;
END;
/
-- -------------------------------------------
-- P13: reset, then summary -> all 0
-- -------------------------------------------
BEGIN
    DBMS_OUTPUT.PUT_LINE('P13 :');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/
 -------------------------------------------
-- P14: can_enroll is private -> PLS-00302
 --(ran once for the screenshot, then commented out)
 -------------------------------------------
 -- DECLARE
 -- v_result VARCHAR2(50);
 -- BEGIN
 -- v_result := registrar_pkg.can_enroll(1010, 103);
 -- END;
 -- /
-- -------------------------------------------
-- P15: proof that nothing was kept
-- -------------------------------------------
SELECT COUNT(*) AS enrollments_after FROM enrollments;      
SELECT COUNT(*) AS log_rows_after    FROM registrar_log;    

SELECT COUNT(*) AS test_rows_left                            
FROM registrar_log
WHERE logged_at >= SYSDATE - 1/24;

SELECT student_id, status      FROM students WHERE student_id = 1049;  -- original status
SELECT course_id, max_students FROM courses  WHERE course_id  = 115;   -- original max