-- ============================================================================
-- SCRIPT: 07_package_management.sql
-- PHASE : Phase 5.2 - Package Management (database administrator script)
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- 1. The four packages with status and number of source lines
-- ============================================================================
SELECT
    o.object_name,
    o.object_type,
    o.status,
    (SELECT COUNT(*)
       FROM user_source s
      WHERE s.name = o.object_name
        AND s.type = o.object_type)  AS source_lines
FROM user_objects o
WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY o.object_name, o.object_type;

-- ============================================================================
-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
-- ============================================================================
SELECT referenced_name, name AS dependent_name, type AS dependent_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
   AND referenced_type = 'PACKAGE'
 ORDER BY referenced_name, name, type;

-- ============================================================================
-- 3. Recompile only the body of registrar_pkg and show that it is still VALID
-- ============================================================================
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

-- ============================================================================
-- 4. Retire the old standalone Assignment 4 functions and procedures
-- ============================================================================

-- 4a. Does any package still use them? (expected: no rows)
SELECT name, type, referenced_name, referenced_type
  FROM user_dependencies
 WHERE type IN ('PACKAGE', 'PACKAGE BODY')
   AND referenced_type IN ('FUNCTION', 'PROCEDURE');

-- 4b. Drop them (the objects listed by the Phase 0 baseline, query 3)
BEGIN
    FOR r IN (SELECT object_name, object_type
                FROM user_objects
               WHERE object_type IN ('FUNCTION', 'PROCEDURE'))
    LOOP
        EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
    END LOOP;
END;
/

-- 4c. List USER_OBJECTS again (expected: no standalone function or procedure)
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;