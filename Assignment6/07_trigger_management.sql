-- =====================================================
-- ASSIGNMENT 6: GUARDING THE REGISTRAR DATA
-- TRIGGER MANAGEMENT
-- File: 07_trigger_management.sql
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- =====================================================

set serveroutput on;

-- Step 1: List all triggers

select trigger_name, trigger_type, triggering_event, table_name, status from user_triggers order by table_name, trigger_name;

-- Step 2: Disable the audit trigger

alter trigger trg_enrollments_audit disable;

select trigger_name, status from user_triggers where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- Step 3: Test with the audit trigger disabled

savepoint audit_disabled_test;

update enrollments set score = score where enrollment_id = 1;

select count(*) as total_audit_records from enrollment_audit;

select enrollment_id, action from enrollment_audit where enrollment_id = 1;

-- Step 4: Rollback the test update

rollback to audit_disabled_test;

-- Re-enable the audit trigger

alter trigger trg_enrollments_audit enable;

-- Verify the trigger status

select trigger_name, status from user_triggers where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- Step 5: Verify trigger validity and status

select t.trigger_name, t.table_name, o.status as object_status, t.status as trigger_status
from user_triggers t
join user_objects o on t.trigger_name = o.object_name
where o.object_type = 'TRIGGER'
order by t.trigger_name;

-- Check for trigger compilation errors

select name, line, position, text from user_errors where type = 'TRIGGER';

-- Step 6: Final baseline verification

prompt Total students
select count(*) as total_students from students;

prompt Total courses
select count(*) as total_courses from courses;

prompt Total enrollments
select count(*) as total_enrollments from enrollments;

prompt Total audit records
select count(*) as total_audit_records from enrollment_audit;

prompt Grade mismatches
select count(*) as grade_mismatches
from enrollments
where score is not null
and nvl(grade, 'U') <> reg_util_pkg.letter_grade(score);

prompt Course capacity violations
select c.course_id, c.course_code, c.max_students, count(e.enrollment_id) as active_enrollments
from courses c
join enrollments e on c.course_id = e.course_id
where e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students;

prompt Student formatting issues
select count(*) as formatting_issues
from students
where first_name <> initcap(trim(first_name))
or last_name <> initcap(trim(last_name))
or email <> lower(trim(email));

prompt Course 115 original capacity
select course_id, max_students from courses where course_id = 115;

prompt Student 1049 original status
select student_id, status from students where student_id = 1049;

prompt END OF ASSIGNMENT 6 TRIGGER MANAGEMENT