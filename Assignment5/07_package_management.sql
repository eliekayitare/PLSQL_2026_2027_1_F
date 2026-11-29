-- Phase 5.2: package management (DBA script)
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 100
COLUMN object_name FORMAT A25
COLUMN name FORMAT A25
COLUMN referenced_name FORMAT A25

-- 1. packages, status and source lines
SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*) FROM user_source s
        WHERE  s.name = o.object_name AND s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    o.object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER  BY o.object_name, o.object_type;

-- 2. who depends on reg_constants_pkg and reg_util_pkg
SELECT name, type, referenced_name
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    type IN ('PACKAGE', 'PACKAGE BODY')
ORDER  BY referenced_name, name, type;

-- 3. recompile the body and confirm it is VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'REGISTRAR_PKG';

-- 4a. does any package still use a standalone function/procedure?
SELECT d.name AS package_name, d.type, d.referenced_name AS standalone_object
FROM   user_dependencies d
WHERE  d.type IN ('PACKAGE', 'PACKAGE BODY')
AND    d.referenced_type IN ('FUNCTION', 'PROCEDURE');
-- (expected: no rows)

-- 4b. drop the old standalone objects (skips any that a package still uses)
BEGIN
  FOR r IN (SELECT object_name, object_type FROM user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            AND    object_name NOT IN (SELECT referenced_name FROM user_dependencies
                                       WHERE  type IN ('PACKAGE','PACKAGE BODY')
                                       AND    referenced_type IN ('FUNCTION','PROCEDURE'))) LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
  END LOOP;
END;
/

-- 4c. final list
SELECT object_name, object_type, status FROM user_objects
ORDER  BY object_type, object_name;
