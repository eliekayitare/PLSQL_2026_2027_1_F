-- =============================================================================
-- File: 07_package_management.sql
-- Phase 5.2: DBA Package Inspection, Recompilation, and Standalone Retirement
--          (INSY 8311 - Assignment 5)
-- =============================================================================

SET SERVEROUTPUT ON;

-- -----------------------------------------------------------------------------
-- 1. List the four packages (SPECIFICATION and BODY) from USER_OBJECTS
--    and count source lines from USER_SOURCE
-- -----------------------------------------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status,
       NVL(s.line_count, 0) AS source_lines
  FROM user_objects o
  LEFT JOIN (
      SELECT name,
             type,
             COUNT(*) AS line_count
        FROM user_source
       WHERE name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
         AND type IN ('PACKAGE', 'PACKAGE BODY')
       GROUP BY name, type
  ) s
    ON o.object_name = s.name
   AND o.object_type = s.type
 WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
   AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
 ORDER BY o.object_name,
          CASE o.object_type WHEN 'PACKAGE' THEN 1 ELSE 2 END;

-- -----------------------------------------------------------------------------
-- 2. Show which packages depend on REG_CONSTANTS_PKG and REG_UTIL_PKG
-- -----------------------------------------------------------------------------
SELECT referenced_name,
       referenced_type,
       name            AS dependent_name,
       type            AS dependent_type,
       dependency_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
   AND referenced_type = 'PACKAGE'
 ORDER BY referenced_name, name, type;

-- -----------------------------------------------------------------------------
-- 3. Recompile REGISTRAR_PKG body and verify it remains VALID
-- -----------------------------------------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

SELECT line,
       position,
       text
  FROM user_errors
 WHERE name = 'REGISTRAR_PKG'
 ORDER BY line, position;

-- -----------------------------------------------------------------------------
-- 4. Retire old standalone Assignment 4 functions and procedures:
--    (a) Check USER_DEPENDENCIES first to confirm no package still uses them
--    (b) DROP remaining standalone functions and procedures
--    (c) List USER_OBJECTS again
-- -----------------------------------------------------------------------------
SELECT d.referenced_name,
       d.referenced_type,
       d.name            AS dependent_name,
       d.type            AS dependent_type
  FROM user_dependencies d
  JOIN user_objects o
    ON d.referenced_name = o.object_name
   AND d.referenced_type = o.object_type
 WHERE o.object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY d.referenced_name, d.name;

-- Drop remaining standalone functions and procedures
BEGIN
    FOR obj IN (
        SELECT object_name, object_type
          FROM user_objects
         WHERE object_type IN ('FUNCTION', 'PROCEDURE')
         ORDER BY object_type, object_name
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ' || obj.object_type || ' ' || obj.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || obj.object_type || ': ' || obj.object_name);
    END LOOP;
END;
/

-- List USER_OBJECTS again after retiring standalone objects
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name; 