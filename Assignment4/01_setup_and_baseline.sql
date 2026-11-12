
-- =====================================================
-- ASSIGNMENT 4: AUCA REGISTRAR MODULE
-- PHASE 0: SETUP AND SQL BASELINE
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- =====================================================

-- 0.1 CREATE REGISTRAR_LOG TABLE

create table registrar_log (
log_id number primary key,
action varchar2(30) not null,
student_id number,
course_id number,
details varchar2(400),
logged_by varchar2(30) default user,
logged_at date default sysdate,
constraint registrar_log_action_ck
check (
action in (
'ENROLL',
'ENROLL_REJECTED',
'SCORE',
'SCORE_REJECTED',
'GPA_UPDATE'
)
    )
);

-- CREATE SEQUENCE

create sequence registrar_log_seq
start with 1
increment by 1
nocache
nocycle;


-- =====================================================
-- 0.2 (A) CAPACITY OVERVIEW
-- =====================================================

select c.course_code, c.course_name, c.max_students,
count(e.enrollment_id) as active_enrollments,
c.max_students - count(e.enrollment_id) as seats_left,
round( count(e.enrollment_id) / nullif(c.max_students, 0) * 100, 1) as fill_rate_percent
from courses c
left join enrollments e
on c.course_id = e.course_id
and e.status = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_percent desc nulls last;


-- =====================================================
-- 0.2 (B) GPA CHECK
-- =====================================================

with calculated_gpas as (
select student_id, round(least(avg(score) / 25, 4), 2) as calculated_gpa
from enrollments
where score is not null
group by student_id
)
select s.student_id, s.first_name, s.last_name, s.gpa as stored_gpa, g.calculated_gpa,
round(abs(s.gpa - g.calculated_gpa), 2) as difference
from students s
join calculated_gpas g
on s.student_id = g.student_id
where s.gpa is not null
and abs(s.gpa - g.calculated_gpa) > 0.5
order by difference desc;


-- =====================================================
-- 0.2 (C) STUDENTS WAITING FOR GRADES
-- =====================================================

select s.student_id, s.first_name, s.last_name,
(
select count(*)
from enrollments e
where e.student_id = s.student_id
and e.score is null
) as ungraded_courses
from students s
where exists (
select 1
from enrollments e
where e.student_id = s.student_id
and e.score is null
)
order by ungraded_courses desc;

