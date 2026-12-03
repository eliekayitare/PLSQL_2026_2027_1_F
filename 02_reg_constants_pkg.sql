-- ===========================================
-- PACKAGE : reg_constants_pkg   (specification only)   Phase 1
-- Purpose : every fixed value of the Registrar Module, defined once
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--           c_pass_mark, c_score_min, c_score_max, c_round_step,
--           c_gpa_divisor, c_gpa_max, c_advanced_level, c_min_gpa_500,
--           c_tuition_per_credit, c_student_active, c_enrollment_active,
--           c_act_enroll, c_act_enroll_rejected, c_act_score,
--           c_act_score_rejected, c_act_gpa_update
--Names: Manirarora Remy 
-- ID:28949
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
  -- R6: lower bound of each letter grade
  c_grade_a_min         CONSTANT NUMBER := 90;
  c_grade_b_min         CONSTANT NUMBER := 80;
  c_grade_c_min         CONSTANT NUMBER := 70;
  c_grade_d_min         CONSTANT NUMBER := 60;
  c_pass_mark           CONSTANT NUMBER := c_grade_d_min;  -- below D = F

  -- R5: valid score range and rounding step
  c_score_min           CONSTANT NUMBER := 0;
  c_score_max           CONSTANT NUMBER := 100;
  c_round_step          CONSTANT NUMBER := 0.5;

  -- R7: GPA formula
  c_gpa_divisor         CONSTANT NUMBER := 25;
  c_gpa_max             CONSTANT NUMBER := 4;

  -- R4: 500-level courses need a minimum GPA
  c_advanced_level      CONSTANT NUMBER := 500;
  c_min_gpa_500         CONSTANT NUMBER := 3.0;

  -- R10: tuition
  c_tuition_per_credit  CONSTANT NUMBER := 150000;

  -- R1 / R3 / R10: status values used by the module
  c_student_active      CONSTANT VARCHAR2(20) := 'Active';
  c_enrollment_active   CONSTANT VARCHAR2(20) := 'Active';

  -- R8: the five log action names
  c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SHOW ERRORS

-- Quick check: print the constants
BEGIN
  DBMS_OUTPUT.PUT_LINE('Grade bounds A/B/C/D : ' || reg_constants_pkg.c_grade_a_min || '/' ||
    reg_constants_pkg.c_grade_b_min || '/' || reg_constants_pkg.c_grade_c_min || '/' ||
    reg_constants_pkg.c_grade_d_min);
  DBMS_OUTPUT.PUT_LINE('Tuition per credit    : ' || reg_constants_pkg.c_tuition_per_credit);
  DBMS_OUTPUT.PUT_LINE('GPA divisor / max     : ' || reg_constants_pkg.c_gpa_divisor || ' / ' ||
    reg_constants_pkg.c_gpa_max);
END;
/
