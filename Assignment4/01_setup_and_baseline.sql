set serveroutput on

-- ===========================================
-- phase 0: setup and sql baseline
-- author : [Laure Inema] | id: [28954]
-- ===========================================

-- 0.1 the log table
create table registrar_log (
  log_id     number primary key,
  action     varchar2(30) not null,
  student_id number,
  course_id  number,
  details    varchar2(400),
  logged_by  varchar2(30) default user,
  logged_at  date default sysdate,
  constraint ck_log_action check (action in
    ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);

create sequence registrar_log_seq start with 1;

-- 0.2a capacity overview
select c.course_code, c.course_name, c.max_students,
       count(e.enrollment_id)                  as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(count(e.enrollment_id) / nullif(c.max_students, 0) * 100, 1) as fill_rate_pct
from   courses c
left join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group  by c.course_id, c.course_code, c.course_name, c.max_students
order  by fill_rate_pct desc;

-- 0.2b gpa check: stored gpa differs by more than 0.5 from the r7 gpa
select s.student_id, s.first_name || ' ' || s.last_name as student_name,
       s.gpa as stored_gpa, x.calc_gpa
from   students s
join  (select student_id, least(4, round(avg(score) / 25, 2)) as calc_gpa
       from   enrollments
       where  score is not null
       group  by student_id) x on x.student_id = s.student_id
where  abs(s.gpa - x.calc_gpa) > 0.5
order  by s.student_id;

-- 0.2c waiting for grades (exists, not a join)
select s.student_id, s.first_name, s.last_name,
       (select count(*) from enrollments e
        where e.student_id = s.student_id and e.score is null) as ungraded_courses
from   students s
where  exists (select 1 from enrollments e
               where e.student_id = s.student_id and e.score is null)
order  by ungraded_courses desc, s.student_id;

select sequence_name, last_number from user_sequences where sequence_name = 'ENROLLMENT_SEQ';