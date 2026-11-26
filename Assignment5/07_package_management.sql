SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN name FORMAT A22
COLUMN referenced_name FORMAT A22
COLUMN object_name FORMAT A28

PROMPT === 1. The four packages: status ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY object_name, object_type;

PROMPT === 1b. Source lines ===
SELECT name, type, COUNT(*) AS source_lines
FROM   user_source
WHERE  type IN ('PACKAGE', 'PACKAGE BODY')
AND    name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                'REGISTRAR_PKG', 'REPORT_PKG')
GROUP BY name, type
ORDER BY name, type;

PROMPT === 2. Who depends on reg_constants_pkg and reg_util_pkg ===
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    referenced_owner = USER
ORDER BY referenced_name, name, type;

PROMPT === 3. Recompile registrar_pkg body ===
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

PROMPT === 4a. Do any packages still use the old standalone objects? ===
-- Replace the names with your Assignment 4 objects, UPPERCASE,
-- exactly as listed in your Phase 0 "Current objects" output.
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('<OLD_NAME_1>', '<OLD_NAME_2>' /* , ... */)
AND    referenced_type IN ('FUNCTION', 'PROCEDURE')
AND    type IN ('PACKAGE', 'PACKAGE BODY');
-- Expected: no rows selected

PROMPT === 4b. Drop the old standalone objects ===
-- One statement per object, matching the 4a list.
-- DROP FUNCTION  <old_function_name>;
-- DROP PROCEDURE <old_procedure_name>;

PROMPT === 4c. Objects after cleanup ===
SELECT object_name, object_type, status
FROM   user_objects
ORDER BY object_type, object_name;