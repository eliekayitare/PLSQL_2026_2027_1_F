SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 5.1: Integration Test (P1 - P15) in a single transaction + ROLLBACK
-- ============================================================================

-- P14 (Run first by itself to capture PLS-00302 screenshot, then comment out)
/*
DECLARE
    v_res VARCHAR2(50);
BEGIN
    v_res := registrar_pkg.can_enroll(1010, 103);
END;
/
*/

-- Main test transaction (P1 - P13, then P15 after ROLLBACK)
DECLARE
    v_msg         VARCHAR2(400);
    v_seats_id    NUMBER;
    v_seats_code  NUMBER;
    v_old_gpa     NUMBER;
    v_new_gpa     NUMBER;
    v_p1_enr_id   NUMBER;
    v_enr_cnt     NUMBER;
    v_log_cnt     NUMBER;
BEGIN
    -- Prepare test conditions: student 1049 -> 'Suspended', course 115 max_students -> 3
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    -- P1: enroll_student(1010, 103, ...) -> Enrolled
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);

    SELECT enrollment_id
    INTO v_p1_enr_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id  = 103;

    -- P2: enroll_student(1001, 'CS101', ...) -> Rejected: ALREADY ENROLLED
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);

    -- P3: enroll_student(1016, 'CS501', ...) -> Rejected: GPA TOO LOW
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);

    -- P4: enroll_student(1049, 104, ...) -> Rejected: STUDENT NOT ACTIVE
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);

    -- P5: enroll_student(1020, 'ENG101', ...) -> Rejected: COURSE FULL
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);

    -- P6: enroll_student(1030, 'XX999', ...) -> Rejected: COURSE NOT FOUND
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);

    -- P7: reg_util_pkg.seats_left(103) and seats_left('CS202')
    v_seats_id   := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('P7: seats_left(103)=' || v_seats_id || ', seats_left(CS202)=' || v_seats_code);

    -- P8: record_score(P1 enrollment, 87.3, ...) -> Score saved: 87.5 (B)
    registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);

    -- P9: record_score(5, 105, ...) -> Rejected, score unchanged
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg);

    -- P10: recalculate_gpa(1010, ...) -> 2.80 -> 3.05
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10: GPA ' || TO_CHAR(v_old_gpa, 'FM990.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM990.00'));

    -- P11: report_pkg.tuition_for_student(1001) and (1010)
    DBMS_OUTPUT.PUT_LINE(
        'P11: 1001=' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
        || ', 1010=' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010))
    );

    -- P12: print_session_summary
    DBMS_OUTPUT.PUT_LINE('--- P12 Summary ---');
    registrar_pkg.print_session_summary;

    -- P13: reset_session, then print_session_summary
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('--- P13 Summary After Reset ---');
    registrar_pkg.print_session_summary;
END;
/

-- Roll back test transaction
ROLLBACK;

-- P15: Verify 75 enrollments and no test rows in REGISTRAR_LOG
SELECT COUNT(*) AS enrollments_count FROM enrollments;
SELECT COUNT(*) AS log_rows_count FROM registrar_log;

SET SERVEROUTPUT ON
EXEC registrar_pkg.print_session_summary;