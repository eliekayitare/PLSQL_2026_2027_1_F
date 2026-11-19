SET SERVEROUTPUT ON;

-- ============================================================================
-- PHASE 5.2: DBA Package Inspection, Recompilation, and Cleanup
-- ============================================================================

-- 1. List the four packages (SPECIFICATION and BODY) from USER_OBJECTS with
--    status, plus source line counts from USER_SOURCE
SELECT o.object_name,
       o.object_type,
       o.status,
       COUNT(s.line) AS source_lines
  FROM user_objects o
  LEFT JOIN user_source s
    ON o.object_name = s.name
   AND o.object_type = s.type
 WHERE o.object_name IN (
           'REG_CONSTANTS_PKG',
           'REG_UTIL_PKG',
           'REGISTRAR_PKG',
           'REPORT_PKG'
       )
   AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
 GROUP BY o.object_name, o.object_type, o.status
 ORDER BY o.object_name, o.object_type;

-- 2. Show from USER_DEPENDENCIES which objects depend on REG_CONSTANTS_PKG
--    and REG_UTIL_PKG
SELECT name,
       type,
       referenced_name,
       referenced_type,
       dependency_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
 ORDER BY referenced_name, type, name;

-- 3. Recompile REGISTRAR_PKG body with ALTER PACKAGE ... COMPILE BODY and
--    verify it remains VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
   AND object_type IN ('PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type;

-- 4. Before retiring old standalone Assignment 4 functions and procedures,
--    check USER_DEPENDENCIES to confirm no package still references them
SELECT d.name AS dependent_name,
       d.type AS dependent_type,
       d.referenced_name,
       d.referenced_type
  FROM user_dependencies d
  JOIN user_objects o
    ON d.referenced_name = o.object_name
   AND d.referenced_type = o.object_type
 WHERE o.object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY o.object_type, o.object_name, d.name;

-- 5. Drop standalone Assignment 4 functions and procedures (if they exist)
--    so only the modular packages remain.
--    Review the list of standalone objects from Phase 0.2c first so you only
--    drop old standalone registrar/helper routines you want to retire (and not
--    anything unrelated you wish to keep).
DECLARE
    CURSOR c_standalones IS
        SELECT object_name, object_type
          FROM user_objects
         WHERE object_type IN ('FUNCTION', 'PROCEDURE')
           AND object_name LIKE 'PR\_%' ESCAPE '\';
BEGIN
    FOR rec IN c_standalones LOOP
        EXECUTE IMMEDIATE 'DROP ' || rec.object_type || ' ' || rec.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || rec.object_type || ': ' || rec.object_name);
    END LOOP;
END;
/

-- 6. List USER_OBJECTS again to confirm packages are VALID and retired
--    standalone objects are removed
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;





 -- 1. Check object status and source line counts for all four packages
SELECT o.object_name,
       o.object_type,
       o.status,
       COUNT(s.line) AS source_lines
  FROM user_objects o
  LEFT JOIN user_source s
    ON o.object_name = s.name
   AND o.object_type = s.type
 WHERE o.object_name IN (
           'REG_CONSTANTS_PKG',
           'REG_UTIL_PKG',
           'REGISTRAR_PKG',
           'REPORT_PKG'
       )
   AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
 GROUP BY o.object_name, o.object_type, o.status
 ORDER BY o.object_name, o.object_type;

-- 2. Check dependencies on REG_CONSTANTS_PKG and REG_UTIL_PKG
SELECT name,
       type,
       referenced_name,
       referenced_type,
       dependency_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
 ORDER BY referenced_name, type, name;

-- 3. Confirm all four packages are VALID and retired PR_* procedures are gone
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;