-- ============================================================================
-- SCRIPT  : 02_reg_constants_pkg.sql
-- PURPOSE : Phase 1 - Central Constants Package Specification (No Body)
-- MODULE  : Registrar Module 2.0
-- ============================================================================
-- ============================================================================
-- PACKAGE : reg_constants_pkg
-- Purpose : Defines all fixed business rules, thresholds, status values,
--           tuition rates, and audit log action codes in a single location.
-- Public  : All c_* constants listed below (Specification only; no body)
-- Rules   : R1 - R10
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

    -- Letter grade lower boundaries & pass mark (Rule R6)
    c_grade_a_min       CONSTANT NUMBER := 90;
    c_grade_b_min       CONSTANT NUMBER := 80;
    c_grade_c_min       CONSTANT NUMBER := 70;
    c_grade_d_min       CONSTANT NUMBER := 60;
    c_pass_mark         CONSTANT NUMBER := 60;

    -- Score validation boundaries & rounding step (Rule R5)
    c_min_score         CONSTANT NUMBER := 0;
    c_max_score         CONSTANT NUMBER := 100;
    c_score_round_step  CONSTANT NUMBER := 0.5;

    -- GPA calculation parameters & 500-level prerequisite (Rules R4 & R7)
    c_gpa_divisor       CONSTANT NUMBER := 25;
    c_max_gpa           CONSTANT NUMBER(3,2) := 4.00;
    c_min_gpa_500_level CONSTANT NUMBER(3,2) := 3.00;
    c_level_500_digit   CONSTANT CHAR(1) := '5';

    -- Finance & tuition rate per credit in RWF (Rule R10)
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Student and enrollment status values (Rules R1, R3, R10)
    c_status_active     CONSTANT VARCHAR2(20) := 'Active';

    -- Audit trail log action codes for REGISTRAR_LOG (Rule R8)
    c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/

-- Verification query confirming specification compiled and is VALID
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';