
-- ===========================================
-- ASSIGNMENT 5: PHASE 1
-- PACKAGE: REG_CONSTANTS_PKG
-- Description: Stores shared constants used
-- by the registrar packages.
-- Public elements: Grade boundaries, score
-- rules, GPA rules, tuition, statuses and
-- log action names.
-- ===========================================

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- Grade boundaries
    c_grade_a_min CONSTANT NUMBER := 90;
    c_grade_b_min CONSTANT NUMBER := 80;
    c_grade_c_min CONSTANT NUMBER := 70;
    c_grade_d_min CONSTANT NUMBER := 60;

    -- Score rules
    c_pass_mark CONSTANT NUMBER := 60;
    c_score_min CONSTANT NUMBER := 0;
    c_score_max CONSTANT NUMBER := 100;
    c_rounding_step CONSTANT NUMBER := 0.5;

    -- GPA rules
    c_gpa_divisor CONSTANT NUMBER := 25;
    c_gpa_max CONSTANT NUMBER := 4.00;
    c_500_level_min_gpa CONSTANT NUMBER := 3.00;

    -- Tuition
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Status values
    c_student_active CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    -- Log action names
    c_log_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/
