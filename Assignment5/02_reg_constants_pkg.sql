/*
  NAMES: SEZERANO Pacific 
  ID: 29732
  PL/SQL ASSIGNMENT5*/
  
  -- PHASE 1: reg_constants_pkg

SET SERVEROUTPUT ON;
SET VERIFY OFF;

create or replace package reg_constants_pkg is

-- Grade lower bounds (R6)
c_grade_a constant number := 90;
c_grade_b constant number := 80;
c_grade_c constant number := 70;
c_grade_d constant number := 60;

    -- Passing mark
c_pass_mark constant number := 60;

-- Score limits and rounding (R5)
c_min_score constant number:= 0;
c_max_score constant number:= 100;
c_round_step constant number:= 0.5;

-- GPA values
c_gpa_divisor constant number:= 25;
c_gpa_max constant number := 4;
c_500_level_min_gpa constant number := 3.0;

-- Tuition
c_tuition_per_credit constant number:=150000;

-- Status values
c_student_active constant varchar2 (20):= 'Active';
c_enrollment_active constant varchar2 (20):= 'Active';

-- Registrar log actions
c_log_enroll  constant varchar2 (30) := 'enroll';
c_log_enroll_rejected constant varchar2 (30):= 'enroll_rejected';
c_log_score constant varchar2 (30) := 'score';
c_log_score_rejected  constant varchar2 (30) := 'score_rejected';
c_log_gpa_update  constant varchar2 (30) := 'gpa_update';

end reg_constants_pkg;
/

-- TEST
begin
dbms_output.put_line('Grade A: ' || reg_constants_pkg.c_grade_a);
dbms_output.put_line('Pass mark: ' || reg_constants_pkg.c_pass_mark);
dbms_output.put_line('Tuition per credit: ' || reg_constants_pkg.c_tuition_per_credit);
end;
/

