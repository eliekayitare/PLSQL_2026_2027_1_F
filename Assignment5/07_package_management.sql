-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- Phase 6: Package management
-- Author: Muyango Hirwa Herve | ID: 29276
-- =====================================================

set serveroutput on;

-- 6.1 Package status

select object_name, object_type, status
from user_objects
where object_name in (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG')
order by object_name, object_type;

-- Number of source lines

select name, type, count(*) as source_lines
from user_source
where name in (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG')
group by name, type
order by name, type;

-- 6.2 Package dependencies

select name, type, referenced_name, referenced_type
from user_dependencies
where name in (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG')
and referenced_name in (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG')
and name <> referenced_name
order by name, referenced_name;

-- 6.3 Recompile registrar package body

alter package registrar_pkg compile body;

show errors package body registrar_pkg;

-- Verify status after recompilation

select object_name, object_type, status
from user_objects
where object_name in (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG')
order by object_name, object_type;

-- 6.4 Check dependencies on old standalone routines

select name, type, referenced_name, referenced_type
from user_dependencies
where referenced_name in (
'FN_CAN_ENROLL',
'FN_LETTER_GRADE',
'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE',
'FN_STUDENT_NAME',
'PR_COURSE_REPORT',
'PR_ENROLL_STUDENT',
'PR_LOG_ACTION',
'PR_RECALCULATE_ALL_GPAS',
'PR_RECALCULATE_GPA',
'PR_RECORD_SCORE',
'PR_ROUND_SCORE')
and referenced_owner = user
order by name, referenced_name;

-- =====================================================
-- 6.5 remove old standalone routines
-- Check dependencies before dropping any routine.
-- Skip routines that have already been removed.
-- DDL statements implicitly commit transactions.
-- =====================================================

declare
v_names sys.odcivarchar2list := sys.odcivarchar2list(
'FN_CAN_ENROLL',
'FN_LETTER_GRADE',
'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE',
'FN_STUDENT_NAME',
'PR_COURSE_REPORT',
'PR_ENROLL_STUDENT',
'PR_LOG_ACTION',
'PR_RECALCULATE_ALL_GPAS',
'PR_RECALCULATE_GPA',
'PR_RECORD_SCORE',
'PR_ROUND_SCORE');

v_count number;

begin

select count(*) into v_count
from user_dependencies
where referenced_name in (select column_value from table(v_names))
and referenced_owner = user
and (name not in (select column_value from table(v_names))
or type not in ('FUNCTION', 'PROCEDURE'));

if v_count > 0 then
raise_application_error(-20001,
'Other objects depend on the old routines');
end if;

for rec in (
select object_name, object_type
from user_objects
where object_name in
(select column_value from table(v_names))
and object_type in ('FUNCTION', 'PROCEDURE')
order by case when object_type = 'PROCEDURE'
then 1 else 2 end
) loop

execute immediate 'drop ' || rec.object_type ||
' ' || rec.object_name;

dbms_output.put_line('Dropped: ' || rec.object_name);

end loop;

end;
/

-- Verify old routines have been removed

select object_name, object_type, status
from user_objects
where object_name in (
'FN_CAN_ENROLL',
'FN_LETTER_GRADE',
'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE',
'FN_STUDENT_NAME',
'PR_COURSE_REPORT',
'PR_ENROLL_STUDENT',
'PR_LOG_ACTION',
'PR_RECALCULATE_ALL_GPAS',
'PR_RECALCULATE_GPA',
'PR_RECORD_SCORE',
'PR_ROUND_SCORE');

-- Verify all packages remain valid

select object_name, object_type, status
from user_objects
where object_name in (
'REG_CONSTANTS_PKG',
'REG_UTIL_PKG',
'REGISTRAR_PKG',
'REPORT_PKG')
order by object_name, object_type;