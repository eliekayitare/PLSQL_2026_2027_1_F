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



SELECT name, type, referenced_name, referenced_type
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

-- Drop old standalone procedures

DROP PROCEDURE PR_RECALCULATE_ALL_GPAS;
DROP PROCEDURE PR_ENROLL_STUDENT;
DROP PROCEDURE PR_RECORD_SCORE;
DROP PROCEDURE PR_COURSE_REPORT;
DROP PROCEDURE PR_RECALCULATE_GPA;

-- Drop old standalone functions

DROP FUNCTION FN_CAN_ENROLL;
DROP FUNCTION FN_LETTER_GRADE;
DROP FUNCTION FN_SEATS_LEFT;
DROP FUNCTION FN_STUDENT_AVERAGE;
DROP FUNCTION FN_STUDENT_NAME;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
AND object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY object_name, object_type;

PROMPT ===== 7. Final check (should only show packages) =====
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_name;
 