-- ===========================================
-- PACKAGE: reg_constants_pkg
-- Purpose: Stores constants used by the Registrar Module.
-- Public: Tuition, score, GPA, grade and student status constants.
-- Author: Nurssah Ufitinema | ID: 29584
-- ===========================================
-----Phase 1: reg_constants_pkg 


CREATE OR REPLACE PACKAGE reg_constants_pkg AS

-- Tuition
c_tuition_per_credit CONSTANT NUMBER := 150000;

-- Score limits
c_min_score CONSTANT NUMBER := 0;
c_max_score CONSTANT NUMBER := 100;

-- GPA limits
c_max_gpa CONSTANT NUMBER := 4.00;
c_gpa_divisor CONSTANT NUMBER := 25;

-- 500 level course
c_500_level CONSTANT NUMBER := 500;
c_min_gpa_500 CONSTANT NUMBER := 3.00;

-- Grade limits
c_grade_a CONSTANT NUMBER := 90;
c_grade_b CONSTANT NUMBER := 80;
c_grade_c CONSTANT NUMBER := 70;
c_grade_d CONSTANT NUMBER := 60;
-- Score rounding
c_score_rounding CONSTANT NUMBER := 0.5;
-- Student status
c_active_status CONSTANT VARCHAR2(20) := 'Active';
c_suspended_status CONSTANT VARCHAR2(20) := 'Suspended';
END;
/
---- this is test for my package 
set serveroutput on;

begin
dbms_output.put_line('Tuition: ' ||
reg_constants_pkg.c_tuition_per_credit);
 dbms_output.put_line('Maximum GPA: ' ||
reg_constants_pkg.c_max_gpa);
dbms_output.put_line('Minimum GPA for 500 level: ' ||
reg_constants_pkg.c_min_gpa_500);
dbms_output.put_line('Grade A starts at: ' ||
reg_constants_pkg.c_grade_a);
end;
/