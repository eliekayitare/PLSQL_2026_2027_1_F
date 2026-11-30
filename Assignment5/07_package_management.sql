-- SCRIPT : 07_package_management.sql
-- Purpose: Inspect package objects, line counts, dependencies, recompile body,
--        and safely retire old standalone Assignment 4 functions/procedures
-- Author : Tuyumvire Elissa | ID: 29736

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 1. List all 4 packages (spec & body) with status and source line count
SELECT o.object_name,
       o.object_type,
       o.status,
       COUNT(s.line) AS source_lines
  FROM user_objects o
  LEFT JOIN user_source s
    ON o.object_name = s.name
   AND o.object_type = s.type
 WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
 GROUP BY o.object_name, o.object_type, o.status
 ORDER BY o.object_name, o.object_type;

-- 2. Show which packages depend on REG_CONSTANTS_PKG and REG_UTIL_PKG
SELECT name            AS dependent_object,
       type            AS dependent_type,
       referenced_name AS referenced_package,
       referenced_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
   AND name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
 ORDER BY referenced_name, name, type;

-- 3. Recompile registrar_pkg body and confirm it remains VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

-- 4a. Prove via USER_DEPENDENCIES that no package still uses standalone routines
SELECT name            AS package_name,
       type            AS package_part,
       referenced_name AS standalone_routine,
       referenced_type
  FROM user_dependencies
 WHERE type IN ('PACKAGE', 'PACKAGE BODY')
   AND referenced_type IN ('FUNCTION', 'PROCEDURE');

-- 4b. Retire (DROP) all old standalone Assignment 4 functions and procedures
BEGIN
    FOR obj IN (
        SELECT object_name, object_type
          FROM user_objects
         WHERE object_type IN ('FUNCTION', 'PROCEDURE')
         ORDER BY object_type, object_name
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ' || obj.object_type || ' ' || obj.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped standalone ' || obj.object_type || ': ' || obj.object_name);
    END LOOP;
END;
/

-- 4c. Final USER_OBJECTS listing confirming only packages remain
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;