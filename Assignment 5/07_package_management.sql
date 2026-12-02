--===============================================
-- Phase 5: Package Management
--===============================================
set serveroutput on;

select
    object_name,
    object_type,
    status
from user_objects
where object_type in ('PACKAGE', 'PACKAGE BODY')
and object_name in (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
order by object_name, object_type;

--- the number of source lines
select
    name,
    type,
    count(*) as total_lines
from user_source
where name in (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
group by name, type
order by name, type;

-- package dependencies
select
    name as dependent_package,
    type,
    referenced_name,
    referenced_type
from user_dependencies
where referenced_name in (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG'
)
order by referenced_name, name;

alter package registrar_pkg compile body;

-- status
select
    object_name,
    object_type,
    status
from user_objects
where object_name = 'REGISTRAR_PKG';

-- list old functions and procedures
select
    object_name,
    object_type,
    status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;

-- =================================
select
    name,
    type,
    referenced_name,
    referenced_type
from user_dependencies
where referenced_type in ('FUNCTION', 'PROCEDURE')
order by referenced_name;

--- drop old functions and procedures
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

-- list database objects again
select
    object_name,
    object_type,
    status
from user_objects
where object_type in (
    'PACKAGE',
    'PACKAGE BODY',
    'FUNCTION',
    'PROCEDURE'
)
order by object_type, object_name;