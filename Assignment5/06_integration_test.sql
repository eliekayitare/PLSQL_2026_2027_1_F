
-- =========================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 5: INTEGRATION TESTING
-- Author: Umuhire Sangwa Thania
-- Student ID: 29314
-- =========================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- Protect original database records
SAVEPOINT integration_start;

-- Prepare test conditions
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

BEGIN
    registrar_pkg.reset_session;
END;
/

DECLARE
    v_message VARCHAR2(400);
    v_enrollment_id NUMBER;
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;

BEGIN

    -- P1: Successful enrollment
    DBMS_OUTPUT.PUT_LINE('===== P1 =====');

    registrar_pkg.enroll_student(
        1010, 103, v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P2: Duplicate enrollment
    DBMS_OUTPUT.PUT_LINE('===== P2 =====');

    registrar_pkg.enroll_student(
        1001, 'CS101', v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P3: GPA too low
    DBMS_OUTPUT.PUT_LINE('===== P3 =====');

    registrar_pkg.enroll_student(
        1016, 'CS501', v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P4: Inactive student
    DBMS_OUTPUT.PUT_LINE('===== P4 =====');

    registrar_pkg.enroll_student(
        1049, 104, v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P5: Course full
    DBMS_OUTPUT.PUT_LINE('===== P5 =====');

    registrar_pkg.enroll_student(
        1020, 'ENG101', v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P6: Course not found
    DBMS_OUTPUT.PUT_LINE('===== P6 =====');

    registrar_pkg.enroll_student(
        1030, 'XX999', v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P7: Overloaded seats_left function
    DBMS_OUTPUT.PUT_LINE('===== P7 =====');

    DBMS_OUTPUT.PUT_LINE(
        'By course ID: ' ||
        reg_util_pkg.seats_left(103)
    );

    DBMS_OUTPUT.PUT_LINE(
        'By course code: ' ||
        reg_util_pkg.seats_left('CS202')
    );


    -- P8: Record and round a valid score
    DBMS_OUTPUT.PUT_LINE('===== P8 =====');

    SELECT enrollment_id
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103;

    registrar_pkg.record_score(
        v_enrollment_id, 87.3, v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P9: Reject an invalid score
    DBMS_OUTPUT.PUT_LINE('===== P9 =====');

    registrar_pkg.record_score(
        5, 105, v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);


    -- P10: Recalculate student GPA
    DBMS_OUTPUT.PUT_LINE('===== P10 =====');

    registrar_pkg.recalculate_gpa(
        1010, v_old_gpa, v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Old GPA: ' || v_old_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'New GPA: ' || v_new_gpa
    );


    -- P11: Tuition calculation
    DBMS_OUTPUT.PUT_LINE('===== P11 =====');

    DBMS_OUTPUT.PUT_LINE(
        'Student 1001: ' ||
        reg_util_pkg.format_rwf(
            report_pkg.tuition_for_student(1001)
        )
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1010: ' ||
        reg_util_pkg.format_rwf(
            report_pkg.tuition_for_student(1010)
        )
    );


    -- P12: Session summary
    DBMS_OUTPUT.PUT_LINE('===== P12 =====');

    registrar_pkg.print_session_summary;

END;
/

-- Verify score records before rollback
SELECT enrollment_id, student_id,
       course_id, score, grade
FROM enrollments
WHERE (student_id = 1010 AND course_id = 103)
   OR enrollment_id = 5;

-- Verify generated log records
SELECT action, student_id, course_id, details
FROM registrar_log
ORDER BY log_id;

-- Restore original database records
ROLLBACK TO integration_start;

-- Observe package state after rollback
PROMPT ===== SESSION SUMMARY AFTER ROLLBACK =====

BEGIN
    registrar_pkg.print_session_summary;
END;
/

-- P13: Reset session counters
PROMPT ===== P13 =====

BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/

-- P14: Private function access test
-- Run separately, then leave commented.

-- SELECT registrar_pkg.can_enroll(1010, 103)
-- FROM dual;


-- P15: Verify database restoration
PROMPT ===== P15 =====

SELECT COUNT(*) AS enrollment_count
FROM enrollments;

SELECT COUNT(*) AS log_count
FROM registrar_log;

SELECT student_id, status, gpa
FROM students
WHERE student_id IN (1010, 1016, 1049);

SELECT course_id, course_code, max_students
FROM courses
WHERE course_id IN (103, 115);
