-- ============================================================================
-- PACKAGE: reg_constants_pkg
-- Purpose: Centralize all fixed business rule values, thresholds, statuses,
--          and log action constants (R1-R10). Specification only.
-- Public : c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min,
--          c_pass_mark, c_min_score, c_max_score, c_round_step,
--          c_gpa_divisor, c_gpa_max, c_500_level_min_gpa, c_tuition_per_credit,
--          c_status_active, c_act_enroll, c_act_enroll_rej, c_act_score,
--          c_act_score_rej, c_act_gpa_upd
-- Author : Ingabire Urujeni Rena | ID: 20251SEN244
-- ============================================================================

CREATE OR REPLACE PACKAGE reg_constants_pkg IS
    -- Grade boundaries (Rule 6)
    c_grade_a_min        CONSTANT NUMBER       := 90;
    c_grade_b_min        CONSTANT NUMBER       := 80;
    c_grade_c_min        CONSTANT NUMBER       := 70;
    c_grade_d_min        CONSTANT NUMBER       := 60;
    c_pass_mark          CONSTANT NUMBER       := 60;

    -- Score validation and rounding (Rule 5)
    c_min_score          CONSTANT NUMBER       := 0;
    c_max_score          CONSTANT NUMBER       := 100;
    c_round_step         CONSTANT NUMBER       := 0.5;

    -- GPA calculation and 500-level prerequisite threshold (Rule 4, Rule 7)
    c_gpa_divisor        CONSTANT NUMBER       := 25;
    c_gpa_max            CONSTANT NUMBER       := 4.00;
    c_500_level_min_gpa  CONSTANT NUMBER       := 3.00;

    -- Financial rate (Rule 10)
    c_tuition_per_credit CONSTANT NUMBER       := 150000;

    -- Status values (Rule 1, Rule 3, Rule 10)
    c_status_active      CONSTANT VARCHAR2(20) := 'Active';

    -- Registrar log action identifiers (Rule 8)
    c_act_enroll         CONSTANT VARCHAR2(30) := 'ENROLL';
    c_act_enroll_rej     CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_act_score          CONSTANT VARCHAR2(30) := 'SCORE';
    c_act_score_rej      CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';
    c_act_gpa_upd        CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
END reg_constants_pkg;
/