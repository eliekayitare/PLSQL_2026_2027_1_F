-- ===========================================
-- SCRIPT  : 07_package_management.sql (Phase 5.2, for the DBA)
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN object_name FORMAT A25
COLUMN name        FORMAT A25
COLUMN referenced_name FORMAT A25

-- 1. Packages (spec + body) with status
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER  BY object_name, object_type;

-- 1b. Source lines
SELECT name, type, COUNT(*) AS source_lines
FROM   user_source
WHERE  name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
AND    type IN ('PACKAGE','PACKAGE BODY')
GROUP  BY name, type
ORDER  BY name, type;

-- 2. Who depends on the constants and utility packages
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG')
AND    name IN ('REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER  BY referenced_name, name, type;

-- 3. Recompile the body only and show it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'REGISTRAR_PKG';

-- 4a. Does any package still use a standalone function/procedure?  (expect 0 rows)
SELECT d.name, d.type, d.referenced_name, d.referenced_type
FROM   user_dependencies d
WHERE  d.type IN ('PACKAGE','PACKAGE BODY')
AND    d.referenced_type IN ('FUNCTION','PROCEDURE');

-- 4b. Drop the old standalone objects (stops if any package still depends on them)
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n
  FROM   user_dependencies
  WHERE  type IN ('PACKAGE','PACKAGE BODY')
  AND    referenced_type IN ('FUNCTION','PROCEDURE');
  IF v_n > 0 THEN
    RAISE_APPLICATION_ERROR(-20001, 'A package still uses a standalone routine - nothing dropped.');
  END IF;
  FOR r IN (SELECT object_name, object_type FROM user_objects
            WHERE  object_type IN ('FUNCTION','PROCEDURE')) LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
  END LOOP;
END;
/

-- 4c. Final listing
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION','PROCEDURE','PACKAGE','PACKAGE BODY')
ORDER  BY object_type, object_name;
