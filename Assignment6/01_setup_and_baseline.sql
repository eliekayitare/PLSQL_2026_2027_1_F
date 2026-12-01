set serveroutput on;

declare
    v_count number;
begin
    select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';
    if v_count = 0 then
        execute immediate q'[
            create table enrollment_audit (
                audit_id number primary key,
                enrollment_id number,
                student_id number,
                course_id number,
                action char(1) check (action in ('I','U','D')),
                old_status varchar2(20),
                new_status varchar2(20),
                old_score number,
                new_score number,
                old_grade varchar2(2),
                new_grade varchar2(2),
                changed_by varchar2(30) default user,
                changed_at timestamp default systimestamp
            )
        ]';
        dbms_output.put_line('enrollment_audit created');
    else
        dbms_output.put_line('enrollment_audit already exists');
    end if;
    select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
    if v_count = 0 then
        execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1';
        dbms_output.put_line('enrollment_audit_seq created');
    else
        dbms_output.put_line('enrollment_audit_seq already exists');
    end if;
end;
/

-- baseline 1: score and stored grade do not agree
select e.enrollment_id, s.first_name || ' ' || s.last_name as student_name,
       c.course_code, e.score, e.grade as stored_grade,
       case when e.score >= 90 then 'A'
            when e.score >= 80 then 'B'
            when e.score >= 70 then 'C'
            when e.score >= 60 then 'D' else 'F' end as correct_grade
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where e.score is not null
and (e.grade is null or e.grade <>
       case when e.score >= 90 then 'A'
            when e.score >= 80 then 'B'
            when e.score >= 70 then 'C'
            when e.score >= 60 then 'D' else 'F' end)
order by e.enrollment_id;

-- baseline 2: over-full courses (zero rows is acceptable)
select c.course_id, c.course_code, c.max_students,
       count(e.enrollment_id) as active_enrollments
from courses c
left join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students;

-- baseline 3: formatting problems
select student_id, first_name, last_name, email
from students
where email <> lower(email)
   or first_name <> initcap(trim(first_name))
   or last_name <> initcap(trim(last_name))
   or first_name <> trim(first_name)
   or last_name <> trim(last_name);
