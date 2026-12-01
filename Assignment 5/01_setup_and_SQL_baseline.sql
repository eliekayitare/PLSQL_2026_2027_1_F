
-- =====================================================================
--0.1 : the log table 
-- =====================================================================
set serveroutput on;

declare
    v_count number;
begin
    select count(*)
    into v_count
    from user_tables
    where table_name = 'REGISTRAR_LOG';

    if v_count = 0 then
        execute immediate '
            create table registrar_log (
                log_id number primary key,
                action varchar2(30) not null,
                student_id number,
                course_id number,
                details varchar2(400),
                logged_by varchar2(30) default user,
                logged_at date default sysdate
            )';

        dbms_output.put_line('registrar_log table created.');
    else
        dbms_output.put_line('registrar_log table already exists.');
    end if;
end;
/

-- =====================================================================
-- 0.2 SQL baseline queries

-- Query 1:Tuition baseline
-- =====================================================================

select
    s.student_id,
    s.first_name || ' ' || s.last_name as student_name,
    count(e.enrollment_id) as active_enrollments,
    nvl(sum(c.credits), 0) as total_credits,
    nvl(sum(c.credits), 0) * 150000 as tuition
from students s
left join enrollments e
    on s.student_id = e.student_id
    and e.status = 'Active'
left join courses c
    on e.course_id = c.course_id
where s.student_id between 1001 and 1010
group by
    s.student_id,
    s.first_name,
    s.last_name
order by s.student_id;

-- =====================================================================
-- Query 2: grade distribution
-- =====================================================================

select
    c.course_code,

    count(case when e.score >= 90 then 1 end) as grade_a,
    count(case when e.score >= 80 and e.score < 90 then 1 end) as grade_b,
    count(case when e.score >= 70 and e.score < 80 then 1 end) as grade_c,
    count(case when e.score >= 60 and e.score < 70 then 1 end) as grade_d,
    count(case when e.score < 60 then 1 end) as grade_f,
    count(case when e.score is null then 1 end) as ungraded

from courses c
left join enrollments e
    on e.course_id = c.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;

-- =====================================================================
-- Query 3: User Objects
-- =====================================================================

select
    object_name,
    object_type,
    status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;

