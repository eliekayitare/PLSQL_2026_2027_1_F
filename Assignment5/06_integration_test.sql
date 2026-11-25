SET SERVEROUTPUT ON

-- ===========================================
-- SCRIPT  : 06_integration_test.sql (Phase 5.1)
-- Purpose : tests the four packages in one transaction, prints the
--           session summary, then ROLLBACK and proves the data is
--           back to normal
-- Params  : none
-- Returns : none
-- Rules   : R1 to R10 (through the packages)
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================

-- ===========================================
-- Test conditions (same as Assignment 4) and a clean set of counters
-- ===========================================
BEGIN
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

registrar_pkg.reset_session;
DBMS_OUTPUT.PUT_LINE('Test conditions set: student 1049 Suspended, course 115 max_students = 3');
END;
/

-- ===========================================
-- P1 to P6: enrollment requests
-- ===========================================
DECLARE
v_message VARCHAR2(200);
BEGIN
registrar_pkg.enroll_student(1010, 103, v_message);
DBMS_OUTPUT.PUT_LINE('P1 enroll_student(1010, 103)      -> ' || v_message);

registrar_pkg.enroll_student(1001, 'CS101', v_message);
DBMS_OUTPUT.PUT_LINE('P2 enroll_student(1001, CS101)    -> ' || v_message);

registrar_pkg.enroll_student(1016, 'CS501', v_message);
DBMS_OUTPUT.PUT_LINE('P3 enroll_student(1016, CS501)    -> ' || v_message);

registrar_pkg.enroll_student(1049, 104, v_message);
DBMS_OUTPUT.PUT_LINE('P4 enroll_student(1049, 104)      -> ' || v_message);

registrar_pkg.enroll_student(1020, 'ENG101', v_message);
DBMS_OUTPUT.PUT_LINE('P5 enroll_student(1020, ENG101)   -> ' || v_message);

registrar_pkg.enroll_student(1030, 'XX999', v_message);
DBMS_OUTPUT.PUT_LINE('P6 enroll_student(1030, XX999)    -> ' || v_message);
END;
/

-- ===========================================
-- P7: seats_left by ID and by code (both must give the same number)
-- ===========================================
BEGIN
DBMS_OUTPUT.PUT_LINE('P7 seats_left(103)      = ' || reg_util_pkg.seats_left(103));
DBMS_OUTPUT.PUT_LINE('P7 seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));
END;
/

-- ===========================================
-- P8 and P9: scores
-- ===========================================
DECLARE
v_message       VARCHAR2(200);
v_enrollment_id enrollments.enrollment_id%TYPE;
v_score         enrollments.score%TYPE;
BEGIN
-- the enrollment created in P1 is found with SQL, not typed in
SELECT enrollment_id
INTO v_enrollment_id
FROM enrollments
WHERE student_id = 1010
AND course_id  = 103;

registrar_pkg.record_score(v_enrollment_id, 87.3, v_message);
DBMS_OUTPUT.PUT_LINE('P8 record_score(enrollment ' || v_enrollment_id
|| ', 87.3) -> ' || v_message);

registrar_pkg.record_score(5, 105, v_message);
DBMS_OUTPUT.PUT_LINE('P9 record_score(5, 105)  -> ' || v_message);

-- proof that the score of enrollment 5 did not change
SELECT score
INTO v_score
FROM enrollments
WHERE enrollment_id = 5;
DBMS_OUTPUT.PUT_LINE('P9 score of enrollment 5 is still ' || v_score);
END;
/

-- ===========================================
-- P10: GPA of student 1010
-- ===========================================
DECLARE
v_old NUMBER;
v_new NUMBER;
BEGIN
registrar_pkg.recalculate_gpa(1010, v_old, v_new);
DBMS_OUTPUT.PUT_LINE('P10 recalculate_gpa(1010) -> '
|| TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));
END;
/

-- ===========================================
-- P11: tuition
-- ===========================================
BEGIN
DBMS_OUTPUT.PUT_LINE('P11 tuition_for_student(1001) = '
|| reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)));
DBMS_OUTPUT.PUT_LINE('P11 tuition_for_student(1010) = '
|| reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
END;
/

-- ===========================================
-- P12: session summary
-- ===========================================
BEGIN
DBMS_OUTPUT.PUT_LINE('P12 print_session_summary:');
registrar_pkg.print_session_summary;
END;
/

-- ===========================================
-- ROLLBACK: undo every change of this test
-- (placed here so that README question 3 can be observed)
-- ===========================================
ROLLBACK;

-- README question 3: the counters after the ROLLBACK, before reset_session.
-- Package variables are not part of the transaction, so they keep their values.
BEGIN
DBMS_OUTPUT.PUT_LINE('After ROLLBACK, before reset_session:');
registrar_pkg.print_session_summary;
END;
/

-- ===========================================
-- P13: reset_session, then the summary again
-- ===========================================
BEGIN
registrar_pkg.reset_session;
DBMS_OUTPUT.PUT_LINE('P13 after reset_session:');
registrar_pkg.print_session_summary;
END;
/

-- ===========================================
-- P14: a private routine cannot be called from outside the package.
-- 1. Remove the two leading dashes of every line below and run the block.
--    It must fail with PLS-00302 (component CAN_ENROLL must be declared).
-- 2. Take the screenshot.
-- 3. Put the dashes back (comment it out) so the script runs without errors.
-- ===========================================
-- BEGIN
-- DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

-- ===========================================
-- P15: proof that everything was rolled back
-- ===========================================
SELECT (SELECT COUNT(*) FROM enrollments)  AS enrollments,
(SELECT COUNT(*) FROM registrar_log) AS test_log_rows
FROM dual;

SELECT (SELECT status FROM students WHERE student_id = 1049)      AS student_1049_status,
(SELECT max_students FROM courses WHERE course_id = 115)   AS course_115_capacity
FROM dual;