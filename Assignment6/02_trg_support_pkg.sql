-- Run after 01_setup_and_baseline.sql
set serveroutput on size unlimited

-- ===========================================
-- PACKAGE : trg_support_pkg (specification)
-- Purpose : error codes, one standard way to raise errors from triggers, and the maintenance-mode switch
-- Public : c_err_* constants, raise_error, set_maintenance_mode, is_maintenance_mode
-- Rules : R1, R3, R4, R5, R6, R9, R10, R11 (the error codes of the rules table)
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package trg_support_pkg is
  c_err_invalid_student    constant pls_integer := -20101;
  c_err_student_not_active constant pls_integer := -20102;
  c_err_course_full        constant pls_integer := -20103;
  c_err_invalid_score      constant pls_integer := -20104;
  c_err_grade_change       constant pls_integer := -20105;
  c_err_course_in_use      constant pls_integer := -20106;
  c_err_capacity_too_low   constant pls_integer := -20107;
  c_err_maintenance_mode   constant pls_integer := -20108;
  c_err_gpa_too_low        constant pls_integer := -20109;

  procedure raise_error (p_code in pls_integer, p_detail in varchar2 default null);
  procedure set_maintenance_mode (p_on in boolean);
  function is_maintenance_mode return boolean;
end trg_support_pkg;
/

-- ===========================================
-- PACKAGE BODY : trg_support_pkg
-- Purpose : implementation; the message texts and the maintenance flag are private
-- Rules : R10 (maintenance flag), error format of all rules
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package body trg_support_pkg is

  -- private flag: can only be changed through set_maintenance_mode (rule R10)
  g_maintenance boolean := false;

  -- error_text (PRIVATE): the standard text of each error code. Params: p_code IN.
  function error_text (p_code in pls_integer) return varchar2 is
  begin
    return case p_code
      when c_err_invalid_student    then 'Invalid student data'
      when c_err_student_not_active then 'Student is not active'
      when c_err_course_full        then 'Course is full'
      when c_err_invalid_score      then 'Invalid score'
      when c_err_grade_change       then 'Grade cannot be changed on its own'
      when c_err_course_in_use      then 'Course is in use'
      when c_err_capacity_too_low   then 'Capacity is lower than the current enrollments'
      when c_err_maintenance_mode   then 'Maintenance mode is on'
      when c_err_gpa_too_low        then 'GPA too low for a 500-level course'
      else 'Unknown error'
    end;
  end error_text;

  -- raise_error: raises the error with the standard text plus the detail. Params: p_code IN, p_detail IN.
  -- Oracle adds the 'ORA-20103: ' prefix by itself, so the message only holds the text and the detail.
  procedure raise_error (p_code in pls_integer, p_detail in varchar2 default null) is
  begin
    raise_application_error(p_code,
      error_text(p_code) || case when p_detail is not null then ': ' || p_detail end);
  end raise_error;

  -- set_maintenance_mode: switches rule R10 on or off. Params: p_on IN.
  procedure set_maintenance_mode (p_on in boolean) is
  begin
    g_maintenance := nvl(p_on, false);
  end set_maintenance_mode;

  -- is_maintenance_mode: true while maintenance mode is on.
  function is_maintenance_mode return boolean is
  begin
    return g_maintenance;
  end is_maintenance_mode;

end trg_support_pkg;
/

-- ===========================================
-- TASK 1.1 TEST: raise_error with two codes, and the Assignment 5 helpers
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
begin
  -- first code: each call is in its own inner block with a handler that compares SQLCODE
  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
  exception
    when others then
      dbms_output.put_line('SQLCODE ' || sqlcode || ' | ' || sqlerrm);
      dbms_output.put_line(case when sqlcode = trg_support_pkg.c_err_course_full then 'PASS' else 'FAIL' end);
  end;

  -- second code, without a detail
  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
  exception
    when others then
      dbms_output.put_line('SQLCODE ' || sqlcode || ' | ' || sqlerrm);
      dbms_output.put_line(case when sqlcode = trg_support_pkg.c_err_invalid_score then 'PASS' else 'FAIL' end);
  end;

  -- maintenance flag: starts FALSE, changes only through the procedure
  dbms_output.put_line('Maintenance at start: ' || case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);
  trg_support_pkg.set_maintenance_mode(true);
  dbms_output.put_line('After set(TRUE): ' || case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);
  trg_support_pkg.set_maintenance_mode(false);
  dbms_output.put_line('After set(FALSE): ' || case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);

  -- the Assignment 5 helpers still work
  dbms_output.put_line('letter_grade(89.5) = ' || reg_util_pkg.letter_grade(89.5) ||
                       ' | letter_grade(90) = ' || reg_util_pkg.letter_grade(90) ||
                       ' | round_score(87.3) = ' || reg_util_pkg.round_score(87.3));
end;
/
-- Each raise_error call sits in its own inner block with a when others handler, so the script keeps running after the error. The test checks that sqlcode equals the constant passed, and that the Assignment 5 helper packages still return the right values (A for 90, 87.5 for 87.3).
