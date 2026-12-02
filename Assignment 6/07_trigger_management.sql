-- INSY 8311 Database Development with PL/SQL
-- Assignment 6 (Project): Guarding the Registrar Data - Triggers
-- Phase 5.2: trigger management (for the database administrator)
-- Lorie Altessa UGANJE - 28820
--
-- alter trigger is ddl: it commits the open transaction first. that is why
-- this script is separate from the go-live test.

set serveroutput on

----------- 1. all the triggers ---------------------------
select trigger_name, table_name, trigger_type, triggering_event, status
from   user_triggers
where  trigger_name like 'TRG\_%' escape '\'
order by table_name, trigger_name;

----------- 2. switch the audit trigger off and prove it ---------------------------
alter trigger trg_enrollments_audit disable;

variable g_start_audit_id number
begin
    select nvl(max(audit_id), 0) into :g_start_audit_id from enrollment_audit;
end;
/

update enrollments set score = score where enrollment_id = 1;

-- expected 0: the trigger is disabled, so no audit row was written
select count(*) as audit_rows_written
from   enrollment_audit
where  audit_id > :g_start_audit_id;

rollback;

alter trigger trg_enrollments_audit enable;

----------- 3. everything valid and enabled ---------------------------
select o.object_name,
       o.object_type,
       o.status          as compile_status,
       t.status          as trigger_status
from   user_objects o
left join user_triggers t on t.trigger_name = o.object_name
where (o.object_type = 'TRIGGER' and o.object_name like 'TRG\_%' escape '\')
   or  o.object_name = 'TRG_SUPPORT_PKG'
order by o.object_type, o.object_name;

----------- 4. the three phase 0 baseline queries again ---------------------------
-- baseline 1: grade mismatches
select e.enrollment_id,
       s.first_name || ' ' || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade                            as stored_grade,
       case
           when e.score >= 90 then 'A'
           when e.score >= 80 then 'B'
           when e.score >= 70 then 'C'
           when e.score >= 60 then 'D'
           else 'F'
       end                                as correct_grade
from   enrollments e
join   students s on s.student_id = e.student_id
join   courses  c on c.course_id  = e.course_id
where  e.score is not null
and    nvl(e.grade, '-') <> case
                                when e.score >= 90 then 'A'
                                when e.score >= 80 then 'B'
                                when e.score >= 70 then 'C'
                                when e.score >= 60 then 'D'
                                else 'F'
                            end
order by e.enrollment_id;

-- baseline 2: capacity check
select c.course_id,
       c.course_code,
       c.max_students,
       count(*) as active_enrollments
from   courses c
join   enrollments e on e.course_id = c.course_id
where  e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order by c.course_code;

-- baseline 3: formatting check
select student_id, first_name, last_name, email
from   students
where  email      <> lower(email)
or     first_name <> initcap(trim(first_name))
or     last_name  <> initcap(trim(last_name))
order by student_id;
