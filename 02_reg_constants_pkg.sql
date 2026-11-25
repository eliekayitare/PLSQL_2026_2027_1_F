-- ===========================================
-- PACKAGE: reg_constants_pkg
-- Purpose: Store all fixed Registrar values
-- Public: Constants used by other packages
-- Author: Your Name | ID: Your Student ID
-- ===========================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
   -- Letter grade boundaries
   c_grade_a CONSTANT NUMBER := 90;
   c_grade_b CONSTANT NUMBER := 80;
   c_grade_c CONSTANT NUMBER := 70;
   c_grade_d CONSTANT NUMBER := 60;

   -- Pass mark
   c_pass_mark CONSTANT NUMBER := 60;

   -- Score rules
   c_score_min CONSTANT NUMBER := 0;
   c_score_max CONSTANT NUMBER := 100;
   c_round_step CONSTANT NUMBER := 0.5;

   -- GPA rules
   c_gpa_divisor CONSTANT NUMBER := 25;
   c_gpa_max CONSTANT NUMBER := 4;

   -- 500-level GPA requirement
   c_gpa_min_500 CONSTANT NUMBER := 3.0;

   -- Tuition
   c_tuition_per_credit CONSTANT NUMBER := 150000;

   -- Status values
   c_status_active CONSTANT VARCHAR2(20) := 'Active';
   c_status_enrolled CONSTANT VARCHAR2(20) := 'Enrolled';  

   -- Log actions
   c_log_enroll CONSTANT VARCHAR2(30) := 'ENROLL';
   c_log_enroll_rej CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
   c_log_score CONSTANT VARCHAR2(30) := 'SCORE';
   c_log_score_rej CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
   c_log_gpa_update CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SELECT OBJECT_NAME,
       OBJECT_TYPE,
       STATUS
FROM USER_OBJECTS
WHERE OBJECT_NAME = 'REG_CONSTANTS_PKG';