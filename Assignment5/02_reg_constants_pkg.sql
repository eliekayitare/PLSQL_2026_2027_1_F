-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : Single home for every fixed value of the Registrar module
--           (grade bounds, score rules, GPA rules, tuition rate,
--            status values, log action names)
-- Public  : c_grade_a, c_grade_b, c_grade_c, c_grade_d, c_pass_mark,
--           c_score_min, c_score_max, c_round_step,
--           c_gpa_divisor, c_gpa_max, c_gpa_min_500,
--           c_tuition_per_credit, c_status_active,
--           c_log_enroll, c_log_enroll_rej, c_log_score,
--           c_log_score_rej, c_log_gpa_update
-- Note    : Specification only - no body is needed because it
--           contains constants and no executable code.
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
   -- Letter grade lower bounds (R6)
   c_grade_a CONSTANT NUMBER := 90;
   c_grade_b CONSTANT NUMBER := 80;
   c_grade_c CONSTANT NUMBER := 70;
   c_grade_d CONSTANT NUMBER := 60;

   -- Pass mark
   c_pass_mark CONSTANT NUMBER := 60;

   -- Score range and rounding step (R5)
   c_score_min  CONSTANT NUMBER := 0;
   c_score_max  CONSTANT NUMBER := 100;
   c_round_step CONSTANT NUMBER := 0.5;

   -- GPA rules (R7)
   c_gpa_divisor CONSTANT NUMBER := 25;
   c_gpa_max     CONSTANT NUMBER := 4;

   -- Minimum GPA for 500-level courses (R4)
   c_gpa_min_500 CONSTANT NUMBER := 3.0;

   -- Tuition per credit in RWF (R10)
   c_tuition_per_credit CONSTANT NUMBER := 150000;

   -- Status values (R1, R3, R10)
   c_status_active CONSTANT VARCHAR2(20) := 'Active';

   -- Log action names (R8)
   c_log_enroll     CONSTANT VARCHAR2(30) := 'ENROLL';
   c_log_enroll_rej CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
   c_log_score      CONSTANT VARCHAR2(30) := 'SCORE';
   c_log_score_rej  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
   c_log_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SHOW ERRORS PACKAGE reg_constants_pkg

PROMPT ===== reg_constants_pkg STATUS =====
SELECT OBJECT_NAME, OBJECT_TYPE, STATUS
  FROM USER_OBJECTS
 WHERE OBJECT_NAME = 'REG_CONSTANTS_PKG';

-- Quick check that the constants can be read
SET SERVEROUTPUT ON
BEGIN
   DBMS_OUTPUT.PUT_LINE('Tuition per credit: ' || reg_constants_pkg.c_tuition_per_credit);
   DBMS_OUTPUT.PUT_LINE('Active status     : ' || reg_constants_pkg.c_status_active);
END;
/