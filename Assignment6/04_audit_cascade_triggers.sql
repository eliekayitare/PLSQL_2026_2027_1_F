-- =====================================================================
-- 04_audit_cascade_triggers.sql  --  PHASE 3: audit, cascade, statement
-- Run order: after 03. No trigger commits or rolls back.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Purpose : writes one ENROLLMENT_AUDIT row per changed enrollment with
--           the action ('I', 'U', 'D'), the old and new status, score and
--           grade (old values are NULL for an INSERT, new values NULL for
--           a DELETE); changed_by and changed_at come from the defaults
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
    v_action enrollment_audit.action%type;
begin
    v_action := case
                    when inserting then 'I'
                    when updating  then 'U'
                    when deleting  then 'D'
                end;

    insert into enrollment_audit
        (audit_id, enrollment_id, student_id, course_id, action,
         old_status, new_status, old_score, new_score, old_grade, new_grade)
    values
        (enrollment_audit_seq.nextval,
         nvl(:new.enrollment_id, :old.enrollment_id),
         nvl(:new.student_id,    :old.student_id),
         nvl(:new.course_id,     :old.course_id),
         v_action,
         :old.status, :new.status,
         :old.score,  :new.score,
         :old.grade,  :new.grade);
end trg_enrollments_audit;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Purpose : when a student stops being 'Active', sets all of his or her
--           Active enrollments to 'Dropped' and prints how many changed.
--           These updates fire the ENROLLMENTS triggers in turn (audit
--           rows are written for them).
-- Note    : a WHEN clause is plain SQL, so it cannot use package
--           constants; 'Active' is written here and nowhere else.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and nvl(new.status, '-') <> 'Active')
declare
    v_dropped number;
begin
    update enrollments
    set    status = trg_support_pkg.c_status_dropped
    where  student_id = :new.student_id
    and    status     = reg_constants_pkg.c_enrollment_active;

    v_dropped := sql%rowcount;

    dbms_output.put_line('trg_students_status_cascade: student ' || :new.student_id
        || ' is now ' || :new.status || ', ' || v_dropped
        || ' Active enrollment(s) set to ' || trg_support_pkg.c_status_dropped);
end trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Purpose : after the whole statement has finished, one GROUP BY /
--           HAVING query looks for a course with more Active enrollments
--           than max_students; if one is found the error undoes the
--           whole statement. A statement trigger may query ENROLLMENTS,
--           a row trigger may not (ORA-04091, see the demo below).
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
begin
    for r in (select c.course_code, c.max_students, count(*) as active_count
              from courses c
              join enrollments e on e.course_id = c.course_id
              where e.status = reg_constants_pkg.c_enrollment_active
              group by c.course_id, c.course_code, c.max_students
              having count(*) > c.max_students
              order by c.course_code)
    loop
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            r.course_code || ' has ' || r.active_count || ' Active enrollments for '
            || r.max_students || ' seats');
    end loop;
end trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Purpose : rejects any change to ENROLLMENTS while maintenance mode
--           is on (-20108)
-- Why statement level: the rule is about the statement, not about any
--           row. A statement trigger fires once, before a single row is
--           touched, and it fires even when the statement affects no
--           rows; a row trigger would repeat the same check for every
--           row and would not fire at all for a statement with 0 rows.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
    if trg_support_pkg.is_maintenance_mode then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
            'no INSERT, UPDATE or DELETE on ENROLLMENTS is allowed');
    end if;
end trg_enrollments_maintenance;
/

-- =====================================================================
-- README QUESTION 1 DEMO: the capacity check (R4) in a ROW trigger
-- A temporary row-level trigger counts the Active enrollments of the
-- course in ENROLLMENTS itself. With INSERT ... SELECT, Oracle raises
-- ORA-04091 (table is mutating). The trigger is dropped right after.
-- =====================================================================
create or replace trigger trg_demo_capacity_row
before insert on enrollments
for each row
declare
    v_active number;
    v_max    courses.max_students%type;
begin
    select count(*) into v_active            -- reads the table being changed
    from enrollments
    where course_id = :new.course_id
      and status    = reg_constants_pkg.c_enrollment_active;

    select max_students into v_max from courses where course_id = :new.course_id;

    if v_active >= v_max then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            'course ' || :new.course_id);
    end if;
end trg_demo_capacity_row;
/

begin
    insert into enrollments (enrollment_id, student_id, course_id)
    select enrollment_seq.nextval, 1010, 103 from dual;

    dbms_output.put_line('Demo: no error (unexpected)');
exception
    when others then
        dbms_output.put_line('Demo INSERT ... SELECT with the row-level capacity check:');
        dbms_output.put_line('SQLCODE = ' || sqlcode);
        dbms_output.put_line(sqlerrm);
end;
/

rollback;

drop trigger trg_demo_capacity_row;

-- ===========================================
-- CHECK: all eight triggers compiled and enabled (demo trigger gone)
-- ===========================================
column trigger_name     format a30
column table_name       format a12
column trigger_type     format a16
column triggering_event format a28
select t.trigger_name, t.table_name, t.trigger_type, t.triggering_event,
       t.status, o.status as compiled
from user_triggers t
join user_objects  o on o.object_name = t.trigger_name and o.object_type = 'TRIGGER'
where t.trigger_name like 'TRG\_%' escape '\'
order by t.table_name, t.trigger_name;
clear columns
