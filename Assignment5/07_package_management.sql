-- ===========================================
-- PHASE 5.2: package management (script for the database administrator)
-- Author : Ishimwe Ghislain | ID: 20251SEN170
-- Note   : the drop statements in part 4 work only once, the objects are gone after that
-- ===========================================
set linesize 200
set pagesize 100
column object_name format a25
column object_type format a14
column status format a8
column source_lines format 999
column name format a25
column type format a14
column referenced_name format a25
column referenced_type format a16

-- ===========================================
-- PART 1: the four packages with status and source lines
-- ===========================================
select o.object_name,
o.object_type,
o.status,
(select count(*)
from user_source s
where s.name = o.object_name
and s.type = o.object_type) as source_lines
from user_objects o
where o.object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
and o.object_type in ('PACKAGE', 'PACKAGE BODY')
order by o.object_name, o.object_type;

-- ===========================================
-- PART 2: which packages depend on reg_constants_pkg and reg_util_pkg
-- ===========================================
select d.referenced_name,
d.name,
d.type,
d.referenced_type
from user_dependencies d
where d.referenced_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
and d.name <> d.referenced_name
order by d.referenced_name, d.name, d.type;

-- ===========================================
-- PART 3: recompile the body of registrar_pkg and check it is still valid
-- ===========================================
alter package registrar_pkg compile body;

select object_name, object_type, status
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;

-- ===========================================
-- PART 4: retire the old standalone assignment 4 functions and procedures
-- ===========================================
-- 4.1 the old objects that exist now
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;

-- 4.2 does any package still use them? this must return no rows
select d.name, d.type, d.referenced_name, d.referenced_type
from user_dependencies d
where d.type in ('PACKAGE', 'PACKAGE BODY')
and d.referenced_type in ('FUNCTION', 'PROCEDURE')
order by d.name, d.referenced_name;

-- 4.3 drop them: procedures first, then functions (fn_square belongs to an earlier assignment, so it stays)
drop procedure pr_course_report;
drop procedure pr_enroll_student;
drop procedure pr_log_action;
drop procedure pr_recalculate_all_gpas;
drop procedure pr_recalculate_gpa;
drop procedure pr_record_score;
drop procedure pr_round_score;

drop function fn_can_enroll;
drop function fn_letter_grade;
drop function fn_seats_left;
drop function fn_student_average;
drop function fn_student_name;

-- 4.4 list again: the old objects are gone
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;

-- the four packages are still valid
select object_name, object_type, status
from user_objects
where object_type in ('PACKAGE', 'PACKAGE BODY')
and object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
order by object_name, object_type;
