-- ===========================================
-- 07_package_management.sql  (Phase 5.2)
-- Purpose : DBA checks on the four packages, recompile, retire old objects
-- Author  : UWAMARIYA HENRIETTE | ID: 29585
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- 1. The four packages: status and number of source lines
SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*) FROM user_source s
         WHERE s.name = o.object_name AND s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY o.object_name, o.object_type;

-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
SELECT name, type, referenced_name
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    referenced_owner = USER
AND    type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY referenced_name, name, type;

-- 3. Recompile registrar_pkg and show that it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

-- 4a. Old standalone routines currently in the schema
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

-- 4b. Does any package still use a standalone routine? Expect no rows.
SELECT d.name AS package_name, d.type, d.referenced_name, d.referenced_type
FROM   user_dependencies d
WHERE  d.type IN ('PACKAGE', 'PACKAGE BODY')
AND    d.referenced_owner = USER
AND    d.referenced_type IN ('FUNCTION', 'PROCEDURE');

-- 4c. Drop the old routines listed below. Put the names of your old
--     Registrar routines in v_names, e.g. SYS.ODCIVARCHAR2LIST('FN_A', 'PROC_B').
--     DROP cannot be undone and commits, so list only objects you are sure about.
DECLARE
  v_names   SYS.ODCIVARCHAR2LIST := SYS.ODCIVARCHAR2LIST();
  v_dropped NUMBER := 0;
BEGIN
  FOR i IN 1 .. v_names.COUNT LOOP
    FOR o IN (SELECT object_name, object_type
                FROM user_objects
               WHERE object_type IN ('FUNCTION', 'PROCEDURE')
                 AND object_name = UPPER(v_names(i))) LOOP
      EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name;
      DBMS_OUTPUT.PUT_LINE('Dropped ' || o.object_type || ' ' || o.object_name);
      v_dropped := v_dropped + 1;
    END LOOP;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(v_dropped || ' object(s) dropped.');
END;
/

-- 4d. List the standalone routines again
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;