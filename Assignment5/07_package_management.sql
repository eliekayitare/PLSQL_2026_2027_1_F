
-- =========================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 5: PACKAGE MANAGEMENT
-- Author: Umuhire Sangwa Thania
-- Student ID: 29314
-- =========================================================

-- 1. Verify all package objects

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY object_name, object_type;


-- 2. Count source code lines

SELECT name, type, COUNT(*) AS total_lines
FROM user_source
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
GROUP BY name, type
ORDER BY name, type;


-- 3. Display package dependencies

SELECT name,
       type,
       referenced_name,
       referenced_type
FROM user_dependencies
WHERE name IN (
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
AND referenced_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG'
)
ORDER BY name, referenced_name;


-- 4. Recompile the registrar package body

ALTER PACKAGE registrar_pkg COMPILE BODY;

SHOW ERRORS PACKAGE BODY registrar_pkg;


-- 5. Verify status after recompilation

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG';


-- 6. Identify existing standalone functions and procedures

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;


-- 7. Check dependencies on standalone routines

SELECT name, type, referenced_name, referenced_type
FROM user_dependencies
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
AND referenced_type IN ('FUNCTION', 'PROCEDURE');


-- =========================================================
-- 8. Remove old Assignment 4 standalone routines
-- =========================================================

-- Drop procedures
DROP PROCEDURE pr_recalculate_all_gpas;
DROP PROCEDURE pr_recalculate_gpa;
DROP PROCEDURE pr_enroll_student;
DROP PROCEDURE pr_record_score;
DROP PROCEDURE pr_course_report;
DROP PROCEDURE pr_round_score;
DROP PROCEDURE pr_log_action;

-- Drop functions
DROP FUNCTION fn_can_enroll;
DROP FUNCTION fn_letter_grade;
DROP FUNCTION fn_seats_left;
DROP FUNCTION fn_student_average;
DROP FUNCTION fn_student_name;


-- 9. Verify standalone routines were removed

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_name;


-- 10. Verify all packages remain valid

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY object_name, object_type;