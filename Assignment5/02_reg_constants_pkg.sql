SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : holds every fixed value of the Registrar Module in one
--           place (specification only, there is no body)
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--           c_pass_mark, c_min_score, c_max_score, c_round_step,
--           c_gpa_divisor, c_gpa_max, c_gpa_decimals, c_advanced_level,
--           c_min_gpa_500, c_tuition_per_credit, c_student_active,
--           c_enrollment_active, c_act_enroll, c_act_enroll_rejected,
--           c_act_score, c_act_score_rejected, c_act_gpa_update
-- Rules   : R1, R3, R4, R5, R6, R7, R8, R10
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

-- R6: lower bound of each letter grade
c_grade_a_min        CONSTANT NUMBER := 90;
c_grade_b_min        CONSTANT NUMBER := 80;
c_grade_c_min        CONSTANT NUMBER := 70;
c_grade_d_min        CONSTANT NUMBER := 60;

-- pass mark (the lowest passing score, same as the D boundary)
c_pass_mark          CONSTANT NUMBER := 60;

-- R5: score range and rounding step
c_min_score          CONSTANT NUMBER := 0;
c_max_score          CONSTANT NUMBER := 100;
c_round_step         CONSTANT NUMBER := 0.5;

-- R7: GPA formula
c_gpa_divisor        CONSTANT NUMBER := 25;
c_gpa_max            CONSTANT NUMBER := 4;
c_gpa_decimals       CONSTANT NUMBER := 2;

-- R4: 500-level courses need a minimum GPA
c_advanced_level     CONSTANT NUMBER := 5;
c_min_gpa_500        CONSTANT NUMBER := 3.0;

-- R10: tuition rate in RWF per credit
c_tuition_per_credit CONSTANT NUMBER := 150000;

-- R1, R3: status values used by the module
c_student_active     CONSTANT VARCHAR2(20) := 'Active';
c_enrollment_active  CONSTANT VARCHAR2(20) := 'Active';

-- R8: the five action names of REGISTRAR_LOG
c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/

-- -------------------------------------------
-- Proof: the constants can be read from PL/SQL
-- -------------------------------------------
BEGIN
DBMS_OUTPUT.PUT_LINE('Grade A starts at   : ' || reg_constants_pkg.c_grade_a_min);
DBMS_OUTPUT.PUT_LINE('Tuition per credit  : ' || reg_constants_pkg.c_tuition_per_credit);
DBMS_OUTPUT.PUT_LINE('Active status value : ' || reg_constants_pkg.c_student_active);
DBMS_OUTPUT.PUT_LINE('Log action (enroll) : ' || reg_constants_pkg.c_act_enroll);
END;
/

-- -------------------------------------------
-- Proof: only a PACKAGE row exists, there is no PACKAGE BODY
-- -------------------------------------------
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG'
ORDER BY object_type;