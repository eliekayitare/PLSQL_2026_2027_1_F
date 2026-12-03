-- =====================================================================
-- 01_setup_and_baseline.sql  --  PHASE 0: Setup and SQL baseline
-- Run order: first. Safe to run more than once.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- TASK 0.1: REGISTRAR_LOG and REGISTRAR_LOG_SEQ
-- Purpose : create the log table and its sequence only when they are
--           missing (kept as they are if they exist from Assignment 4)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
declare
    v_count number;
begin
    -- 1. Does the table already exist in my schema?
    select count(*) into v_count
    from user_tables
    where table_name = 'REGISTRAR_LOG';

    if v_count = 0 then
        -- DDL cannot be written directly in PL/SQL, so it runs as dynamic SQL
        execute immediate q'[
            create table registrar_log (
                log_id     number        primary key,
                action     varchar2(30)  not null
                           constraint chk_registrar_log_action check (action in
                           ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')),
                student_id number,
                course_id  number,
                details    varchar2(400),
                logged_by  varchar2(30)  default user,
                logged_at  date          default sysdate
            )]';
        dbms_output.put_line('REGISTRAR_LOG created');
    else
        dbms_output.put_line('REGISTRAR_LOG already exists - kept');
    end if;

    -- 2. Same check for the sequence that numbers the log rows
    select count(*) into v_count
    from user_sequences
    where sequence_name = 'REGISTRAR_LOG_SEQ';

    if v_count = 0 then
        execute immediate 'create sequence registrar_log_seq start with 1 increment by 1';
        dbms_output.put_line('REGISTRAR_LOG_SEQ created');
    else
        dbms_output.put_line('REGISTRAR_LOG_SEQ already exists - kept');
    end if;
end;
/

-- ===========================================
-- TASK 0.2a: Tuition baseline (students 1001-1010)
-- Purpose : Active enrollments, credits and tuition per student;
--           students with no enrollment show 0 (LEFT JOIN + NVL)
-- Rules   : R10 (150,000 per credit, Active enrollments only)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select s.student_id,
       s.first_name || ' ' || s.last_name      as full_name,
       count(e.enrollment_id)                  as active_enrollments,
       nvl(sum(c.credits), 0)                  as total_credits,
       nvl(sum(c.credits), 0) * 150000         as tuition
from students s
left join enrollments e
       on e.student_id = s.student_id
      and e.status     = 'Active'     -- in the ON clause, so students without Active rows are kept
left join courses c
       on c.course_id  = e.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;

-- ===========================================
-- TASK 0.2b: Grade distribution (Computer Science)
-- Purpose : number of A-F per course, calculated from the score with
--           CASE (not from the stored grade), plus ungraded enrollments
-- Rules   : R6
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select c.course_code,
       count(case when e.score >= 90                    then 1 end) as a_count,
       count(case when e.score >= 80 and e.score < 90   then 1 end) as b_count,
       count(case when e.score >= 70 and e.score < 80   then 1 end) as c_count,
       count(case when e.score >= 60 and e.score < 70   then 1 end) as d_count,
       count(case when e.score <  60                    then 1 end) as f_count,
       count(case when e.enrollment_id is not null
                   and e.score is null                  then 1 end) as ungraded
from courses c
left join enrollments e
       on e.course_id = c.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;

-- ===========================================
-- TASK 0.2c: Current standalone objects
-- Purpose : the Assignment 4 functions and procedures that the
--           packages will replace (dropped in Phase 5)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;