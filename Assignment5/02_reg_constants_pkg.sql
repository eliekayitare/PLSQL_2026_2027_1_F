SET SERVEROUTPUT ON;

-- ============================================================================
-- PACKAGE: reg_constants_pkg
-- Purpose: Centralize all fixed business rule values, grade boundaries,
--          status codes, and log action names as public constants (R1-R10).
-- Public : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--          c_pass_mark, c_score_min, c_score_max, c_score_step,
--          c_gpa_divisor, c_gpa_max, c_level500_min_gpa, c_level500_pattern,
--          c_tuition_per_credit, c_status_active, c_log_enroll,
--          c_log_enroll_rejected, c_log_score, c_log_score_rejected,
--          c_log_gpa_update
-- Author : IRIBAGIZA Benitha Laura | ID: 29594
-- ============================================================================
CREATE OR REPLACE PACKAGE reg_constants_pkg IS
    -- Letter grade lower boundaries (Rule R6)
    c_grade_a_min         CONSTANT NUMBER       := 90;
    c_grade_b_min         CONSTANT NUMBER       := 80;
    c_grade_c_min         CONSTANT NUMBER       := 70;
    c_grade_d_min         CONSTANT NUMBER       := 60;
    c_pass_mark           CONSTANT NUMBER       := 60;

    -- Score validation and rounding parameters (Rule R5)
    c_score_min           CONSTANT NUMBER       := 0;
    c_score_max           CONSTANT NUMBER       := 100;
    c_score_step          CONSTANT NUMBER       := 0.5;

    -- GPA calculation and 500-level prerequisite rules (Rules R4, R7)
    c_gpa_divisor         CONSTANT NUMBER       := 25;
    c_gpa_max             CONSTANT NUMBER       := 4.00;
    c_level500_min_gpa    CONSTANT NUMBER       := 3.0;
    c_level500_pattern    CONSTANT VARCHAR2(10) := '%5__';

    -- Tuition calculation rate in RWF per credit (Rule R10)
    c_tuition_per_credit  CONSTANT NUMBER       := 150000;

    -- Student and enrollment status values (Rules R1, R3, R10)
    c_status_active       CONSTANT VARCHAR2(20) := 'Active';

    -- REGISTRAR_LOG action values (Rule R8)
    c_log_enroll          CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score           CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_score_rejected  CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update      CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/

-- Test reading some constants
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REG_CONSTANTS_PKG';

BEGIN
    DBMS_OUTPUT.PUT_LINE('Tuition per credit: ' || reg_constants_pkg.c_tuition_per_credit);
    DBMS_OUTPUT.PUT_LINE('Grade A min: ' || reg_constants_pkg.c_grade_a_min);
END;
/