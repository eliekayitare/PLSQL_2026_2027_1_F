-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================

-- PHASE 1: CONSTANTS PACKAGE (SPECIFICATION ONLY)
-- There is intentionally no package body because this package contains constants only.

CREATE OR REPLACE PACKAGE reg_constants_pkg AS
    c_grade_a       CONSTANT NUMBER := 90;
    c_grade_b       CONSTANT NUMBER := 80;
    c_grade_c       CONSTANT NUMBER := 70;
    c_grade_d       CONSTANT NUMBER := 60;
    c_pass_mark     CONSTANT NUMBER := 60;

    c_score_min     CONSTANT NUMBER := 0;
    c_score_max     CONSTANT NUMBER := 100;
    c_round_step    CONSTANT NUMBER := 0.5;

    c_gpa_divisor   CONSTANT NUMBER := 25;
    c_gpa_max       CONSTANT NUMBER := 4;
    c_500_gpa_min   CONSTANT NUMBER := 3.0;

    c_tuition_rate  CONSTANT NUMBER := 150000;

    c_student_active    CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

SHOW ERRORS PACKAGE reg_constants_pkg;

-- README question 1 guidance:
-- A constants-only package needs no body because all public values are initialized
-- in the specification. If tuition changes, edit c_tuition_rate and recompile the
-- specification; dependent packages may become INVALID and must be recompiled.
