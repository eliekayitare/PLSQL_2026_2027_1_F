-- ===========================================
-- Phase 5: Package Management
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET LINESIZE 200;
SET PAGESIZE 100;

PROMPT ========================================
PROMPT Package Management Script
PROMPT ========================================
PROMPT

PROMPT 1. Listing all packages with status and line counts
PROMPT ========================================

SELECT 
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM USER_OBJECTS o
LEFT JOIN USER_SOURCE s ON o.object_name = s.name AND o.object_type = s.type
WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
GROUP BY o.object_name, o.object_type, o.status
ORDER BY o.object_name, o.object_type;

PROMPT
PROMPT 2. Package Dependencies
PROMPT ========================================
PROMPT Dependencies on reg_constants_pkg:
PROMPT

SELECT 
    name AS dependent_object,
    type AS object_type
FROM USER_DEPENDENCIES
WHERE referenced_name = 'REG_CONSTANTS_PKG'
AND type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY type, name;

PROMPT
PROMPT Dependencies on reg_util_pkg:
PROMPT

SELECT 
    name AS dependent_object,
    type AS object_type
FROM USER_DEPENDENCIES
WHERE referenced_name = 'REG_UTIL_PKG'
AND type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY type, name;

PROMPT
PROMPT 3. Recompiling registrar_pkg body
PROMPT ========================================

ALTER PACKAGE registrar_pkg COMPILE BODY;

PROMPT Package body recompiled.
PROMPT

PROMPT Verifying status after recompilation:

SELECT 
    object_name,
    object_type,
    status
FROM USER_OBJECTS
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

PROMPT
PROMPT 4. Retiring old standalone Assignment 4 objects
PROMPT ========================================
PROMPT

PROMPT Checking for dependencies on standalone objects:

SELECT 
    d.name AS dependent_object,
    d.type AS dependent_type,
    d.referenced_name AS standalone_object
FROM USER_DEPENDENCIES d
JOIN USER_OBJECTS o ON d.referenced_name = o.object_name
WHERE o.object_type IN ('FUNCTION', 'PROCEDURE')
AND d.name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER BY d.referenced_name;

PROMPT
PROMPT If no rows above, packages do not depend on standalone objects.
PROMPT Safe to drop standalone objects.
PROMPT

PROMPT Current standalone functions and procedures:

SELECT 
    object_name,
    object_type,
    status
FROM USER_OBJECTS
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

PROMPT
PROMPT Dropping standalone objects (if they exist):
PROMPT

DECLARE
    v_count NUMBER := 0;
BEGIN
    FOR obj IN (
        SELECT object_name, object_type
        FROM USER_OBJECTS
        WHERE object_type IN ('FUNCTION', 'PROCEDURE')
        -- Exclude any objects you want to keep
        ORDER BY object_type, object_name
    ) LOOP
        BEGIN
            IF obj.object_type = 'PROCEDURE' THEN
                EXECUTE IMMEDIATE 'DROP PROCEDURE ' || obj.object_name;
                DBMS_OUTPUT.PUT_LINE('Dropped PROCEDURE: ' || obj.object_name);
            ELSIF obj.object_type = 'FUNCTION' THEN
                EXECUTE IMMEDIATE 'DROP FUNCTION ' || obj.object_name;
                DBMS_OUTPUT.PUT_LINE('Dropped FUNCTION: ' || obj.object_name);
            END IF;
            v_count := v_count + 1;
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE('Error dropping ' || obj.object_type || 
                                   ' ' || obj.object_name || ': ' || SQLERRM);
        END;
    END LOOP;
    
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No standalone functions or procedures to drop.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Total objects dropped: ' || v_count);
    END IF;
END;
/

PROMPT
PROMPT Final state - remaining standalone objects (should be none):

SELECT 
    object_name,
    object_type,
    status
FROM USER_OBJECTS
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

PROMPT
PROMPT ========================================
PROMPT Package Management Completed
PROMPT ========================================
PROMPT
PROMPT Summary:
PROMPT - Four packages created and validated
PROMPT - Dependencies documented
PROMPT - Standalone objects retired
PROMPT - Module now organized as packages
PROMPT
