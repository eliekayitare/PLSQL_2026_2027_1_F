
-- =====================================================
-- ASSIGNMENT 6: GUARDING THE REGISTRAR DATA
-- PHASE 0: SETUP AND SQL BASELINE
-- Course: INSY 8311
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- =====================================================

set serveroutput on;

-- =====================================================
-- 0.1 CREATE ENROLLMENT_AUDIT TABLE
-- =====================================================

declare
    v_count number;
begin
    select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';

    if v_count = 0 then
        execute immediate q'[
            create table enrollment_audit as
            select
                cast(null as number) as audit_id,
                e.enrollment_id,
                e.student_id,
                e.course_id,
                cast(null as char(1)) as action,
                case when 1 = 0 then e.status end as old_status,
                case when 1 = 0 then e.status end as new_status,
                case when 1 = 0 then e.score end as old_score,
                case when 1 = 0 then e.score end as new_score,
                case when 1 = 0 then e.grade end as old_grade,
                case when 1 = 0 then e.grade end as new_grade,
                cast(null as varchar2(30)) as changed_by,
                cast(null as timestamp) as changed_at
            from enrollments e
            where 1 = 0
        ]';

dbms_output.put_line('enrollment_audit table created.');
else
dbms_output.put_line('enrollment_audit table already exists.');
end if;
end;
/

-- =====================================================
-- 0.2 ADD AUDIT TABLE CONSTRAINTS AND DEFAULTS
-- =====================================================

declare
v_count number;
begin
-- Make old and new values nullable when needed
for r in (select column_name from user_tab_columns where table_name = 'ENROLLMENT_AUDIT' and nullable = 'N' and column_name in ('OLD_STATUS', 'NEW_STATUS', 'OLD_SCORE', 'NEW_SCORE', 'OLD_GRADE', 'NEW_GRADE')) loop
execute immediate 'alter table enrollment_audit modify (' || r.column_name || ' null)';
end loop;

-- Add primary key if missing
select count(*) into v_count from user_constraints where table_name = 'ENROLLMENT_AUDIT' and constraint_type = 'P';
if v_count = 0 then
execute immediate 'alter table enrollment_audit add constraint enrollment_audit_pk primary key (audit_id)';
end if;

-- Allow only I, U and D as audit actions
select count(*) into v_count from user_constraints where table_name = 'ENROLLMENT_AUDIT' and constraint_name = 'ENROLLMENT_AUDIT_ACTION_CK';
if v_count = 0 then
execute immediate q'[alter table enrollment_audit add constraint enrollment_audit_action_ck check (action in ('I', 'U', 'D'))]';
end if;

-- Make action required
select count(*) into v_count from user_tab_columns where table_name = 'ENROLLMENT_AUDIT' and column_name = 'ACTION' and nullable = 'Y';
if v_count > 0 then
execute immediate 'alter table enrollment_audit modify (action not null)';
end if;

-- Add default values
execute immediate 'alter table enrollment_audit modify (changed_by default user, changed_at default systimestamp)';
dbms_output.put_line('audit table constraints and defaults checked.');
end;
/

-- =====================================================
-- 0.3 CREATE ENROLLMENT_AUDIT_SEQ
-- =====================================================

declare
v_count number;
begin
select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
if v_count = 0 then
execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1 nocache nocycle';
dbms_output.put_line('enrollment_audit_seq created.');
else
dbms_output.put_line('enrollment_audit_seq already exists.');
end if;
end;
/

-- =====================================================
-- 0.4 BASELINE QUERY 1: GRADE MISMATCHES
-- =====================================================
-- Find grades that do not match their scores.
select e.enrollment_id, s.first_name || ' ' || s.last_name as student_name, c.course_code, e.score, e.grade as stored_grade, 
case 
when e.score >= 90 then 'A' 
when e.score >= 80 then 'B' 
when e.score >= 70 then 'C' 
when e.score >= 60 then 'D' 
else 'F' 
end as correct_grade 
from enrollments e 
join students s 
on e.student_id = s.student_id 
join courses c 
on e.course_id = c.course_id 
where e.score is not null and nvl(e.grade, '?') <> 
case 
when e.score >= 90 then 'A' 
when e.score >= 80 then 'B' 
when e.score >= 70 then 'C' 
when e.score >= 60 then 'D' 
else 'F' 
end 
order by e.enrollment_id;

-- =====================================================
-- 0.5 BASELINE QUERY 2: COURSE CAPACITY
-- =====================================================
-- Find courses exceeding their maximum capacity.
select c.course_id, c.course_code, c.max_students, count(e.enrollment_id) as active_enrollments 
from courses c 
left join enrollments e 
on c.course_id = e.course_id and e.status = 'Active' 
group by c.course_id, c.course_code, c.max_students 
having count(e.enrollment_id) > c.max_students 
order by c.course_code;

-- =====================================================
-- 0.6 BASELINE QUERY 3: STUDENT FORMATTING
-- =====================================================
-- Find students with incorrectly formatted names or emails.
select student_id, first_name, last_name, email, status
from students 
where first_name <> initcap(trim(first_name)) or last_name <> initcap(trim(last_name)) or email <> lower(trim(email)) 
order by student_id;

-- =====================================================
-- 0.7 VERIFY AUDIT TABLE AND SEQUENCE
-- =====================================================
select object_name, object_type, status 
from user_objects 
where object_name in ('ENROLLMENT_AUDIT', 'ENROLLMENT_AUDIT_SEQ') 
order by object_name;

-- Check constraints.
select constraint_name, constraint_type, status 
from user_constraints 
where table_name = 'ENROLLMENT_AUDIT' 
order by constraint_name;

-- Check column types and nullable values.
select column_name, data_type, nullable 
from user_tab_columns 
where table_name = 'ENROLLMENT_AUDIT' 
order by column_id;

-- Check audit row count.
select count(*) as total_audit_rows 
from enrollment_audit;
