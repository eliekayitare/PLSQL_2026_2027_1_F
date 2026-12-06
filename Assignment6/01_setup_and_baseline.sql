-- ===========================================
-- ASSIGNMENT 6: Guarding the Registrar Data (Triggers)
-- PHASE 0: setup and SQL baseline
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- Run in XEPDB1 with F5; the file can be run again
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100
column constraint_name format a30
column sequence_name format a24
column student_name format a22
column course_code format a11
column stored_grade format a12
column correct_grade format a13
column email format a32
column first_name format a12
column last_name format a12

-- ===========================================
-- TASK 0.1: the audit table and the sequence
-- ===========================================
prompt
prompt ===== 0.1 Audit table and sequence =====

-- create the table and the sequence only if they are missing
declare
v_count number;
begin
select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';
if v_count = 0 then
execute immediate q'[create table enrollment_audit (
audit_id number primary key,
enrollment_id number,
student_id number,
course_id number,
action char(1) not null,
old_status varchar2(20),
new_status varchar2(20),
old_score number(5,2),
new_score number(5,2),
old_grade varchar2(2),
new_grade varchar2(2),
changed_by varchar2(30) default user,
changed_at timestamp default systimestamp,
constraint ck_enrollment_audit_action check (action in ('I', 'U', 'D'))
)]';
dbms_output.put_line('Table ENROLLMENT_AUDIT created');
else
dbms_output.put_line('Table ENROLLMENT_AUDIT already exists, kept');
end if;

select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
if v_count = 0 then
execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1';
dbms_output.put_line('Sequence ENROLLMENT_AUDIT_SEQ created');
else
dbms_output.put_line('Sequence ENROLLMENT_AUDIT_SEQ already exists, kept');
end if;
end;
/

-- proof: the columns, the constraints and the sequence
desc enrollment_audit

select constraint_name, constraint_type
from user_constraints
where table_name = 'ENROLLMENT_AUDIT'
order by constraint_type;

select sequence_name, min_value, increment_by
from user_sequences
where sequence_name = 'ENROLLMENT_AUDIT_SEQ';

-- ===========================================
-- TASK 0.2(a): grade mismatches
-- ===========================================
prompt
prompt ===== 0.2(a) Grade mismatches =====
-- the correct grade is worked out from the score with case, not taken from the stored grade
select enrollment_id, student_name, course_code, score, stored_grade, correct_grade
from (select e.enrollment_id,
s.first_name || ' ' || s.last_name as student_name,
c.course_code,
e.score,
e.grade as stored_grade,
case
when e.score >= 90 then 'A'
when e.score >= 80 then 'B'
when e.score >= 70 then 'C'
when e.score >= 60 then 'D'
else 'F'
end as correct_grade
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where e.score is not null)
where stored_grade is null
or stored_grade <> correct_grade
order by enrollment_id;

-- ===========================================
-- TASK 0.2(b): capacity check
-- ===========================================
prompt
prompt ===== 0.2(b) Capacity check =====
-- courses with more Active enrollments than max_students; no rows is a good answer
select c.course_code,
c.max_students,
count(e.enrollment_id) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id
where e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students
order by c.course_code;

-- ===========================================
-- TASK 0.2(c): formatting check
-- ===========================================
prompt
prompt ===== 0.2(c) Formatting check =====
-- email not in lower case, or a name that is not in proper case
select student_id, first_name, last_name, email
from students
where email <> lower(email)
or first_name <> initcap(first_name)
or last_name <> initcap(last_name)
order by student_id;