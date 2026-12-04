-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module,
--           defined once (R1, R4-R7, R8, R10)
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min,
--           c_grade_d_min, c_pass_mark,
--           c_min_score, c_max_score, c_round_step,
--           c_gpa_divisor, c_gpa_max, c_min_gpa_500,
--           c_tuition_per_credit,
--           c_student_active, c_enrollment_active,
--           c_act_enroll, c_act_enroll_rejected,
--           c_act_score, c_act_score_rejected,
--           c_act_gpa_update
-- Author  : Melissa Fred | ID: 20251SEN184
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg AS

  -- Letter grade lower bounds (R6)
  c_grade_a_min         CONSTANT NUMBER := 90;
  c_grade_b_min         CONSTANT NUMBER := 80;
  c_grade_c_min         CONSTANT NUMBER := 70;
  c_grade_d_min         CONSTANT NUMBER := 60;

  -- Pass mark (60 = lowest D, because R6 gives F below 60)
  c_pass_mark           CONSTANT NUMBER := 60;

  -- Score range and rounding step (R5)
  c_min_score           CONSTANT NUMBER := 0;
  c_max_score           CONSTANT NUMBER := 100;
  c_round_step          CONSTANT NUMBER := 0.5;

  -- GPA (R7) and 500-level requirement (R4)
  c_gpa_divisor         CONSTANT NUMBER := 25;
  c_gpa_max             CONSTANT NUMBER := 4;
  c_min_gpa_500         CONSTANT NUMBER := 3.0;

  -- Tuition (R10)
  c_tuition_per_credit  CONSTANT NUMBER := 150000;

  -- Status values (R1, R3, R10)
  c_student_active      CONSTANT VARCHAR2(10) := 'Active';
  c_enrollment_active   CONSTANT VARCHAR2(10) := 'Active';

  -- Log action names (R8)
  c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/
SHOW ERRORS PACKAGE reg_constants_pkg