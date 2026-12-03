-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================

-- PHASE 5.2: PACKAGE MANAGEMENT
-- Review dependencies before dropping old standalone Assignment 4 objects.
-- Confirm the object names against USER_OBJECTS before executing DROP statements.

SET SERVEROUTPUT ON;

PROMPT ===== FOUR PACKAGES: STATUS AND SOURCE LINE COUNTS =====
SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*)
        FROM USER_SOURCE s
        WHERE s.name = o.object_name
          AND s.type = o.object_type) AS source_lines
FROM USER_OBJECTS o
WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
  AND o.object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG',
                        'REGISTRAR_PKG','REPORT_PKG')
ORDER BY o.object_name, o.object_type;

PROMPT ===== DEPENDENCIES ON CONSTANTS AND UTILITY PACKAGES =====
SELECT name AS dependent_object, type AS dependent_type,
       referenced_name, referenced_type
FROM USER_DEPENDENCIES
WHERE referenced_owner = USER
  AND referenced_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG')
ORDER BY referenced_name, name;

PROMPT ===== RECOMPILE REGISTRAR PACKAGE BODY =====
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM USER_OBJECTS
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

PROMPT ===== OLD STANDALONE OBJECT DEPENDENCIES =====
SELECT name AS dependent_object, type AS dependent_type,
       referenced_name, referenced_type
FROM USER_DEPENDENCIES
WHERE referenced_name IN (
    'FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT',
    'FN_STUDENT_AVERAGE','FN_CAN_ENROLL',
    'PR_LOG_ACTION','PR_ROUND_SCORE','PR_ENROLL_STUDENT',
    'PR_RECORD_SCORE','PR_RECALCULATE_GPA'
)
ORDER BY referenced_name, name;

-- DROP ONLY AFTER confirming the dependency query shows no remaining callers.
-- These statements retire the Assignment 4 standalone routines.
BEGIN
    FOR r IN (
        SELECT object_name, object_type
        FROM USER_OBJECTS
        WHERE object_type IN ('FUNCTION','PROCEDURE')
          AND object_name IN (
              'FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT',
              'FN_STUDENT_AVERAGE','FN_CAN_ENROLL',
              'PR_LOG_ACTION','PR_ROUND_SCORE','PR_ENROLL_STUDENT',
              'PR_RECORD_SCORE','PR_RECALCULATE_GPA'
          )
    ) LOOP
        IF r.object_type = 'FUNCTION' THEN
            EXECUTE IMMEDIATE 'DROP FUNCTION ' || DBMS_ASSERT.SIMPLE_SQL_NAME(r.object_name);
        ELSIF r.object_type = 'PROCEDURE' THEN
            EXECUTE IMMEDIATE 'DROP PROCEDURE ' || DBMS_ASSERT.SIMPLE_SQL_NAME(r.object_name);
        END IF;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
    END LOOP;
END;
/

PROMPT ===== FINAL USER_OBJECTS LIST =====
SELECT object_name, object_type, status
FROM USER_OBJECTS
WHERE object_type IN ('FUNCTION','PROCEDURE','PACKAGE','PACKAGE BODY')
ORDER BY object_type, object_name;

-- README question 4 guidance:
-- A package body change preserves the public specification, so callers still
-- depend on the same interface and normally do not need recompilation. A
-- specification change can alter public declarations and dependency signatures,
-- invalidating dependent objects which then need recompilation.
