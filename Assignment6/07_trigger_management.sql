-- Run after 06_go_live_test.sql (which ends with ROLLBACK, so nothing is pending here).
-- ALTER TRIGGER is a DDL statement, which is why this script is kept out of the Go-Live test.
set serveroutput on size unlimited

-- ===========================================
-- TASK 5.2(a): All triggers with table, type, event and status
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
order by table_name, trigger_name;
-- Lists every trigger of the schema. A trigger made in class (not part of this module) may also appear in the list.

-- ===========================================
-- TASK 5.2(b): Disable the audit trigger, update, show that nothing was audited, roll back, enable again
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
alter trigger trg_enrollments_audit disable;

update enrollments set score = score where enrollment_id = 1;

-- audit rows written for enrollment 1 in the last minute (expected: 0, because the trigger is disabled)
select count(*) as audit_rows_for_enrollment_1
from enrollment_audit
where enrollment_id = 1
and changed_at >= systimestamp - interval '1' minute;

rollback;

alter trigger trg_enrollments_audit enable;
-- While the trigger is disabled the update still works but nothing is written to ENROLLMENT_AUDIT, which shows what the trigger does and why it must be enabled again. The rollback undoes the update, and the trigger is switched on again.

-- ===========================================
-- TASK 5.2(c): Every trigger and package is VALID and ENABLED
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select o.object_name, o.object_type, o.status as object_status, t.status as trigger_status
from user_objects o
left join user_triggers t on t.trigger_name = o.object_name
where (o.object_type = 'TRIGGER')
or (o.object_type in ('PACKAGE', 'PACKAGE BODY')
    and o.object_name in ('TRG_SUPPORT_PKG', 'REPORT_PKG', 'REG_UTIL_PKG', 'REG_CONSTANTS_PKG', 'REGISTRAR_PKG'))
order by o.object_type, o.object_name;
-- The first status column comes from user_objects (VALID or INVALID), the second from user_triggers (ENABLED or DISABLED; empty for packages).

-- ===========================================
-- TASK 5.2(d): The three Phase 0 baseline queries again
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
-- grade mismatches
select e.enrollment_id,
s.first_name || ' ' || s.last_name as student_name,
c.course_code, e.score, e.grade as stored_grade,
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
and nvl(e.grade, 'none') <> case
  when e.score >= 90 then 'A'
  when e.score >= 80 then 'B'
  when e.score >= 70 then 'C'
  when e.score >= 60 then 'D'
  else 'F'
end
order by e.enrollment_id;

-- capacity check
select c.course_code, c.max_students, count(e.enrollment_id) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students
order by c.course_code;

-- formatting check
select student_id, first_name, last_name, email
from students
where email <> lower(email)
or first_name <> initcap(first_name)
or last_name <> initcap(last_name)
order by student_id;
-- Same three queries as in 01_setup_and_baseline.sql, run again at the end of the project. The Go-Live test rolls back its changes, so the data is the same as at the start, and the numbers can be compared with the Phase 0 numbers.
