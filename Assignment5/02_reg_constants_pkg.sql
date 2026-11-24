-- Run after 01_setup_and_baseline.sql
set serveroutput on size unlimited

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined once (specification only, no body)
-- Public : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min, c_pass_mark,
--          c_score_min, c_score_max, c_score_step, c_gpa_divisor, c_gpa_max, c_gpa_min_500,
--          c_advanced_digit, c_tuition_per_credit, c_student_active, c_enrollment_active,
--          c_act_enroll, c_act_enroll_rejected, c_act_score, c_act_score_rejected, c_act_gpa_update
-- Rules : R1, R4, R5, R6, R7, R8, R10
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package reg_constants_pkg is
  -- R6: lower bound of each letter grade (anything below the D bound is an F)
  c_grade_a_min constant number := 90;
  c_grade_b_min constant number := 80;
  c_grade_c_min constant number := 70;
  c_grade_d_min constant number := 60;
  c_pass_mark   constant number := 60;

  -- R5: allowed score range and rounding step
  c_score_min  constant number := 0;
  c_score_max  constant number := 100;
  c_score_step constant number := 0.5;

  -- R7: GPA formula (average score / divisor, never above the maximum)
  c_gpa_divisor constant number := 25;
  c_gpa_max     constant number := 4;

  -- R4: 500-level courses (first digit of the number in the course code) need this GPA
  c_advanced_digit constant varchar2(1) := '5';
  c_gpa_min_500    constant number := 3.0;

  -- R10: tuition per credit in RWF
  c_tuition_per_credit constant number := 150000;

  -- R1 and R3: status values used by the module
  c_student_active    constant varchar2(10) := 'Active';
  c_enrollment_active constant varchar2(10) := 'Active';

  -- R8: the five action names allowed in REGISTRAR_LOG
  c_act_enroll          constant varchar2(30) := 'ENROLL';
  c_act_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
  c_act_score           constant varchar2(30) := 'SCORE';
  c_act_score_rejected  constant varchar2(30) := 'SCORE_REJECTED';
  c_act_gpa_update      constant varchar2(30) := 'GPA_UPDATE';
end reg_constants_pkg;
/

-- quick check that the constants can be read from a plsql block
begin
  dbms_output.put_line('Tuition per credit: ' || reg_constants_pkg.c_tuition_per_credit);
  dbms_output.put_line('GPA divisor: ' || reg_constants_pkg.c_gpa_divisor);
end;
/
-- This package has no body because constants carry their value in the specification itself, there is no code to run. If a value such as the tuition rate changes, only this specification is edited and recompiled; the package bodies that use the constant become invalid and get recompiled (automatically on next use, or manually).
