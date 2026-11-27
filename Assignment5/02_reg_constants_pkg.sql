-- ============================================================================
-- SCRIPT: 02_reg_constants_pkg.sql
-- PHASE : Phase 1 - Constants package (specification only)
-- ============================================================================

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined once
--           (grade boundaries, score range, GPA formula, tuition rate,
--            status values and log action names)
-- Public  : c_grade_a, c_grade_b, c_grade_c, c_grade_d, c_pass_mark,
--           c_letter_a .. c_letter_f,
--           c_min_score, c_max_score, c_score_step,
--           c_gpa_divisor, c_max_gpa, c_gpa_decimals,
--           c_restricted_level, c_min_gpa_restricted,
--           c_tuition_per_credit, c_currency,
--           c_student_active, c_enroll_active,
--           c_act_enroll, c_act_enroll_rejected, c_act_score,
--           c_act_score_rejected, c_act_gpa_update
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

    -- R6: lower bound of each letter grade (below c_grade_d is F)
    c_grade_a            CONSTANT NUMBER := 90;
    c_grade_b            CONSTANT NUMBER := 80;
    c_grade_c            CONSTANT NUMBER := 70;
    c_grade_d            CONSTANT NUMBER := 60;
    c_pass_mark          CONSTANT NUMBER := 60;

    -- R6: the letters themselves
    c_letter_a           CONSTANT VARCHAR2(1) := 'A';
    c_letter_b           CONSTANT VARCHAR2(1) := 'B';
    c_letter_c           CONSTANT VARCHAR2(1) := 'C';
    c_letter_d           CONSTANT VARCHAR2(1) := 'D';
    c_letter_f           CONSTANT VARCHAR2(1) := 'F';

    -- R5: score range and rounding step
    c_min_score          CONSTANT NUMBER := 0;
    c_max_score          CONSTANT NUMBER := 100;
    c_score_step         CONSTANT NUMBER := 0.5;

    -- R7: GPA formula
    c_gpa_divisor        CONSTANT NUMBER := 25;
    c_max_gpa            CONSTANT NUMBER := 4;
    c_gpa_decimals       CONSTANT NUMBER := 2;

    -- R4: 500-level courses need a minimum GPA
    c_restricted_level   CONSTANT NUMBER := 500;
    c_min_gpa_restricted CONSTANT NUMBER := 3.0;

    -- R10: tuition
    c_tuition_per_credit CONSTANT NUMBER := 150000;
    c_currency           CONSTANT VARCHAR2(3) := 'RWF';

    -- R1 / R3: status values used by the module
    c_student_active     CONSTANT VARCHAR2(20) := 'Active';
    c_enroll_active      CONSTANT VARCHAR2(20) := 'Active';

    -- R8: log action names (same values as the CHECK on REGISTRAR_LOG)
    c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/

-- Quick check that the package compiled and the values can be read
SET SERVEROUTPUT ON;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Tuition per credit : ' || reg_constants_pkg.c_tuition_per_credit);
    DBMS_OUTPUT.PUT_LINE('GPA divisor        : ' || reg_constants_pkg.c_gpa_divisor);
    DBMS_OUTPUT.PUT_LINE('Grade A from       : ' || reg_constants_pkg.c_grade_a);
END;
/

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REG_CONSTANTS_PKG';
