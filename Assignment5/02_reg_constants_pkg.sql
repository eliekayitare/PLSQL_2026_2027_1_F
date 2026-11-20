-- ===========================================
-- PACKAGE : reg_constants_pkg
-- Purpose : Store all fixed business values
-- Public  : All declared constants
-- Rules   : R1, R3, R4, R5, R6, R7, R8, R10
-- Author  : Muyango Hirwa Herve | ID: 29276
-- ===========================================

create or replace package reg_constants_pkg as

-- R6: Letter grade boundaries
c_grade_a constant number := 90;
c_grade_b constant number := 80;
c_grade_c constant number := 70;
c_grade_d constant number := 60;
c_pass_mark constant number := 60;

-- R5: Score range and rounding
c_min_score constant number := 0;
c_max_score constant number := 100;
c_round_step constant number := 0.5;

-- R7: GPA calculation
c_gpa_divisor constant number := 25;
c_max_gpa constant number := 4;

-- R4: Minimum GPA for 500-level courses
c_min_gpa_500 constant number := 3.0;
c_course_level_500 constant number := 500;

-- R10: Tuition per credit
c_tuition_rate constant number := 150000;

-- R1, R3, R10: Status values
c_student_active constant varchar2(20) := 'Active';
c_enrollment_active constant varchar2(20) := 'Active';

-- R8: Log action names
c_log_enroll constant varchar2(30) := 'ENROLL';
c_log_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
c_log_score constant varchar2(30) := 'SCORE';
c_log_score_rejected constant varchar2(30) := 'SCORE_REJECTED';
c_log_gpa_update constant varchar2(30) := 'GPA_UPDATE';

end reg_constants_pkg;
/

-- PHASE 1: TEST CONSTANTS

set serveroutput on;

begin
dbms_output.put_line('Grade A: ' || reg_constants_pkg.c_grade_a);
dbms_output.put_line('Pass mark: ' || reg_constants_pkg.c_pass_mark);
dbms_output.put_line('Rounding step: ' || reg_constants_pkg.c_round_step);
dbms_output.put_line('GPA divisor: ' || reg_constants_pkg.c_gpa_divisor);
dbms_output.put_line('Maximum GPA: ' || reg_constants_pkg.c_max_gpa);
dbms_output.put_line('Tuition rate: ' || reg_constants_pkg.c_tuition_rate);
dbms_output.put_line('Student status: ' || reg_constants_pkg.c_student_active);
end;
/

select object_name, object_type, status from user_objects
where object_name = 'REG_CONSTANTS_PKG';