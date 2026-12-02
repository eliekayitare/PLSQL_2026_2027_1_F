-- =====================================================================
-- assignment 5 - registrar module 2.0
-- script  : 02_reg_constants_pkg.sql             (phase 1)
-- =====================================================================

-- ===========================================
-- package : reg_constants_pkg  (specification only - no body)
-- purpose : every fixed value of the registrar module, defined once
-- public  : grade bounds (c_grade_a_min .. c_grade_d_min), c_pass_mark,
--           score range and rounding step, gpa divisor / maximum,
--           minimum gpa for 500-level courses, tuition per credit,
--           status values, the five log action names
-- rules   : r1, r4, r5, r6, r7, r8, r10
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace package reg_constants_pkg is

-- letter-grade lower bounds (r6)
c_grade_a_min        constant number := 90;
c_grade_b_min        constant number := 80;
c_grade_c_min        constant number := 70;
c_grade_d_min        constant number := 60;
c_pass_mark          constant number := 60;   -- lowest passing score (d)

-- letter-grade values (r6)
c_grade_a            constant varchar2(1) := 'A';
c_grade_b            constant varchar2(1) := 'B';
c_grade_c            constant varchar2(1) := 'C';
c_grade_d            constant varchar2(1) := 'D';
c_grade_f            constant varchar2(1) := 'F';

-- score range and rounding (r5)
c_score_min          constant number := 0;
c_score_max          constant number := 100;
c_round_step         constant number := 0.5;

-- gpa formula (r7) and 500-level requirement (r4)
c_gpa_divisor        constant number := 25;
c_gpa_max            constant number := 4;
c_gpa_decimals       constant pls_integer := 2;
c_min_gpa_500        constant number := 3.0;
c_level_500_digit    constant varchar2(1) := '5';   -- first digit of course number

-- tuition (r10)
c_tuition_per_credit constant number := 150000;
c_currency           constant varchar2(3) := 'RWF';

-- status values (r1, r3, r10)
c_status_active      constant varchar2(20) := 'Active';

-- log action names (r8)
c_act_enroll          constant varchar2(30) := 'ENROLL';
c_act_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
c_act_score           constant varchar2(30) := 'SCORE';
c_act_score_rejected  constant varchar2(30) := 'SCORE_REJECTED';
c_act_gpa_update      constant varchar2(30) := 'GPA_UPDATE';

end reg_constants_pkg;
/


set serveroutput on
begin
dbms_output.put_line('Tuition per credit : ' || reg_constants_pkg.c_tuition_per_credit);
dbms_output.put_line('GPA divisor        : ' || reg_constants_pkg.c_gpa_divisor);
dbms_output.put_line('Active status      : ' || reg_constants_pkg.c_status_active);
end;
/