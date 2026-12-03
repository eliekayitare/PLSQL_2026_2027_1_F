
-- ===============================================
-- Phase 1: Setup and SQL Baseline
-- Audit Table 
-- ===============================================

-- create the audit table
create table enrollment_audit (
    audit_id number primary key,
    enrollment_id number,
    student_id number,
    course_id number,
    action char(1),
    old_status varchar2(20),
    new_status varchar2(20),
    old_score number,
    new_score number,
    old_grade varchar2(2),
    new_grade varchar2(2),
    changed_by varchar2(30) default user,
    changed_at timestamp default systimestamp,

    constraint chk_audit_action
    check (action in ('i', 'u', 'd'))
);

-- create a sequence to generate audit ids
create sequence enrollment_audit_seq
start with 1
increment by 1;

-- ================================================
-- Query 1: Find incorrect grades
-- ================================================

select e.enrollment_id,
       s.first_name || ' ' || s.last_name as student_name,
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
join students s on e.student_id = s.student_id
join courses c on e.course_id = c.course_id
where e.score is not null
  and e.grade <> case
           when e.score >= 90 then 'A'
           when e.score >= 80 then 'B'
           when e.score >= 70 then 'C'
           when e.score >= 60 then 'D'
           else 'F'
       end;
       
-- ===============================================
-- Query 2: Check course capacity  
-- ===============================================

select
    c.course_id,
    c.course_code,
    c.max_students,
    count(e.enrollment_id) as active_enrollments

from courses c
join enrollments e
    on c.course_id = e.course_id

where e.status = 'active'

group by
    c.course_id,
    c.course_code,
    c.max_students

having count(e.enrollment_id) > c.max_students;

-- ===============================================
-- Query 3: Check student formatting
-- ===============================================
select
    student_id,
    first_name,
    last_name,
    email
from students

where email <> lower(email)
   or first_name <> initcap(trim(first_name))
   or last_name <> initcap(trim(last_name));

