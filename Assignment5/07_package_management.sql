-- ===========================================
-- FILE    : 07_package_management.sql
-- Purpose : Phase 5.2 - DBA script: status, size, dependencies,
--           recompile, retire old standalone objects
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- Branch  : 29556_larissa_daniella_niyoyita_assignment5
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN object_name FORMAT A22
COLUMN name        FORMAT A22
COLUMN referenced_name FORMAT A22

PROMPT ===== 1. The four packages (specification and body) =====
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
 ORDER BY object_name, object_type;

PROMPT ===== 2. Source lines per specification and body =====
SELECT name, type, COUNT(*) AS source_lines
  FROM user_source
 WHERE name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                'REGISTRAR_PKG', 'REPORT_PKG')
   AND type IN ('PACKAGE', 'PACKAGE BODY')
 GROUP BY name, type
 ORDER BY name, type;

PROMPT ===== 3. Who depends on reg_constants_pkg and reg_util_pkg =====
SELECT name, type, referenced_name, referenced_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
   AND name IN ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
 ORDER BY referenced_name, name, type;

PROMPT ===== 4. Recompile registrar_pkg body =====
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

PROMPT ===== 5a. Old standalone functions and procedures =====
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;

PROMPT ===== 5b. Do any of my packages still use them? (expect: no rows) =====
SELECT d.name AS package_name, d.type, d.referenced_name, d.referenced_type
  FROM user_dependencies d
 WHERE d.name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                  'REGISTRAR_PKG', 'REPORT_PKG')
   AND d.referenced_owner = USER
   AND d.referenced_type IN ('FUNCTION', 'PROCEDURE');

PROMPT ===== 6. Dropping the old standalone objects =====
DECLARE
   v_in_use NUMBER;
BEGIN
   -- safety check: stop if a package still depends on any of them
   SELECT COUNT(*)
     INTO v_in_use
     FROM user_dependencies d
    WHERE d.name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                     'REGISTRAR_PKG', 'REPORT_PKG')
      AND d.referenced_owner = USER
      AND d.referenced_type IN ('FUNCTION', 'PROCEDURE');

   IF v_in_use > 0 THEN
      RAISE_APPLICATION_ERROR(-20001,
         'A package still uses a standalone routine - nothing dropped.');
   END IF;

   FOR r IN (SELECT object_name, object_type
               FROM user_objects
              WHERE object_type IN ('FUNCTION', 'PROCEDURE')
              ORDER BY object_type, object_name)
   LOOP
      EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
      DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
   END LOOP;
END;
/

PROMPT ===== 7. Final listing (packages remain, no standalone routines) =====
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type, object_name;