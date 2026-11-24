-- Run last, after 06_integration_test.sql. The DROP section can only run once (the objects are gone afterwards).
set serveroutput on size unlimited

-- ===========================================
-- TASK 5.2(a): The four packages, their status and their size
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select o.object_name, o.object_type, o.status,
(select count(*) from user_source s
 where s.name = o.object_name and s.type = o.object_type) as source_lines
from user_objects o
where o.object_type in ('PACKAGE', 'PACKAGE BODY')
and o.object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
order by o.object_name, o.object_type;
-- user_objects gives the status of each specification and body, user_source holds one row per line of code, so counting the rows gives the number of lines.

-- ===========================================
-- TASK 5.2(b): Which packages depend on reg_constants_pkg and reg_util_pkg
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select referenced_name, name as dependent_object, type as dependent_type
from user_dependencies
where referenced_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
and referenced_type = 'PACKAGE'
order by referenced_name, name, type;
-- user_dependencies lists every object that uses another one, so filtering on the two referenced names shows who depends on them.

-- ===========================================
-- TASK 5.2(c): Recompile registrar_pkg and check it is still VALID
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
alter package registrar_pkg compile body;

select object_name, object_type, status
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;
-- Only the body is recompiled; the specification and the objects that call the package stay as they are.

-- ===========================================
-- TASK 5.2(d): Retire the old standalone Assignment 4 objects
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
-- Step 1: does anything outside the old objects still use them? (it must return no rows)
select name, type, referenced_name
from user_dependencies
where referenced_name in ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
                          'FN_CAN_ENROLL', 'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                          'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
and name not in ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
                 'FN_CAN_ENROLL', 'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                 'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
order by name;
-- The old objects use each other, so those rows are left out with the not in list. Anything left in the result would be a package or other object that still depends on an old routine. Only drop when this returns no rows.

-- Step 2: drop the old standalone functions and procedures
drop function fn_letter_grade;
drop function fn_student_name;
drop function fn_seats_left;
drop function fn_student_average;
drop function fn_can_enroll;
drop procedure pr_log_action;
drop procedure pr_round_score;
drop procedure pr_enroll_student;
drop procedure pr_record_score;
drop procedure pr_recalculate_gpa;
drop procedure pr_recalculate_all_gpas;
drop procedure pr_course_report;
-- Only the twelve objects of the old Registrar Module are dropped; objects from class exercises (like fn_emp_category) are not part of it and stay.

-- Step 3: list the functions and procedures again
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;
