SET SERVEROUTPUT ON;

-- ==========================================================
-- STEP 1: TEST CONDITIONS
-- Purpose : create the situations that the requests need:
--           - student 1049 becomes 'Suspended' (for T4, R1)
--           - course 115 gets only 3 seats (for T5, R3)
-- Notes   : no COMMIT, so these changes are part of the same
--           transaction and are undone in Step 7.
-- ==========================================================
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;


-- ==========================================================
-- STEPS 2 TO 5: ONE ANONYMOUS BLOCK
-- Purpose : enrollment requests, scores, GPA recalculation and
--           the Computer Science report.
-- ==========================================================

DECLARE
    v_message       VARCHAR2(200);    -- OUT message of the procedures
    v_enrollment_id enrollments.enrollment_id%TYPE;

    v_old_gpa       students.gpa%TYPE;
    v_new_gpa       students.gpa%TYPE;

BEGIN
    DBMS_OUTPUT.PUT_LINE('====================================');
    DBMS_OUTPUT.PUT_LINE('       REGISTRATION DAY TEST');
    DBMS_OUTPUT.PUT_LINE('====================================');

    -- ------------------------------------------------------
    -- STEP 2: ENROLLMENT REQUESTS
    -- The seven requests come from a query (SELECT ... FROM dual
    -- joined with UNION ALL) and are processed by a cursor FOR loop.
    -- ------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('STEP 2: ENROLLMENT REQUESTS');

    FOR req IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual
        UNION ALL
        SELECT 1001, 101 FROM dual
        UNION ALL
        SELECT 1016, 110 FROM dual
        UNION ALL
        SELECT 1049, 104 FROM dual
        UNION ALL
        SELECT 1020, 115 FROM dual
        UNION ALL
        SELECT 9999, 101 FROM dual
        UNION ALL
        SELECT 1030, 999 FROM dual
    )
    LOOP
     -- Positional notation: student, course, OUT message
        pr_enroll_student(
            req.student_id,
            req.course_id,
            v_message
        );
       -- Print the message returned by the procedure
        DBMS_OUTPUT.PUT_LINE(
            'Student ' || req.student_id ||
            ', Course ' || req.course_id ||
            ': ' || v_message
        );
    END LOOP;


    -- STEP 3: Record scores
    DBMS_OUTPUT.PUT_LINE('------------------------------------');
    DBMS_OUTPUT.PUT_LINE('STEP 3: RECORD SCORES');

    -- Find the new enrollment ID; do not type it manually
    SELECT enrollment_id
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103
      AND status = 'Active';

    -- Score for student 1010 in course 103
    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('Student 1010: ' || v_message);

    -- Score for enrollment 3
    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 3: ' || v_message);

    -- Invalid score for enrollment 5
    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 5: ' || v_message);

    -- Non-existent enrollment
    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 9999: ' || v_message);


    -- STEP 4: Recalculate GPAs
    DBMS_OUTPUT.PUT_LINE('------------------------------------');
    DBMS_OUTPUT.PUT_LINE('STEP 4: GPA RECALCULATION');

    pr_recalculate_gpa(
        1001,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1001: ' ||
        TO_CHAR(v_old_gpa, 'FM0.00') ||
        ' -> ' ||
        TO_CHAR(v_new_gpa, 'FM0.00')
    );

    pr_recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1010: ' ||
        TO_CHAR(v_old_gpa, 'FM0.00') ||
        ' -> ' ||
        TO_CHAR(v_new_gpa, 'FM0.00')
    );


    -- STEP 5: Generate Computer Science report
    DBMS_OUTPUT.PUT_LINE('------------------------------------');
    DBMS_OUTPUT.PUT_LINE('STEP 5: COURSE REPORT');

    pr_course_report('Computer Science');

END;
/

-- STEP 6A: Count log records by action
-- Expected: ENROLL 1, ENROLL_REJECTED 6, SCORE 2,
--           SCORE_REJECTED 2, GPA_UPDATE 2.
-- This assumes REGISTRAR_LOG was empty before the run; Step 7
-- confirms that it is empty again afterwards.
SELECT action, COUNT(*) AS total_records
FROM registrar_log
GROUP BY action
ORDER BY action;


-- STEP 6B: Check that all functions and procedures are VALID
-- Any INVALID object would mean a compilation problem.
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
  AND object_name IN (
      'FN_LETTER_GRADE',
      'FN_STUDENT_NAME',
      'FN_SEATS_LEFT',
      'FN_STUDENT_AVERAGE',
      'FN_CAN_ENROLL',
      'PR_LOG_ACTION',
      'PR_ROUND_SCORE',
      'PR_ENROLL_STUDENT',
      'PR_RECORD_SCORE',
      'PR_RECALCULATE_GPA',
      'PR_RECALCULATE_ALL_GPAS',
      'PR_COURSE_REPORT'
  )
ORDER BY object_type, object_name;
-- STEP 7: Undo all Registration Day test changes
ROLLBACK;

-- Confirm original enrollment count
SELECT COUNT(*) AS total_enrollments
FROM enrollments;


-- Confirm no test log records remain
SELECT COUNT(*) AS total_log_records
FROM registrar_log;


-- Confirm student 1049 is back to original status
SELECT student_id, status
FROM students
WHERE student_id = 1049;


-- Confirm course 115 capacity is restored
SELECT course_id, course_code, max_students
FROM courses
WHERE course_id = 115;

---------------------------------------------------------------------------------------------------
SELECT action, COUNT(*) AS total_records
FROM registrar_log
GROUP BY action
ORDER BY action;



SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT *
FROM (
    SELECT *
    FROM registrar_log
    ORDER BY log_id DESC
)
WHERE ROWNUM <= 15;

SELECT status, COUNT(*) AS total
FROM enrollments
GROUP BY status;
SELECT COUNT(*) AS total_enrollments,
       COUNT(DISTINCT enrollment_id) AS unique_enrollment_ids
FROM enrollments;

SELECT *
FROM (
    SELECT enrollment_id,
           student_id,
           course_id,
           enrollment_date,
           status
    FROM enrollments
    ORDER BY enrollment_id
)
WHERE ROWNUM <= 10;



SELECT MIN(enrollment_id) AS first_id,
       MAX(enrollment_id) AS last_id,
       COUNT(*) AS total_records
FROM enrollments;

SELECT MAX(logged_at) AS latest_log_date
FROM registrar_log;

SELECT action, student_id, course_id, details, logged_at
FROM registrar_log
WHERE logged_at >= TO_DATE('09-NOV-2026', 'DD-MON-YYYY')
ORDER BY log_id;

SELECT enrollment_id, student_id, course_id, score, grade
FROM enrollments
WHERE student_id = 1010
AND course_id = 103;

SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_record_score(68, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 1: ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 2: ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 3: ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 4: ' || v_message);
END;
/

SET SERVEROUTPUT ON;

DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);

    DBMS_OUTPUT.PUT_LINE('Student: 1001');
    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/

ROLLBACK;



