
-- ==========================================================
-- ASSIGNMENT 5
-- PHASE 5.1: INTEGRATION TEST (13 PTS)
-- File: 06_integration_test.sql
-- Student: Nurssah Ufitinema
-- ID: 29584
-- ==========================================================


-- Start integration testing with clean session counters
BEGIN
    registrar_pkg.reset_session;
END;
/

-- Check existing log rows before the tests
SELECT COUNT(*) AS log_rows_before
FROM registrar_log;




SET SERVEROUTPUT ON;

-- Prepare test conditions in one transaction
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;


-- ==========================================================
-- P1: SUCCESSFUL ENROLLMENT
-- ==========================================================

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- ==========================================================
-- P2: DUPLICATE ENROLLMENT
-- ==========================================================

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- ==========================================================
-- P3: LOW GPA REJECTION
-- ==========================================================

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- ==========================================================
-- P4: SUSPENDED STUDENT REJECTION
-- ==========================================================

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(1049, 104, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- ==========================================================
-- P5: COURSE FULL REJECTION
-- ==========================================================

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- ==========================================================
-- P6: INVALID COURSE REJECTION
-- ==========================================================

DECLARE
    v_message VARCHAR2(200);
BEGIN
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- ==========================================================
-- P7: CHECK AVAILABLE SEATS
-- ==========================================================

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Seats left by ID: ' || reg_util_pkg.seats_left(103)
    );
    DBMS_OUTPUT.PUT_LINE(
        'Seats left by code: ' || reg_util_pkg.seats_left('CS202')
    );
END;
/


-- ==========================================================
-- P8: RECORD VALID SCORE
-- Find the enrollment created in P1 using SQL
-- ==========================================================

DECLARE
    v_enrollment_id NUMBER;
    v_message VARCHAR2(200);
BEGIN
    SELECT MAX(enrollment_id)
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
    AND course_id = 103
    AND status = 'Active';

    registrar_pkg.record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- ==========================================================
-- P9: REJECT INVALID SCORE AND CHECK SCORE UNCHANGED
-- ==========================================================

DECLARE
    v_old_score NUMBER;
    v_new_score NUMBER;
    v_message VARCHAR2(200);
BEGIN
    SELECT score
    INTO v_old_score
    FROM enrollments
    WHERE enrollment_id = 5;

    registrar_pkg.record_score(5, 105, v_message);

    SELECT score
    INTO v_new_score
    FROM enrollments
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE(v_message);
    DBMS_OUTPUT.PUT_LINE('Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('New score: ' || NVL(TO_CHAR(v_new_score), 'NULL'));

    IF v_old_score = v_new_score
       OR (v_old_score IS NULL AND v_new_score IS NULL) THEN
        DBMS_OUTPUT.PUT_LINE('Score unchanged: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Score unchanged: NO');
    END IF;
END;
/


-- ==========================================================
-- P10: RECALCULATE STUDENT GPA
-- ==========================================================

DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/


-- ==========================================================
-- P11: TEST TUITION FUNCTIONS
-- ==========================================================

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Student 1001 tuition: RWF ' ||
        TO_CHAR(report_pkg.tuition_for_student(1001), 'FM999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1010 tuition: RWF ' ||
        TO_CHAR(report_pkg.tuition_for_student(1010), 'FM999,999,999')
    );
END;
/


-- ==========================================================
-- P12: PRINT SESSION SUMMARY
-- ==========================================================

BEGIN
    registrar_pkg.print_session_summary;
END;
/


-- ==========================================================
-- P13: RESET SESSION AND PRINT SUMMARY
-- ==========================================================

BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/


-- ==========================================================
-- P14: PRIVATE ROUTINE TEST
-- Run separately to capture PLS-00302 screenshot.
-- Then leave this call commented in the final script.
-- ==========================================================

-- BEGIN
----DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /


-- ==========================================================
-- P15: ROLLBACK AND VERIFY
-- ==========================================================

ROLLBACK;

SELECT COUNT(*) AS enrollment_count FROM enrollments;

SELECT COUNT(*) AS test_log_count FROM registrar_log;

-- README QUESTION 3:
-- Check session counters again after rollback.

BEGIN
    registrar_pkg.print_session_summary;
END;
/







-- ==========================================
-- 5.2.1: LIST PACKAGES AND SOURCE LINES
-- ==========================================

SELECT
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM user_objects o
LEFT JOIN user_source s
    ON o.object_name = s.name
    AND o.object_type = s.type
WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND o.object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
GROUP BY o.object_name, o.object_type, o.status
ORDER BY o.object_name, o.object_type;





-- ==========================================
-- 5.2.2: CHECK PACKAGE DEPENDENCIES
-- ==========================================

SELECT
    name AS dependent_package,
    type AS dependent_type,
    referenced_name AS referenced_package,
    referenced_type
FROM user_dependencies
WHERE referenced_type = 'PACKAGE'
AND referenced_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG'
)
AND type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY referenced_name, name, type;



-- ==========================================
-- 5.2.3: RECOMPILE REGISTRAR_PKG BODY
-- ==========================================

ALTER PACKAGE REGISTRAR_PKG COMPILE BODY;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
AND object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY object_type;
---test private function can_enroll
-----this function should not be accessible outside registrar_pkg

BEGIN
    DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
END;
/
