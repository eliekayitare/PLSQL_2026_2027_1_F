-- Run after 06_go_live_test.sql is finished.
-- DDL such as ALTER TRIGGER commits earlier uncommitted work.

select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
where trigger_name in (
    'TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE'
)
order by trigger_name;

alter trigger trg_enrollments_audit disable;

select count(*) as audit_rows_before from enrollment_audit;
update enrollments set score = score where enrollment_id = 1;
select count(*) as audit_rows_while_disabled from enrollment_audit;
rollback;

alter trigger trg_enrollments_audit enable;

select object_name, object_type, status
from user_objects
where object_name = 'TRG_SUPPORT_PKG'
   or object_name in (
    'TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE'
)
order by object_name, object_type;

select trigger_name, status from user_triggers
where trigger_name in (
    'TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE'
)
order by trigger_name;

-- repeat Phase 0 baseline 1
select e.enrollment_id, s.first_name || ' ' || s.last_name as student_name,
       c.course_code, e.score, e.grade as stored_grade,
       case when e.score >= 90 then 'A' when e.score >= 80 then 'B'
            when e.score >= 70 then 'C' when e.score >= 60 then 'D' else 'F' end as correct_grade
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where e.score is not null and (e.grade is null or e.grade <>
       case when e.score >= 90 then 'A' when e.score >= 80 then 'B'
            when e.score >= 70 then 'C' when e.score >= 60 then 'D' else 'F' end)
order by e.enrollment_id;

-- repeat Phase 0 baseline 2
select c.course_id, c.course_code, c.max_students,
       count(e.enrollment_id) as active_enrollments
from courses c
left join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students;

-- repeat Phase 0 baseline 3
select student_id, first_name, last_name, email
from students
where email <> lower(email)
   or first_name <> initcap(trim(first_name))
   or last_name <> initcap(trim(last_name))
   or first_name <> trim(first_name)
   or last_name <> trim(last_name);
