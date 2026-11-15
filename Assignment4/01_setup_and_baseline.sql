-- 01_setup_and_baseline.sql  (Phase 0)

set serveroutput on
create sequence registrar_log_seq
start with 1
increment by 1;

create table registrar_log (
log_id number primary key,
action varchar2(30) not null,
student_id number,
course_id number,
details varchar2(400),
logged_by varchar2(30) default user,
logged_at date default sysdate,
constraint chk_registrar_action check (
action in ('enroll', 'enroll_rejected', 'score', 'score_rejected', 'gpa_update')
)
);

select c.course_code, c.course_name, c.max_students,
count(e.student_id) as active_enrollments,
(c.max_students - count(e.student_id)) as seats_left,
round((count(e.student_id) * 100.0) / nullif(c.max_students, 0), 1) as fill_rate
from courses c
left join enrollments e on c.course_id = e.course_id and upper(e.status) = 'active'
group by c.course_code, c.course_name, c.max_students
order by fill_rate desc;

select s.first_name, s.last_name,
least(4.00, round(avg(e.score) / 25, 2)) as calculated_gpa,
s.gpa
from students s
join enrollments e on e.student_id = s.student_id
group by s.first_name, s.last_name, s.gpa
having abs(s.gpa - least(4.00, round(avg(e.score) / 25, 2))) > 0.5;

select s.first_name, s.last_name,
(select count(*) from enrollments e
where e.student_id = s.student_id and e.score is null) as ungraded_courses
from students s
where exists (select 1 from enrollments e
where e.student_id = s.student_id and e.score is null);

