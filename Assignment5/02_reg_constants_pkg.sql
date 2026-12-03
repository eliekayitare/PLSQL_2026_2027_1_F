create or replace package reg_constants_pkg as 
--grade boundaries
c_grade_a_min constant number :=90;
c_grade_b_min constant number :=80;
c_grade_c_min constant number :=70;
c_grade_d_min constant number :=60;

-- passsing mark
c_pss_mark constant number :=60;

-- rules of score
c_score_min constant number :=0;
c_score_max constant number :=100;
c_score_step constant number :=0.5;

--rules of gpa
c_gpa_divisor constant number :=25;
c_gpa_max constant number :=4;
c_gpa_500_min constant number :=3.0;

--tuition 

c_tuition_per_credit constant number :=150000;

--status values 
c_student_active constant varchar2(20):='Active';
c_enrollments_active constant varchar2(20):='Active';
--log action names 
c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
end reg_constants_pkg;
/



