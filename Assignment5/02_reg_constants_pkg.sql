-- INSY 8311 Database Development with PL/SQL
-- Assignment 5 (Project): Registrar Module 2.0 - Packages
-- Phase 1: reg_constants_pkg
-- Lorie Altessa UGANJE - 28820

set serveroutput on

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the registrar module, defined once
--           (grade boundaries, score range, gpa formula, tuition rate,
--           status names and log action names)
-- Public  : grade bounds   c_grade_a_min, c_grade_b_min, c_grade_c_min,
--                          c_grade_d_min, c_pass_mark
--           grade letters  c_letter_a .. c_letter_f
--           scores         c_score_min, c_score_max, c_score_step
--           gpa            c_gpa_divisor, c_gpa_max, c_gpa_decimals,
--                          c_min_gpa_500_level, c_restricted_level
--           tuition        c_tuition_per_credit, c_currency
--           statuses       c_status_active
--           log actions    c_act_enroll, c_act_enroll_rejected, c_act_score,
--                          c_act_score_rejected, c_act_gpa_update
-- Note    : specification only - there is nothing to implement, so no body
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
create or replace package reg_constants_pkg is

    -- r6: lower bound of each letter grade; below c_grade_d_min is an f
    c_grade_a_min        constant number := 90;
    c_grade_b_min        constant number := 80;
    c_grade_c_min        constant number := 70;
    c_grade_d_min        constant number := 60;
    c_pass_mark          constant number := c_grade_d_min;   -- lowest passing score (a d)

    -- r6: the letters themselves
    c_letter_a           constant varchar2(1) := 'A';
    c_letter_b           constant varchar2(1) := 'B';
    c_letter_c           constant varchar2(1) := 'C';
    c_letter_d           constant varchar2(1) := 'D';
    c_letter_f           constant varchar2(1) := 'F';

    -- r5: valid score range and rounding step
    c_score_min          constant number := 0;
    c_score_max          constant number := 100;
    c_score_step         constant number := 0.5;

    -- r7: gpa = average graded score / 25, 2 decimals, never above 4.00
    c_gpa_divisor        constant number := 25;
    c_gpa_max            constant number := 4;
    c_gpa_decimals       constant pls_integer := 2;

    -- r4: 500-level courses need a gpa of at least 3.0; the level is the
    --     hundreds digit of the course code (cs501 -> '5')
    c_min_gpa_500_level  constant number := 3.0;
    c_restricted_level   constant varchar2(1) := '5';

    -- r10: tuition per credit
    c_tuition_per_credit constant number := 150000;
    c_currency           constant varchar2(3) := 'RWF';

    -- r1, r3, r10: student and enrollment status used by the module
    c_status_active      constant varchar2(20) := 'Active';

    -- r8: the five registrar_log action names (match the check constraint)
    c_act_enroll          constant varchar2(30) := 'ENROLL';
    c_act_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
    c_act_score           constant varchar2(30) := 'SCORE';
    c_act_score_rejected  constant varchar2(30) := 'SCORE_REJECTED';
    c_act_gpa_update      constant varchar2(30) := 'GPA_UPDATE';

end reg_constants_pkg;
/

-- check: the constants can be read from pl/sql
begin
    dbms_output.put_line('grade a from    : ' || reg_constants_pkg.c_grade_a_min);
    dbms_output.put_line('score range     : ' || reg_constants_pkg.c_score_min || ' - '
                                              || reg_constants_pkg.c_score_max
                                              || ' (step ' || reg_constants_pkg.c_score_step || ')');
    dbms_output.put_line('gpa             : avg / ' || reg_constants_pkg.c_gpa_divisor
                                              || ', max ' || reg_constants_pkg.c_gpa_max);
    dbms_output.put_line('500-level min   : ' || reg_constants_pkg.c_min_gpa_500_level);
    dbms_output.put_line('tuition / credit: ' || reg_constants_pkg.c_tuition_per_credit);
    dbms_output.put_line('active status   : ' || reg_constants_pkg.c_status_active);
end;
/

-- check: a specification only, no body
select object_name, object_type, status
from   user_objects
where  object_name = 'REG_CONSTANTS_PKG'
order by object_type;
