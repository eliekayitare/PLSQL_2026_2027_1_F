-- =============================================================================
-- File: 02_reg_constants_pkg.sql
-- Phase 1: reg_constants_pkg Specification Only (INSY 8311 - Assignment 5)
-- PACKAGE: reg_constants_pkg
-- Purpose: Centralized constants for Registrar Module 2.0 (Rules R1-R10)
-- Public : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--          c_pass_mark, c_score_min, c_score_max, c_score_round_step,
--          c_gpa_divisor, c_gpa_max, c_gpa_scale,
--          c_min_gpa_500_level, c_level_500_min,
--          c_tuition_per_credit,
--          c_status_active,
--          c_action_enroll, c_action_enroll_rejected, c_action_score,
--          c_action_score_rejected, c_action_gpa_update
-- Author : INEZA ANGE PROMISE  ID: 29803
-- =============================================================================

SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE reg_constants_pkg IS
    -- Grade lower bounds (Rule R6)
    c_grade_a_min         CONSTANT NUMBER       := 90;
    c_grade_b_min         CONSTANT NUMBER       := 80;
    c_grade_c_min         CONSTANT NUMBER       := 70;
    c_grade_d_min         CONSTANT NUMBER       := 60;

    -- Pass mark and score rules (Rule R5)
    c_pass_mark           CONSTANT NUMBER       := 50;
    c_score_min           CONSTANT NUMBER       := 0;
    c_score_max           CONSTANT NUMBER       := 100;
    c_score_round_step    CONSTANT NUMBER       := 0.5;

    -- GPA rules (Rule R7)
    c_gpa_divisor         CONSTANT NUMBER       := 25;
    c_gpa_max             CONSTANT NUMBER       := 4;
    c_gpa_scale           CONSTANT PLS_INTEGER  := 2;

    -- 500-level course GPA requirement (Rule R4)
    c_min_gpa_500_level   CONSTANT NUMBER       := 3.0;
    c_level_500_min       CONSTANT NUMBER       := 500;

    -- Tuition rate per credit (Rule R10)
    c_tuition_per_credit  CONSTANT NUMBER       := 150000;

    -- Status values (Rule R1 / R3 / R10)
    c_status_active       CONSTANT VARCHAR2(20) := 'Active';

    -- Registrar log action values (Rule R8 / Phase 0.1)
    c_action_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_action_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_action_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_action_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

-- -----------------------------------------------------------------------------
-- Phase 1 Verification Queries
-- -----------------------------------------------------------------------------

-- 1. Verify package specification object and status (no PACKAGE BODY should exist)
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REG_CONSTANTS_PKG'
 ORDER BY object_type;

-- 2. Check for any compilation errors
SELECT line,
       position,
       text
  FROM user_errors
 WHERE name = 'REG_CONSTANTS_PKG'
 ORDER BY line, position;

-- 3. Quick test reading constants from reg_constants_pkg
BEGIN
    DBMS_OUTPUT.PUT_LINE('Grade A min: ' || reg_constants_pkg.c_grade_a_min);
    DBMS_OUTPUT.PUT_LINE('500-level min GPA: ' || reg_constants_pkg.c_min_gpa_500_level);
    DBMS_OUTPUT.PUT_LINE('Tuition per credit: ' || reg_constants_pkg.c_tuition_per_credit);
    DBMS_OUTPUT.PUT_LINE('Active status: ' || reg_constants_pkg.c_status_active);
    DBMS_OUTPUT.PUT_LINE('Log action ENROLL: ' || reg_constants_pkg.c_action_enroll);
END;
/