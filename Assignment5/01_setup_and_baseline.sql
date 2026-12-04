-- =====================================================================
-- ASSIGNMENT 5 - REGISTRAR MODULE 2.0
-- Phase 0: Setup and SQL Baseline
-- Student: Nyange Arnold | ID: 23094
-- File   : 01_setup_and_baseline.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 100

column full_name format a25
column object_name format a28

-- ---------------------------------------------------------------------
-- 0.1 REGISTRAR_LOG: keep it if Assignment 4 already created it,
-- otherwise create it with EXECUTE IMMEDIATE.
-- ---------------------------------------------------------------------
declare
   v_count number;
begin
   select count(*)
     into v_count
     from user_tables
    where table_name = 'REGISTRAR_LOG';

   if v_count = 0 then
      execute immediate q'[
         create table registrar_log (
            log_id     number        not null,
            action     varchar2(30)  not null,
            student_id number,
            course_id  number,
            details    varchar2(400),
            logged_by  varchar2(30)  default user,
            logged_at  date          default sysdate,
            constraint pk_registrar_log primary key (log_id),
            constraint chk_registrar_action check (
               action in ('ENROLL','ENROLL_REJECTED','SCORE',
                          'SCORE_REJECTED','GPA_UPDATE')
            )
         )]';
      dbms_output.put_line('REGISTRAR_LOG created');
   else
      dbms_output.put_line('REGISTRAR_LOG already exists - kept');
   end if;

   select count(*)
     into v_count
     from user_sequences
    where sequence_name = 'REGISTRAR_LOG_SEQ';

   if v_count = 0 then
      execute immediate 'create sequence registrar_log_seq start with 1';
      dbms_output.put_line('REGISTRAR_LOG_SEQ created');
   else
      dbms_output.put_line('REGISTRAR_LOG_SEQ already exists - kept');
   end if;
end;
/

-- ---------------------------------------------------------------------
-- 0.2 BASELINE 1: tuition for students 1001 to 1010 (rule R10).
-- Active enrollments only, credits summed from COURSES.
-- ---------------------------------------------------------------------
prompt ===== BASELINE 1: TUITION (STUDENTS 1001-1010) =====
select s.student_id,
       s.first_name || ' ' || s.last_name as full_name,
       count(e.enrollment_id) as active_enrollments,
       nvl(sum(c.credits), 0) as total_credits,
       nvl(sum(c.credits), 0) * 150000 as tuition
from students s
left join enrollments e
       on e.student_id = s.student_id
      and e.status = 'Active'
left join courses c
       on c.course_id = e.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;

-- ---------------------------------------------------------------------
-- 0.2 BASELINE 2: grade distribution per Computer Science course.
-- Grades are recalculated from SCORE with CASE (rule R6), not read
-- from the stored GRADE column. Ungraded enrollments are counted too.
-- ---------------------------------------------------------------------
prompt ===== BASELINE 2: GRADE DISTRIBUTION (COMPUTER SCIENCE) =====
select c.course_code,
       sum(case when e.score >= 90 then 1 else 0 end) as a,
       sum(case when e.score >= 80 and e.score < 90 then 1 else 0 end) as b,
       sum(case when e.score >= 70 and e.score < 80 then 1 else 0 end) as c,
       sum(case when e.score >= 60 and e.score < 70 then 1 else 0 end) as d,
       sum(case when e.score < 60 then 1 else 0 end) as f,
       sum(case when e.score is null then 1 else 0 end) as ungraded
from courses c
left join enrollments e on e.course_id = c.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;

-- ---------------------------------------------------------------------
-- 0.2 BASELINE 3: the standalone objects that the packages will replace.
-- ---------------------------------------------------------------------
prompt ===== BASELINE 3: CURRENT FUNCTIONS AND PROCEDURES =====
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;
