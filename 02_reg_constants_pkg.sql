NAMES:UWASE QUESIE
ID:29208

-- ===================================
-- PACKAGE : reg_constants_pkg
-- Purpose : Phase 1 - Fixed values and constants (R1-R10)
-- Public  : All c_* constants
-- Author  : [Your Name] | ID: [Your ID]
-- ===================================

CREATE OR REPLACE PACKAGE reg_constants_pkg IS
  c_grade_a_lower       CONSTANT NUMBER := 90;
  c_grade_b_lower       CONSTANT NUMBER := 80;
  c_grade_c_lower       CONSTANT NUMBER := 70;
  c_grade_d_lower       CONSTANT NUMBER := 60;
  c_pass_mark           CONSTANT NUMBER := 60;

  c_score_min           CONSTANT NUMBER := 0;
  c_score_max           CONSTANT NUMBER := 100;
  c_score_round_step    CONSTANT NUMBER := 0.5;

  c_gpa_divisor         CONSTANT NUMBER := 25;
  c_gpa_max             CONSTANT NUMBER := 4.00;
  c_gpa_min_500         CONSTANT NUMBER := 3.0;

  c_tuition_per_credit  CONSTANT NUMBER := 150000;

  c_status_active       CONSTANT VARCHAR2(20) := 'Active';

  c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
  c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
  c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/