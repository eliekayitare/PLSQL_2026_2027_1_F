-- trigger management script for the database administrator (phase 5.2).
-- it is run after the go-live test. alter trigger is a ddl statement: it ends
-- the current transaction with a commit, so no uncommitted work may be
-- pending when it runs (see readme question 2).

set serveroutput on size unlimited
set linesize 200
set pagesize 100
column trigger_name format a32
column table_name format a14
column trigger_type format a18
column triggering_event format a32
column object_name format a28

-- 1. all triggers with their table, type, triggering event and status
select trigger_name, table_name, trigger_type, triggering_event, status
from   user_triggers
where  lower(trigger_name) like 'trg\_%' escape '\'
order  by table_name, trigger_name;

-- 2. disable the audit trigger and show that an update writes no audit row
alter trigger trg_enrollments_audit disable;

variable b_aud number
begin
  select count(*) into :b_aud from enrollment_audit;
end;
/

update enrollments set score = score where enrollment_id = 1;

select :b_aud                                           as audit_rows_before,
       count(*)                                         as audit_rows_after,
       case when count(*) = :b_aud
            then 'no audit row was written'
            else 'an audit row was written' end         as result
from   enrollment_audit;

rollback;

alter trigger trg_enrollments_audit enable;

-- 3. every trigger and the package are valid and enabled
select o.object_name, o.object_type, o.status as object_status, t.status as trigger_status
from   user_objects o
       left join user_triggers t on t.trigger_name = o.object_name
where  (o.object_type = 'TRIGGER' and lower(o.object_name) like 'trg\_%' escape '\')
or     (lower(o.object_name) = 'trg_support_pkg'
        and o.object_type in ('PACKAGE', 'PACKAGE BODY'))
order  by o.object_type, o.object_name;

-- 4. the three baseline queries of phase 0, run again. the grade mismatches
--    and the formatting problems should now be fewer (or none) because the
--    triggers have been cleaning the rows that were updated.

-- query 1: grade mismatches
column student_name format a25
select e.enrollment_id,
       s.first_name || ' ' || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade                            as stored_grade,
       case when e.score >= 90 then 'A'
            when e.score >= 80 then 'B'
            when e.score >= 70 then 'C'
            when e.score >= 60 then 'D'
            else 'F' end                  as correct_grade
from   enrollments e
       join students s on s.student_id = e.student_id
       join courses c  on c.course_id  = e.course_id
where  e.score is not null
and    nvl(e.grade, '-') <> case when e.score >= 90 then 'A'
                                 when e.score >= 80 then 'B'
                                 when e.score >= 70 then 'C'
                                 when e.score >= 60 then 'D'
                                 else 'F' end
order  by e.enrollment_id;

-- query 2: capacity check
select c.course_code,
       c.max_students,
       count(*) as active_enrollments
from   courses c
       join enrollments e on e.course_id = c.course_id
where  e.status = 'Active'
group  by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order  by c.course_code;

-- query 3: formatting check
select student_id, first_name, last_name, email
from   students
where  email <> lower(email)
or     first_name <> initcap(first_name)
or     last_name  <> initcap(last_name)
order  by student_id;
