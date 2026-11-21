SET SERVEROUTPUT ON SIZE UNLIMITED

-- P14 check (uncomment temporarily to capture PLS-00302 screenshot, then re-comment):
-- DECLARE
--     v_res VARCHAR2(100);
-- BEGIN
--     v_res := registrar_pkg.can_enroll(1010, 103);
-- END;
-- /

DECLARE
    v_msg         VARCHAR2(400);
    v_p1_enr_id   enrollments.enrollment_id%TYPE;
    v_old_gpa     NUMBER;
    v_new_gpa     NUMBER;
    v_seats_id    NUMBER;
    v_seats_code  NUMBER;
    v_enr_count   NUMBER;
    v_log_count   NUMBER;
BEGIN
    -- Prepare test conditions in single transaction
    UPDATE students
       SET status = 'Suspended'
     WHERE student_id = 1049;

    UPDATE courses
       SET max_students = 3
     WHERE course_id = 115;

    -- P1: enroll_student(1010, 103, ...)
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);

    SELECT enrollment_id
      INTO v_p1_enr_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id = 103;

    -- P2: enroll_student(1001, 'CS101', ...)
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);

    -- P3: enroll_student(1016, 'CS501', ...)
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);

    -- P4: enroll_student(1049, 104, ...)
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);

    -- P5: enroll_student(1020, 'ENG101', ...)
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);

    -- P6: enroll_student(1030, 'XX999', ...)
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);

    -- P7: seats_left(103) and seats_left('CS202')
    v_seats_id   := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('P7: seats_left(103)=' || v_seats_id || ', seats_left(CS202)=' || v_seats_code);

    -- P8: record_score(P1 enrollment, 87.3, ...)
    registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);

    -- P9: record_score(5, 105, ...)
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg);

    -- P10: recalculate_gpa(1010, ...)
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- P11: tuition_for_student(1001) and (1010)
    DBMS_OUTPUT.PUT_LINE(
        'P11: 1001=' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
        ', 1010=' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010))
    );

    -- P12: print_session_summary
    DBMS_OUTPUT.PUT_LINE('--- P12 Summary ---');
    registrar_pkg.print_session_summary;

    -- P13: reset_session, then print_session_summary
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('--- P13 Summary After Reset ---');
    registrar_pkg.print_session_summary;

    -- P15: ROLLBACK and verify state
    ROLLBACK;

    SELECT COUNT(*) INTO v_enr_count FROM enrollments;
    SELECT COUNT(*) INTO v_log_count FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('P15 Post-ROLLBACK enrollments count: ' || v_enr_count);
    DBMS_OUTPUT.PUT_LINE('P15 Post-ROLLBACK registrar_log count: ' || v_log_count);
END;
/