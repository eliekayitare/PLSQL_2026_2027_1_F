SELECT student_id, first_name, last_name, status, gpa
FROM students
WHERE student_id = 1049;

SELECT course_id, course_code, course_name, max_students
FROM courses
WHERE course_id = 115;

SELECT COUNT(*) AS current_enrollment_count
FROM enrollments;

SELECT COUNT(*) AS current_log_count
FROM registrar_log;



UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

SAVEPOINT registration_day_start;

SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT course_id, course_code, max_students
FROM courses
WHERE course_id = 115;




SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);

    CURSOR c_requests IS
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
        SELECT 1030, 999 FROM dual;
BEGIN
    FOR request_rec IN c_requests
    LOOP
        pr_enroll_student(
            request_rec.student_id,
            request_rec.course_id,
            v_message
        );

        DBMS_OUTPUT.PUT_LINE(
            'Student ' || request_rec.student_id ||
            ' | Course ' || request_rec.course_id ||
            ' | ' || v_message
        );
    END LOOP;
END;
/


SELECT enrollment_id,
       student_id,
       course_id,
       enrollment_date,
       status,
       score,
       grade
FROM enrollments
WHERE student_id = 1010
  AND course_id = 103
ORDER BY enrollment_id DESC;


SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_record_score(79, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8: ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9: ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_message);
END;
/


SELECT enrollment_id,
       student_id,
       course_id,
       score,
       grade
FROM enrollments
WHERE enrollment_id IN (3, 5, 79)
ORDER BY enrollment_id;


SET SERVEROUTPUT ON;

DECLARE
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);

    DBMS_OUTPUT.PUT_LINE('Student 1001:');
    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);

    DBMS_OUTPUT.PUT_LINE('Student 1010:');
    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/



BEGIN
    pr_course_report('Computer Science');
END;
/


SELECT action, COUNT(*) AS total_actions
FROM registrar_log
GROUP BY action
ORDER BY action;


SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
  AND object_name LIKE 'FN\_%' ESCAPE '\'
   OR object_type = 'PROCEDURE'
ORDER BY object_type, object_name;


SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE (
    object_type = 'FUNCTION'
    AND object_name LIKE 'FN\_%' ESCAPE '\'
)
OR (
    object_type = 'PROCEDURE'
)
ORDER BY object_type, object_name;



ROLLBACK;

SELECT COUNT(*) AS enrollment_count
FROM enrollments;

SELECT COUNT(*) AS log_count
FROM registrar_log;

SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT course_id, max_students
FROM courses
WHERE course_id = 115;