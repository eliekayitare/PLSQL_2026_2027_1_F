-- package: reg_constants_pkg
-- purpose: share fixed registrar rules and message values
-- public: grade thresholds, score limits, gpa values, statuses, tuition rate and log actions
-- author: davy karl karuranga | id: 29197
create or replace package reg_constants_pkg is
    c_grade_a constant number := 90;
    c_grade_b constant number := 80;
    c_grade_c constant number := 70;
    c_grade_d constant number := 60;
    c_pass_mark constant number := 60;
    c_score_min constant number := 0;
    c_score_max constant number := 100;
    c_round_step constant number := 0.5;
    c_gpa_divisor constant number := 25;
    c_gpa_max constant number := 4;
    c_level_500 constant varchar2(1) := '5';
    c_min_level_500_gpa constant number := 3.0;
    c_tuition_per_credit constant number := 150000;
    c_student_active constant varchar2(10) := 'Active';
    c_enrollment_active constant varchar2(10) := 'Active';
    c_log_enroll constant varchar2(30) := 'ENROLL';
    c_log_enroll_rejected constant varchar2(30) := 'ENROLL_REJECTED';
    c_log_score constant varchar2(30) := 'SCORE';
    c_log_score_rejected constant varchar2(30) := 'SCORE_REJECTED';
    c_log_gpa_update constant varchar2(30) := 'GPA_UPDATE';
    c_letter_a constant varchar2(1) := 'A';
    c_letter_b constant varchar2(1) := 'B';
    c_letter_c constant varchar2(1) := 'C';
    c_letter_d constant varchar2(1) := 'D';
    c_letter_f constant varchar2(1) := 'F';
end reg_constants_pkg;
/

set serveroutput on;

begin
    dbms_output.put_line(
        'Tuition per credit: ' ||
        reg_constants_pkg.c_tuition_per_credit
    );
end;
/