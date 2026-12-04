-- =====================================================================
-- ASSIGNMENT 5 - REGISTRAR MODULE 2.0
-- Phase 1: reg_constants_pkg (specification only)
-- Student: Nyange Arnold | ID: 23094
-- File   : 02_reg_constants_pkg.sql
-- =====================================================================

set serveroutput on
set define off

-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : single place for every fixed value of the module (R1-R10)
-- Public  : c_grade_a, c_grade_b, c_grade_c, c_grade_d, c_pass_mark,
--           c_score_min, c_score_max, c_round_step, c_gpa_divisor,
--           c_gpa_max, c_min_gpa_500, c_level_500,
--           c_tuition_per_credit, c_currency, c_status_active,
--           c_action_enroll, c_action_enroll_rejected, c_action_score,
--           c_action_score_rejected, c_action_gpa_update
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace package reg_constants_pkg is
   c_grade_a            constant number := 90;
   c_grade_b            constant number := 80;
   c_grade_c            constant number := 70;
   c_grade_d            constant number := 60;
   c_pass_mark          constant number := 60;

   c_score_min          constant number := 0;
   c_score_max          constant number := 100;
   c_round_step         constant number := 0.5;

   c_gpa_divisor        constant number := 25;
   c_gpa_max            constant number := 4;
   c_min_gpa_500        constant number := 3.0;
   c_level_500          constant varchar2(1) := '5';

   c_tuition_per_credit constant number := 150000;
   c_currency           constant varchar2(3) := 'RWF';

   c_status_active      constant varchar2(20) := 'Active';

   c_action_enroll          constant varchar2(30) := 'ENROLL';
   c_action_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
   c_action_score           constant varchar2(30) := 'SCORE';
   c_action_score_rejected  constant varchar2(30) := 'SCORE_REJECTED';
   c_action_gpa_update      constant varchar2(30) := 'GPA_UPDATE';
end reg_constants_pkg;
/
