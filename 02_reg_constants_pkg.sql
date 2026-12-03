-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module (R1-R10)
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min,
--           c_grade_d_min, c_pass_mark, c_score_min, c_score_max,
--           c_score_step, c_gpa_divisor, c_gpa_max, c_min_gpa_500,
--           c_tuition_per_credit, c_student_active,
--           c_enrollment_active, c_act_enroll, c_act_enroll_rejected,
--           c_act_score, c_act_score_rejected, c_act_gpa_update
-- Author  : UTAMURIZA UWASE Sandrine | ID: 24803
-- ===========================================
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE reg_constants_pkg AS
  c_grade_a_min         CONSTANT NUMBER       := 90;
  c_grade_b_min         CONSTANT NUMBER       := 80;
  c_grade_c_min         CONSTANT NUMBER       := 70;
  c_grade_d_min         CONSTANT NUMBER       := 60;
  c_pass_mark           CONSTANT NUMBER       := 60;
  c_score_min           CONSTANT NUMBER       := 0;
  c_score_max           CONSTANT NUMBER       := 100;
  c_score_step          CONSTANT NUMBER       := 0.5;
  c_gpa_divisor         CONSTANT NUMBER       := 25;
  c_gpa_max             CONSTANT NUMBER       := 4;
  c_min_gpa_500         CONSTANT NUMBER       := 3.0;
  c_tuition_per_credit  CONSTANT NUMBER       := 150000;
  c_student_active      CONSTANT VARCHAR2(20) := 'Active';
  c_enrollment_active   CONSTANT VARCHAR2(20) := 'Active';
  c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
  c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
  c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SHOW ERRORS PACKAGE reg_constants_pkg

-- Status check: expect one PACKAGE row, VALID, and no PACKAGE BODY row
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_CONSTANTS_PKG';


BEGIN
  DBMS_OUTPUT.PUT_LINE('tuition rate : ' || reg_constants_pkg.c_tuition_per_credit);
  DBMS_OUTPUT.PUT_LINE('gpa divisor  : ' || reg_constants_pkg.c_gpa_divisor);
  DBMS_OUTPUT.PUT_LINE('active status: ' || reg_constants_pkg.c_student_active);
END;
/