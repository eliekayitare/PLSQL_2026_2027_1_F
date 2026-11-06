-- ============================================================================
-- SCRIPT: 01_setup_and_baseline.sql
-- PHASE : Phase 0 - Setup and SQL Baseline
-- ============================================================================

DROP sequence registrar_log_seq;
DROP TABLE registrar_log cascade constraints;

create sequence registrar_log_seq
    start with 1
    increment by 1;

create table registrar_log(
    log_id number primary key,
    action varchar2(50) not null,
    student_id number,
    course_id number,
    details varchar2(400),
    logged_by varchar2(30) default user,
    logged_at date default sysdate,
    check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

-- 0.2 SQL baseline queries

-- Query 1: Capacity overview
-- Uses a simple LEFT JOIN and GROUP BY to show enrollments and available seats

select
    c.course_code,
    c.course_name,
    c.max_students,
    count(e.enrollment_id) as active_enrollments, 
    c.max_students - count(e.enrollment_id) as seats_left,round((count(e.enrollment_id)/c.max_students)*100,1) as fill_rate_percent
from courses c
left join ENROLLMENTS e
    on e.COURSE_ID = c.COURSE_ID
where e.STATUS = 'Active'
group by c.COURSE_CODE, c.COURSE_NAME, c.MAX_STUDENTS
order by fill_rate_percent desc;

-- Query 2: GPA check
-- Checks students whose stored GPA differs from calculated Rule R7 GPA by more than 0.5

select 
    s.student_id,
    s.first_name || ' ' || s.last_name as student_name,
    s.gpa as stored_gpa,
    round(avg(e.score)/25,2) as calculated_gpa,
    abs(s.gpa - round(avg(e.score)/25,2)) as difference
from students s
join ENROLLMENTS e on s.student_id = e.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(s.gpa - round(avg(e.score)/25,2)) > 0.5;


-- Query 3: Waiting for grades
-- Uses simple EXISTS and a subquery to find students with ungraded enrollments

select
    s.student_id,
    first_name || ' ' || last_name as student_name,
    (select count(*)
        from ENROLLMENTS e
        where e.student_id = s.student_id
        and e.score is null
    ) as ungraded_courses
from students s
where exists (
    select 1 from enrollments e
    where e.student_id = s.student_id
    and e.score is null
)
order by s.student_id;
