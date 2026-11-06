-- ============================================================
-- SCRIPT: 01_setup_and_baseline.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 0 - Setup and SQL Baseline
-- ============================================================

set serveroutput on;

-- ------------------------------------------------------------
-- Task 0.1: Log Table and Sequence (R8)
-- ------------------------------------------------------------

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

-- Create sequence for log table primary keys
create sequence registrar_log_seq
    start with 1
    increment by 1
    nocache
    nocycle;

-- Create audit log table
create table registrar_log (
    log_id     number,
    action     varchar2(30) not null,
    student_id number,
    course_id  number,
    details    varchar2(400),
    logged_by  varchar2(30) default user,
    logged_at  date default sysdate,
    constraint pk_registrar_log primary key (log_id),
    constraint chk_log_action check (
        action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')
    )
);

-- ------------------------------------------------------------
-- Task 0.2: SQL Baseline Diagnostic Queries
-- ------------------------------------------------------------

-- Baseline Query 1: Capacity overview
-- Shows course code, course name, max_students, number of Active enrollments,
-- seats left, and fill rate percentage. Ordered by fill rate descending.
select 
    c.course_code,
    c.course_name,
    c.max_students,
    count(case when e.status = 'Active' then 1 end) as active_enrollments,
    c.max_students - count(case when e.status = 'Active' then 1 end) as seats_left,
    round(
        (count(case when e.status = 'Active' then 1 end) / c.max_students) * 100, 
        1
    ) as fill_rate_pct
from 
    courses c
left join
    enrollments e on c.course_id = e.course_id
group by 
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students
order by
    fill_rate_pct DESC;


-- Baseline Query 2: GPA Discrepancy Check (Rule R7)
-- Identifies students whose stored GPA differs by more than 0.5 from their
-- rule-calculated GPA (avg score / 25, rounded to 2 decimal places).
select 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.gpa AS stored_gpa,
    round(avg(e.score) / 25, 2) AS calculated_gpa,
    round(abs(s.gpa - (avg(e.score) / 25)), 2) AS gpa_difference
from 
    students s
join 
    enrollments e on s.student_id = e.student_id
where 
    e.score is not null
group by
    s.student_id, 
    s.first_name, 
    s.last_name, 
    s.gpa
having
    abs(s.gpa - round(avg(e.score) / 25, 2)) > 0.5
order by 
    gpa_difference desc;


-- Baseline Query 3: Waiting for Grades
-- Lists students who have at least one enrollment without a score,
-- displaying student ID, full name, and total count of ungraded courses.
-- Uses a correlated subquery / EXISTS without a main join.
select 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    (
        select count(*)
        from enrollments e
        where e.student_id = s.student_id
          and e.score is null
    ) as ungraded_courses_count
from 
    students s
where 
    exists (
        select 1
        from enrollments e
        where e.student_id = s.student_id
          and e.score is null
    )
order by 
    ungraded_courses_count desc, 
    s.student_id asc;