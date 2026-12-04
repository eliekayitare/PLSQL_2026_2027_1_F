-- =====================================================================
-- ASSIGNMENT 6 - DATABASE TRIGGERS
-- Phase 0: setup and SQL baseline
-- Student: Nyange Arnold | ID: 23094
-- File   : 01_setup_and_baseline.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 120

column full_name      format a25
column course_code    format a10
column stored_grade   format a13
column correct_grade  format a13
column email          format a30
column issue          format a45

-- ---------------------------------------------------------------------
-- 0.1 ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ.
-- The table is kept if it already exists, so this script is safe to
-- rerun. The sequence is kept for the same reason.
-- ---------------------------------------------------------------------
declare
   v_count number;
begin
   select count(*)
     into v_count
     from user_tables
    where table_name = 'ENROLLMENT_AUDIT';

   if v_count = 0 then
      execute immediate q'[
         create table enrollment_audit (
            audit_id      number        not null,
            enrollment_id number        not null,
            student_id    number,
            course_id     number,
            action        char(1)       not null,
            old_status    varchar2(20),
            new_status    varchar2(20),
            old_score     number(5,2),
            new_score     number(5,2),
            old_grade     varchar2(2),
            new_grade     varchar2(2),
            changed_by    varchar2(30)  default user,
            changed_at    timestamp     default systimestamp,
            constraint pk_enrollment_audit primary key (audit_id),
            constraint chk_enrollment_audit_action
               check (action in ('I', 'U', 'D'))
         )]';
      dbms_output.put_line('ENROLLMENT_AUDIT created');
   else
      dbms_output.put_line('ENROLLMENT_AUDIT already exists - kept');
   end if;

   select count(*)
     into v_count
     from user_sequences
    where sequence_name = 'ENROLLMENT_AUDIT_SEQ';

   if v_count = 0 then
      execute immediate 'create sequence enrollment_audit_seq start with 1';
      dbms_output.put_line('ENROLLMENT_AUDIT_SEQ created');
   else
      dbms_output.put_line('ENROLLMENT_AUDIT_SEQ already exists - kept');
   end if;
end;
/

-- ---------------------------------------------------------------------
-- 0.2 BASELINE 1: enrollments whose stored grade does not match the
-- grade calculated from score (rule R5). A correct row returns no row
-- from this query.
-- ---------------------------------------------------------------------
prompt ===== BASELINE 1: GRADE MISMATCHES =====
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

-- ---------------------------------------------------------------------
-- 0.3 BASELINE 2: courses whose active enrollment count is already
-- above max_students (rule R4). A correct course returns no row.
-- ---------------------------------------------------------------------
prompt ===== BASELINE 2: CAPACITY VIOLATIONS =====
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

-- ---------------------------------------------------------------------
-- 0.4 BASELINE 3: students whose names or emails are not stored in
-- the required format (rule R1). A correct row returns no row.
-- ---------------------------------------------------------------------
prompt ===== BASELINE 3: NAME AND EMAIL FORMAT VIOLATIONS =====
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
