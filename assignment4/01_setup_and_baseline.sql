create table registrar_log (
    log_id number primary key,
    action varchar2(30) not null,
    student_id number,
    course_id number,
    details varchar2(400),
    logged_by varchar2(30) default user,
    logged_at date default sysdate,
    constraint chk_registrar_action check (
        action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')
    )
);

create sequence registrar_log_seq start with 1 increment by 1;

select c.course_code, c.course_name, c.max_students,
       count(e.enrollment_id) as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(100 * count(e.enrollment_id) / nullif(c.max_students, 0), 1) as fill_rate
from courses c
left join enrollments e on c.course_id = e.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate desc;

select s.student_id, s.first_name, s.last_name,
       s.gpa as stored_gpa,
       round(least(4, avg(e.score) / 25), 2) as calculated_gpa
from students s
join enrollments e on e.student_id = s.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(s.gpa - round(least(4, avg(e.score) / 25), 2)) > 0.5;

select s.student_id, s.first_name, s.last_name,
       (select count(*) from enrollments e
        where e.student_id = s.student_id and e.score is null) as ungraded_courses
from students s
where exists (select 1 from enrollments e
              where e.student_id = s.student_id and e.score is null);
