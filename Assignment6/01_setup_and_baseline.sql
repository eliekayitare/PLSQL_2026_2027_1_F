

set serveroutput on

create table enrollment_audit(audit_id number primary key, enrollment_id number, student_id number, course_id number,
    action char(1) check (action in ('I', 'U', 'D')),old_status varchar2(20), new_status varchar2(20), 
    old_score number(5,2), new_score number(5,2), old_grade varchar2(2), new_grade varchar2(2), changed_by varchar2(30) default user, changed_at timestamp default systimestamp);

create sequence enrollment_audit_seq start with 1 increment by 1;


select e.enrollment_id, s.first_name || ' ' || s.last_name as student_name, c.course_code, e.score, e.grade as stored_grade,
    case 
        when e.score>= 90 then 'A'
        when e.score>= 80 then 'B'
        when e.score>= 70 then 'C'
        when e.score>= 60 then 'D'
        else 'F'
    end as correct_grade
from enrollments e 
join students s on s.student_id = e.student_id 
join courses c on c.course_id = e.course_id where e.score is not null 
    and e.grade <> case 
                    when e.score >= 90 then 'A'
                    when e.score >= 80 then 'B'
                    when e.score >= 70 then 'C'
                    when e.score >= 60 then 'D'
                    else 'F'
                    end 
    order by e.enrollment_id;


select c.course_code, c.max_students, count(*) as active_enroll from courses c 
    join enrollments e on e.course_id = c.course_id and e.status = 'Active' group by c.course_code, c.max_students
    having count(*) > c.max_students order by c.course_code;



select student_id, first_name, last_name, email from students where email <> lower(email) or first_name <> initcap(first_name)
                or last_name <> initcap(last_name) order by student_id;