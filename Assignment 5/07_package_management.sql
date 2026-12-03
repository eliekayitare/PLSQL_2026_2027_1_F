SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 5.2: Package Management & Retiring Old Standalone Routines
-- ============================================================================

-- 1. Four packages (spec and body) status and line counts
SELECT
    o.object_name,
    o.object_type,
    o.status,
    NVL(s.line_count, 0) AS source_lines
FROM user_objects o
LEFT JOIN (
    SELECT
        name,
        type,
        COUNT(*) AS line_count
    FROM user_source
    GROUP BY name, type
) s
  ON s.name = o.object_name
 AND s.type = o.object_type
WHERE o.object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY o.object_name, o.object_type;

-- 2. Dependencies on reg_constants_pkg and reg_util_pkg
SELECT
    name,
    type,
    referenced_owner,
    referenced_name,
    referenced_type,
    dependency_type
FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER BY referenced_name, type, name;

-- 3. Recompile registrar_pkg body and verify VALID status
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

-- 4. Check that no object/package depends on old Assignment 4 standalone routines
SELECT
    name,
    type,
    referenced_name,
    referenced_type
FROM user_dependencies
WHERE referenced_name IN (
    'FN_CAN_ENROLL',
    'FN_LETTER_GRADE',
    'FN_SEATS_LEFT',
    'FN_STUDENT_AVERAGE',
    'FN_STUDENT_NAME',
    'PR_COURSE_REPORT',
    'PR_ENROLL_STUDENT',
    'PR_LOG_ACTION',
    'PR_RECALCULATE_ALL_GPAS',
    'PR_RECALCULATE_GPA',
    'PR_RECORD_SCORE',
    'PR_ROUND_SCORE'
)
ORDER BY referenced_name, name;

-- 5. Drop old standalone Assignment 4 functions and procedures
DROP FUNCTION fn_can_enroll;
DROP FUNCTION fn_letter_grade;
DROP FUNCTION fn_seats_left;
DROP FUNCTION fn_student_average;
DROP FUNCTION fn_student_name;

DROP PROCEDURE pr_course_report;
DROP PROCEDURE pr_enroll_student;
DROP PROCEDURE pr_log_action;
DROP PROCEDURE pr_recalculate_all_gpas;
DROP PROCEDURE pr_recalculate_gpa;
DROP PROCEDURE pr_record_score;
DROP PROCEDURE pr_round_score;

-- 6. List USER_OBJECTS again after cleanup
SELECT
    object_name,
    object_type,
    status,
    last_ddl_time
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;