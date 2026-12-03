-- ===========================================
-- FILE    : 07_package_management.sql   (Phase 5.2)
-- Purpose : DBA script - list the packages, show dependencies,
--           recompile registrar_pkg, retire the old standalone
--           Assignment 4 functions and procedures
-- Run as  : lecturer, F5 (Run Script)
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200

-- -------------------------------------------
-- 1. The four packages (spec and body), status and source lines
-- -------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status,
       (SELECT COUNT(*)
        FROM   user_source s
        WHERE  s.name = o.object_name
        AND    s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                         'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY o.object_name, o.object_type;

-- -------------------------------------------
-- 2. Who depends on reg_constants_pkg and reg_util_pkg
-- -------------------------------------------
SELECT name            AS dependent_object,
       type            AS dependent_type,
       referenced_name AS depends_on,
       referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER  BY referenced_name, name, type;

-- -------------------------------------------
-- 3. Recompile the body of registrar_pkg and show it is still VALID
-- -------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status, last_ddl_time
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

-- -------------------------------------------
-- 4. Retire the old standalone Assignment 4 routines
-- 4a. Objects that will be dropped
-- -------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;

-- 4b. Proof that no package uses them (expected: no rows selected)
SELECT d.name AS package_name, d.type, d.referenced_name, d.referenced_type
FROM   user_dependencies d
WHERE  d.type IN ('PACKAGE', 'PACKAGE BODY')
AND    d.referenced_type IN ('FUNCTION', 'PROCEDURE')
AND    d.referenced_owner = USER;

-- 4c. Drop them (only those that no package depends on)
BEGIN
  FOR r IN (SELECT o.object_name, o.object_type
            FROM   user_objects o
            WHERE  o.object_type IN ('FUNCTION', 'PROCEDURE')
            AND    NOT EXISTS (SELECT 1
                               FROM   user_dependencies d
                               WHERE  d.referenced_name = o.object_name
                               AND    d.type IN ('PACKAGE', 'PACKAGE BODY'))
            ORDER  BY o.object_type DESC)   -- procedures first, then functions
  LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
  END LOOP;
END;
/

-- 4d. Objects after the clean-up: only the packages (and other objects) remain
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;
