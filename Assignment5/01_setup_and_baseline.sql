-- ===========================================
-- Assignment 5: Registrar Module 2.0 (Packages)
-- Phase 0: Setup and SQL baseline
-- Author: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- Run the whole file with F5 in SQL Developer (XEPDB1)
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100
column student_name format a22
column tuition format 999,999,999
column course_code format a12
column object_name format a30
column object_type format a15
column status format a10

-- ===========================================
-- TASK 0.1: Log table and sequence
-- ===========================================
prompt
prompt ===== 0.1 Log table and sequence =====

-- the script checks user_tables and user_sequences first
-- the table and the sequence are only created when they are missing, so it works in both cases
declare
v_count number;
begin
select count(*) into v_count from user_tables where table_name = 'REGISTRAR_LOG';
if v_count = 0 then
execute immediate q'[create table registrar_log (
log_id number primary key,
action varchar2(30) not null,
student_id number,
course_id number,
details varchar2(400),
logged_by varchar2(30) default user,
logged_at date default sysdate,
constraint ck_registrar_log_action
check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
)]';
dbms_output.put_line('Table REGISTRAR_LOG created');
else
dbms_output.put_line('Table REGISTRAR_LOG already exists, kept');
end if;

select count(*) into v_count from user_sequences where sequence_name = 'REGISTRAR_LOG_SEQ';
if v_count = 0 then
execute immediate 'create sequence registrar_log_seq start with 1 increment by 1';
dbms_output.put_line('Sequence REGISTRAR_LOG_SEQ created');
else
dbms_output.put_line('Sequence REGISTRAR_LOG_SEQ already exists, kept');
end if;
end;
/

-- ===========================================
-- TASK 0.2(a): Tuition baseline
-- ===========================================
prompt
prompt ===== 0.2(a) Tuition baseline, students 1001 to 1010 =====

-- left join keeps a student with no enrollments, nvl makes the credits and the tuition 0
-- tuition = total credits * 150,000 (rule R10), only Active enrollments are counted
select s.student_id,
s.first_name || ' ' || s.last_name as student_name,
count(e.enrollment_id) as active_enrollments,
nvl(sum(c.credits), 0) as total_credits,
nvl(sum(c.credits), 0) * 150000 as tuition
from students s
left join enrollments e on e.student_id = s.student_id and e.status = 'Active'
left join courses c on c.course_id = e.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;

-- ===========================================
-- TASK 0.2(b): Grade distribution
-- ===========================================
prompt
prompt ===== 0.2(b) Grade distribution, Computer Science courses =====

-- the letter is worked out from the score with case (rule R6), not read from the grade column
-- count(case ...) only counts the rows where the case gives 1
select c.course_code,
count(case when e.score >= 90 then 1 end) as a_count,
count(case when e.score >= 80 and e.score < 90 then 1 end) as b_count,
count(case when e.score >= 70 and e.score < 80 then 1 end) as c_count,
count(case when e.score >= 60 and e.score < 70 then 1 end) as d_count,
count(case when e.score < 60 then 1 end) as f_count,
count(case when e.score is null then 1 end) as ungraded
from courses c
left join enrollments e on e.course_id = c.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;

-- ===========================================
-- TASK 0.2(c): Current objects
-- ===========================================
prompt
prompt ===== 0.2(c) Functions and procedures in my schema =====

-- these are the objects the packages will replace
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;