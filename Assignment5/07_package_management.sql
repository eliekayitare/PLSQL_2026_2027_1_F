-- ===========================================
-- SCRIPT  : 07_package_management.sql
-- Purpose : Phase 5 - DBA script: inspect packages, check
--           dependencies, recompile, retire Assignment 4 objects
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
SET SERVEROUTPUT ON;

-- -------------------------------------------
-- 1a. The four packages and their status
-- -------------------------------------------
SELECT object_name, object_type, status, last_ddl_time
FROM user_objects
WHERE object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                      'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- -------------------------------------------
-- 1b. Number of source lines of each part
-- -------------------------------------------
SELECT name, type, COUNT(*) AS source_lines
FROM user_source
WHERE name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
               'REGISTRAR_PKG', 'REPORT_PKG')
GROUP BY name, type
ORDER BY name, type;

-- -------------------------------------------
-- 2. Who depends on reg_constants_pkg and reg_util_pkg?
-- -------------------------------------------
SELECT referenced_name AS used_package,
       name            AS used_by,
       type            AS used_by_type
FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER BY referenced_name, name, type;

-- -------------------------------------------
-- 3. Recompile the registrar_pkg body only
-- -------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

-- still VALID? (the other packages are not affected)
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                      'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

-- -------------------------------------------
-- 4a. Standalone objects BEFORE the clean-up
-- -------------------------------------------
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

-- -------------------------------------------
-- 4b. Does any PACKAGE still use them? (expected: no rows)
-- -------------------------------------------
SELECT name AS package_name, type, referenced_name, referenced_type
FROM user_dependencies
WHERE type IN ('PACKAGE', 'PACKAGE BODY')
  AND referenced_type IN ('FUNCTION', 'PROCEDURE');

-- -------------------------------------------
-- 4c. Drop the old Assignment 4 objects
--     (only those that exist -> no error on a fresh database)
-- -------------------------------------------
BEGIN
    FOR o IN (SELECT object_name, object_type
              FROM user_objects
              WHERE object_type IN ('FUNCTION', 'PROCEDURE')
                AND object_name IN ('NAME_1',      -- <- replace with YOUR
                                    'NAME_2',      --    Assignment 4 names
                                    'NAME_3'))     --    (in CAPITALS)
    LOOP
        EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || o.object_type || ' ' || o.object_name);
    END LOOP;
END;
/

-- -------------------------------------------
-- 4d. Objects AFTER the clean-up
-- -------------------------------------------
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER BY object_type, object_name;