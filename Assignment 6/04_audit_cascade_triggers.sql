-- INSY 8311 Database Development with PL/SQL
-- Assignment 6 (Project): Guarding the Registrar Data - Triggers
-- Phase 3: audit, cascade and statement-level triggers
-- Lorie Altessa UGANJE - 28820

set serveroutput on

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : writes one enrollment_audit row for every inserted, updated or
--           deleted enrollment, with the old and new status, score and grade
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- after row: the before triggers have already rounded the score and set the
-- grade, so :new holds the values that are really stored. it writes to a
-- different table, so there is no mutating-table problem.
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
    v_action enrollment_audit.action%type;
begin
    v_action := case
                    when inserting then trg_support_pkg.c_audit_insert
                    when updating  then trg_support_pkg.c_audit_update
                    else                trg_support_pkg.c_audit_delete
                end;

    -- for an insert every :old value is null, for a delete every :new value is null
    insert into enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
                                  old_status, new_status, old_score, new_score,
                                  old_grade, new_grade, changed_by, changed_at)
    values (enrollment_audit_seq.nextval,
            nvl(:new.enrollment_id, :old.enrollment_id),
            nvl(:new.student_id,    :old.student_id),
            nvl(:new.course_id,     :old.course_id),
            v_action,
            :old.status, :new.status,
            :old.score,  :new.score,
            :old.grade,  :new.grade,
            user, systimestamp);
end trg_enrollments_audit;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Purpose : when a student stops being Active, all his or her Active
--           enrollments become Dropped
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- the when clause is a sql condition and cannot use a package constant, so the
-- value 'Active' is written there; the body uses the constants.
-- the update below fires the enrollments triggers too (audit row 'U' for each
-- dropped enrollment, then the capacity check). none of them reads STUDENTS
-- on an update, so there is no mutating-table problem.
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
    update enrollments
    set    status     = trg_support_pkg.c_status_dropped
    where  student_id = :new.student_id
    and    status     = reg_constants_pkg.c_status_active;

    dbms_output.put_line('trg_students_status_cascade: student ' || :new.student_id
                         || ' is now ' || :new.status || ', ' || sql%rowcount
                         || ' enrollment(s) set to ' || trg_support_pkg.c_status_dropped);
end trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : after the whole insert / status update, checks that no course has
--           more Active enrollments than max_students; if one has, the error
--           undoes the whole statement
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- a row-level trigger may not query ENROLLMENTS while it is being changed
-- (ora-04091). a statement-level trigger runs once the statement is finished,
-- when the table is stable, so it may count the rows of its own table.
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
begin
    for r in (select c.course_code, c.max_students, count(*) as active_count
              from   enrollments e
              join   courses c on c.course_id = e.course_id
              where  e.status = reg_constants_pkg.c_status_active
              group by c.course_id, c.course_code, c.max_students
              having count(*) > c.max_students) loop
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    r.course_code || ' has ' || r.active_count || ' of '
                                    || r.max_students || ' seats taken');
    end loop;
end trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : while maintenance mode is on, rejects every insert, update or
--           delete on ENROLLMENTS
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- why statement level: the rule is about the statement, not about any row.
-- the check runs once, before any row is touched, so it costs one call no
-- matter how many rows the statement would change, and it also blocks a
-- statement that matches no rows. a row-level trigger would repeat the same
-- check for every row and would not fire at all for a zero-row statement.
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
    if trg_support_pkg.is_maintenance_mode then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    case
                                        when inserting then 'insert'
                                        when updating  then 'update'
                                        else                'delete'
                                    end || ' on ENROLLMENTS rejected');
    end if;
end trg_enrollments_maintenance;
/

-- check: the four triggers compiled and are enabled
select trigger_name, table_name, trigger_type, triggering_event, status
from   user_triggers
where  trigger_name in ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
order by table_name, trigger_name;

select object_name, status
from   user_objects
where  object_type = 'TRIGGER'
and    object_name in ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                       'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
order by object_name;

----------- readme question 1 (experiment, left commented out) ---------------------------
-- putting the r4 capacity check inside the row-level trg_enrollments_before_insert
-- means that trigger has to count the rows of ENROLLMENTS while ENROLLMENTS is
-- being changed. to reproduce the error for the screenshot:
--   1. add to trg_enrollments_before_insert:
--        select count(*) into v_count from enrollments
--        where course_id = :new.course_id and status = reg_constants_pkg.c_status_active;
--   2. run a multi-row insert ... select, inside a transaction, then roll back:
--        insert into enrollments (enrollment_id, student_id, course_id)
--        select enrollment_seq.nextval, student_id, 103
--        from   students where student_id in (1010, 1011);
--        rollback;
--   3. expected: ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
--   4. re-run 03_validation_triggers.sql to put the original trigger back.
