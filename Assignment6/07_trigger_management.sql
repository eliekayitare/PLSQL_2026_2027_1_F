-- =====================================================================
-- 07_trigger_management.sql  --  PHASE 5.2: trigger management (DBA)
-- Run order: after 06 (the Go-Live test), never inside it: ALTER
--            TRIGGER is DDL and commits the open transaction.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;
set linesize 200
set pagesize 100
column trigger_name     format a30
column table_name       format a12
column trigger_type     format a16
column triggering_event format a28
column object_name      format a30
column object_type      format a14
column student_name     format a20
column course_code      format a11
column stored_grade     format a12
column correct_grade    format a13
column first_name       format a12
column last_name        format a12
column email            format a28
column query            format a22

-- ===========================================
-- STEP 1: all my triggers with table, type, event and status
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
where trigger_name like 'TRG\_%' escape '\'
order by table_name, trigger_name;

-- ===========================================
-- STEP 2: switch the audit trigger off, prove that no audit row is
-- written, roll back and switch it on again
-- ===========================================
variable v_audit_max number
begin
    select nvl(max(audit_id), 0) into :v_audit_max from enrollment_audit;
end;
/

alter trigger trg_enrollments_audit disable;

select trigger_name, status
from user_triggers
where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

update enrollments set score = score where enrollment_id = 1;

select count(*) as audit_rows_written      -- must be 0: the trigger was disabled
from enrollment_audit
where audit_id > :v_audit_max;

rollback;

alter trigger trg_enrollments_audit enable;

-- ===========================================
-- STEP 3: every trigger and the package are VALID and ENABLED
-- ===========================================
select o.object_name, o.object_type, o.status,
       nvl(t.status, '-') as enabled
from user_objects o
left join user_triggers t on t.trigger_name = o.object_name
where o.object_name like 'TRG\_%' escape '\'
order by o.object_type, o.object_name;

-- ===========================================
-- STEP 4: the three Phase 0 baseline queries again
-- (the Go-Live test was rolled back, so the stored data is unchanged:
--  the triggers fix a row only when it is inserted or updated)
-- ===========================================

-- 4a. Grade mismatches (R5)
select e.enrollment_id,
       s.first_name || ' ' || s.last_name  as student_name,
       c.course_code,
       e.score,
       e.grade                             as stored_grade,
       case
           when e.score >= 90 then 'A'
           when e.score >= 80 then 'B'
           when e.score >= 70 then 'C'
           when e.score >= 60 then 'D'
           else 'F'
       end                                 as correct_grade
from enrollments e
join students s on s.student_id = e.student_id
join courses  c on c.course_id  = e.course_id
where e.score is not null
  and nvl(e.grade, '-') <> case
                               when e.score >= 90 then 'A'
                               when e.score >= 80 then 'B'
                               when e.score >= 70 then 'C'
                               when e.score >= 60 then 'D'
                               else 'F'
                           end
order by e.enrollment_id;

-- 4b. Capacity check (R4)
select c.course_code,
       c.max_students,
       count(*) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id
where e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order by c.course_code;

-- 4c. Formatting check (R1)
select student_id, first_name, last_name, email
from students
where email      <> lower(email)
   or first_name <> initcap(first_name)
   or last_name  <> initcap(last_name)
order by student_id;

-- 4d. Number of rows returned by each query (compare with Phase 0)
select 'Grade mismatches' as query, count(*) as rows_returned
from enrollments
where score is not null
  and nvl(grade, '-') <> case
                             when score >= 90 then 'A'
                             when score >= 80 then 'B'
                             when score >= 70 then 'C'
                             when score >= 60 then 'D'
                             else 'F'
                         end
union all
select 'Courses over capacity', count(*)
from (select c.course_id
      from courses c
      join enrollments e on e.course_id = c.course_id
      where e.status = 'Active'
      group by c.course_id, c.max_students
      having count(*) > c.max_students)
union all
select 'Formatting problems', count(*)
from students
where email      <> lower(email)
   or first_name <> initcap(first_name)
   or last_name  <> initcap(last_name);

clear columns
