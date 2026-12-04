-- =====================================================================
-- ASSIGNMENT 6 - DATABASE TRIGGERS
-- Phase 1: trg_support_pkg (errors and maintenance mode)
-- Student: Nyange Arnold | ID: 23094
-- File   : 02_trg_support_pkg.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 120

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : one place for trigger error codes, error messages, and the
--           maintenance-mode flag
-- Public  : all c_err_* constants, raise_error,
--           set_maintenance_mode, is_maintenance_mode
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace package trg_support_pkg is

   c_err_invalid_student     constant pls_integer := -20101;
   c_err_student_not_active  constant pls_integer := -20102;
   c_err_course_full         constant pls_integer := -20103;
   c_err_invalid_score       constant pls_integer := -20104;
   c_err_grade_change        constant pls_integer := -20105;
   c_err_course_in_use       constant pls_integer := -20106;
   c_err_capacity_too_low    constant pls_integer := -20107;
   c_err_maintenance_mode    constant pls_integer := -20108;
   c_err_gpa_too_low         constant pls_integer := -20109;

   -- -------------------------------------------
   -- PURPOSE : raise one trigger error with a standard message
   -- PARAMS  : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
   -- RULES   : every trigger calls this instead of typing -20xxx
   -- -------------------------------------------
   procedure raise_error(p_code   in pls_integer,
                         p_detail in varchar2 default null);

   -- -------------------------------------------
   -- PURPOSE : switch maintenance mode on or off for this session
   -- PARAMS  : p_on IN BOOLEAN
   -- RULES   : R10
   -- -------------------------------------------
   procedure set_maintenance_mode(p_on in boolean);

   -- -------------------------------------------
   -- PURPOSE : report whether maintenance mode is on
   -- RETURNS : BOOLEAN
   -- RULES   : R10
   -- -------------------------------------------
   function is_maintenance_mode return boolean;
end trg_support_pkg;
/

-- ===========================================
-- PACKAGE BODY: trg_support_pkg
-- ===========================================
create or replace package body trg_support_pkg is

   v_maintenance_mode boolean := false;

   -- -------------------------------------------
   -- PURPOSE : standard message for each trigger error code
   -- PARAMS  : p_code IN PLS_INTEGER
   -- RULES   : private helper for raise_error
   -- -------------------------------------------
   function error_message(p_code in pls_integer) return varchar2 is
   begin
      return case p_code
                when c_err_invalid_student    then 'Invalid student data'
                when c_err_student_not_active then 'Student is not active'
                when c_err_course_full        then 'Course is full'
                when c_err_invalid_score      then 'Invalid score'
                when c_err_grade_change       then 'Grade can only change when score changes'
                when c_err_course_in_use      then 'Course still has enrollments'
                when c_err_capacity_too_low   then 'Capacity is below active enrollment count'
                when c_err_maintenance_mode   then 'Maintenance mode is on'
                when c_err_gpa_too_low        then 'GPA too low for a 500-level course'
                else 'Unknown trigger error'
             end;
   end error_message;

   -- -------------------------------------------
   -- PURPOSE : raise one trigger error with a standard message
   -- PARAMS  : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
   -- RULES   : R1-R11
   -- -------------------------------------------
   procedure raise_error(p_code   in pls_integer,
                         p_detail in varchar2 default null) is
      v_message varchar2(400) := error_message(p_code);
   begin
      if p_detail is not null then
         v_message := v_message || ': ' || p_detail;
      end if;

      raise_application_error(p_code, v_message);
   end raise_error;

   -- -------------------------------------------
   -- PURPOSE : switch maintenance mode on or off for this session
   -- PARAMS  : p_on IN BOOLEAN
   -- RULES   : R10
   -- -------------------------------------------
   procedure set_maintenance_mode(p_on in boolean) is
   begin
      v_maintenance_mode := p_on;
   end set_maintenance_mode;

   -- -------------------------------------------
   -- PURPOSE : report whether maintenance mode is on
   -- RETURNS : BOOLEAN
   -- RULES   : R10
   -- -------------------------------------------
   function is_maintenance_mode return boolean is
   begin
      return v_maintenance_mode;
   end is_maintenance_mode;
end trg_support_pkg;
/

-- ---------------------------------------------------------------------
-- Proof that the package works before any trigger uses it.
-- ---------------------------------------------------------------------
prompt ===== PHASE 1: TRIGGER ERROR CODES AND MAINTENANCE MODE =====
declare
   v_pass number := 0;
   v_fail number := 0;
begin
   begin
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                  'CS202 has 25 of 25 seats taken');
   exception
      when others then
         dbms_output.put_line('course full -> SQLCODE ' || sqlcode
                              || ' | ' || sqlerrm);
         if sqlcode = trg_support_pkg.c_err_course_full then
            dbms_output.put_line('PASS: c_err_course_full matches SQLCODE');
            v_pass := v_pass + 1;
         else
            dbms_output.put_line('FAIL: c_err_course_full does not match');
            v_fail := v_fail + 1;
         end if;
   end;

   begin
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                  'email has no @');
   exception
      when others then
         dbms_output.put_line('invalid student -> SQLCODE ' || sqlcode
                              || ' | ' || sqlerrm);
         if sqlcode = trg_support_pkg.c_err_invalid_student then
            dbms_output.put_line('PASS: c_err_invalid_student matches SQLCODE');
            v_pass := v_pass + 1;
         else
            dbms_output.put_line('FAIL: c_err_invalid_student does not match');
            v_fail := v_fail + 1;
         end if;
   end;

   if not trg_support_pkg.is_maintenance_mode then
      dbms_output.put_line('PASS: maintenance mode starts off');
      v_pass := v_pass + 1;
   else
      dbms_output.put_line('FAIL: maintenance mode starts on');
      v_fail := v_fail + 1;
   end if;

   trg_support_pkg.set_maintenance_mode(true);
   if trg_support_pkg.is_maintenance_mode then
      dbms_output.put_line('PASS: maintenance mode switched on');
      v_pass := v_pass + 1;
   else
      dbms_output.put_line('FAIL: maintenance mode did not switch on');
      v_fail := v_fail + 1;
   end if;

   trg_support_pkg.set_maintenance_mode(false);
   if not trg_support_pkg.is_maintenance_mode then
      dbms_output.put_line('PASS: maintenance mode switched off');
      v_pass := v_pass + 1;
   else
      dbms_output.put_line('FAIL: maintenance mode did not switch off');
      v_fail := v_fail + 1;
   end if;

   dbms_output.put_line('reuse A5 helpers: round_score(87.3)='
                        || reg_util_pkg.round_score(87.3)
                        || ', letter_grade(87.5)='
                        || reg_util_pkg.letter_grade(
                              reg_util_pkg.round_score(87.3)));
   dbms_output.put_line('checks passed=' || v_pass || ' failed=' || v_fail);
end;
/

prompt ===== PHASE 1: PACKAGE STATUS =====
select object_name, object_type, status
from user_objects
where object_name = 'TRG_SUPPORT_PKG'
order by object_type;
