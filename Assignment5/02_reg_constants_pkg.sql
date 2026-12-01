CREATE OR REPLACE PACKAGE reg_constants_pkg AS
  
    c_grade_A CONSTANT NUMBER := 90;
    c_grade_B CONSTANT NUMBER := 80;
    c_grade_C CONSTANT NUMBER := 70;
    c_grade_D CONSTANT NUMBER := 60;
    c_pass_mark CONSTANT NUMBER := 60;
    
  
    c_score_min CONSTANT NUMBER := 0;
    c_score_max CONSTANT NUMBER := 100;
    c_score_round_step CONSTANT NUMBER := 0.5;
    
   
    c_gpa_divisor CONSTANT NUMBER := 25;
    c_gpa_maximum CONSTANT NUMBER := 4.00;
    c_gpa_min_500_level CONSTANT NUMBER := 3.0;
    
    
    c_tuition_per_credit CONSTANT NUMBER := 150000;
    
    
    c_status_active CONSTANT VARCHAR2(10) := 'Active';
    
   
    c_log_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
    
END reg_constants_pkg;
/

SHOW ERRORS;

PROMPT reg_constants_pkg specification created successfully!
