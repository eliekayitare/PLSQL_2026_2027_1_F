-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : defines once every fixed value of the Registrar Module
--  (specification only, no body)
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
-- c_pass_mark, c_min_score, c_max_score, c_score_step,
-- c_gpa_divisor, c_gpa_max, c_gpa_decimals,
-- c_min_gpa_advanced, c_advanced_level,
--  c_tuition_per_credit,
-- c_student_active, c_enrollment_active,
-- c_act_enroll, c_act_enroll_rejected, c_act_score,
--  c_act_score_rejected, c_act_gpa_update
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
SET SERVEROUTPUT ON
CREATE OR REPLACE PACKAGE reg_constants_pkg AS c_grade_a_min CONSTANT NUMBER := 90;
c_grade_b_min CONSTANT NUMBER := 80;
c_grade_c_min CONSTANT NUMBER := 70;
c_grade_d_min CONSTANT NUMBER := 60;
c_pass_mark CONSTANT NUMBER := c_grade_d_min;
c_min_score CONSTANT NUMBER := 0;
c_max_score CONSTANT NUMBER := 100;
c_score_step CONSTANT NUMBER := 0.5;
c_gpa_divisor CONSTANT NUMBER := 25;
c_gpa_max CONSTANT NUMBER := 4;
c_gpa_decimals CONSTANT NUMBER := 2;
c_min_gpa_advanced CONSTANT NUMBER := 3.0;
c_advanced_level CONSTANT VARCHAR2(1) := '5';
c_tuition_per_credit CONSTANT NUMBER := 150000;
c_student_active CONSTANT VARCHAR2(10) := 'Active';
c_enrollment_active CONSTANT VARCHAR2(10) := 'Active';
c_act_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
c_act_score CONSTANT VARCHAR2(30) := 'SCORE';
c_act_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
c_act_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SELECT object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';
BEGIN DBMS_OUTPUT.PUT_LINE(
    'Grade A starts at : ' || reg_constants_pkg.c_grade_a_min
);
DBMS_OUTPUT.PUT_LINE(
    'Grade D starts at : ' || reg_constants_pkg.c_grade_d_min
);
DBMS_OUTPUT.PUT_LINE(
    'Score range : ' || reg_constants_pkg.c_min_score || ' to ' || reg_constants_pkg.c_max_score
);
DBMS_OUTPUT.PUT_LINE(
    'Tuition per credit: ' || reg_constants_pkg.c_tuition_per_credit
);
DBMS_OUTPUT.PUT_LINE(
    'Log action 1   : ' || reg_constants_pkg.c_act_enroll
);
END;
/