-- ===========================================
-- ASSIGNMENT 5 - PHASE 5.1
-- FILE: 06_integration_test.sql
-- PURPOSE: Integration testing of all packages
-- AUTHOR: KIRENGA AIME JULES | ID: 27345
-- ===========================================

SET SERVEROUTPUT ON;


-- ===========================================
-- PHASE 5.1: INTEGRATION TEST
-- ===========================================

DECLARE
    v_message       VARCHAR2(400);
    v_enrollment_id NUMBER;
    v_old_gpa       NUMBER;
    v_new_gpa       NUMBER;
    v_old_score     NUMBER;
    v_new_score     NUMBER;
    v_seats_id      NUMBER;
    v_seats_code    NUMBER;
    v_tuition_1001  NUMBER;
    v_tuition_1010  NUMBER;
    v_enrollments   NUMBER;
    v_test_logs     NUMBER;
    v_log_before    NUMBER;
BEGIN
    -- Record the starting log ID for rollback verification
    SELECT NVL(MAX(log_id), 0)
    INTO v_log_before
    FROM registrar_log;

    -- Prepare test conditions
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    DBMS_OUTPUT.PUT_LINE('===== PHASE 5.1 TESTS =====');

    -- P1: Successful enrollment
    registrar_pkg.enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE('P1: ' || v_message);

    -- Find the enrollment created by P1
    SELECT MAX(enrollment_id)
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103;

    -- P2: Already enrolled
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    DBMS_OUTPUT.PUT_LINE('P2: ' || v_message);

    -- P3: GPA too low
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    DBMS_OUTPUT.PUT_LINE('P3: ' || v_message);

    -- P4: Student not active
    registrar_pkg.enroll_student(1049, 104, v_message);
    DBMS_OUTPUT.PUT_LINE('P4: ' || v_message);

    -- P5: Course full
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    DBMS_OUTPUT.PUT_LINE('P5: ' || v_message);

    -- P6: Course not found
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    DBMS_OUTPUT.PUT_LINE('P6: ' || v_message);

    -- P7: Test both seats_left versions
    v_seats_id := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');

    DBMS_OUTPUT.PUT_LINE('P7: Seats by ID = ' || v_seats_id);
    DBMS_OUTPUT.PUT_LINE('P7: Seats by code = ' || v_seats_code);

    -- P8: Record valid score for P1 enrollment
    registrar_pkg.record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('P8: ' || v_message);

    -- P9: Invalid score; verify score remains unchanged
    SELECT score
    INTO v_old_score
    FROM enrollments
    WHERE enrollment_id = 5;

    registrar_pkg.record_score(5, 105, v_message);

    SELECT score
    INTO v_new_score
    FROM enrollments
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('P9: ' || v_message);
    DBMS_OUTPUT.PUT_LINE(
        'P9: Score before = ' || NVL(TO_CHAR(v_old_score), 'NULL')
    );
    DBMS_OUTPUT.PUT_LINE(
        'P9: Score after = ' || NVL(TO_CHAR(v_new_score), 'NULL')
    );

    -- P10: Recalculate GPA
    registrar_pkg.recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'P10: GPA ' || v_old_gpa || ' -> ' || v_new_gpa
    );

    -- P11: Check tuition for students 1001 and 1010
    v_tuition_1001 := report_pkg.tuition_for_student(1001);
    v_tuition_1010 := report_pkg.tuition_for_student(1010);

    DBMS_OUTPUT.PUT_LINE(
        'P11: Student 1001 = ' ||
        reg_util_pkg.format_rwf(v_tuition_1001)
    );

    DBMS_OUTPUT.PUT_LINE(
        'P11: Student 1010 = ' ||
        reg_util_pkg.format_rwf(v_tuition_1010)
    );

    -- P12: Print session summary
    DBMS_OUTPUT.PUT_LINE('===== P12: SESSION SUMMARY =====');
    registrar_pkg.print_session_summary;

    -- P13: Reset session counters
    DBMS_OUTPUT.PUT_LINE('===== P13: RESET SESSION =====');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;

    -- P14: Private function must not be accessible externally
    DBMS_OUTPUT.PUT_LINE('===== P14: PRIVATE ROUTINE TEST =====');

    BEGIN
        EXECUTE IMMEDIATE
            'BEGIN registrar_pkg.can_enroll(1010, 103); END;';
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE(
                'P14: Expected private-access error: ' || SQLERRM
            );
    END;

    -- P15: Roll back all test changes
    ROLLBACK;

    SELECT COUNT(*)
    INTO v_enrollments
    FROM enrollments;

    SELECT COUNT(*)
    INTO v_test_logs
    FROM registrar_log
    WHERE log_id > v_log_before;

    DBMS_OUTPUT.PUT_LINE('===== P15: ROLLBACK VERIFICATION =====');
    DBMS_OUTPUT.PUT_LINE(
        'Enrollment rows after rollback: ' || v_enrollments
    );
    DBMS_OUTPUT.PUT_LINE(
        'Test log rows after rollback: ' || v_test_logs
    );

END;
/
