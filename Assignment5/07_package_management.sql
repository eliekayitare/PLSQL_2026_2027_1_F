-- ===========================================
-- ASSIGNMENT 5: PHASE 5.2
-- PACKAGE MANAGEMENT
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- ===========================================
-- 5.2.1: List package specifications and bodies
-- Show compilation status and source line counts
-- ===========================================

SELECT
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM user_objects o
LEFT JOIN user_source s
    ON o.object_name = s.name
    AND o.object_type = s.type
WHERE o.object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
GROUP BY
    o.object_name,
    o.object_type,
    o.status
ORDER BY
    o.object_name,
    o.object_type;
    -- ===========================================
-- 5.2.2: Show package dependencies
-- ===========================================

SELECT
    name AS dependent_package,
    type AS dependent_type,
    referenced_name AS referenced_package,
    referenced_type
FROM user_dependencies
WHERE referenced_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG'
)
AND referenced_type = 'PACKAGE'
ORDER BY
    referenced_name,
    name;
    -- ===========================================
-- 5.2.3: Recompile REGISTRAR_PKG body
-- ===========================================

ALTER PACKAGE registrar_pkg COMPILE BODY;

-- Verify package status after recompilation
SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;
-- ===========================================
-- 5.2.4: List standalone procedures and functions
-- ===========================================

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('PROCEDURE', 'FUNCTION')
ORDER BY object_type, object_name;
-- ===========================================
-- 5.2.5: Check dependencies on old routines
-- ===========================================

SELECT
    name AS dependent_object,
    type AS dependent_type,
    referenced_name AS old_routine,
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
AND referenced_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY referenced_name, name;
-- ===========================================
-- 5.2.6: Check whether packages use old routines
-- ===========================================

SELECT
    name AS dependent_package,
    type AS dependent_type,
    referenced_name AS old_routine,
    referenced_type
FROM user_dependencies
WHERE type IN ('PACKAGE', 'PACKAGE BODY')
AND referenced_name IN (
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
AND referenced_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY name, referenced_name;
-- ===========================================
-- 5.2.7: Retire old Assignment 4 routines
-- ===========================================

DROP FUNCTION FN_CAN_ENROLL;
DROP FUNCTION FN_LETTER_GRADE;
DROP FUNCTION FN_SEATS_LEFT;
DROP FUNCTION FN_STUDENT_AVERAGE;
DROP FUNCTION FN_STUDENT_NAME;

DROP PROCEDURE PR_COURSE_REPORT;
DROP PROCEDURE PR_ENROLL_STUDENT;
DROP PROCEDURE PR_LOG_ACTION;
DROP PROCEDURE PR_RECALCULATE_ALL_GPAS;
DROP PROCEDURE PR_RECALCULATE_GPA;
DROP PROCEDURE PR_RECORD_SCORE;
DROP PROCEDURE PR_ROUND_SCORE;
-- ===========================================
-- 5.2.8: Final package and routine verification
-- ===========================================

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN (
    'PACKAGE',
    'PACKAGE BODY',
    'PROCEDURE',
    'FUNCTION'
)
ORDER BY object_type, object_name;