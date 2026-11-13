
set serveroutput on;

-- =========================================================
-- PHASE 4: REGISTRATION DAY INTEGRATION TEST
-- Purpose: Tests enrollment, scoring, GPA updates and reports.
-- Rules: R1-R9.
-- All test changes are rolled back at the end.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

-- 1. Prepare test conditions
update students
set status = 'Suspended'
where student_id = 1049;

update courses
set max_students = 3
where course_id = 115;

-- 2. Test seven enrollment requests
declare
cursor c_requests is
select 1010 as student_id, 103 as course_id from dual
union all
select 1001, 101 from dual
union all
select 1016, 110 from dual
union all
select 1049, 104 from dual
union all
select 1020, 115 from dual
union all
select 9999, 101 from dual
union all
select 1030, 999 from dual;

v_message varchar2(200);
v_new_enrollment_id enrollments.enrollment_id%type;
v_old_gpa number;
v_new_gpa number;
begin
dbms_output.put_line('===== ENROLLMENT REQUESTS =====');
for request_rec in c_requests loop
pr_enroll_student(
request_rec.student_id,
request_rec.course_id,
v_message
);
dbms_output.put_line('Student ' || request_rec.student_id ||
', Course ' || request_rec.course_id ||
': ' || v_message
);
end loop;

 -- 3. Find the newly created enrollment for 1010/103
select max(enrollment_id)
into v_new_enrollment_id
from enrollments
where student_id = 1010
and course_id = 103;
dbms_output.put_line('===== SCORE RECORDING =====');

-- Score for the newly enrolled student
pr_record_score(v_new_enrollment_id, 87.3, v_message);
dbms_output.put_line('New enrollment: ' || v_message);

-- Existing enrollment scores
pr_record_score(3, 91.2, v_message);
dbms_output.put_line('Enrollment 3: ' || v_message);
pr_record_score(5, 105, v_message);
dbms_output.put_line('Enrollment 5: ' || v_message);
pr_record_score(9999, 80, v_message);
dbms_output.put_line('Enrollment 9999: ' || v_message);

-- 4. Recalculate GPA for two students
dbms_output.put_line('===== GPA RECALCULATION =====');
pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
dbms_output.put_line('Student 1001: Old GPA = ' || v_old_gpa ||
', New GPA = ' || v_new_gpa
);
pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
dbms_output.put_line('Student 1010: Old GPA = ' || v_old_gpa ||
', New GPA = ' || v_new_gpa);

-- 5. Run Computer Science course report
dbms_output.put_line('===== COMPUTER SCIENCE REPORT =====');
pr_course_report('Computer Science');

end;
/

-- 6. Verify registrar log counts
PROMPT ===== REGISTRAR LOG COUNTS =====

select action, count(*) as total
from registrar_log
group by action
order by action;

-- 7. Verify required database objects
PROMPT ===== OBJECT VALIDITY =====

select object_name, object_type, status
from user_objects
where object_name in (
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
order by object_type, object_name;

-- 8. Roll back all test changes
PROMPT ===== ROLLING BACK TEST TRANSACTION =====

rollback;

-- 9. Verify original data is restored
PROMPT ===== FINAL DATABASE CHECK =====

select count(*) as enrollment_count
from enrollments;

select count(*) as registrar_log_count
from registrar_log;

select student_id, status
from students
where student_id = 1049;

select course_id, max_students
from courses
where course_id = 115;



