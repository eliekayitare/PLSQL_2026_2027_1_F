-- =====================================================================
-- ASSIGNMENT 5 - REGISTRAR MODULE 2.0
-- Phase 5.2: package management
-- Student: Nyange Arnold | ID: 23094
-- File   : 07_package_management.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 120

column object_name format a28
column referenced_name format a28
column referenced_type format a15

-- ====================================================================
-- Part A: USER_OBJECTS - package status and dependency relationships
-- ====================================================================
prompt ===== PART A1: PACKAGE OBJECT STATUS =====
select object_name, object_type, status
from user_objects
where object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                      'REGISTRAR_PKG', 'REPORT_PKG')
order by object_name, object_type;

prompt ===== PART A2: DIRECT DEPENDENCIES (USER_DEPENDENCIES) =====
select name, type, referenced_name, referenced_type
from user_dependencies
where name in ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
  and referenced_owner = user
  and referenced_type in ('PACKAGE', 'TABLE')
order by name, referenced_type, referenced_name;

-- ====================================================================
-- Part B: packages are stored in the DB, not recompiled from disk
-- call a package, then show it is still VALID without running a file
-- ====================================================================
prompt ===== PART B: CALL PACKAGE, THEN CONFIRM IT IS STORED =====
select reg_util_pkg.format_rwf(150000) as sample_call
from dual;

select object_name, object_type, status
from user_objects
where object_name = 'REG_UTIL_PKG'
order by object_type;

-- ====================================================================
-- Part C: controlled spec change -> dependent body becomes INVALID
-- remove a function from the spec, show INVALID, then restore
-- ====================================================================
prompt ===== PART C1: REMOVE FORMAT_RWF FROM REG_UTIL_PKG SPEC =====
create or replace package reg_util_pkg is
   function letter_grade(p_score in number) return varchar2;
   function round_score(p_score in number) return number;
   function student_name(p_student_id in number) return varchar2;
   function student_name(p_first_name in varchar2,
                         p_last_name  in varchar2) return varchar2;
   function seats_left(p_course_id in number) return number;
   function seats_left(p_course_code in varchar2) return number;
end reg_util_pkg;
/

prompt ===== PART C2: AFFECTED BODIES NOW INVALID =====
select object_name, object_type, status
from user_objects
where object_name in ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
order by object_name, object_type;

prompt ===== PART C3: RESTORE THE REAL SPEC AND RECOMPILE =====
create or replace package reg_util_pkg is
   function letter_grade(p_score in number) return varchar2;
   function round_score(p_score in number) return number;
   function student_name(p_student_id in number) return varchar2;
   function student_name(p_first_name in varchar2,
                         p_last_name  in varchar2) return varchar2;
   function seats_left(p_course_id in number) return number;
   function seats_left(p_course_code in varchar2) return number;
   function format_rwf(p_amount in number) return varchar2;
end reg_util_pkg;
/

alter package reg_util_pkg compile body;
alter package registrar_pkg compile body;
alter package report_pkg compile body;

prompt ===== PART C4: ALL VALID AGAIN =====
select object_name, object_type, status
from user_objects
where object_name in ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
order by object_name, object_type;

-- ====================================================================
-- Part D: retire the old standalone A4 objects
-- The block only ignores ORA-04043 (object does not exist), so the
-- script can be run again after the objects have already been retired.
-- ====================================================================
prompt ===== PART D1: DROP OLD STANDALONE ROUTINES =====
declare
   procedure drop_object(p_type in varchar2, p_name in varchar2) is
   begin
      execute immediate 'drop ' || p_type || ' ' || p_name;
      dbms_output.put_line('Dropped ' || p_type || ' ' || p_name);
   exception
      when others then
         if sqlcode = -4043 then
            dbms_output.put_line('Already absent: ' || p_type || ' ' || p_name);
         else
            raise;
         end if;
   end;
begin
   drop_object('function',  'fn_letter_grade');
   drop_object('function',  'fn_seats_left');
   drop_object('function',  'fn_student_name');
   drop_object('function',  'fn_can_enroll');
   drop_object('function',  'fn_student_average');
   drop_object('procedure', 'pr_round_score');
   drop_object('procedure', 'pr_log_action');
   drop_object('procedure', 'pr_enroll_student');
   drop_object('procedure', 'pr_record_score');
   drop_object('procedure', 'pr_recalculate_gpa');
   drop_object('procedure', 'pr_recalculate_all_gpas');
   drop_object('procedure', 'pr_course_report');
end;
/

prompt ===== PART D2: CONFIRM OLD ROUTINES ARE GONE =====
select object_name, object_type
from user_objects
where object_name in (
   'FN_LETTER_GRADE', 'FN_SEATS_LEFT', 'FN_STUDENT_NAME',
   'FN_CAN_ENROLL', 'FN_STUDENT_AVERAGE', 'PR_ROUND_SCORE',
   'PR_LOG_ACTION', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
   'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
)
order by object_type, object_name;

prompt ===== PART D3: WHAT REMAINS =====
select object_name, object_type, status
from user_objects
where object_type in ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
order by object_type, object_name;
