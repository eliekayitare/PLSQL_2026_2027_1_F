-- ============================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 1: CONSTANTS PACKAGE
-- Course: INSY 8311
-- Author: Umuhire Sangwa Thania
-- ID: 29314
-- ============================================================

-- PACKAGE: reg_constants_pkg
-- Purpose: Centralise all fixed values used by the
--          Registrar Module.
-- Public:
-- Grade boundaries, score limits, GPA values,
-- tuition rate, statuses and logging actions.
-- Body: Not required because this package contains
--       constants only.

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- Grade boundaries
    c_grade_a CONSTANT NUMBER := 90;
    c_grade_b CONSTANT NUMBER := 80;
    c_grade_c CONSTANT NUMBER := 70;
    c_grade_d CONSTANT NUMBER := 60;

    -- Pass mark
    c_pass_mark CONSTANT NUMBER := 60;

    -- Score limits and rounding
    c_score_min CONSTANT NUMBER := 0;
    c_score_max CONSTANT NUMBER := 100;
    c_rounding_step CONSTANT NUMBER := 0.5;

    -- GPA settings
    c_gpa_divisor CONSTANT NUMBER := 25;
    c_gpa_max CONSTANT NUMBER := 4;
    c_min_gpa_500_level CONSTANT NUMBER := 3.0;

    -- Tuition
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Status values
    c_student_active CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    -- Logging actions
    c_log_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30)
        := 'ENROLL_REJECTED';
    c_log_score CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected CONSTANT VARCHAR2(30)
        := 'SCORE_REJECTED';
    c_log_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/

-- ============================================================
-- VERIFY PACKAGE
-- ============================================================

SELECT OBJECT_NAME, OBJECT_TYPE, STATUS
FROM USER_OBJECTS
WHERE OBJECT_NAME = 'REG_CONSTANTS_PKG'
ORDER BY OBJECT_TYPE;

-- ============================================================
-- END OF PHASE 1
-- ============================================================