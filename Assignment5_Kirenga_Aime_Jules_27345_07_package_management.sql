-- ===========================================
-- ASSIGNMENT 5 - PHASE 5.2
-- FILE: 07_package_management.sql
-- PURPOSE: Package management and dependency checks
-- AUTHOR: KIRENGA AIME JULES | ID: 27345
-- ===========================================

SET SERVEROUTPUT ON;

-- ===========================================
-- TASK 1: PACKAGE STATUS AND SOURCE LINE COUNTS
-- ===========================================

SELECT
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM user_objects o
LEFT JOIN user_source s
    ON o.object_name = s.name
   AND o.object_type = s.type
WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
  AND o.object_name IN (
      'REG_CONSTANTS_PKG',
      'REG_UTIL_PKG',
      'REGISTRAR_PKG',
      'REPORT_PKG'
  )
GROUP BY
    o.object_name,
    o.object_type,
    o.status
ORDER BY
    o.object_name,
    o.object_type;


-- ===========================================
-- TASK 2: PACKAGE DEPENDENCIES
-- ===========================================

SELECT
    name AS dependent_package,
    referenced_name AS dependency
FROM user_dependencies
WHERE referenced_type = 'PACKAGE'
  AND referenced_name IN (
      'REG_CONSTANTS_PKG',
      'REG_UTIL_PKG'
  )
ORDER BY referenced_name, name;
