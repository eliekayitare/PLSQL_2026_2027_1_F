-- =============================================================================
-- PACKAGE : reg_constants_pkg
-- Purpose : Central repository of all fixed business rule constants (R1-R10)
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--           c_pass_mark, c_score_min, c_score_max, c_round_step,
--           c_gpa_divisor, c_gpa_max, c_min_gpa_500, c_tuition_per_credit,
--           c_status_active, c_log_enroll, c_log_enroll_rejected,
--           c_log_score, c_log_score_rejected, c_log_gpa_update
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

    -- Letter grade lower bounds (R6)
    c_grade_a_min        CONSTANT NUMBER := 90;
    c_grade_b_min        CONSTANT NUMBER := 80;
    c_grade_c_min        CONSTANT NUMBER := 70;
    c_grade_d_min        CONSTANT NUMBER := 60;
    c_pass_mark          CONSTANT NUMBER := 60;

    -- Score validation and rounding (R5)
    c_score_min          CONSTANT NUMBER := 0;
    c_score_max          CONSTANT NUMBER := 100;
    c_round_step         CONSTANT NUMBER := 0.5;

    -- GPA calculation parameters (R7)
    c_gpa_divisor        CONSTANT NUMBER := 25;
    c_gpa_max            CONSTANT NUMBER := 4.00;

    -- 500-level prerequisite GPA threshold (R4)
    c_min_gpa_500        CONSTANT NUMBER := 3.0;

    -- Tuition calculation rate (R10)
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Active status value (R1, R3, R10)
    c_status_active      CONSTANT VARCHAR2(20) := 'Active';

    -- Audit log action codes (R8)
    c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/