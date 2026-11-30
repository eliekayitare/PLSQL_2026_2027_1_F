-- =====================================================
-- assignment 6: guarding the registrar data
-- phase 6: trigger management
-- author: Muyango Hirwa Herve
-- student id: 29276
-- =====================================================

set serveroutput on;

-- 1. checking the status of all eight triggers
select trigger_name, trigger_type, triggering_event, table_name, status 
from user_triggers 
where trigger_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT', 'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE', 'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE') 
order by trigger_name;

-- 2. disabling the enrollment audit trigger
alter trigger trg_enrollments_audit disable;

-- 3. confirming the audit trigger is disabled
select trigger_name, status 
from user_triggers 
where trigger_name = 'TRG_ENROLLMENTS_AUDIT';

-- 4. recording the audit count 
select count(*) as audit_before from enrollment_audit;

-- 5. updating an enrollment while auditing is disabled
update enrollments set score = score 
where enrollment_id = 1;

-- 6. checking that no new audit record was created
select count(*) as audit_after from enrollment_audit;

-- 7. undo the test update
rollback;

-- 8. enable the audit trigger again
alter trigger trg_enrollments_audit enable;

-- 9. verifing that all eight triggers are enabled
select trigger_name, status 
from user_triggers 
where trigger_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT', 'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE', 'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE') 
order by trigger_name;

-- 10. check for invalid trigger objects
select object_name, object_type, status 
from user_objects 
where object_type = 'TRIGGER' and object_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT', 'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE', 'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE') 
order by object_name;

-- 11. verify the original database records
select count(*) as total_enrollments from enrollments;
select count(*) as total_students from students;
select max_students from courses where course_id = 115;
select count(*) as total_audit_records from enrollment_audit;
