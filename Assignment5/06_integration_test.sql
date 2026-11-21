-- ===========================================
-- ASSIGNMENT 5: PHASE 5.1
-- INTEGRATION TEST
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON;

-- Prepare the required test conditions
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;
-- ===========================================
-- P1: Successful enrollment
-- ===========================================

DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P2: Reject duplicate enrollment
-- ===========================================

DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P3: Reject low-GPA student from 500-level course
-- ===========================================

DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P4: Reject a student who is not Active
-- ===========================================

DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1049, 104, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P5: Reject enrollment when course is full
-- ===========================================

DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P6: Reject an invalid course code
-- ===========================================

DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P7: Test seats_left overloads
-- ===========================================

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Seats left for course 103: ' ||
        reg_util_pkg.seats_left(103)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Seats left for CS202: ' ||
        reg_util_pkg.seats_left('CS202')
    );
END;
/
-- ===========================================
-- P8: Record a valid score
-- ===========================================

DECLARE
    v_enrollment_id NUMBER;
    v_message VARCHAR2(4000);
BEGIN
    SELECT enrollment_id
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103
      AND status = 'Active';

    registrar_pkg.record_score(
        v_enrollment_id,
        87.3,
        v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P9: Reject a score outside the valid range
-- ===========================================

DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
-- ===========================================
-- P10: Recalculate student GPA
-- ===========================================

DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/
-- ===========================================
-- P11: Test tuition functions
-- ===========================================

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Student 1001 tuition: RWF ' ||
        report_pkg.tuition_for_student(1001)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1010 tuition: RWF ' ||
        report_pkg.tuition_for_student(1010)
    );
END;
/
-- ===========================================
-- P12: Print session summary
-- ===========================================

BEGIN
    registrar_pkg.print_session_summary;
END;
/
-- ===========================================
-- P13: Reset session counters
-- ===========================================

BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/
ROLLBACK;
SELECT COUNT(*) AS total_enrollments
FROM enrollments;
-- ===========================================
-- P14: Private procedure access test
-- Run separately as a negative test.
-- Expected: PLS-00302
-- ===========================================

-- BEGIN
--     registrar_pkg.can_enroll(1010, 103);
-- END;
-- /
-- ===========================================
-- P15: Roll back integration test changes
-- ===========================================

ROLLBACK;

-- Verify that the original enrollment count is restored
SELECT COUNT(*) AS total_enrollments
FROM enrollments;

-- Verify that the P1 test enrollment was rolled back
SELECT COUNT(*) AS test_enrollment_count
FROM enrollments
WHERE student_id = 1010
  AND course_id = 103;
  
  ROLLBACK;

SELECT COUNT(*) AS total_enrollments
FROM enrollments;

SELECT COUNT(*) AS test_enrollment_count
FROM enrollments
WHERE student_id = 1010
  AND course_id = 103;
  
  BEGIN
    registrar_pkg.can_enroll(1010, 103);
END;
/