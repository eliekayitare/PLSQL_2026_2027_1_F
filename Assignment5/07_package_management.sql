-- ============================================================================
-- FILE: 07_package_management.sql
-- Purpose: DBA inspection of package objects, source line counts, dependency
--          trees, body recompilation, and safe retirement of Assignment 4 routines.
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

SET SERVEROUTPUT ON;

-- 1. List the four packages (SPECIFICATION and BODY) with status and source line count
SELECT o.object_name,
       o.object_type,
       o.status,
       COUNT(s.line) AS source_lines
  FROM user_objects o
  LEFT JOIN user_source s
    ON o.object_name = s.name
   AND o.object_type = s.type
 WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
   AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
 GROUP BY o.object_name, o.object_type, o.status
 ORDER BY o.object_name, o.object_type;

-- 2. Show dependencies on REG_CONSTANTS_PKG and REG_UTIL_PKG
SELECT referenced_name,
       referenced_type,
       name AS dependent_name,
       type AS dependent_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
 ORDER BY referenced_name, dependent_name, dependent_type;

-- 3. Recompile registrar_pkg body and verify VALID status
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG';

-- 4. Verify no package still depends on standalone Assignment 4 functions/procedures,
--    then DROP all standalone functions/procedures safely.
SELECT d.name AS dependent_package,
       d.type AS dependent_type,
       d.referenced_name AS old_standalone_object,
       d.referenced_type
  FROM user_dependencies d
 WHERE d.referenced_type IN ('FUNCTION', 'PROCEDURE')
   AND d.name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG');

BEGIN
    FOR rec IN (
        SELECT object_name, object_type
          FROM user_objects
         WHERE object_type IN ('FUNCTION', 'PROCEDURE')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ' || rec.object_type || ' ' || rec.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || rec.object_type || ': ' || rec.object_name);
    END LOOP;
END;
/

-- 5. Final USER_OBJECTS verification
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;