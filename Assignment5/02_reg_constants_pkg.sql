-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module (R1-R10)
-- Public  : grade bounds, pass mark, score range and step,
--           GPA divisor/max/decimals, 500-level min GPA,
--           tuition per credit, status values, log actions
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

    -- Letter grade lower bounds (R6)
    c_grade_a_min        CONSTANT NUMBER := 90;
    c_grade_b_min        CONSTANT NUMBER := 80;
    c_grade_c_min        CONSTANT NUMBER := 70;
    c_grade_d_min        CONSTANT NUMBER := 60;
    c_pass_mark          CONSTANT NUMBER := 60;

    -- Score range and rounding step (R5)
    c_score_min          CONSTANT NUMBER := 0;
    c_score_max          CONSTANT NUMBER := 100;
    c_score_step         CONSTANT NUMBER := 0.5;

    -- GPA formula (R7)
    c_gpa_divisor        CONSTANT NUMBER := 25;
    c_gpa_max            CONSTANT NUMBER := 4;
    c_gpa_decimals       CONSTANT NUMBER := 2;

    -- 500-level courses need a minimum GPA (R4)
    c_level_500          CONSTANT NUMBER := 500;
    c_min_gpa_500        CONSTANT NUMBER := 3.0;

    -- Tuition (R10)
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Status values (R1, R3, R10)
    c_student_active     CONSTANT VARCHAR2(20) := 'Active';
    c_enroll_active      CONSTANT VARCHAR2(20) := 'Active';

    -- Log action names (R8)
    c_act_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_act_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_act_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_act_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/
-- test the constants
SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE('A from      : ' || reg_constants_pkg.c_grade_a_min);
    DBMS_OUTPUT.PUT_LINE('Pass mark   : ' || reg_constants_pkg.c_pass_mark);
    DBMS_OUTPUT.PUT_LINE('Score step  : ' || reg_constants_pkg.c_score_step);
    DBMS_OUTPUT.PUT_LINE('GPA divisor : ' || reg_constants_pkg.c_gpa_divisor);
    DBMS_OUTPUT.PUT_LINE('Min GPA 500 : ' || reg_constants_pkg.c_min_gpa_500);
    DBMS_OUTPUT.PUT_LINE('Tuition     : ' || reg_constants_pkg.c_tuition_per_credit);
    DBMS_OUTPUT.PUT_LINE('Status      : ' || reg_constants_pkg.c_student_active);
    DBMS_OUTPUT.PUT_LINE('Log action  : ' || reg_constants_pkg.c_act_enroll);
END;
/
