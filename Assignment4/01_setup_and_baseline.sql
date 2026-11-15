-- ===========================================
-- PHASE 0: Setup and SQL baseline
-- Script  : 01_setup_and_baseline.sql
-- Purpose : creates REGISTRAR_LOG and REGISTRAR_LOG_SEQ (0.1), then runs the
--           three baseline queries of the Registrar (0.2)
-- Rules   : supports R8 (the log); the queries preview R1, R3 and R7
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================

set serveroutput on;

-- ---------------------------------------------------------------
-- 0.1  The log table and its sequence
--      (the two guarded drops only make the script re-runnable)
-- ---------------------------------------------------------------


begin 
    execute immediate 'drop table registrar_log purge';
exception
    when others then
        if sqlcode != -942 then
            raise;
        end if;
end;
/



begin 
    execute immediate 'drop sequence registrar_log_seq';
exception
    when others then
        if sqlcode != -2289 then
            raise;
        end if;
end;
/


create table registrar_log (
    log_id number   primary key,
    action varchar2(30) not null,
    student_id number,
    course_id number,
    details varchar2(400),
    logged_by varchar2(30) default user,
    logged_at date default sysdate,
    constraint chk_registrar_log_action
        check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

create sequence registrar_log_seq start with 1 increment by 1;


-- ---------------------------------------------------------------
-- 0.2  SQL baseline: keep the output of these three queries
-- ---------------------------------------------------------------
-- Query 1: capacity overview.
-- LEFT JOIN so courses without enrollments still appear. The 'Active'
-- filter is in the ON clause: in WHERE it would remove those courses.

begin
    dbms_output.put_line('---------- Capacity overview ----------');
end;
/

select c.course_code,
        c.course_name, 
        c.max_students,
        count(e.enrollment_id) as active_enrollments,
        c.max_students - count(e.enrollment_id) as seats_left,
        round(count(e.enrollment_id) * 100 / nullif(c.max_students,0),1) as fill_rate_pct
from courses c
left join enrollments e
on e.course_id = c.course_id
and e.status = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_pct desc, course_code;

-- Query 2: GPA check. R7 = average graded score / 25, rounded to 2
-- decimals, never above 4.00. Students with no graded score are left out.

begin
    dbms_output.put_line('---------- GPA Check ----------');
end;
/

select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       s.gpa as stored_gpa,
       least(round(g.avg_score / 25, 2), 4)
from students s
join(select student_id, avg(score) as avg_score
    from enrollments
    where score is not null
    group by student_id) g
    on g.student_id = s.student_id
where abs(s.gpa - least(round(g.avg_score / 25, 2), 4)) > 0.5
order by s.student_id;

-- Query 3: waiting for grades (EXISTS plus a scalar subquery, no join).

begin
    dbms_output.put_line('---------- Ungraded ----------');
end;
/

select s.student_id,
        s.first_name,
        s.last_name,
        (select count(*) from enrollments e2 where e2.student_id=s.student_id and e2.score is null) as ungraded_courses
from students s
where exists (select 1 from enrollments e where e.student_id = s.student_id and e.score is null)
order by ungraded_courses desc, s.student_id;





















