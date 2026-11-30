-- SCRIPT : 06_integration_test.sql
-- Purpose: End-to-end integration test suite (P1-P15) inside a single rollback transaction
-- Author : Tuyumvire Elissa | ID: 29736

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- Tests P1 - P12 (Single Transaction)
-- ============================================================================
DECLARE
    v_msg          VARCHAR2(400);
    v_p1_enroll_id enrollments.enrollment_id%TYPE;
    v_score_before enrollments.score%TYPE;
    v_score_after  enrollments.score%TYPE;
    v_old_gpa      NUMBER;
    v_new_gpa      NUMBER;
BEGIN
    -- Prepare test conditions
    UPDATE students
       SET status = 'Suspended'
     WHERE student_id = 1049;

    UPDATE courses
       SET max_students = 3
     WHERE course_id = 115;

    -- P1: Valid enrollment by course_id
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1  | ' || v_msg);

    -- P2: Duplicate active enrollment by course_code
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2  | ' || v_msg);

    -- P3: 500-level course with GPA < 3.0
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3  | ' || v_msg);

    -- P4: Suspended student
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4  | ' || v_msg);

    -- P5: Full course (course 115 / ENG101)
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5  | ' || v_msg);

    -- P6: Non-existent course code
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6  | ' || v_msg);

    -- P7: Overloaded seats_left by ID and by code
    DBMS_OUTPUT.PUT_LINE('P7  | seats_left(103) = ' || reg_util_pkg.seats_left(103) ||
                         ', seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

    -- P8: Find P1 enrollment_id dynamically and record score 87.3 -> 87.5 (B)
    SELECT enrollment_id
      INTO v_p1_enroll_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id = 103;

    registrar_pkg.record_score(v_p1_enroll_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8  | (ID ' || v_p1_enroll_id || ') ' || v_msg);

    -- P9: Out-of-range score (105) rejected, existing score unchanged
    SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
    registrar_pkg.record_score(5, 105, v_msg);
    SELECT score INTO v_score_after FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('P9  | ' || v_msg ||
                         ' | Score before: ' || NVL(TO_CHAR(v_score_before), 'NULL') ||
                         ', after: ' || NVL(TO_CHAR(v_score_after), 'NULL'));

    -- P10: Recalculate GPA for student 1010
    registrar_pkg.recalculate_gpa(1010, v_msg, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10 | ' || v_msg);

    -- P11: Tuition calculation for students 1001 and 1010
    DBMS_OUTPUT.PUT_LINE('P11 | Student 1001: ' ||
                         reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
                         ' | Student 1010: ' ||
                         reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    -- P12: Print session summary before ROLLBACK
    DBMS_OUTPUT.PUT_LINE('P12 | Session summary before ROLLBACK:');
    registrar_pkg.print_session_summary;
END;
/

-- ============================================================================
-- Test P15 & README Q3: Roll back all test DML and inspect DB + session state
-- ============================================================================
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback
  FROM enrollments;

SELECT COUNT(*) AS test_rows_in_registrar_log
  FROM registrar_log
 WHERE logged_at >= SYSDATE - (5 / 1440);

-- README Q3 check: Run print_session_summary after ROLLBACK (before reset_session)
BEGIN
    DBMS_OUTPUT.PUT_LINE('Post-ROLLBACK session summary (before reset_session):');
    registrar_pkg.print_session_summary;

    -- P13: Reset session counters and print again
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('P13 | After reset_session:');
    registrar_pkg.print_session_summary;
END;
/

