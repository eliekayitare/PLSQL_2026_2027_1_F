-- ===================================
-- FILE   : 07_package_management.sql
-- Purpose: Package management and cleanup
-- ===================================
SET SERVEROUTPUT ON;

PROMPT ===== 1. My four packages (spec + body) =====
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
 ORDER BY object_name, object_type;

PROMPT ===== 2. Source line counts =====
SELECT name, type, COUNT(*) AS lines
  FROM user_source
 WHERE name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
 GROUP BY name, type
 ORDER BY name, type;

PROMPT ===== 3. Dependencies on reg_constants_pkg / reg_util_pkg =====
SELECT name, referenced_name, referenced_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG')
   AND name IN ('REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
 ORDER BY name, referenced_name;

PROMPT ===== 4. Recompile registrar_pkg body =====
ALTER PACKAGE registrar_pkg COMPILE BODY;

-- Show that it is still VALID
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG';

PROMPT ===== 5. Check old standalone objects for dependencies =====
-- First, let's see what standalone functions/procedures exist that aren't our packages
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
   AND object_name NOT IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
 ORDER BY object_name;
 PROMPT ===== 6. Dropping old standalone objects =====
-- Replace these with the actual names from your Step 5 output!
DROP FUNCTION calculate_gpa;
DROP PROCEDURE enroll_student;
DROP PROCEDURE record_score;

PROMPT ===== 7. Final check (should only show packages) =====
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_name;