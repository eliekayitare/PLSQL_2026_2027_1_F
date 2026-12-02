-- =====================================================================
-- assignment 5 - registrar module 2.0
-- script  : 01_setup_and_baseline.sql            (phase 0)
-- purpose : make sure registrar_log / registrar_log_seq exist, then
--           run the three sql baseline queries.
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================
set serveroutput on
set linesize 200
set pagesize 100


declare
v_count number;
begin
select count(*) into v_count
from user_tables
where table_name = 'REGISTRAR_LOG';

if v_count = 0 then
execute immediate q'[
create table registrar_log (
log_id     number        constraint registrar_log_pk primary key,
action     varchar2(30)  not null
constraint registrar_log_action_ck
check (action in ('ENROLL','ENROLL_REJECTED',
'SCORE','SCORE_REJECTED','GPA_UPDATE')),
student_id number,
course_id  number,
details    varchar2(400),
logged_by  varchar2(30)  default user,
logged_at  date          default sysdate
)]';
dbms_output.put_line('REGISTRAR_LOG created.');
else
dbms_output.put_line('REGISTRAR_LOG already exists - kept.');
end if;

select count(*) into v_count
from user_sequences
where sequence_name = 'REGISTRAR_LOG_SEQ';

if v_count = 0 then
execute immediate 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
dbms_output.put_line('REGISTRAR_LOG_SEQ created.');
else
dbms_output.put_line('REGISTRAR_LOG_SEQ already exists - kept.');
end if;
end;
/


rollback;

declare
v_len number;
begin

for c in (select uc.constraint_name
from user_constraints uc
join user_cons_columns ucc
on ucc.constraint_name = uc.constraint_name
where uc.table_name = 'REGISTRAR_LOG'
and uc.constraint_type = 'C'
and ucc.column_name = 'ACTION'
and upper(uc.search_condition_vc) not like '%IS NOT NULL%')
loop
execute immediate 'alter table registrar_log drop constraint ' || c.constraint_name;
dbms_output.put_line('dropped old check constraint ' || c.constraint_name);
end loop;


execute immediate q'[
alter table registrar_log add constraint chk_registrar_action
check (action in ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
enable novalidate]';
dbms_output.put_line('added check constraint chk_registrar_action (5 actions).');


select data_length into v_len
from user_tab_columns
where table_name = 'REGISTRAR_LOG'
and column_name = 'DETAILS';

if v_len < 400 then
execute immediate 'alter table registrar_log modify (details varchar2(400))';
dbms_output.put_line('details widened to varchar2(400).');
end if;
end;
/

-- ---------------------------------------------------------------------
-- 2. sql baseline (7 pts)
-- ---------------------------------------------------------------------

-- 2a. tuition baseline: students 1001-1010, active enrollments only.
--     left join with the status filter in the on clause keeps students
--     that have no active enrollment (they show 0).
select s.student_id,
s.first_name || ' ' || s.last_name        as full_name,
count(e.enrollment_id)                    as active_enrollments,
nvl(sum(c.credits), 0)                    as total_credits,
nvl(sum(c.credits), 0) * 150000           as tuition_rwf
from students s
left join enrollments e
on e.student_id = s.student_id
and e.status     = 'Active'
left join courses c
on c.course_id  = e.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;

-- 2b. grade distribution for every computer science course,
--     calculated from the score with case (rule r6), not from the stored grade.
select c.course_code,
sum(case when e.score >= 90                  then 1 else 0 end) as a_count,
sum(case when e.score >= 80 and e.score < 90 then 1 else 0 end) as b_count,
sum(case when e.score >= 70 and e.score < 80 then 1 else 0 end) as c_count,
sum(case when e.score >= 60 and e.score < 70 then 1 else 0 end) as d_count,
sum(case when e.score <  60                  then 1 else 0 end) as f_count,
sum(case when e.enrollment_id is not null
and e.score is null                then 1 else 0 end) as ungraded
from courses c
left join enrollments e on e.course_id = c.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;

-- 2c. current standalone objects (the ones the packages will replace).
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;