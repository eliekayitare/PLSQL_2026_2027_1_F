-- =====================================================================
-- ASSIGNMENT 6 - DATABASE TRIGGERS
-- Phase 3: audit, cascade, capacity and maintenance triggers
-- Student: Nyange Arnold | ID: 23094
-- File   : 04_audit_cascade_triggers.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 120

-- ============================================================
-- TRIGGER  : trg_enrollments_audit
-- Table    : ENROLLMENTS
-- Timing   : AFTER | Level: ROW
-- Events   : INSERT OR UPDATE OR DELETE
-- Rules    : R7
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_enrollments_audit
after insert or update or delete on enrollments
for each row
declare
   v_action enrollment_audit.action%type;
begin
   if inserting then
      v_action := 'I';
   elsif updating then
      v_action := 'U';
   else
      v_action := 'D';
   end if;

   insert into enrollment_audit (
      audit_id, enrollment_id, student_id, course_id, action,
      old_status, new_status, old_score, new_score, old_grade, new_grade,
      changed_by, changed_at
   ) values (
      enrollment_audit_seq.nextval,
      nvl(:new.enrollment_id, :old.enrollment_id),
      nvl(:new.student_id, :old.student_id),
      nvl(:new.course_id, :old.course_id),
      v_action,
      :old.status, :new.status,
      :old.score, :new.score,
      :old.grade, :new.grade,
      user, systimestamp
   );
end;
/

-- ============================================================
-- TRIGGER  : trg_students_status_cascade
-- Table    : STUDENTS
-- Timing   : AFTER | Level: ROW
-- Events   : UPDATE OF status (with WHEN old Active and new not Active)
-- Rules    : R8
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_students_status_cascade
after update of status on students
for each row
when (old.status = 'Active' and new.status <> 'Active')
begin
   update enrollments
      set status = 'Dropped'
    where student_id = :new.student_id
      and status = reg_constants_pkg.c_status_active;

   dbms_output.put_line(
      case sql%rowcount
         when 1 then '1 enrollment set to Dropped'
         else sql%rowcount || ' enrollments set to Dropped'
      end);
end;
/

-- ============================================================
-- TRIGGER  : trg_enrollments_capacity
-- Table    : ENROLLMENTS
-- Timing   : AFTER | Level: STATEMENT
-- Events   : INSERT OR UPDATE OF status
-- Rules    : R4
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_enrollments_capacity
after insert or update of status on enrollments
declare
   cursor c_over_capacity is
      select c.course_code,
             c.max_students,
             count(e.enrollment_id) as active_count
        from courses c
        join enrollments e
          on e.course_id = c.course_id
         and e.status = reg_constants_pkg.c_status_active
       group by c.course_code, c.max_students
      having count(e.enrollment_id) > c.max_students;
begin
   for rec in c_over_capacity loop
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_course_full,
         'course ' || rec.course_code || ' has ' || rec.active_count
         || ' active enrollment(s) but max_students is '
         || rec.max_students);
   end loop;
end;
/

-- ============================================================
-- TRIGGER  : trg_enrollments_maintenance
-- Table    : ENROLLMENTS
-- Timing   : BEFORE | Level: STATEMENT
-- Events   : INSERT OR UPDATE OR DELETE
-- Rules    : R10
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_enrollments_maintenance
before insert or update or delete on enrollments
begin
   -- Statement-level is right here because maintenance mode is a rule for
   -- the whole statement, not for one row. One check blocks the statement
   -- before any row is touched and avoids repeating the check per row.
   if trg_support_pkg.is_maintenance_mode then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_maintenance_mode,
         'ENROLLMENTS is locked for maintenance');
   end if;
end;
/

prompt ===== PHASE 3: AUDIT, CASCADE, CAPACITY AND MAINTENANCE TRIGGERS =====
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
where trigger_name in (
   'TRG_ENROLLMENTS_AUDIT',
   'TRG_STUDENTS_STATUS_CASCADE',
   'TRG_ENROLLMENTS_CAPACITY',
   'TRG_ENROLLMENTS_MAINTENANCE'
)
order by trigger_name;
