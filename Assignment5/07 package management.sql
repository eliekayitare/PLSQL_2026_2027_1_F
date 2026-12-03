-- =====================================================
-- Assignment 5 - Phase 5.2 : Package management (DBA script)
-- Author : Ingabire Alicia | ID: 20251SEN126
-- =====================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1. The four packages (specification and body) with status
SELECT object_name, object_type, status, last_ddl_time
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
AND object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- 1b. Number of source lines of each
SELECT name, type, COUNT(*) AS source_lines
FROM   user_source
WHERE  name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
AND    type IN ('PACKAGE', 'PACKAGE BODY')
GROUP  BY name, type
ORDER  BY name, type;

-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
SELECT referenced_name, name AS dependent_object, type AS dependent_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    type IN ('PACKAGE', 'PACKAGE BODY')
ORDER  BY referenced_name, name, type;

-- 3. Recompile registrar_pkg body and show it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

-- 4. Retire the old Assignment 4 standalone objects
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
AND    referenced_type IN ('FUNCTION', 'PROCEDURE');

-- 4b. DROP the Assignment 4 standalone objects
DROP FUNCTION  fn_can_enroll;
DROP FUNCTION  fn_letter_grade;
DROP FUNCTION  fn_seats_left;
DROP FUNCTION  fn_student_average;
DROP FUNCTION  fn_student_name;
DROP PROCEDURE pr_course_report;
DROP PROCEDURE pr_enroll_student;
DROP PROCEDURE pr_log_action;
DROP PROCEDURE pr_recalculate_all_gpas;
DROP PROCEDURE pr_recalculate_gpa;
DROP PROCEDURE pr_record_score;
DROP PROCEDURE pr_round_score;

-- 4c. List objects again
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;