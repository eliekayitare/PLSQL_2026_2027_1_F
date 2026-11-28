-- ============================================================================
-- SCRIPT: 06_integration_test.sql
-- PHASE : Phase 5.1 - Integration Test
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- Everything below runs in ONE transaction. Nothing is committed: the script
-- ends with ROLLBACK and proves that the data is back to its earlier state.
-- ============================================================================

-- Counts before the test (used for the P15 proof)
VARIABLE b_enr NUMBER
VARIABLE b_log NUMBER
BEGIN
    SELECT COUNT(*) INTO :b_enr FROM enrollments;
    SELECT COUNT(*) INTO :b_log FROM registrar_log;
END;
/

-- Test conditions: student 1049 Suspended, course 115 limited to 3 seats
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

-- ============================================================================
-- P1 to P6: enrollment tests
-- ============================================================================
DECLARE
    v_msg VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1 : ' || v_msg);

    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2 : ' || v_msg);

    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3 : ' || v_msg);

    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4 : ' || v_msg);

    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5 : ' || v_msg);

    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6 : ' || v_msg);
END;
/

-- P7: seats_left by course id and by course code
SELECT reg_util_pkg.seats_left(103)     AS seats_by_id,
       reg_util_pkg.seats_left('CS202') AS seats_by_code
FROM dual;

-- ============================================================================
-- P8 to P10: scores and GPA
-- The enrollment created in P1 is found with SQL, not typed.
-- ============================================================================
DECLARE
    v_txt VARCHAR2(200);
    v_eid NUMBER;
    v_old NUMBER;
    v_new NUMBER;
BEGIN
    SELECT enrollment_id
      INTO v_eid
      FROM enrollments
     WHERE student_id = 1010
       AND course_id  = 103;

    registrar_pkg.record_score(v_eid, 87.3, v_txt);
    DBMS_OUTPUT.PUT_LINE('P8 : ' || v_txt);

    registrar_pkg.record_score(5, 105, v_txt);
    DBMS_OUTPUT.PUT_LINE('P9 : ' || v_txt);

    registrar_pkg.recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));
END;
/

-- P11: tuition of students 1001 and 1010
SELECT reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) AS tuition_1001,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)) AS tuition_1010
FROM dual;

-- P12: session summary
BEGIN
    registrar_pkg.print_session_summary;
END;
/

-- ============================================================================
-- P14: private routine called from outside.
-- Remove the comment marks, run it once for the screenshot (PLS-00302),
-- then comment it out again so the script runs without error.
-- ============================================================================
-- DECLARE
--     v_result VARCHAR2(30);
-- BEGIN
--     v_result := registrar_pkg.can_enroll(1010, 103);
-- END;
-- /

-- ============================================================================
-- P15: ROLLBACK and proof
-- ============================================================================
ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments)  AS enrollments_now,
       :b_enr                              AS enrollments_before,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows_now,
       :b_log                              AS log_rows_before
FROM dual;

SELECT (SELECT status FROM students WHERE student_id = 1049)      AS status_1049,
       (SELECT max_students FROM courses WHERE course_id = 115)   AS max_students_115
FROM dual;

-- README question 3: summary after ROLLBACK and before reset_session.
-- The counters are package variables, so ROLLBACK does not change them.
BEGIN
    registrar_pkg.print_session_summary;
END;
/

-- ============================================================================
-- P13: reset_session, then the summary again (all counters 0)
-- ============================================================================
BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/