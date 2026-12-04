-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : every fixed value of the module in one place
-- Public  : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--           c_pass_mark, c_min_score, c_max_score, c_round_step,
--           c_gpa_divisor, c_gpa_max, c_min_gpa_advanced, c_advanced_level,
--           c_tuition_per_credit, c_student_active, c_enrollment_active,
--           c_action_enroll, c_action_enroll_rejected, c_action_score,
--           c_action_score_rejected, c_action_gpa_update
-- Author  : Umunyehirwe Jehovah Jireh Amina| ID: 20251SEN247
-- ===========================================
-- specification only, there is no body because constants need no code
create or replace package reg_constants_pkg is
-- grade boundaries (rule R6)
c_grade_a_min constant number := 90;
c_grade_b_min constant number := 80;
c_grade_c_min constant number := 70;
c_grade_d_min constant number := 60;
-- the assignment gives no pass mark, I used 60 because grade D starts at 60
c_pass_mark constant number := 60;
-- score range and rounding step (rule R5)
c_min_score constant number := 0;
c_max_score constant number := 100;
c_round_step constant number := 0.5;
-- gpa (rules R4 and R7)
c_gpa_divisor constant number := 25;
c_gpa_max constant number := 4;
c_min_gpa_advanced constant number := 3.0;
-- a course is 500-level when the number in its code is 500 or more
c_advanced_level constant number := 500;
-- tuition per credit in RWF (rule R10)
c_tuition_per_credit constant number := 150000;
-- status values used by the module
c_student_active constant varchar2(10) := 'Active';
c_enrollment_active constant varchar2(10) := 'Active';
-- action names written to registrar_log (rule R8)
c_action_enroll constant varchar2(30) := 'ENROLL';
c_action_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
c_action_score constant varchar2(30) := 'SCORE';
c_action_score_rejected constant varchar2(30) := 'SCORE_REJECTED';
c_action_gpa_update constant varchar2(30) := 'GPA_UPDATE';
end reg_constants_pkg;
/