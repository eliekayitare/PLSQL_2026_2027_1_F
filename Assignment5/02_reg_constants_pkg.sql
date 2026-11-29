-- ===========================================
-- SCRIPT  : 02_reg_constants_pkg.sql
-- Phase   : 1 - Constants package
-- Purpose : defines every fixed value of the Registrar Module once
--           so that no other script repeats a literal
-- Objects : package REG_CONSTANTS_PKG (specification only)
-- Rules   : R1, R4, R5, R6, R7, R8, R10
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- A constants-only package needs no body: every element is declared
-- and initialised in the specification, and constants cannot be
-- reassigned, so there is no executable code to place in a body.
-- Other packages reference the values in qualified form, e.g.
-- REG_CONSTANTS_PKG.C_TUITION_PER_CREDIT.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 200
SET FEEDBACK ON
SET VERIFY OFF


-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : single home for all fixed values (R1-R10)
-- Public  : c_status_active, c_status_suspended,
--           c_score_min, c_score_max, c_score_step,
--           c_grade_a_min, c_grade_b_min, c_grade_c_min,
--           c_grade_d_min, c_gpa_divisor, c_gpa_max,
--           c_advanced_gpa_min, c_advanced_level,
--           c_tuition_per_credit,
--           c_action_enroll, c_action_enroll_rejected,
--           c_action_score, c_action_score_rejected,
--           c_action_gpa_update
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS

    -- Student status names (R1)
    c_status_active      CONSTANT VARCHAR2(20) := 'Active';
    c_status_suspended   CONSTANT VARCHAR2(20) := 'Suspended';

    -- Score range and rounding step (R5)
    c_score_min          CONSTANT NUMBER := 0;
    c_score_max          CONSTANT NUMBER := 100;
    c_score_step         CONSTANT NUMBER := 0.5;

    -- Letter-grade boundaries (R6)
    c_grade_a_min        CONSTANT NUMBER := 90;
    c_grade_b_min        CONSTANT NUMBER := 80;
    c_grade_c_min        CONSTANT NUMBER := 70;
    c_grade_d_min        CONSTANT NUMBER := 60;

    -- GPA formula and 500-level requirement (R7, R4)
    c_gpa_divisor        CONSTANT NUMBER := 25;
    c_gpa_max            CONSTANT NUMBER := 4.00;
    c_advanced_gpa_min   CONSTANT NUMBER := 3.00;
    c_advanced_level     CONSTANT CHAR(1)  := '5';

    -- Tuition rate in RWF per credit (R10)
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- The only values the audit table may hold (R8, CHECK constraint)
    c_action_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_action_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_action_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_action_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/


-- Proof: the constants exist and hold the expected values.
-- A package constant is a PL/SQL value, so it is read in a PL/SQL
-- block; outside PL/SQL, SQL cannot resolve a package constant.
DECLARE
    v_status   VARCHAR2(20) := reg_constants_pkg.c_status_active;
    v_divisor  NUMBER       := reg_constants_pkg.c_gpa_divisor;
    v_max      NUMBER       := reg_constants_pkg.c_gpa_max;
    v_adv_min  NUMBER       := reg_constants_pkg.c_advanced_gpa_min;
    v_rate     NUMBER       := reg_constants_pkg.c_tuition_per_credit;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Active status      = ' || v_status);
    DBMS_OUTPUT.PUT_LINE('GPA divisor        = ' || v_divisor);
    DBMS_OUTPUT.PUT_LINE('GPA cap            = ' || v_max);
    DBMS_OUTPUT.PUT_LINE('500-level min GPA  = ' || v_adv_min);
    DBMS_OUTPUT.PUT_LINE('Tuition per credit = ' || v_rate);
END;
/

-- The specification must be VALID.
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_CONSTANTS_PKG'
ORDER  BY object_type;
