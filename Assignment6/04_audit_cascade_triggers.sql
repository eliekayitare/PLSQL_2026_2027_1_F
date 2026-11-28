-- Run after 03_validation_triggers.sql
set serveroutput on size unlimited

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
  v_action enrollment_audit.action%type;
begin
  -- the predicates tell which event fired the trigger
  if inserting then
    v_action := 'I';
  elsif updating then
    v_action := 'U';
  else
    v_action := 'D';
  end if;

  -- for an INSERT the :old values are NULL, for a DELETE the :new values are NULL
  insert into enrollment_audit
    (audit_id, enrollment_id, student_id, course_id, action,
     old_status, new_status, old_score, new_score, old_grade, new_grade)
  values
    (enrollment_audit_seq.nextval,
     nvl(:new.enrollment_id, :old.enrollment_id),
     nvl(:new.student_id, :old.student_id),
     nvl(:new.course_id, :old.course_id),
     v_action,
     :old.status, :new.status, :old.score, :new.score, :old.grade, :new.grade);
end trg_enrollments_audit;
/
-- An after row trigger so a row is only logged once it has really been written. Every touched row is logged, even when an update leaves the values the same.

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW
-- Events  : UPDATE OF status (WHEN old status is Active and new status is not)
-- Rules   : R8
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
-- The when clause can only use literals, not package constants, so 'Active' is typed there.
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
  -- the student stops being Active: his or her Active enrollments become Dropped
  update enrollments
  set status = 'Dropped'
  where student_id = :new.student_id
  and status = reg_constants_pkg.c_enrollment_active;

  dbms_output.put_line(sql%rowcount || ' enrollment(s) set to Dropped for student ' || :new.student_id);
end trg_students_status_cascade;
/
-- The when clause keeps the body from running on every update; it only runs when a student changes from Active to something else. The update inside fires the ENROLLMENTS triggers too (audit, capacity and maintenance), so every dropped enrollment is audited.

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
begin
  -- one query after the whole statement: any course with more Active enrollments than seats?
  for r in (select c.course_code, c.max_students, count(*) as active_count
            from enrollments e
            join courses c on c.course_id = e.course_id
            where e.status = reg_constants_pkg.c_enrollment_active
            group by c.course_id, c.course_code, c.max_students
            having count(*) > c.max_students) loop
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
      r.course_code || ' has ' || r.active_count || ' of ' || r.max_students || ' seats taken');
  end loop;
end trg_enrollments_capacity;
/
-- A statement-level trigger is allowed to read the table it is defined on, a row-level trigger is not (that is the mutating-table error, README question 1). The error undoes the whole statement.

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
  if trg_support_pkg.is_maintenance_mode then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
      'ENROLLMENTS cannot be changed until maintenance mode is switched off');
  end if;
end trg_enrollments_maintenance;
/
-- Why statement level: the rule is about the operation as a whole, not about one row. The trigger runs once per statement, before any row is touched, and it also runs when the statement would have affected zero rows, so the table is protected completely.

-- check that all triggers of the module compiled and are enabled
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
where trigger_name like 'TRG\_%' escape '\'
order by table_name, trigger_name;

-- ===========================================
-- README QUESTION 1 EXPERIMENT (optional, commented out): capacity check inside a row-level trigger
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
-- Step 1: put the capacity check into a row-level BEFORE INSERT trigger (a demo copy, so the real trigger stays clean).
--         Uncomment, run only this block:
-- create or replace trigger trg_enrollments_demo_capacity
-- before insert on enrollments
-- for each row
-- declare
--   v_active number;
-- begin
--   select count(*) into v_active from enrollments
--   where course_id = :new.course_id and status = 'Active';
-- end;
-- /
-- Step 2: test it with an INSERT ... SELECT that inserts several rows (take the screenshot of the error):
-- insert into enrollments (enrollment_id, student_id, course_id)
-- select enrollment_seq.nextval, student_id, 102 from students where student_id in (1011, 1012);
-- Expected error: ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
-- (if another error shows first, use other student ids that can enroll in that course)
-- Step 3: undo and remove the demo trigger, then comment this block out again:
-- rollback;
-- drop trigger trg_enrollments_demo_capacity;
