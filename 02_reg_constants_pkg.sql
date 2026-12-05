-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : one definition of each fixed registrar business value (R1-R10)
-- Public  : all c_ constants below
-- Author  : Kenny Niyonshuti | ID: 29367
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
  c_grade_a CONSTANT NUMBER := 90;
  c_grade_b CONSTANT NUMBER := 80;
  c_grade_c CONSTANT NUMBER := 70;
  c_grade_d CONSTANT NUMBER := 60;
  c_pass_mark CONSTANT NUMBER := 60;
  c_score_min CONSTANT NUMBER := 0;
  c_score_max CONSTANT NUMBER := 100;
  c_score_step CONSTANT NUMBER := 0.5;
  c_gpa_divisor CONSTANT NUMBER := 25;
  c_gpa_max CONSTANT NUMBER := 4;
  c_advanced_gpa_min CONSTANT NUMBER := 3.0;
  c_advanced_level CONSTANT VARCHAR2(1) := '5';
  c_tuition_per_credit CONSTANT NUMBER := 150000;
  c_student_active CONSTANT VARCHAR2(20) := 'Active';
  c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';
  c_action_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
  c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_action_score CONSTANT VARCHAR2(30) := 'SCORE';
  c_action_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_action_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SHOW ERRORS PACKAGE reg_constants_pkg
