-- ===========================================
-- SCRIPT  : 07_package_management.sql (Phase 5.2)
-- Purpose : DBA checks, recompilation, retiring old standalone objects
-- Author  : Uwera Justine ID:28866
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200

-- 1. The four packages: status and source lines
SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*) FROM user_source s
         WHERE s.name = o.object_name AND s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER  BY o.object_name, o.object_type;

-- 2. Who depends on reg_constants_pkg and reg_util_pkg?
SELECT name, type, referenced_name
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG')
AND    type IN ('PACKAGE','PACKAGE BODY')
ORDER  BY referenced_name, name, type;

-- 3. Recompile the body only and show it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'REGISTRAR_PKG';

-- 4a. Old standalone routines and whether any package still uses them
SELECT o.object_name, o.object_type,
       (SELECT COUNT(*) FROM user_dependencies d
         WHERE d.referenced_name = o.object_name
           AND d.referenced_type = o.object_type
           AND d.type IN ('PACKAGE','PACKAGE BODY')) AS used_by_packages
FROM   user_objects o
WHERE  o.object_type IN ('FUNCTION','PROCEDURE')
ORDER  BY o.object_type, o.object_name;

-- 4b. Drop only the routines that no package uses
BEGIN
  FOR r IN (SELECT o.object_name, o.object_type
              FROM user_objects o
             WHERE o.object_type IN ('FUNCTION','PROCEDURE')
               AND NOT EXISTS (SELECT 1 FROM user_dependencies d
                                WHERE d.referenced_name = o.object_name
                                  AND d.referenced_type = o.object_type
                                  AND d.type IN ('PACKAGE','PACKAGE BODY'))) LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
  END LOOP;
END;
/

-- 4c. Final list of objects
SELECT object_name, object_type, status FROM user_objects
ORDER BY object_type, object_name;
