
SET SERVEROUTPUT ON;

-- =====================================================================
--0.1 : the log table 
-- =====================================================================

begin
    execute immediate 'drop table registrar_log purge';
exception
    when others then
        if sqlcode != -942 then   -- -942 = table or view does not exist
            raise;
        end if;
end;
/

begin
    execute immediate 'drop sequence registrar_log_seq';
exception
    when others then
        if sqlcode != -2289 then  -- -2289 = sequence does not exist
            raise;
        end if;
end;
/

create table registrar_log (
    log_id      number         constraint registrar_log_pk primary key,
    action      varchar2(30)   constraint registrar_log_action_nn not null,
    student_id  number,
    course_id   number,
    details     varchar2(400),
    logged_by   varchar2(30)   default user,
    logged_at   date           default sysdate,
    constraint registrar_log_action_ck
        check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                          'SCORE_REJECTED', 'GPA_UPDATE'))
);
CREATE SEQUENCE registrar_log_seq
    start with 1
    increment by 1;


-- 0.2 SQL baseline queries

-- Query 1: Capacity overview
-- Shows all courses (even with 0 enrollments) ordered by fill rate descending
select
    c.course_code,
    c.course_name,
    c.max_students,
    nvl(e.active_enrollments, 0) as active_enrollments,
    c.max_students - nvl(e.active_enrollments, 0) as seats_left,
    round(nvl(e.active_enrollments, 0) / c.max_students * 100, 1) as fill_rate_percent
from courses c  
left join (select course_id,count(*) as active_enrollments from enrollments
    where status = 'Active'
    group by course_id) e
    on c.course_id = e.course_id
order by fill_rate_percent desc;

-- Query 2: GPA check
-- Checks students whose stored GPA is different from Rule R7 calculated GPA by > 0.5
select
    s.student_id,
    s.first_name || ' ' || s.last_name as student_name,
    s.gpa as stored_gpa,
    least(4.00, round(avg(e.score) / 25, 2)) as calculated_gpa,
    abs(s.gpa - least(4.00, round(avg(e.score) / 25, 2))) as difference
from students s
join enrollments e on s.student_id = e.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(s.gpa - least(4.00, round(avg(e.score) / 25, 2))) > 0.5;

-- Query 3: Waiting for grades
-- Uses subquery/EXISTS to find students the ones with ungraded enrollments
select
    s.student_id,
    s.first_name || ' ' || s.last_name as student_name,
    (select count(*)
     from enrollments e
     where e.student_id = s.student_id
       and e.score is null
    ) as ungraded_courses
from students s
where exists (
    select 1
    from enrollments e
    where e.student_id = s.student_id
      and e.score is null
)
order by s.student_id;


