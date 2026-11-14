-- =====================================================================
-- Assignment 4 - Phase 0: Setup and SQL baseline
-- Author :isingizwe hugue christopher   ID:28541
-- =====================================================================
set serveroutput on

-- ---------- 0.1 The log table ----------
create table registrar_log (
  log_id      number          constraint pk_registrar_log primary key,
  action      varchar2(30)    not null,
  student_id  number,
  course_id   number,
  details     varchar2(400),
  logged_by   varchar2(30)    default user,
  logged_at   date            default sysdate,
  constraint chk_registrar_log_action
    check (action in ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);


create sequence registrar_log_seq start with 1 increment by 1;

desc registrar_log

-- ---------- 0.2 (a) Capacity overview ----------
select c.course_code,
       c.course_name,
       c.max_students,
       count(e.enrollment_id) as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(count(e.enrollment_id) * 100
             / nullif(c.max_students, 0), 1) as fill_rate_pct
from   courses c
left join enrollments e
       on  e.course_id = c.course_id
       and e.status    = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_pct desc nulls last, c.course_code;





-- ---------- 0.2 (b) GPA check ----------
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       s.gpa as stored_gpa,
       least(round(avg(e.score) / 25, 2), 4) as r7_gpa
from   students s
join   enrollments e on e.student_id = s.student_id
where  e.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(nvl(s.gpa, 0) - least(round(avg(e.score) / 25, 2), 4)) > 0.5
order by s.student_id;





-- ---------- 0.2 (c) Waiting for grades ----------
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       (select count(*)
        from   enrollments e2
        where  e2.student_id = s.student_id
        and    e2.score is null)            as ungraded_courses
from   students s
where  exists (select 1
               from   enrollments e
               where  e.student_id = s.student_id
               and    e.score is null)
order by ungraded_courses desc, s.student_id;

