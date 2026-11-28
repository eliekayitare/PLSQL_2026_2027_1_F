/*
  NAMES: SEZERANO Pacific 
  ID: 29732
  PL/SQL ASSIGNMENT5*/
  
  -- PHASE 5.2:  PACKAGE MANAGEMENT
  
  -- Step 1: List package specifications and bodies

select object_name, object_type, status
from user_objects
where object_type in ('PACKAGE', 'PACKAGE BODY')
and object_name in ( 'REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG' )
order by object_name, object_type;

-- Step 2: Display source code line counts

select name, type, count(*) as total_lines
from user_source
where name in ( 'REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG' )
group by name, type
order by name, type;

-- Step 3: Display package dependencies

select name, type, referenced_name, referenced_type
from user_dependencies
where name in ( 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
and referenced_type in ('PACKAGE', 'PACKAGE BODY')
order by name, referenced_name;

-- Step 4: Recompile registrar package body

ALTER PACKAGE registrar_pkg COMPILE BODY;

-- Verify compilation status

select object_name, object_type, status
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;

-- Step 5: Check dependencies on old standalone objects

select name, type, referenced_name, referenced_type
from user_dependencies
where referenced_name in (
'FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT', 'FN_STUDENT_NAME', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION', 'PR_RECALCULATE_GPA', 'PR_RECORD_SCORE', 'PR_COURSES_REPORT' )
order by referenced_name, name;

-- Step 6: Verify new packages do not depend on old standalone objects

select name, type,referenced_name, referenced_type
from user_dependencies
where name in ( 'REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
and referenced_name in (
'FN_CAN_ENROLL', 'FN_LETTER_GRADE','FN_SEATS_LEFT', 'FN_STUDENT_NAME', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION', 'PR_RECALCULATE_GPA', 'PR_RECORD_SCORE', 'PR_COURSES_REPORT', 'PR_RECALCULATE_ALL_GPAS');

-- Step 7: List standalone functions and procedures

select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;


-- Step 9: Drop old Assignment 4 Registrar objects

drop procedure PR_ENROLL_STUDENT;
drop procedure PR_LOG_ACTION;
drop procedure PR_RECALCULATE_GPA;
drop procedure PR_RECORD_SCORE;
drop procedure PR_COURSES_REPORT;
drop procedure PR_RECALCULATE_ALL_GPAS;
drop function FN_CAN_ENROLL;
drop function FN_LETTER_GRADE;
drop function FN_SEATS_LEFT;
drop function FN_STUDENT_NAME;

-- Step 10: Final verification of remaining objects

select object_name, object_type, status
from user_objects
where object_type in ( 'PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
order by object_type, object_name;

-- Final check: New packages and removed old Registrar objects

select object_name, object_type, status
from user_objects
where object_name in ( 'REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG','FN_CAN_ENROLL','FN_LETTER_GRADE','FN_SEATS_LEFT',
'FN_STUDENT_NAME', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION', 'PR_RECALCULATE_GPA', 'PR_RECORD_SCORE', 'PR_COURSES_REPORT', 'PR_RECALCULATE_ALL_GPAS')
order by object_name, object_type;