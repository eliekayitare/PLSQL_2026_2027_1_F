set serveroutput on size unlimited
 
-- ===========================================
-- TASK 0.1: REGISTRAR_LOG table and sequence
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
create table registrar_log (
  log_id     number primary key,
  action     varchar2(30) not null,
  student_id number,
  course_id  number,
  details    varchar2(400),
  logged_by  varchar2(30) default user,
  logged_at  date default sysdate,
  constraint ck_registrar_log_action check
    (action in ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);
-- The check constraint only lets the five allowed action names in, so a typo in a procedure fails straight away instead of polluting the log. logged_by and logged_at use default user / sysdate so the procedures never have to pass them (R8).
 
create sequence registrar_log_seq start with 1 increment by 1;
-- The log_id values come from this sequence, used by pr_log_action in Phase 2.
 
-- ===========================================
-- TASK 0.2(a): Capacity overview (baseline)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select c.course_code, c.course_name, c.max_students,
count(e.enrollment_id) as active_enrollments,
c.max_students - count(e.enrollment_id) as seats_left,
round(count(e.enrollment_id) / c.max_students * 100, 1) as fill_rate_pct
from courses c
left join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_pct desc;
-- Put the status = 'Active' filter inside the left join's on clause instead of a where, because a where on e.status would drop the courses with no enrollments and they have to appear with 0.
 
-- ===========================================
-- TASK 0.2(b): GPA check (baseline)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select s.student_id, s.first_name || ' ' || s.last_name as full_name,
s.gpa as stored_gpa,
least(round(avg(e.score) / 25, 2), 4) as calculated_gpa
from students s
join enrollments e on e.student_id = s.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(s.gpa - least(round(avg(e.score) / 25, 2), 4)) > 0.5
order by s.student_id;
-- Calculated the GPA the way rule R7 says (average graded score / 25, 2 decimals, capped at 4.00) and used having to keep only the students whose stored GPA is more than 0.5 away from it.
 
-- ===========================================
-- TASK 0.2(c): Waiting for grades (baseline)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select s.student_id, s.first_name || ' ' || s.last_name as full_name,
(select count(*) from enrollments e2
 where e2.student_id = s.student_id and e2.score is null) as ungraded_courses
from students s
where exists (select 1 from enrollments e
              where e.student_id = s.student_id and e.score is null)
order by s.student_id;
-- Used exists to find the students with at least one ungraded enrollment (no join, as asked) and a correlated subquery to count how many they have.