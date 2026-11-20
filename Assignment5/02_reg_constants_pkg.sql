-- ===========================================
-- PACKAGE : reg_constants_pkg (specification only)
-- Purpose : every fixed value of the Registrar Module
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
-- c_pass_mark, c_score_min, c_score_max, c_score_step,
-- c_gpa_divisor, c_gpa_max, c_gpa_decimals, c_min_gpa_advanced,
-- c_advanced_level, c_tuition_per_credit,
-- c_student_active, c_enroll_active, c_act_* (5 log actions)
-- Author  : Carmel Niyokwozogorwa | ID: 29559
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
  c_grade_a_min CONSTANT NUMBER := 90;
  c_grade_b_min CONSTANT NUMBER := 80;
  c_grade_c_min CONSTANT NUMBER := 70;
  c_grade_d_min CONSTANT NUMBER := 60;
  c_pass_mark CONSTANT NUMBER := 60;
  c_score_min CONSTANT NUMBER := 0;
  c_score_max CONSTANT NUMBER := 100;
  c_score_step CONSTANT NUMBER := 0.5;
  c_gpa_divisor CONSTANT NUMBER := 25;
  c_gpa_max CONSTANT NUMBER := 4;
  c_gpa_decimals CONSTANT PLS_INTEGER := 2;
  c_min_gpa_advanced CONSTANT NUMBER := 3.0;
  c_advanced_level CONSTANT NUMBER := 500;
  c_tuition_per_credit CONSTANT NUMBER := 150000;
  c_student_active CONSTANT VARCHAR2(10) := 'Active';
  c_enroll_active CONSTANT VARCHAR2(10) := 'Active';
  c_act_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rej CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rej CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

-- test the constants
SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE('A from      : ' || reg_constants_pkg.c_grade_a_min);
    DBMS_OUTPUT.PUT_LINE('Pass mark   : ' || reg_constants_pkg.c_pass_mark);
    DBMS_OUTPUT.PUT_LINE('Score step  : ' || reg_constants_pkg.c_score_step);
    DBMS_OUTPUT.PUT_LINE('GPA divisor : ' || reg_constants_pkg.c_gpa_divisor);
    DBMS_OUTPUT.PUT_LINE('Min GPA 500 : ' || reg_constants_pkg.c_min_gpa_advanced);
    DBMS_OUTPUT.PUT_LINE('Tuition     : ' || reg_constants_pkg.c_tuition_per_credit);
    DBMS_OUTPUT.PUT_LINE('Status      : ' || reg_constants_pkg.c_student_active);
    DBMS_OUTPUT.PUT_LINE('Log action  : ' || reg_constants_pkg.c_act_enroll);
END;
/