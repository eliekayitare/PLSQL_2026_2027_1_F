-- ============================================================
-- PACKAGE: reg_constants_pkg
-- Purpose: Central repository of business rule constants for the
--          AUCA Registrar Module (Rules R1 - R10)
-- Public : Grade boundaries (c_grade_a..d, c_pass_mark),
--          Score bounds & step (c_min_score, c_max_score, c_round_step),
--          GPA divisor & max (c_gpa_divisor, c_max_gpa, c_min_gpa_500),
--          Tuition rate (c_tuition_per_credit),
--          Status values (c_status_active),
--          Log action names (c_log_enroll, c_log_enroll_rejected,
--          c_log_score, c_log_score_rejected, c_log_gpa_update)
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- Letter grade lower boundaries (Rule R6)
    c_grade_a            CONSTANT NUMBER := 90;
    c_grade_b            CONSTANT NUMBER := 80;
    c_grade_c            CONSTANT NUMBER := 70;
    c_grade_d            CONSTANT NUMBER := 60;
    c_pass_mark          CONSTANT NUMBER := 60;

    -- Score range and rounding step (Rule R5)
    c_min_score          CONSTANT NUMBER := 0;
    c_max_score          CONSTANT NUMBER := 100;
    c_round_step         CONSTANT NUMBER(2, 1) := 0.5;

    -- GPA calculation parameters (Rules R4 & R7)
    c_gpa_divisor        CONSTANT NUMBER := 25;
    c_max_gpa            CONSTANT NUMBER(3, 2) := 4.00;
    c_min_gpa_500        CONSTANT NUMBER(3, 2) := 3.00;

    -- Financial tuition rate per credit in RWF (Rule R10)
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Standard active status label (Rules R1 & R3)
    c_status_active      CONSTANT VARCHAR2(20) := 'Active';

    -- Audit log action identifiers (Rule R8)
    c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/