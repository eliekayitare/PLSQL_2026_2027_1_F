-- =====================================================================
-- assignment 6 - triggers
-- script  : 04_audit_cascade_triggers.sql        (phase 3)
-- purpose : audit trail, cascade, and the statement-level triggers
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
v_action enrollment_audit.action%type;
begin
v_action := case
when inserting then trg_support_pkg.c_audit_insert
when updating then trg_support_pkg.c_audit_update
else trg_support_pkg.c_audit_delete
end;

-- for an insert the :old values are null, for a delete the :new values
-- are null, so the same insert works for all three events
insert into enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
old_status, new_status, old_score, new_score, old_grade, new_grade,
changed_by, changed_at)
values (enrollment_audit_seq.nextval,
nvl(:new.enrollment_id, :old.enrollment_id),
nvl(:new.student_id, :old.student_id),
nvl(:new.course_id, :old.course_id),
v_action,
:old.status, :new.status,
:old.score, :new.score,
:old.grade, :new.grade,
user, systimestamp);
end;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
update enrollments
set status = trg_support_pkg.c_status_dropped
where student_id = :new.student_id
and status = trg_support_pkg.c_status_active;

dbms_output.put_line('student ' || :new.student_id || ' is now ' || :new.status
|| ': ' || sql%rowcount || ' enrollment(s) set to '
|| trg_support_pkg.c_status_dropped);
end;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
begin
for r in (select c.course_code, c.max_students, count(*) as active_count
from enrollments e
join courses c on c.course_id = e.course_id
where e.status = trg_support_pkg.c_status_active
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students)
loop
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
r.course_code || ' would have ' || r.active_count || ' active enrollments for '
|| r.max_students || ' seats');
end loop;
end;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
if trg_support_pkg.is_maintenance_mode then
trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
'no insert, update or delete on enrollments is allowed');
end if;
end;
/

-- check that all triggers compiled
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
order by table_name, trigger_name;
