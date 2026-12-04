-- 1. Package status and source size
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('PACKAGE','PACKAGE BODY')
  AND object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG');

SELECT name, type, COUNT(*) AS source_lines
FROM user_source
WHERE type IN ('PACKAGE','PACKAGE BODY') AND name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG')
GROUP BY name, type;

-- 2. Who depends on reg_constants_pkg and reg_util_pkg
SELECT name, type, referenced_name
FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG')
  AND referenced_owner = USER;

-- 3. ALTER PACKAGE registrar_pkg COMPILE BODY;
--    then re-query user_objects to show it is still VALID

-- 4. Retire old objects
--    a) SELECT name, type, referenced_name FROM user_dependencies
--       WHERE referenced_name IN (<your A4 object names>) AND type LIKE 'PACKAGE%';
--       (should return no rows)
--    b) DROP FUNCTION <name>; DROP PROCEDURE <name>; ... one for each
--    c) SELECT object_name, object_type, status FROM user_objects ORDER BY object_type, object_name;