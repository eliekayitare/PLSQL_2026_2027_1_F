-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 1: REGISTRAR CONSTANTS PACKAGE
-- PACKAGE: reg_constants_pkg
-- PURPOSE: Stores all fixed values used by the module
-- PUBLIC: All constants declared below
-- AUTHOR: Kirenga Aime Jules | ID: 27345
-- =====================================================

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- Grade boundaries
    c_grade_a CONSTANT NUMBER := 90;
    c_grade_b CONSTANT NUMBER := 80;
    c_grade_c CONSTANT NUMBER := 70;
    c_grade_d CONSTANT NUMBER := 60;

    -- Score rules
    c_pass_mark CONSTANT NUMBER := 60;
    c_min_score CONSTANT NUMBER := 0;
    c_max_score CONSTANT NUMBER := 100;
    c_rounding_step CONSTANT NUMBER := 0.5;

    -- GPA rules
    c_gpa_divisor CONSTANT NUMBER := 25;
    c_max_gpa CONSTANT NUMBER := 4;
    c_min_gpa_500 CONSTANT NUMBER := 3.0;

    -- Tuition
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Status values
    c_student_active CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    -- Log action names
    c_action_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
    c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_action_score CONSTANT VARCHAR2(30) := 'SCORE';
    c_action_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_action_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';
