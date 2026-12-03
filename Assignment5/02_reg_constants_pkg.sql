-- ===========================================
-- PACKAGE : reg_constants_pkg   (Phase 1)
-- Purpose : every fixed value of the Registrar Module, defined once
--           (grade bounds R6, score range R5, GPA formula R7,
--            500-level minimum GPA R4, tuition rate R10,
--            status values R1/R3, log action names R8)
-- Public  : constants only (c_...), no routines, so no body
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

  -- R6 letter grades: lower bound of each grade
  c_grade_a_min      CONSTANT NUMBER := 90;
  c_grade_b_min      CONSTANT NUMBER := 80;
  c_grade_c_min      CONSTANT NUMBER := 70;
  c_grade_d_min      CONSTANT NUMBER := 60;
  c_pass_mark        CONSTANT NUMBER := 60;   -- below this is F

  c_grade_a          CONSTANT VARCHAR2(1) := 'A';
  c_grade_b          CONSTANT VARCHAR2(1) := 'B';
  c_grade_c          CONSTANT VARCHAR2(1) := 'C';
  c_grade_d          CONSTANT VARCHAR2(1) := 'D';
  c_grade_f          CONSTANT VARCHAR2(1) := 'F';

  -- R5 score range and rounding step
  c_score_min        CONSTANT NUMBER := 0;
  c_score_max        CONSTANT NUMBER := 100;
  c_score_step       CONSTANT NUMBER := 0.5;

  -- R7 GPA formula
  c_gpa_divisor      CONSTANT NUMBER := 25;
  c_gpa_max          CONSTANT NUMBER := 4;
  c_gpa_decimals     CONSTANT NUMBER := 2;

  -- R4 500-level courses
  c_level_500        CONSTANT NUMBER := 500;
  c_min_gpa_500      CONSTANT NUMBER := 3.0;

  -- R10 tuition
  c_tuition_per_credit CONSTANT NUMBER := 150000;

  -- R1 / R3 status values
  c_student_active   CONSTANT VARCHAR2(20) := 'Active';
  c_enroll_active    CONSTANT VARCHAR2(20) := 'Active';

  -- R8 log action names
  c_act_enroll           CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rejected  CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score            CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rejected   CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa_update       CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/
SHOW ERRORS PACKAGE reg_constants_pkg

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_CONSTANTS_PKG';
