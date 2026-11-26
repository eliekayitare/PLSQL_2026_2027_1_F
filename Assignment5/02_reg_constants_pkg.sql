--- Phase 1: reg_constants_pkg

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- Grade boundaries
    c_grade_a CONSTANT NUMBER := 90;
    c_grade_b CONSTANT NUMBER := 80;
    c_grade_c CONSTANT NUMBER := 70;
    c_grade_d CONSTANT NUMBER := 60;

    -- Score rules
    c_pass_mark CONSTANT NUMBER := 60;
    c_score_min CONSTANT NUMBER := 0;
    c_score_max CONSTANT NUMBER := 100;
    c_rounding_step CONSTANT NUMBER := 0.5;

    -- GPA rules
    c_gpa_divisor CONSTANT NUMBER := 25;
    c_gpa_max CONSTANT NUMBER := 4.00;
    c_min_gpa_500 CONSTANT NUMBER := 3.00;

    -- Tuition
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Student and enrollment statuses
    c_student_active CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    -- Log action names
    c_log_enrollment CONSTANT VARCHAR2(30) := 'ENROLLMENT';
    c_log_rejection CONSTANT VARCHAR2(30) := 'REJECTION';
    c_log_score_change CONSTANT VARCHAR2(30) := 'SCORE_CHANGE';
    c_log_gpa_change CONSTANT VARCHAR2(30) := 'GPA_CHANGE';
    c_log_score_rejection CONSTANT VARCHAR2(30) := 'SCORE_REJECTION';

END reg_constants_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';