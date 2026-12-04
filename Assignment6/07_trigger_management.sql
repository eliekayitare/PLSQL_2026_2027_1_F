-- =====================================================================
-- ASSIGNMENT 6 - DATABASE TRIGGERS
-- Phase 5.2: trigger management and final baseline
-- Student: Nyange Arnold | ID: 23094
-- File   : 07_trigger_management.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 120
set feedback on

column full_name      format a25
column course_code    format a10
column stored_grade   format a13
column correct_grade  format a13
column email          format a30
column issue          format a45

-- ====================================================================
-- Part A: list every trigger in this assignment
-- ====================================================================
prompt ===== PART A: TRIGGERS IN USER_TRIGGERS =====
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
where trigger_name in (
   'TRG_STUDENTS_VALIDATE',
   'TRG_ENROLLMENTS_BEFORE_INSERT',
   'TRG_ENROLLMENTS_SCORE',
   'TRG_COURSES_PROTECT',
   'TRG_ENROLLMENTS_AUDIT',
   'TRG_STUDENTS_STATUS_CASCADE',
   'TRG_ENROLLMENTS_CAPACITY',
   'TRG_ENROLLMENTS_MAINTENANCE'
)
order by trigger_name;

-- ====================================================================
-- Part B: disable the audit trigger, prove that it is off, rollback,
-- then enable it again. ALTER TRIGGER is DDL, so it commits; that is
-- why this work is kept out of the Go-Live test script.
-- ====================================================================
prompt ===== PART B: DISABLE THE AUDIT TRIGGER =====
select count(*) as audit_rows_before
from enrollment_audit;

alter trigger trg_enrollments_audit disable;

select trigger_name, status
from user_triggers
where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

prompt ===== PART B: UPDATE WITH THE AUDIT TRIGGER DISABLED =====
update enrollments
   set score = score
 where enrollment_id = 1;

select count(*) as audit_rows_after_update
from enrollment_audit;

rollback;

prompt ===== PART B: ENABLE THE AUDIT TRIGGER AGAIN =====
alter trigger trg_enrollments_audit enable;

select trigger_name, status
from user_triggers
where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- ====================================================================
-- Part C: every trigger and the supporting package must be VALID and
-- ENABLED after the management test.
-- ====================================================================
prompt ===== PART C: PACKAGE STATUS =====
select object_name, object_type, status
from user_objects
where object_name in ('TRG_SUPPORT_PKG', 'REPORT_PKG')
order by object_name, object_type;

prompt ===== PART C: TRIGGER STATUS =====
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
where trigger_name in (
   'TRG_STUDENTS_VALIDATE',
   'TRG_ENROLLMENTS_BEFORE_INSERT',
   'TRG_ENROLLMENTS_SCORE',
   'TRG_COURSES_PROTECT',
   'TRG_ENROLLMENTS_AUDIT',
   'TRG_STUDENTS_STATUS_CASCADE',
   'TRG_ENROLLMENTS_CAPACITY',
   'TRG_ENROLLMENTS_MAINTENANCE'
)
order by trigger_name;

-- ====================================================================
-- Part D: the three Phase 0 baseline queries again.
-- The grade mismatches are back because 06 rolled back its transaction;
-- during G1 the same query returned 0 rows.
-- ====================================================================
prompt ===== BASELINE 1 AGAIN: GRADE MISMATCHES =====
select e.enrollment_id,
       s.first_name || ' ' || s.last_name as full_name,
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
where e.score is not null
  and e.grade <> case
                    when e.score >= 90 then 'A'
                    when e.score >= 80 then 'B'
                    when e.score >= 70 then 'C'
                    when e.score >= 60 then 'D'
                    else 'F'
                 end
order by e.enrollment_id;

prompt ===== BASELINE 2 AGAIN: CAPACITY VIOLATIONS =====
select c.course_id,
       c.course_code,
       c.max_students,
       count(e.enrollment_id) as active_count
from courses c
join enrollments e
  on e.course_id = c.course_id
 and e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students
order by c.course_code;

prompt ===== BASELINE 3 AGAIN: NAME AND EMAIL FORMAT VIOLATIONS =====
select s.student_id,
       s.first_name,
       s.last_name,
       s.email,
       case
          when s.first_name <> initcap(trim(s.first_name))
            or s.last_name <> initcap(trim(s.last_name))
          then 'Name is not trimmed/proper case'
          when s.email <> lower(s.email) then 'Email is not lower case'
          when instr(s.email, '@') = 0 then 'Email has no @'
          when instr(s.email, '.', instr(s.email, '@') + 1) = 0
          then 'Email has no dot after @'
       end as issue
from students s
where s.first_name <> initcap(trim(s.first_name))
   or s.last_name <> initcap(trim(s.last_name))
   or s.email <> lower(s.email)
   or instr(s.email, '@') = 0
   or instr(s.email, '.', instr(s.email, '@') + 1) = 0
order by s.student_id;
