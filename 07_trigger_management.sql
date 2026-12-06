-- ===========================================
-- PHASE 5.2: trigger management (script for the database administrator)
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- Run after the Go-Live test, with F5. The data is not changed at the end.
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100
column trigger_name format a30
column table_name format a14
column trigger_type format a18
column triggering_event format a28
column status format a9
column enabled_status format a14
column valid_status format a12
column object_name format a22
column object_type format a14
column student_name format a22
column course_code format a11
column stored_grade format a12
column correct_grade format a13
column email format a32
column first_name format a12
column last_name format a12
column action format a6

-- ===========================================
-- PART 1: all the triggers with table, type, event and status
-- ===========================================
prompt
prompt ===== 1. Triggers in my schema =====
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
order by table_name, trigger_name;

-- ===========================================
-- PART 2: disable the audit trigger and see that no audit row is written
-- ===========================================
-- alter trigger is ddl and commits, so it comes before any change of data
prompt
prompt ===== 2. trg_enrollments_audit disabled =====
alter trigger trg_enrollments_audit disable;

select trigger_name, status
from user_triggers
where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

update enrollments set score = score where enrollment_id = 1;

-- no audit row was written for enrollment 1 (the result must be 0)
select count(*) as audit_rows_enrollment_1
from enrollment_audit
where enrollment_id = 1;

rollback;

alter trigger trg_enrollments_audit enable;

select trigger_name, status
from user_triggers
where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- proof that the trigger works again: the same update now writes one audit row
update enrollments set score = score where enrollment_id = 1;

select audit_id, enrollment_id, action
from enrollment_audit
where enrollment_id = 1;

rollback;

-- ===========================================
-- PART 3: every trigger and the package are VALID and ENABLED
-- ===========================================
prompt
prompt ===== 3. Triggers: enabled and valid =====
select t.trigger_name,
t.status as enabled_status,
o.status as valid_status
from user_triggers t
join user_objects o on o.object_name = t.trigger_name
and o.object_type = 'TRIGGER'
order by t.trigger_name;

prompt
prompt ===== 3. Package trg_support_pkg =====
select object_name, object_type, status
from user_objects
where object_name = 'TRG_SUPPORT_PKG'
order by object_type;

-- ===========================================
-- PART 4: the three phase 0 baseline queries again
-- ===========================================
prompt
prompt ===== 4(a) Grade mismatches =====
select enrollment_id, student_name, course_code, score, stored_grade, correct_grade
from (select e.enrollment_id,
s.first_name || ' ' || s.last_name as student_name,
c.course_code,
e.score,
e.grade as stored_grade,
case
when e.score >= 90 then 'A'
when e.score >= 80 then 'B'
when e.score >= 70 then 'C'
when e.score >= 60 then 'D'
else 'F'
end as correct_grade
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where e.score is not null)
where stored_grade is null
or stored_grade <> correct_grade
order by enrollment_id;

prompt
prompt ===== 4(b) Capacity check =====
select c.course_code,
c.max_students,
count(e.enrollment_id) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id
where e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students
order by c.course_code;

prompt
prompt ===== 4(c) Formatting check =====
select student_id, first_name, last_name, email
from students
where email <> lower(email)
or first_name <> initcap(first_name)
or last_name <> initcap(last_name)
order by student_id;