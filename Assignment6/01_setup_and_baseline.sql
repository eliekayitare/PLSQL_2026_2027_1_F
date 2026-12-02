-- =====================================================================
-- assignment 6 - triggers
-- script  : 01_setup_and_baseline.sql            (phase 0)
-- purpose : create enrollment_audit and its sequence, then run the
--           three sql baseline queries (before any trigger exists)
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================
set serveroutput on
set linesize 200
set pagesize 100

-- ---------------------------------------------------------------------
-- 1. audit table and sequence
-- ---------------------------------------------------------------------
declare
v_count number;
v_status_type varchar2(60);
v_score_type varchar2(60);
v_grade_type varchar2(60);

-- returns the data type of an enrollments column, e.g. varchar2(20)
function col_type (p_column in varchar2) return varchar2 is
v_col user_tab_columns%rowtype;
begin
select * into v_col
from user_tab_columns
where table_name = 'ENROLLMENTS'
and column_name = p_column;

if v_col.data_type in ('VARCHAR2', 'CHAR', 'NVARCHAR2', 'NCHAR') then
return v_col.data_type || '(' || v_col.char_length || ')';
elsif v_col.data_type = 'NUMBER' and v_col.data_precision is not null then
return 'NUMBER(' || v_col.data_precision || ',' || nvl(v_col.data_scale, 0) || ')';
else
return v_col.data_type;
end if;
end col_type;
begin
select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';

if v_count = 0 then
v_status_type := col_type('STATUS');
v_score_type := col_type('SCORE');
v_grade_type := col_type('GRADE');

execute immediate
'create table enrollment_audit ('
|| ' audit_id number constraint enrollment_audit_pk primary key,'
|| ' enrollment_id number,'
|| ' student_id number,'
|| ' course_id number,'
|| ' action char(1) constraint enrollment_audit_action_ck check (action in (''I'',''U'',''D'')),'
|| ' old_status ' || v_status_type || ','
|| ' new_status ' || v_status_type || ','
|| ' old_score ' || v_score_type || ','
|| ' new_score ' || v_score_type || ','
|| ' old_grade ' || v_grade_type || ','
|| ' new_grade ' || v_grade_type || ','
|| ' changed_by varchar2(30) default user,'
|| ' changed_at timestamp default systimestamp)';
dbms_output.put_line('ENROLLMENT_AUDIT created (status ' || v_status_type
|| ', score ' || v_score_type || ', grade ' || v_grade_type || ').');
else
dbms_output.put_line('ENROLLMENT_AUDIT already exists - kept.');
end if;

select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';

if v_count = 0 then
execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1 nocache';
dbms_output.put_line('ENROLLMENT_AUDIT_SEQ created.');
else
dbms_output.put_line('ENROLLMENT_AUDIT_SEQ already exists - kept.');
end if;
end;
/

-- ---------------------------------------------------------------------
-- 2. sql baseline - write down how many rows each query returns
-- ---------------------------------------------------------------------

-- 2a. grade mismatches: graded enrollments whose stored grade is not the
-- grade that rule r5 gives for the score
select e.enrollment_id,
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
where e.score is not null
and nvl(e.grade, '-') <> case
when e.score >= 90 then 'A'
when e.score >= 80 then 'B'
when e.score >= 70 then 'C'
when e.score >= 60 then 'D'
else 'F'
end
order by e.enrollment_id;

-- 2b. capacity check: courses with more active enrollments than
-- max_students (an empty result is a valid answer)
select c.course_id, c.course_code, c.max_students,
count(*) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id
where e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order by c.course_code;

-- 2c. formatting check: e-mail not in lower case, or names not in
-- proper case
select student_id, first_name, last_name, email
from students
where email <> lower(email)
or first_name <> initcap(first_name)
or last_name <> initcap(last_name)
order by student_id;