-- =====================================================================
-- 02_reg_constants_pkg.sql  --  PHASE 1: constants package
-- Run order: after 01. Specification only (no body).
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the Registrar Module, defined once
--           (R1, R3-R8, R10). The other packages read these instead
--           of typing the numbers and texts themselves.
-- Public  : grade bounds  c_grade_a_min .. c_grade_d_min, c_pass_mark
--           letters       c_letter_a .. c_letter_f
--           scores        c_score_min, c_score_max, c_score_step
--           GPA           c_gpa_divisor, c_gpa_max, c_gpa_decimals,
--                         c_advanced_level, c_min_gpa_advanced
--           tuition       c_tuition_per_credit, c_currency
--           status        c_student_active, c_enrollment_active
--           log actions   c_act_enroll, c_act_enroll_rejected,
--                         c_act_score, c_act_score_rejected,
--                         c_act_gpa_update
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace package reg_constants_pkg is

    -- ---------- R6: lower bound of each letter grade ----------
    c_grade_a_min        constant number := 90;
    c_grade_b_min        constant number := 80;
    c_grade_c_min        constant number := 70;
    c_grade_d_min        constant number := 60;
    c_pass_mark          constant number := 60;   -- below this the grade is F

    -- R6: the letters themselves
    c_letter_a           constant varchar2(1) := 'A';
    c_letter_b           constant varchar2(1) := 'B';
    c_letter_c           constant varchar2(1) := 'C';
    c_letter_d           constant varchar2(1) := 'D';
    c_letter_f           constant varchar2(1) := 'F';

    -- ---------- R5: valid score range and rounding step ----------
    c_score_min          constant number := 0;
    c_score_max          constant number := 100;
    c_score_step         constant number := 0.5;

    -- ---------- R7: GPA formula ----------
    c_gpa_divisor        constant number := 25;
    c_gpa_max            constant number := 4;
    c_gpa_decimals       constant pls_integer := 2;

    -- ---------- R4: 500-level courses need a minimum GPA ----------
    c_advanced_level     constant number := 500;  -- course number 500-599
    c_min_gpa_advanced   constant number := 3.0;

    -- ---------- R10: tuition ----------
    c_tuition_per_credit constant number := 150000;
    c_currency           constant varchar2(3) := 'RWF';

    -- ---------- R1, R3, R10: status values used by the module ----------
    c_student_active     constant varchar2(20) := 'Active';
    c_enrollment_active  constant varchar2(20) := 'Active';

    -- ---------- R8: the five REGISTRAR_LOG action names ----------
    c_act_enroll          constant varchar2(30) := 'ENROLL';
    c_act_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
    c_act_score           constant varchar2(30) := 'SCORE';
    c_act_score_rejected  constant varchar2(30) := 'SCORE_REJECTED';
    c_act_gpa_update      constant varchar2(30) := 'GPA_UPDATE';

end reg_constants_pkg;
/

-- ===========================================
-- TEST: the package compiled and its constants can be read
-- Note    : a package constant cannot be selected directly in SQL
--           (SELECT reg_constants_pkg.c_gpa_max FROM dual fails with
--           PLS-00221), so it is read from a PL/SQL block
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select object_name, object_type, status
from user_objects
where object_name = 'REG_CONSTANTS_PKG';

begin
    dbms_output.put_line('Grade A from    : ' || reg_constants_pkg.c_grade_a_min);
    dbms_output.put_line('Score range     : ' || reg_constants_pkg.c_score_min
                         || ' - ' || reg_constants_pkg.c_score_max
                         || ' (step ' || reg_constants_pkg.c_score_step || ')');
    dbms_output.put_line('GPA             : avg / ' || reg_constants_pkg.c_gpa_divisor
                         || ', max ' || reg_constants_pkg.c_gpa_max);
    dbms_output.put_line('500-level min   : ' || reg_constants_pkg.c_min_gpa_advanced);
    dbms_output.put_line('Tuition/credit  : ' || reg_constants_pkg.c_currency || ' '
                         || reg_constants_pkg.c_tuition_per_credit);
    dbms_output.put_line('Active status   : ' || reg_constants_pkg.c_student_active);
    dbms_output.put_line('Log actions     : ' || reg_constants_pkg.c_act_enroll || ', '
                         || reg_constants_pkg.c_act_enroll_rejected || ', '
                         || reg_constants_pkg.c_act_score || ', '
                         || reg_constants_pkg.c_act_score_rejected || ', '
                         || reg_constants_pkg.c_act_gpa_update);
end;
/