ROLLBACK;

BEGIN
    registrar_pkg.reset_session;
END;
/

UPDATE students
SET status = 'Inactive'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 4
WHERE course_id = 115;

SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT course_id, course_code, max_students
FROM courses
WHERE course_id = 115;


--------------

SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(400);
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- P1: Successful enrollment ---');
    registrar_pkg.enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE('P1 Result: ' || v_message);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- P2: Duplicate enrollment ---');
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    DBMS_OUTPUT.PUT_LINE('P2 Result: ' || v_message);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- P3: GPA too low ---');
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    DBMS_OUTPUT.PUT_LINE('P3 Result: ' || v_message);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- P4: Student not active ---');
    registrar_pkg.enroll_student(1049, 104, v_message);
    DBMS_OUTPUT.PUT_LINE('P4 Result: ' || v_message);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- P5: Course full ---');
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    DBMS_OUTPUT.PUT_LINE('P5 Result: ' || v_message);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- P6: Course not found ---');
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    DBMS_OUTPUT.PUT_LINE('P6 Result: ' || v_message);
END;
/


------------------

-- Inspect the private can_enroll implementation
SELECT line, text
FROM user_source
WHERE name = 'REGISTRAR_PKG'
  AND type = 'PACKAGE BODY'
  AND line BETWEEN 35 AND 115
ORDER BY line;

-- Check ENG101 enrollment count after P5
SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS total_enrollments,
       SUM(CASE
             WHEN UPPER(e.status) = 'ACTIVE' THEN 1
             ELSE 0
           END) AS active_enrollments
FROM courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id
WHERE c.course_code = 'ENG101'
GROUP BY c.course_id, c.course_code, c.max_students;


ROLLBACK;

BEGIN
    registrar_pkg.reset_session;
END;
/


UPDATE students
SET status = 'Inactive'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT course_code, max_students
FROM courses
WHERE course_id = 115;



---------------------
SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Seats left for course ID 103: ' ||
        reg_util_pkg.seats_left(103)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Seats left for CS202: ' ||
        reg_util_pkg.seats_left('CS202')
    );
END;
/

SELECT enrollment_id,
       student_id,
       course_id,
       score,
       grade,
       status
FROM enrollments
WHERE student_id = 1010
  AND course_id = 103;
  
  
  

SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(400);
BEGIN
    registrar_pkg.record_score(
        p_enrollment_id => 102,
        p_score         => 87.3,
        p_message       => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P8 Result: ' || v_message);
END;
/



SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(400);
BEGIN
    registrar_pkg.record_score(
        p_enrollment_id => 5,
        p_score         => 105,
        p_message       => v_message
    );

    DBMS_OUTPUT.PUT_LINE('P9 Result: ' || v_message);
END;
/

SELECT enrollment_id, score, grade
FROM enrollments
WHERE enrollment_id = 5;

------
SET SERVEROUTPUT ON;

DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(
        p_student_id => 1010,
        p_old_gpa    => v_old_gpa,
        p_new_gpa    => v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE('P10 Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('P10 New GPA: ' || v_new_gpa);
END;
/


SELECT
    1001 AS student_id,
    report_pkg.tuition_for_student(1001) AS tuition_rwf
FROM dual
UNION ALL
SELECT
    1010,
    report_pkg.tuition_for_student(1010)
FROM dual;



SET SERVEROUTPUT ON;

BEGIN
    registrar_pkg.print_session_summary;
END;
/



SET SERVEROUTPUT ON;

BEGIN
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('Session counters reset.');

    registrar_pkg.print_session_summary;
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE(
        registrar_pkg.can_enroll(1010, 103)
    );
END;
/

ROLLBACK;

SELECT COUNT(*) AS total_enrollments
FROM enrollments;

SELECT COUNT(*) AS test_log_entries
FROM registrar_log
WHERE student_id IN (1010, 1001, 1016, 1049, 1020, 1030)
  AND (
      details LIKE '%CS202%'
      OR details LIKE '%CS101%'
      OR details LIKE '%CS501%'
      OR details LIKE '%ENG101%'
      OR details LIKE '%XX999%'
      OR details LIKE '%SCORE%'
      OR details LIKE '%GPA%'
  );
  
  SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT course_id, course_code, max_students
FROM courses
WHERE course_id = 115;