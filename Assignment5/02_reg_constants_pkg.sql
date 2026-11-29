-- PACKAGE: reg_constants_pkg
-- Purpose: Centralized constants for grades, scoring, GPA, tuition, status, and log actions (R1-R10)
-- Public : c_grade_a, c_grade_b, c_grade_c, c_grade_d, c_pass_mark, c_min_score, c_max_score,
--          c_round_step, c_gpa_divisor, c_max_gpa, c_min_gpa_500, c_tuition_per_credit,
--          c_status_active, c_act_enroll, c_act_enroll_rej, c_act_score, c_act_score_rej, c_act_gpa
-- Author : Tuyumvire Elissa | ID: 29736

CREATE OR REPLACE PACKAGE reg_constants_pkg IS
    c_grade_a            CONSTANT NUMBER := 90;
    c_grade_b            CONSTANT NUMBER := 80;
    c_grade_c            CONSTANT NUMBER := 70;
    c_grade_d            CONSTANT NUMBER := 60;
    c_pass_mark          CONSTANT NUMBER := 60;

    c_min_score          CONSTANT NUMBER := 0;
    c_max_score          CONSTANT NUMBER := 100;
    c_round_step         CONSTANT NUMBER := 0.5;

    c_gpa_divisor        CONSTANT NUMBER := 25;
    c_max_gpa            CONSTANT NUMBER := 4.00;
    c_min_gpa_500        CONSTANT NUMBER := 3.0;

    c_tuition_per_credit CONSTANT NUMBER := 150000;
    c_status_active      CONSTANT VARCHAR2(20) := 'Active';

    c_act_enroll         CONSTANT VARCHAR2(30) := 'ENROLL';
    c_act_enroll_rej     CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_act_score          CONSTANT VARCHAR2(30) := 'SCORE';
    c_act_score_rej      CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_act_gpa            CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REG_CONSTANTS_PKG';