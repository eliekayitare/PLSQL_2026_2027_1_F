-- ============================================================================
-- SCRIPT  : 07_package_management.sql
-- PURPOSE : Phase 5.2 - DBA Package Inspection, Dependency Audit,
--           Recompilation, and Retirement of Assignment 4 Standalone Objects
-- MODULE  : Registrar Module 2.0
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================

SET SERVEROUTPUT ON;

-- ----------------------------------------------------------------------------
-- 1. List all 4 Module Packages (Spec & Body) with Status and Line Count
-- ----------------------------------------------------------------------------
SELECT 
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM user_objects o
LEFT JOIN user_source s
    ON o.object_name = s.name
   AND o.object_type = s.type
WHERE o.object_name IN (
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

-- ----------------------------------------------------------------------------
-- 2. Show Package Dependencies on REG_CONSTANTS_PKG and REG_UTIL_PKG
-- ----------------------------------------------------------------------------
SELECT 
    name AS dependent_object,
    type AS dependent_type,
    referenced_name,
    referenced_type
FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER BY 
    referenced_name, 
    name, 
    type;

-- ----------------------------------------------------------------------------
-- 3. Recompile REGISTRAR_PKG Body and Verify VALID Status
-- ----------------------------------------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT 
    object_name, 
    object_type, 
    status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG';

-- ----------------------------------------------------------------------------
-- 4. Retire Old Assignment 4 Standalone Functions & Procedures
-- ----------------------------------------------------------------------------

-- 4a. Confirm via USER_DEPENDENCIES that zero packages depend on standalone routines
SELECT 
    name AS package_name,
    type AS package_type,
    referenced_name AS standalone_object,
    referenced_type
FROM user_dependencies
WHERE name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
  AND referenced_type IN ('FUNCTION', 'PROCEDURE');

-- 4b. Dynamically DROP all standalone FUNCTION and PROCEDURE objects in schema
DECLARE
    v_dropped_count NUMBER := 0;
BEGIN
    FOR obj IN (
        SELECT object_name, object_type
        FROM user_objects
        WHERE object_type IN ('FUNCTION', 'PROCEDURE')
        ORDER BY object_type, object_name
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ' || obj.object_type || ' ' || obj.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped standalone ' || obj.object_type || ': ' || obj.object_name);
        v_dropped_count := v_dropped_count + 1;
    END LOOP;

    IF v_dropped_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No standalone FUNCTION or PROCEDURE objects remained to drop.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Total standalone routines retired: ' || v_dropped_count);
    END IF;
END;
/

-- 4c. Final USER_OBJECTS Check: Confirm standalone objects are gone & packages VALID
SELECT 
    object_name, 
    object_type, 
    status
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
ORDER BY 
    object_type, 
    object_name;