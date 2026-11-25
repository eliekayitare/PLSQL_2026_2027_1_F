SET SERVEROUTPUT ON

-- ===========================================
-- SCRIPT  : 07_package_management.sql (Phase 5.2)
-- Purpose : for the database administrator: lists the four packages,
--           shows their dependencies, recompiles registrar_pkg and
--           retires the old standalone Assignment 4 objects
-- Params  : none
-- Returns : none
-- Rules   : none
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================

-- -------------------------------------------
-- 1. The four packages (specification and body) with status and size
-- -------------------------------------------
SELECT o.object_name,
o.object_type,
o.status,
(SELECT COUNT(*)
FROM user_source s
WHERE s.name = o.object_name
AND s.type = o.object_type) AS source_lines
FROM user_objects o
WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY o.object_name, o.object_type;

-- -------------------------------------------
-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
-- -------------------------------------------
SELECT referenced_name,
name AS depends_on_it,
type AS object_type
FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY referenced_name, name, type;

-- -------------------------------------------
-- 3. Recompile the body of registrar_pkg and show it is still VALID
-- (a recompile also resets the package state of the session)
-- -------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

-- -------------------------------------------
-- 4. Retire the old standalone Assignment 4 objects
-- 4a. Show that no package still uses them (this query must return no rows)
-- -------------------------------------------
SELECT name AS package_name,
type,
referenced_name AS old_object_used
FROM user_dependencies
WHERE type IN ('PACKAGE', 'PACKAGE BODY')
AND referenced_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT');

-- 4b. Drop them (procedures first, then functions; only the ones that exist)
BEGIN
FOR r IN (SELECT object_type, object_name
FROM user_objects
WHERE object_type IN ('PROCEDURE', 'FUNCTION')
AND object_name IN ('PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT',
'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL')
ORDER BY object_type DESC, object_name)
LOOP
EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
END LOOP;
END;
/

-- 4c. List the functions, procedures and packages again
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER BY object_type, object_name;