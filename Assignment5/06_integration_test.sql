SET SERVEROUTPUT ON;

-- ============================================================================
-- PHASE 5.1: Integration Test Suite (P1 - P15) in a Single Transaction
-- ============================================================================

-- Prepare test conditions:
-- - Student 1049 status = 'Suspended' (for P4)
-- - Course 115 max_students = 3 (for P5: ENG101 has 3 active enrollments)
UPDATE students
   SET status = 'Suspended'
 WHERE student_id = 1049;

UPDATE courses
   SET max_students = 3
 WHERE course_id = 115;

DECLARE
    v_msg         VARCHAR2(400);
    v_old_gpa     NUMBER;
    v_new_gpa     NUMBER;
    v_p1_enr_id   NUMBER;
    v_seats_id    NUMBER;
    v_seats_code  NUMBER;
    v_tuition_1001 NUMBER;
    v_tuition_1010 NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- P1: enroll_student(1010, 103, ...) ---');
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1 Result: ' || v_msg);

    SELECT enrollment_id
      INTO v_p1_enr_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id  = 103;

    DBMS_OUTPUT.PUT_LINE('--- P2: enroll_student(1001, ''CS101'', ...) ---');
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2 Result: ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- P3: enroll_student(1016, ''CS501'', ...) ---');
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3 Result: ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- P4: enroll_student(1049, 104, ...) ---');
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4 Result: ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- P5: enroll_student(1020, ''ENG101'', ...) ---');
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5 Result: ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- P6: enroll_student(1030, ''XX999'', ...) ---');
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6 Result: ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- P7: seats_left(103) and seats_left(''CS202'') ---');
    v_seats_id   := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('P7 Result: seats_left(103)=' || NVL(TO_CHAR(v_seats_id), 'NULL')
                         || ', seats_left(CS202)=' || NVL(TO_CHAR(v_seats_code), 'NULL'));

    DBMS_OUTPUT.PUT_LINE('--- P8: record_score(P1 enrollment, 87.3, ...) ---');
    registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8 Result: ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- P9: record_score(5, 105, ...) ---');
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('P9 Result: ' || v_msg);

    DBMS_OUTPUT.PUT_LINE('--- P10: recalculate_gpa(1010, ...) ---');
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa, v_msg);
    DBMS_OUTPUT.PUT_LINE('P10 Result: ' || v_msg
                         || ' (old=' || TO_CHAR(v_old_gpa, '0.00')
                         || ', new=' || TO_CHAR(v_new_gpa, '0.00') || ')');

    DBMS_OUTPUT.PUT_LINE('--- P11: tuition_for_student(1001) and (1010) ---');
    v_tuition_1001 := report_pkg.tuition_for_student(1001);
    v_tuition_1010 := report_pkg.tuition_for_student(1010);
    DBMS_OUTPUT.PUT_LINE('P11 Result: 1001=' || reg_util_pkg.format_rwf(v_tuition_1001)
                         || ', 1010=' || reg_util_pkg.format_rwf(v_tuition_1010));

    DBMS_OUTPUT.PUT_LINE('--- P12: print_session_summary ---');
    registrar_pkg.print_session_summary;

    DBMS_OUTPUT.PUT_LINE('--- P13: reset_session, then print_session_summary ---');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/

-- P14: Calling private registrar_pkg.can_enroll from outside the package
-- raises PLS-00302. Take a screenshot of the error, then keep this call
-- commented out so the script runs cleanly end-to-end:
--DECLARE
 --  v_check VARCHAR2(100);
-- BEGIN
 --  v_check := registrar_pkg.can_enroll(1010, 103);
 --END;
 --/

-- Roll back the entire test transaction (undoes test setups, DML, and log rows)
ROLLBACK;

-- P15 Verification: Confirm ENROLLMENTS is back to 75 rows and no test rows
-- remain in REGISTRAR_LOG
SELECT COUNT(*) AS enrollment_count
  FROM enrollments;

SELECT COUNT(*) AS test_log_rows_remaining
  FROM registrar_log
 WHERE student_id IN (1010, 1001, 1016, 1049, 1020, 1030)
    OR course_id IN (103, 101, 110, 104, 115)
    OR details LIKE '%enrollment_id=5%'
    OR details LIKE '%XX999%';

-- README Question 3 check: print_session_summary after ROLLBACK (before reset_session)
BEGIN
    registrar_pkg.print_session_summary;
END;
/