-- ===========================================
-- PHASE 3: audit, cascade and statement-level triggers
-- Author : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- Triggers: trg_enrollments_audit, trg_students_status_cascade,
--           trg_enrollments_capacity, trg_enrollments_maintenance
-- Every test block ends with a rollback, so the data stays the same
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100
column action format a6
column old_status format a10
column new_status format a10
column old_grade format a9
column new_grade format a9

-- ===========================================
-- TRIGGER 3.1: trg_enrollments_audit (rule R7)
-- ===========================================
-- after row: it sees the final values, after the before triggers cleaned the score and grade
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
v_action char(1);
begin
-- the predicates tell which event fired the trigger
if inserting then
v_action := 'I';
elsif updating then
v_action := 'U';
else
v_action := 'D';
end if;

-- for an insert the old values are null, for a delete the new values are null
insert into enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
old_status, new_status, old_score, new_score, old_grade, new_grade)
values (enrollment_audit_seq.nextval,
coalesce(:new.enrollment_id, :old.enrollment_id),
coalesce(:new.student_id, :old.student_id),
coalesce(:new.course_id, :old.course_id),
v_action,
:old.status, :new.status,
:old.score, :new.score,
:old.grade, :new.grade);
end trg_enrollments_audit;
/

-- ===========================================
-- TRIGGER 3.2: trg_students_status_cascade (rule R8)
-- ===========================================
-- the when clause: the body runs only when a student leaves Active
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
-- the student left Active, so the Active enrollments are dropped
-- these updates fire the enrollments triggers too, and the audit trigger records them
update enrollments
set status = 'Dropped'
where student_id = :new.student_id
and status = 'Active';

dbms_output.put_line('Student ' || :new.student_id || ' is now ' || :new.status
|| ': ' || sql%rowcount || ' enrollment(s) set to Dropped');
end trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER 3.3: trg_enrollments_capacity (rule R4)
-- ===========================================
-- README question 1: first I put this check inside trg_enrollments_before_insert (row level)
-- and ran an insert ... select with two rows: it gave ORA-04091 (table is mutating)
-- a row-level trigger cannot read the table that the same statement is still changing
-- this statement-level trigger runs once after the whole statement, when the table is no longer mutating
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
declare
v_code courses.course_code%type;
v_active number;
v_max courses.max_students%type;
begin
-- one query after the whole statement: is any course over its capacity?
select c.course_code, count(*), c.max_students
into v_code, v_active, v_max
from courses c
join enrollments e on e.course_id = c.course_id
where e.status = reg_constants_pkg.c_enrollment_active
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
fetch first 1 row only;

-- a course was found, so the whole statement is undone
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
v_code || ' has ' || v_active || ' of ' || v_max || ' seats taken');
exception
when no_data_found then
null;
end trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER 3.4: trg_enrollments_maintenance (rule R10)
-- ===========================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
-- why statement-level: this rule is about the whole action, not about one row
-- the check must run once per statement, before any row is touched, and also when no row matches
-- a row-level trigger would run again for every row, and never when the statement finds 0 rows
if trg_support_pkg.is_maintenance_mode then
trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
'the Registrar has switched on maintenance mode');
end if;
end trg_enrollments_maintenance;
/

-- ===========================================
-- TEST 3.1: the audit trigger (insert, update, delete of one enrollment)
-- ===========================================
declare
v_id number;
begin
v_id := enrollment_seq.nextval;
insert into enrollments (enrollment_id, student_id, course_id)
values (v_id, 1010, 103);
update enrollments set score = 87.3 where enrollment_id = v_id;
delete from enrollments where enrollment_id = v_id;
end;
/

-- the three audit rows: I, U and D
select audit_id, enrollment_id, action, old_status, new_status,
old_score, new_score, old_grade, new_grade
from enrollment_audit
order by audit_id;

rollback;

-- proof: the audit rows were rolled back too
select count(*) as audit_rows_now from enrollment_audit;

-- ===========================================
-- TEST 3.2: the cascade (G7)
-- ===========================================
prompt ===== before =====
select enrollment_id, student_id, course_id, status
from enrollments
where student_id = 1049
order by enrollment_id;

prompt ===== G7: Active -> Suspended (the cascade must run) =====
update students set status = 'Suspended' where student_id = 1049;

prompt ===== after =====
select enrollment_id, student_id, course_id, status
from enrollments
where student_id = 1049
order by enrollment_id;

prompt ===== the audit rows written by the cascade =====
select audit_id, enrollment_id, action, old_status, new_status
from enrollment_audit
order by audit_id;

prompt ===== Active -> Active (the when clause must stop the trigger, no message) =====
update students set status = 'Active' where student_id = 1001;

rollback;

prompt ===== proof after the rollback =====
select (select status from students where student_id = 1049) as status_1049,
(select count(*) from enrollments where student_id = 1049 and status = 'Active') as active_1049,
(select count(*) from enrollment_audit) as audit_rows_now
from dual;

-- ===========================================
-- TEST 3.3: the capacity trigger (G10 and the insert ... select)
-- ===========================================
-- insert ... select with two rows: it gave ORA-04091 with the row-level check, it works now
insert into enrollments (enrollment_id, student_id, course_id)
select enrollment_seq.nextval, student_id, 103
from (select s.student_id
from students s
where s.status = 'Active'
and not exists (select 1
from enrollments e
where e.student_id = s.student_id
and e.course_id = 103)
order by s.student_id
fetch first 2 rows only);

select count(*) as active_in_103
from enrollments
where course_id = 103
and status = 'Active';

rollback;

-- G10: course 115 has 3 seats and 3 Active enrollments, so a new one must be refused (-20103)
update courses set max_students = 3 where course_id = 115;

declare
v_before number;
v_after number;
begin
select count(*) into v_before from enrollments where course_id = 115 and status = 'Active';

insert into enrollments (enrollment_id, student_id, course_id)
values (enrollment_seq.nextval, 1020, 115);
dbms_output.put_line('G10 FAIL: no error');
exception
when others then
select count(*) into v_after from enrollments where course_id = 115 and status = 'Active';
if sqlcode = trg_support_pkg.c_err_course_full and v_before = v_after then
dbms_output.put_line('G10 PASS: ' || sqlerrm);
dbms_output.put_line('G10 Active enrollments in course 115: before ' || v_before || ', after ' || v_after || ' (insert undone)');
else
dbms_output.put_line('G10 FAIL: ' || sqlerrm);
end if;
end;
/

rollback;

-- proof: back to 75 enrollments and course 115 has 35 seats again
select (select count(*) from enrollments) as enrollments_now,
(select max_students from courses where course_id = 115) as seats_115
from dual;

-- ===========================================
-- TEST 3.4: maintenance mode (G16)
-- ===========================================
-- G16: maintenance mode on, then a delete must be refused (-20108), then mode off
begin
trg_support_pkg.set_maintenance_mode(true);

begin
delete from enrollments where enrollment_id = 75;
dbms_output.put_line('G16 FAIL: no error');
exception
when others then
if sqlcode = trg_support_pkg.c_err_maintenance_mode then
dbms_output.put_line('G16 PASS: ' || sqlerrm);
else
dbms_output.put_line('G16 FAIL: ' || sqlerrm);
end if;
end;

trg_support_pkg.set_maintenance_mode(false);
dbms_output.put_line('maintenance mode on? ' || case when trg_support_pkg.is_maintenance_mode then 'yes' else 'no' end);

-- with the mode off, the same delete is allowed
delete from enrollments where enrollment_id = 75;
dbms_output.put_line('mode off: ' || sql%rowcount || ' row deleted');
end;
/

rollback;

select count(*) as enrollments_now from enrollments;