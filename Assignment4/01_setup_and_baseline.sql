-- =====================================================================
-- ASSIGNMENT 4 - REGISTRAR MODULE
-- Phase 0: Setup and SQL Baseline
-- Student: Nyange Arnold | ID: 23094
-- File   : 01_setup_and_baseline.sql
-- =====================================================================

set serveroutput on
set define off

-- Safe re-run: remove the objects from an earlier run if they exist, so
-- this script can be run again without an ORA-00955 error.
begin
   execute immediate 'drop table registrar_log';
exception
   when others then null;
end;
/

begin
   execute immediate 'drop sequence registrar_log_seq';
exception
   when others then null;
end;
/

-- ===========================================
-- TABLE: REGISTRAR_LOG
-- Purpose : audit table for every enrollment, rejected enrollment,
--           score change and GPA change made by the module
-- Rules   : R8
-- ===========================================
create table registrar_log (
   log_id      number        not null,
   action      varchar2(30)  not null,
   student_id  number,
   course_id   number,
   details     varchar2(400),
   logged_by   varchar2(30)  default user,
   logged_at   date          default sysdate,
   constraint pk_registrar_log primary key (log_id),
   constraint chk_registrar_action check (
      action in ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')
   )
);

-- Sequence used to fill REGISTRAR_LOG.log_id
create sequence registrar_log_seq start with 1;

-- ===========================================
-- BASELINE QUERY 1: Capacity overview
-- For every course: code, name, max_students, number of Active
-- enrollments, seats left and fill rate (1 decimal).
-- Courses with no enrollments still appear (outer join).
-- ===========================================
prompt ===== BASELINE 1: CAPACITY OVERVIEW =====
select c.course_code,
       c.course_name,
       c.max_students,
       count(e.enrollment_id) as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(count(e.enrollment_id) / c.max_students * 100, 1) as fill_pct
from courses c
left join enrollments e
       on e.course_id = c.course_id
      and e.status = 'Active'
group by c.course_code, c.course_name, c.max_students
order by fill_pct desc, c.course_code;

-- ===========================================
-- BASELINE QUERY 2: GPA check
-- Students whose stored GPA differs by more than 0.5 from the GPA
-- that rule R7 would give them, both values side by side.
-- ===========================================
prompt ===== BASELINE 2: GPA CHECK (STORED VS R7) =====
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       s.gpa as stored_gpa,
       round(least(avg(e.score) / 25, 4), 2) as r7_gpa
from students s
join enrollments e on e.student_id = s.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(s.gpa - round(least(avg(e.score) / 25, 4), 2)) > 0.5
order by s.student_id;

-- ===========================================
-- BASELINE QUERY 3: Waiting for grades
-- Students with at least one enrollment without a score, with the
-- number of ungraded courses. Uses EXISTS and a subquery (no join).
-- ===========================================
prompt ===== BASELINE 3: WAITING FOR GRADES =====
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       (select count(*)
          from enrollments e
         where e.student_id = s.student_id
           and e.score is null) as ungraded_courses
from students s
where exists (select 1
                from enrollments e
               where e.student_id = s.student_id
                 and e.score is null)
order by ungraded_courses desc, s.student_id;
