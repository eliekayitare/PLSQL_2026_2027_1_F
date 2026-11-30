-- =============================================================================
-- SCRIPT  : 07_package_management.sql
-- PURPOSE : Phase 5.2 - DBA Package Inspection, Dependencies, Recompile & Cleanup
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;

-- 1. List all 4 packages (spec & body) with status and line count from USER_SOURCE
SELECT 
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM USER_OBJECTS o
LEFT JOIN USER_SOURCE s
       ON o.object_name = s.name
      AND o.object_type = s.type
WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
GROUP BY o.object_name, o.object_type, o.status
ORDER BY o.object_name, o.object_type;

-- 2. Show dependencies on REG_CONSTANTS_PKG and REG_UTIL_PKG
SELECT 
    name AS dependent_object,
    type AS dependent_type,
    referenced_name,
    referenced_type
FROM USER_DEPENDENCIES
WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER BY referenced_name, name;

-- 3. Recompile registrar_pkg body and verify VALID status
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM USER_OBJECTS
WHERE object_name = 'REGISTRAR_PKG';

-- 4. Verify no package depends on old standalone Assignment 4 functions/procedures
SELECT 
    name AS dependent_object,
    type AS dependent_type,
    referenced_name,
    referenced_type
FROM USER_DEPENDENCIES
WHERE referenced_name IN (
    'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
    'FN_CAN_ENROLL', 'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
    'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
);

-- 5. Drop old standalone Assignment 4 functions and procedures
BEGIN
    FOR r_old IN (
        SELECT object_name, object_type
        FROM USER_OBJECTS
        WHERE object_type IN ('FUNCTION', 'PROCEDURE')
          AND object_name IN (
              'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
              'FN_CAN_ENROLL', 'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
              'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
          )
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ' || r_old.object_type || ' ' || r_old.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r_old.object_type || ': ' || r_old.object_name);
    END LOOP;
END;
/

-- 6. Final USER_OBJECTS listing confirming only clean valid packages remain
SELECT object_name, object_type, status
FROM USER_OBJECTS
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
ORDER BY object_name, object_type;