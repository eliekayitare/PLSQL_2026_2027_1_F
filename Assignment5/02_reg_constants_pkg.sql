/*
PACKAGE: reg_util_pkg
Purpose: Shared SQL-safe helper functions and overloaded utilities (R1, R3, R5, R6, R10)
Public : letter_grade, round_score, student_name (2 versions),
         seats_left (2 versions), format_rwf
Author : Cynthia Uwase  ID: 29582
*/

CREATE OR REPLACE PACKAGE reg_constants_pkg AS
    -- Grade boundaries & pass mark (Rules R5, R6)
    c_grade_a_min        CONSTANT NUMBER       := 90;
    c_grade_b_min        CONSTANT NUMBER       := 80;
    c_grade_c_min        CONSTANT NUMBER       := 70;
    c_grade_d_min        CONSTANT NUMBER       := 60;
    c_pass_mark          CONSTANT NUMBER       := 60;
     c_student_active      CONSTANT VARCHAR2(20) := 'Active';
    -- Score validation & rounding step (Rule R5)
    c_min_score          CONSTANT NUMBER       := 0;
    c_max_score          CONSTANT NUMBER       := 100;
    c_round_step         CONSTANT NUMBER       := 0.5;

    -- GPA & 500-level eligibility constants (Rules R4, R7)
    c_gpa_divisor        CONSTANT NUMBER       := 25;
    c_max_gpa            CONSTANT NUMBER       := 4;
    c_min_gpa_500_level  CONSTANT NUMBER       := 3.0;

    -- Tuition rate (Rule R10)
    c_tuition_per_credit CONSTANT NUMBER       := 150000;

    -- Status value (Rules R1, R3, R10)
    c_status_active      CONSTANT VARCHAR2(20) := 'Active';

    -- Audit log action constants (Rule R8)
    c_act_enroll         CONSTANT VARCHAR2(30) := 'ENROLL';
    c_act_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_act_score          CONSTANT VARCHAR2(30) := 'SCORE';
    c_act_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_act_gpa_update     CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/
SHOW ERRORS PACKAGE reg_constants_pkg

-- Status check: expect one PACKAGE row, VALID, and no PACKAGE BODY row
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_CONSTANTS_PKG';


BEGIN
  DBMS_OUTPUT.PUT_LINE('tuition rate : ' || reg_constants_pkg.c_tuition_per_credit);
  DBMS_OUTPUT.PUT_LINE('gpa divisor  : ' || reg_constants_pkg.c_gpa_divisor);
  DBMS_OUTPUT.PUT_LINE('active status: ' || reg_constants_pkg.c_student_active);
END;
/