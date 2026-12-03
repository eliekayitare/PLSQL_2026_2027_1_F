/*
PACKAGE: reg_constants_pkg
Purpose: Centralized constants for Registrar Module 2.0 business rules,
         statuses, and audit log actions (R1-R10).
Public : All c_* constants
Author : Umwali Karima Belyse  ID: 28963
*/
CREATE OR REPLACE PACKAGE reg_constants_pkg AS
    -- Grade lower bounds and passing threshold (R5, R6)
    c_grade_a_min     CONSTANT NUMBER       := 90;
    c_grade_b_min     CONSTANT NUMBER       := 80;
    c_grade_c_min     CONSTANT NUMBER       := 70;
    c_grade_d_min     CONSTANT NUMBER       := 60;
    c_pass_mark       CONSTANT NUMBER       := 60;

    -- Score bounds and rounding step (R5)
    c_score_min       CONSTANT NUMBER       := 0;
    c_score_max       CONSTANT NUMBER       := 100;
    c_score_step      CONSTANT NUMBER       := 0.5;

    -- GPA calculation and course-level eligibility thresholds (R4, R7)
    c_gpa_divisor     CONSTANT NUMBER       := 25;
    c_gpa_max         CONSTANT NUMBER       := 4;
    c_min_gpa_500     CONSTANT NUMBER       := 3.0;
    c_level_500_min   CONSTANT NUMBER       := 500;

    -- Tuition rate per credit in RWF (R10)
    c_tuition_per_cr  CONSTANT NUMBER       := 150000;

    -- Status values
    c_status_active   CONSTANT VARCHAR2(20) := 'Active';

    -- REGISTRAR_LOG action values (R8)
    c_act_enroll      CONSTANT VARCHAR2(30) := 'ENROLL';
    c_act_enroll_rej  CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_act_score       CONSTANT VARCHAR2(30) := 'SCORE';
    c_act_score_rej   CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_act_gpa_update  CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
