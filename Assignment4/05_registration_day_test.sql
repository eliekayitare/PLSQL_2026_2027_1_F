---Phase 4: Registration Day Integration Test

set SERVEROUTPUT on;
----4.1 Prepare the test data
----Suspend student 1049 and reduce the capacity of course 115.

BEGIN
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses SET max_students = 3 WHERE course_id = 115;
DBMS_OUTPUT.PUT_LINE('=====STEP1: TEST CONDITION SET ======');
END;
/

----4.2 Test student enrollment
----Test successful enrollment and different reasons for rejection
declare 
v_message VARCHAR2(200);
v_test NUMBER := 0;
begin
----The loop reads the seven requests (T1 to T7) and calls pr_enroll_student for each one
for v_request in (
    select 1010 as student_id, 103 as course_id from dual
    union all select 1001, 101 from dual
    union all select 1016, 110 from dual
    union all select 1049, 104 from dual
    union all select 1020, 115 from dual
    union all select 9999, 101 from dual
    union all select 1030, 999 from dual
) loop
----Count the test number, then enroll and print the message
v_test := v_test + 1;
pr_enroll_student(v_request.student_id, v_request.course_id, v_message);
dbms_output.put_line('T' || v_test || ': ' || v_message);
end loop;
end;
/
----4.3 Test recording scores
---Find the new enrollment ID and test different scores.

DECLARE
v_message VARCHAR2(200);
v_enrollment_id enrollments.enrollment_id%TYPE;
begin
---Find the enrollment ID for student 1010 in course 103
select max(enrollment_id) into v_enrollment_id from enrollments where student_id=1010 and course_id=103;
---T8: Test a valid score that needs rounding
pr_record_score(v_enrollment_id,87.3,v_message);
dbms_output.put_line('T8:' ||v_message);
  -- T9: Test another valid score
pr_record_score(3,91.2,v_message);
dbms_output.put_line('T9:' ||v_message);
----T10: Test  invalid score
pr_record_score(5,105,v_message);
dbms_output.put_line('T10:' ||v_message);
----T11: Test an enrollment that does not exist
pr_record_score(9999,80,v_message);
dbms_output.put_line('T11:' ||v_message);
end;
/

----4.4 Recalculate student GPA
---Recalculate GPA for students 1001 and 1010.
DECLARE
v_old_gpa students.gpa%TYPE;
v_new_gpa students.gpa%TYPE;
begin
-----T12: Recalculate GPA for student 1001
pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa );
DBMS_OUTPUT.PUT_LINE('T12 Old GPA: ' || v_old_gpa ||' New GPA: ' || v_new_gpa);
-- T13: Recalculate GPA for student 1010
pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
DBMS_OUTPUT.PUT_LINE('T13 Old GPA: ' || v_old_gpa ||' New GPA: ' || v_new_gpa);
end;
/
----4.5 Display the Computer Science course report
BEGIN
    pr_course_report('Computer Science');
END;
/
----4.6 Count the actions saved in the registrar log
SELECT action, COUNT(*) AS total_actions FROM registrar_log GROUP BY action ORDER BY action;
----4.7 Check the status of functions and procedures
SELECT object_name, object_type, status FROM user_objects WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
-- 4.8 Undo all changes made during the test
ROLLBACK;
----4.9 Check if the original enrollment count is restored
SELECT COUNT(*) AS total_enrollments
FROM enrollments;
---Check if the test log records have been removed
SELECT COUNT(*) AS total_log_records
FROM registrar_log;

-- Check if student 1049 returned to the original status
SELECT student_id, status FROM students WHERE student_id = 1049;
--Check if course 115 returned to the original capacity
SELECT course_id, max_students FROM courses WHERE course_id = 115;



