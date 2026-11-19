-- ============================================================
-- Project : INSY 8311 - Assignment 5: Registrar Module 2.0
-- File    : 06_integration_test.sql
-- Phase   : 5 - Integration test (P1 to P15)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- Note    : all table changes happen in ONE transaction that ends
--           in ROLLBACK, so the script can be run again and again.
--           The session counters are package variables, not table
--           data, so ROLLBACK does not undo them: the summary is
--           printed once before the ROLLBACK (P12) and once after it
--           (README question 3); reset_session and its summary (P13)
--           come after that.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    -- Test conditions (from the assignment's test table)
    c_suspended_student CONSTANT NUMBER := 1049;
    c_small_course      CONSTANT NUMBER := 115;
    c_small_capacity    CONSTANT NUMBER := 3;
    c_gpa_student       CONSTANT NUMBER := 1010;

    v_message        VARCHAR2(200);
    v_enrollment_id  enrollments.enrollment_id%TYPE;
    v_old_gpa        NUMBER;
    v_new_gpa        NUMBER;
    v_seats_by_id    NUMBER;
    v_seats_by_code  NUMBER;
    v_enr_before     NUMBER;
    v_log_before     NUMBER;
    v_enr_after      NUMBER;
    v_log_after      NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_enr_before FROM enrollments;
    SELECT COUNT(*) INTO v_log_before FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('===== INTEGRATION TEST: REGISTRAR MODULE 2.0 =====');
    DBMS_OUTPUT.PUT_LINE('Enrollments at start: ' || v_enr_before
                         || ' | log rows at start: ' || v_log_before);

    -- --------------------------------------------------------
    -- Test conditions. The first use of registrar_pkg in a session
    -- runs its initialization section (it prints "registrar_pkg loaded").
    -- reset_session makes the counters start from zero.
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Test conditions');
    registrar_pkg.reset_session;
    UPDATE students SET status = 'Suspended' WHERE student_id = c_suspended_student;
    UPDATE courses  SET max_students = c_small_capacity WHERE course_id = c_small_course;
    DBMS_OUTPUT.PUT_LINE('Student ' || c_suspended_student || ' suspended, course '
                         || c_small_course || ' limited to ' || c_small_capacity || ' seats');

    -- --------------------------------------------------------
    -- P1 to P6: enrollments (ID version and course-code version)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Enrollments');
    registrar_pkg.enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE('P1  | enroll_student(1010, 103, ...) -> ' || v_message);

    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    DBMS_OUTPUT.PUT_LINE('P2  | enroll_student(1001, ''CS101'', ...) -> ' || v_message);

    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    DBMS_OUTPUT.PUT_LINE('P3  | enroll_student(1016, ''CS501'', ...) -> ' || v_message);

    registrar_pkg.enroll_student(1049, 104, v_message);
    DBMS_OUTPUT.PUT_LINE('P4  | enroll_student(1049, 104, ...) -> ' || v_message);

    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    DBMS_OUTPUT.PUT_LINE('P5  | enroll_student(1020, ''ENG101'', ...) -> ' || v_message);

    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    DBMS_OUTPUT.PUT_LINE('P6  | enroll_student(1030, ''XX999'', ...) -> ' || v_message);

    -- --------------------------------------------------------
    -- P7: both versions of seats_left
    -- --------------------------------------------------------
    v_seats_by_id   := reg_util_pkg.seats_left(103);
    v_seats_by_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('P7  | seats_left(103) = ' || v_seats_by_id
                         || ' and seats_left(''CS202'') = ' || v_seats_by_code);

    -- --------------------------------------------------------
    -- P8, P9: scores. The enrollment created in P1 is found with SQL.
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Scores and GPA');
    SELECT enrollment_id
    INTO   v_enrollment_id
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;

    registrar_pkg.record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('P8  | record_score(P1 enrollment, 87.3, ...) -> ' || v_message);

    registrar_pkg.record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('P9  | record_score(5, 105, ...) -> ' || v_message);

    -- --------------------------------------------------------
    -- P10: GPA
    -- --------------------------------------------------------
    registrar_pkg.recalculate_gpa(c_gpa_student, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10 | recalculate_gpa(' || c_gpa_student || ', ...) -> '
                         || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- --------------------------------------------------------
    -- P11: tuition, called from a SELECT
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Tuition');
    FOR r IN (SELECT student_id,
                     reg_util_pkg.format_rwf(report_pkg.tuition_for_student(student_id)) AS tuition_text
              FROM   students
              WHERE  student_id IN (1001, 1010)
              ORDER  BY student_id)
    LOOP
        DBMS_OUTPUT.PUT_LINE('P11 | report_pkg.tuition_for_student(' || r.student_id
                             || ') -> ' || r.tuition_text);
    END LOOP;

    -- --------------------------------------------------------
    -- P12: session summary (before the ROLLBACK)
    -- --------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- Session summary');
    DBMS_OUTPUT.PUT_LINE('P12 | print_session_summary:');
    registrar_pkg.print_session_summary;

    -- --------------------------------------------------------
    -- ROLLBACK: undoes the table changes only
    -- --------------------------------------------------------
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('--- ROLLBACK done');

    -- README question 3: the counters after the ROLLBACK, before reset_session
    DBMS_OUTPUT.PUT_LINE('Q3  | print_session_summary after the ROLLBACK (before reset_session):');
    registrar_pkg.print_session_summary;

    -- --------------------------------------------------------
    -- P13: reset_session, then the summary
    -- --------------------------------------------------------
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('P13 | reset_session, then print_session_summary:');
    registrar_pkg.print_session_summary;

    -- --------------------------------------------------------
    -- P14: can_enroll is private. A call from outside the package
    -- cannot compile (PLS-00302). It is run through dynamic SQL so
    -- the error is shown here without stopping the script.
    -- The plain call would be:
    --   BEGIN DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103)); END;
    -- (run it alone for the screenshot, then comment it out again)
    -- --------------------------------------------------------
    BEGIN
        EXECUTE IMMEDIATE 'BEGIN DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103)); END;';
        DBMS_OUTPUT.PUT_LINE('P14 | UNEXPECTED: can_enroll could be called from outside');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('P14 | registrar_pkg.can_enroll(1010, 103) from outside -> ' || SQLERRM);
    END;

    -- --------------------------------------------------------
    -- P15: proof with SQL that the tables are back as they were
    -- --------------------------------------------------------
    SELECT COUNT(*) INTO v_enr_after FROM enrollments;
    SELECT COUNT(*) INTO v_log_after FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('P15 | After ROLLBACK: enrollments = ' || v_enr_after
                         || ' (start: ' || v_enr_before || '), log rows = ' || v_log_after
                         || ' (start: ' || v_log_before || ')');
    IF v_enr_after = v_enr_before AND v_log_after = v_log_before THEN
        DBMS_OUTPUT.PUT_LINE('       Tables are back to their starting state.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('       WARNING: tables differ from the starting state.');
    END IF;
END;
/
