SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================================
-- PACKAGE : reg_constants_pkg
-- Purpose : the single place where every fixed value of the
--           Registrar Module is defined (R5, R6, R7, R8, R10)
-- Public  : grade boundaries c_grade_a .. c_grade_d, c_pass_mark,
--           score range c_min_score / c_max_score / c_round_step,
--           GPA constants, tuition rate, status values, log
--           action names, grade letters and rule reasons
-- Private : none - this is a specification-only package
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================================
CREATE OR REPLACE PACKAGE reg_constants_pkg AS

  -- R6: lower bound of each letter grade. The pass mark is the
  -- same value as the D boundary, written literally only once.
  c_grade_a        CONSTANT NUMBER := 90;
  c_grade_b        CONSTANT NUMBER := 80;
  c_grade_c        CONSTANT NUMBER := 70;
  c_pass_mark      CONSTANT NUMBER := 60;
  c_grade_d        CONSTANT NUMBER := c_pass_mark;

  -- R5: allowed score range and the rounding step.
  c_min_score      CONSTANT NUMBER := 0;
  c_max_score      CONSTANT NUMBER := 100;
  c_round_step     CONSTANT NUMBER := 0.5;

  -- R7: GPA formula, ceiling and the R4 entry requirement.
  c_gpa_divisor    CONSTANT NUMBER := 25;
  c_max_gpa        CONSTANT NUMBER := 4;
  c_min_gpa_500    CONSTANT NUMBER := 3.0;
  c_default_gpa    CONSTANT NUMBER := 0;
  c_advanced_level CONSTANT VARCHAR2(1) := '5';

  -- R10: tuition and the generic zero used by the reports.
  c_tuition_per_credit CONSTANT NUMBER := 150000;
  c_zero               CONSTANT NUMBER := 0;

  -- R1 / R3: the two places where the module uses 'Active'.
  c_student_status_active   CONSTANT VARCHAR2(20) := 'Active';
  c_enrollment_status_active CONSTANT VARCHAR2(20) := c_student_status_active;

  -- R8: the five values allowed in REGISTRAR_LOG.ACTION.
  c_action_enroll         CONSTANT VARCHAR2(30) := 'ENROLL';
  c_action_enroll_rejected CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
  c_action_score          CONSTANT VARCHAR2(30) := 'SCORE';
  c_action_score_rejected CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
  c_action_gpa_update     CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

  -- R6: the letters returned by reg_util_pkg.letter_grade.
  c_letter_a CONSTANT VARCHAR2(1) := 'A';
  c_letter_b CONSTANT VARCHAR2(1) := 'B';
  c_letter_c CONSTANT VARCHAR2(1) := 'C';
  c_letter_d CONSTANT VARCHAR2(1) := 'D';
  c_letter_f CONSTANT VARCHAR2(1) := 'F';

  -- Decision values returned by registrar_pkg.can_enroll.
  c_ok                      CONSTANT VARCHAR2(30) := 'OK';
  c_reason_student_not_found CONSTANT VARCHAR2(30) := 'STUDENT NOT FOUND';
  c_reason_student_not_active CONSTANT VARCHAR2(30) := 'STUDENT NOT ACTIVE';
  c_reason_course_not_found CONSTANT VARCHAR2(30) := 'COURSE NOT FOUND';
  c_reason_already_enrolled CONSTANT VARCHAR2(30) := 'ALREADY ENROLLED';
  c_reason_course_full      CONSTANT VARCHAR2(30) := 'COURSE FULL';
  c_reason_gpa_too_low      CONSTANT VARCHAR2(30) := 'GPA TOO LOW';

  -- Text used by the utility and report packages.
  c_unknown_student CONSTANT VARCHAR2(30) := 'Unknown student';
  c_unknown_semester CONSTANT VARCHAR2(30) := 'Unknown semester';
  c_not_graded      CONSTANT VARCHAR2(20) := 'Not graded';
  c_not_available   CONSTANT VARCHAR2(10) := 'n/a';
  c_rwf_label       CONSTANT VARCHAR2(10) := 'RWF ';

END reg_constants_pkg;
/
