-- ==========================================
-- package:reg_constants_pkg
-- Author:Musabwa Kagisha Jemuel
-- Id:20251SEN172
-- ==========================================
create or replace package reg_constants_pkg as

  c_grade_a_min        constant number := 90;
  c_grade_b_min        constant number := 80;
  c_grade_c_min        constant number := 70;
  c_grade_d_min        constant number := 60;

  c_pass_mark          constant number := 60;

  c_score_min          constant number := 0;
  c_score_max          constant number := 100;
  c_score_step         constant number := 0.5;

  c_gpa_divisor        constant number := 25;
  c_gpa_max            constant number := 4;

  c_gpa_min_500        constant number := 3.0;
  c_advanced_level     constant number := 500;

  c_tuition_per_credit constant number := 150000;

  c_student_active     constant varchar2(10) := 'Active';
  c_enroll_active      constant varchar2(10) := 'Active';

  c_act_enroll          constant varchar2(30) := 'ENROLL';
  c_act_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
  c_act_score           constant varchar2(30) := 'SCORE';
  c_act_score_rejected  constant varchar2(30) := 'SCORE_REJECTED';
  c_act_gpa_update      constant varchar2(30) := 'GPA_UPDATE';

end reg_constants_pkg;
/
show errors package reg_constants_pkg
