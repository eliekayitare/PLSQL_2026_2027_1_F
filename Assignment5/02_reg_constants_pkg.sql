-- ============================================================
-- Project : INSY 8311 - Assignment 5: Registrar Module 2.0
-- File    : 02_reg_constants_pkg.sql
-- Phase   : 1 - reg_constants_pkg (specification only)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================

-- ============================================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined
--           once (rules R1 to R10). Specification only: there is
--           no body because the package holds constants and no code.
-- Public  : c_letter_a, c_letter_b, c_letter_c, c_letter_d,
--           c_letter_f, c_grade_a_min, c_grade_b_min,
--           c_grade_c_min, c_grade_d_min, c_pass_mark,
--           c_min_score, c_max_score, c_round_step,
--           c_gpa_divisor, c_gpa_max, c_gpa_min_500, c_level_500,
--           c_tuition_per_credit, c_student_active,
--           c_enrollment_active, c_action_enroll,
--           c_action_enroll_rejected, c_action_score,
--           c_action_score_rejected, c_action_gpa_update
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PACKAGE reg_constants_pkg
IS
    -- R6: the letters and the lower bound of each grade
    c_letter_a      CONSTANT VARCHAR2(1) := 'A';
    c_letter_b      CONSTANT VARCHAR2(1) := 'B';
    c_letter_c      CONSTANT VARCHAR2(1) := 'C';
    c_letter_d      CONSTANT VARCHAR2(1) := 'D';
    c_letter_f      CONSTANT VARCHAR2(1) := 'F';

    c_grade_a_min   CONSTANT NUMBER := 90;
    c_grade_b_min   CONSTANT NUMBER := 80;
    c_grade_c_min   CONSTANT NUMBER := 70;
    c_grade_d_min   CONSTANT NUMBER := 60;

    -- R6: the pass mark is the lower bound of grade D
    c_pass_mark     CONSTANT NUMBER := c_grade_d_min;

    -- R5: valid score range and rounding step
    c_min_score     CONSTANT NUMBER := 0;
    c_max_score     CONSTANT NUMBER := 100;
    c_round_step    CONSTANT NUMBER := 0.5;

    -- R7: GPA = average score / divisor, never above the maximum
    c_gpa_divisor   CONSTANT NUMBER := 25;
    c_gpa_max       CONSTANT NUMBER := 4;

    -- R4: 500-level courses (first digit of the course number) need this GPA
    c_gpa_min_500   CONSTANT NUMBER       := 3.0;
    c_level_500     CONSTANT VARCHAR2(1)  := '5';

    -- R10: tuition per credit in RWF
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- R1, R3, R10: status values used by the module
    c_student_active    CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    -- R8: the five action names written to REGISTRAR_LOG
    c_action_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_action_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_action_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_action_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SHOW ERRORS
