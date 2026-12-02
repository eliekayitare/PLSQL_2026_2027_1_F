-- INSY 8311 Database Development with PL/SQL
-- Assignment 5 (Project): Registrar Module 2.0 - Packages
-- Phase 0: Setup and SQL Baseline
-- Lorie Altessa UGANJE - 28820

set serveroutput on

-------------------------------------- phase 0.1: the log table ---------------------------------------
-- unlike assignment 4, nothing is dropped: if registrar_log / registrar_log_seq
-- already exist they are kept (with their rows); they are only created when missing.
-- the ddl runs through execute immediate because create table cannot be written
-- directly inside a pl/sql block.
declare
    v_count number;
begin
    select count(*) into v_count from user_tables where table_name = 'REGISTRAR_LOG';

    if v_count = 0 then
        execute immediate
            'create table registrar_log (
                log_id     number        constraint registrar_log_pk primary key,
                action     varchar2(30)  not null,
                student_id number,
                course_id  number,
                details    varchar2(400),
                logged_by  varchar2(30)  default user,
                logged_at  date          default sysdate,
                constraint registrar_log_action_ck
                    check (action in (''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'',
                                      ''SCORE_REJECTED'', ''GPA_UPDATE''))
            )';
        dbms_output.put_line('registrar_log created');
    else
        dbms_output.put_line('registrar_log already exists - kept');
    end if;

    select count(*) into v_count from user_sequences where sequence_name = 'REGISTRAR_LOG_SEQ';

    if v_count = 0 then
        execute immediate 'create sequence registrar_log_seq start with 1 increment by 1 nocache';
        dbms_output.put_line('registrar_log_seq created');
    else
        dbms_output.put_line('registrar_log_seq already exists - kept');
    end if;

    -- registrar_pkg inserts new enrollments with enrollment_seq. the class setup
    -- script normally creates it; if it is missing, create it after the highest
    -- existing enrollment_id so the package body still compiles and inserts work.
    select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_SEQ';

    if v_count = 0 then
        select nvl(max(enrollment_id), 0) + 1 into v_count from enrollments;
        execute immediate 'create sequence enrollment_seq start with ' || v_count || ' increment by 1 nocache';
        dbms_output.put_line('enrollment_seq created, starting at ' || v_count);
    else
        dbms_output.put_line('enrollment_seq already exists - kept');
    end if;
end;
/

-- check: the table and both sequences are there
select table_name from user_tables where table_name = 'REGISTRAR_LOG';

select sequence_name, last_number
from   user_sequences
where  sequence_name in ('REGISTRAR_LOG_SEQ', 'ENROLLMENT_SEQ')
order by sequence_name;


-------------------------------------- phase 0.2: sql baseline ----------------------------------------
----------- baseline 1: tuition ---------------------------
-- students 1001 to 1010: active enrollments, total credits and tuition (credits * 150,000).
-- the 'Active' filter is in the on clause so the left join keeps students with no
-- active enrollment; count(e.enrollment_id) and nvl(sum(...), 0) give them 0.
-- (150000 and 'Active' are typed here on purpose: this is the plain-sql baseline the
--  packages are compared against, not package code.)
select s.student_id,
       s.first_name || ' ' || s.last_name   as full_name,
       count(e.enrollment_id)               as active_enrollments,
       nvl(sum(c.credits), 0)               as total_credits,
       nvl(sum(c.credits), 0) * 150000      as tuition
from   students s
left join enrollments e on e.student_id = s.student_id
                       and e.status     = 'Active'
left join courses c     on c.course_id  = e.course_id
where  s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;

----------- baseline 2: grade distribution ---------------------------
-- every computer science course: the number of a, b, c, d and f scores computed
-- from the score with case (rule r6), not read from the stored grade column,
-- plus the number of ungraded enrollments. the left join keeps courses that have
-- no enrollment at all (all counts 0).
select c.course_code,
       count(case when e.score >= 90                    then 1 end) as a_count,
       count(case when e.score >= 80 and e.score < 90   then 1 end) as b_count,
       count(case when e.score >= 70 and e.score < 80   then 1 end) as c_count,
       count(case when e.score >= 60 and e.score < 70   then 1 end) as d_count,
       count(case when e.score <  60                    then 1 end) as f_count,
       count(case when e.enrollment_id is not null
                   and e.score is null                  then 1 end) as ungraded
from   courses c
left join enrollments e on e.course_id = c.course_id
where  c.department = 'Computer Science'
group by c.course_code
order by c.course_code;

----------- baseline 3: current objects ---------------------------
-- every standalone function and procedure in the schema with its status.
-- these are the assignment 4 objects the packages replace (dropped in phase 5).
select object_name, object_type, status, to_char(last_ddl_time, 'dd-mon-yyyy hh24:mi') as last_ddl
from   user_objects
where  object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;
