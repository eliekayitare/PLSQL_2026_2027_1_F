-- ============================================================================
-- SCRIPT: 01_setup_and_baseline.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Cynthia Uwase | ID: 29582
-- PHASE: 0 - Setup and SQL Baseline
-- ============================================================================

set serveroutput on;

-- ----------------------------------------------------------------------------
-- Task 0.1: Log Table and Sequence (R8)
-- ----------------------------------------------------------------------------

-- Drop existing objects if rerunning setup
begin
    execute immediate 'drop table registrar_log cascade constraints';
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

create sequence registrar_log_seq
    start with 1
    increment by 1;

create table registrar_log (
    log_id      number primary key,
    action      varchar2(30) not null
                check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')),
    student_id  number,
    course_id   number,
    details     varchar2(400),
    logged_by   varchar2(30) default user,
    logged_at   date default sysdate
);

-- ----------------------------------------------------------------------------
-- Task 0.2: SQL Baseline Queries
-- ----------------------------------------------------------------------------

-- 1. Capacity overview
select c.course_code,
       c.course_name,
       c.max_students,
       nvl(e.active_count, 0) as active_enrollments,
       c.max_students - nvl(e.active_count, 0) as seats_left,
       round(nvl(e.active_count, 0) / c.max_students * 100, 1) as fill_rate_pct
from courses c
left join (
    select course_id, count(*) as active_count
    from enrollments
    where status = 'Active'
    group by course_id
) e on c.course_id = e.course_id
order by fill_rate_pct desc;

-- 2. GPA check (stored GPA differs by more than 0.5 from rule R7 GPA)
select s.student_id,
       s.first_name,
       s.last_name,
       s.gpa as stored_gpa,
       least(4.00, round(avg(en.score) / 25, 2)) as calculated_gpa
from students s
join enrollments en on s.student_id = en.student_id
where en.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(s.gpa - least(4.00, round(avg(en.score) / 25, 2))) > 0.5;

-- 3. Waiting for grades (students with at least one enrollment without a score)
select s.student_id,
       s.first_name,
       s.last_name,
       (select count(*)
        from enrollments e
        where e.student_id = s.student_id
          and e.score is null) as ungraded_courses
from students s
where exists (
    select 1
    from enrollments e
    where e.student_id = s.student_id
      and e.score is null
);