NAMES:UWASE QUESIE
ID:29208

-- ===================================
-- SCRIPT  : 07_package_management.sql
-- Purpose : Phase 5.2 - Package management and retiring old objects
-- Author  : [Your Name] | ID: [Your ID]
-- ===================================

SET SERVEROUTPUT ON;

SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*) FROM user_source s WHERE s.name = o.object_name AND s.type = o.object_type) AS src_lines
FROM user_objects o
WHERE o.object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER BY o.object_name, o.object_type;

SELECT name, referenced_name, referenced_type FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG') ORDER BY referenced_name, name;

ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'REGISTRAR_PKG';

-- Drop statements commented out to prevent ORA-00942 errors
/*
DROP PROCEDURE prc_department_employees;
DROP FUNCTION fn_letter_grade;
DROP FUNCTION fn_student_name;
DROP FUNCTION fn_seats_left;
DROP PROCEDURE pr_log_action;
DROP PROCEDURE pr_enroll_student;
*/

SELECT object_name, object_type, status FROM user_objects
WHERE object_type IN ('PACKAGE','PACKAGE BODY','FUNCTION','PROCEDURE')
ORDER BY object_type, object_name;