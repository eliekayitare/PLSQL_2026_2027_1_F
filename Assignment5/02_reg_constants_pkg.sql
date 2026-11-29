-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined once
-- Public  : c_grade_a/b/c/d_min, c_pass_mark, c_score_min/max, c_score_step,
--           c_gpa_divisor, c_gpa_max, c_min_gpa_500, c_tuition_per_credit,
--           c_status_active, c_enr_active, c_act_* (5 log action names)
-- Note    : specification only, no body
-- Author  :Uwera Justine | ID: 28866
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
  c_grade_a_min        CONSTANT NUMBER := 90;
  c_grade_b_min        CONSTANT NUMBER := 80;
  c_grade_c_min        CONSTANT NUMBER := 70;
  c_grade_d_min        CONSTANT NUMBER := 60;
  c_pass_mark          CONSTANT NUMBER := 60;
  c_score_min          CONSTANT NUMBER := 0;
  c_score_max          CONSTANT NUMBER := 100;
  c_score_step         CONSTANT NUMBER := 0.5;
  c_gpa_divisor        CONSTANT NUMBER := 25;
  c_gpa_max            CONSTANT NUMBER := 4;
  c_min_gpa_500        CONSTANT NUMBER := 3.0;
  c_tuition_per_credit CONSTANT NUMBER := 150000;
  c_status_active      CONSTANT VARCHAR2(10) := 'Active';  -- student status
  c_enr_active         CONSTANT VARCHAR2(10) := 'Active';  -- enrollment status
  c_act_enroll         CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rej     CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score          CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rej      CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa            CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SHOW ERRORS
