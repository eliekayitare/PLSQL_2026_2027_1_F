-- ===========================================
-- SCRIPT  : 07_package_management.sql (Phase 5.2)
-- Purpose : DBA checks, recompile, retire the Assignment 4 objects
-- Author  : [Umuhire Kevine] | ID: [28877]
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 1. The four packages: spec and body, status, source lines
SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*) FROM user_source s
         WHERE s.name = o.object_name AND s.type = o.object_type) AS source_lines
  FROM user_objects o
 WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
   AND o.object_name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG',
                         'REGISTRAR_PKG','REPORT_PKG')
 ORDER BY o.object_name, o.object_type;

-- 2. Who depends on reg_constants_pkg and reg_util_pkg
SELECT referenced_name, name AS dependent, type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
   AND referenced_type = 'PACKAGE'
 ORDER BY referenced_name, name, type;

-- 3. Recompile the body and show it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG';

-- 4a. No package may still use a standalone function/procedure
--     (expected: no rows)
SELECT name, type, referenced_name, referenced_type
  FROM user_dependencies
 WHERE name IN ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
   AND referenced_type IN ('FUNCTION', 'PROCEDURE')
   AND referenced_owner = USER;

-- 4b. Drop the old standalone objects.
--     EDIT THE LIST to match the Phase 0 "current objects" query; only
--     names in this list are dropped, so unrelated objects are safe.
DECLARE
BEGIN
   FOR obj IN (SELECT object_name, object_type
                 FROM user_objects
                WHERE object_type IN ('FUNCTION', 'PROCEDURE')
                  AND object_name IN ('ENROLL_STUDENT', 'RECORD_SCORE',
                                      'RECALCULATE_GPA', 'LETTER_GRADE',
                                      'ROUND_SCORE', 'STUDENT_NAME',
                                      'SEATS_LEFT', 'CAN_ENROLL',
                                      'LOG_ACTION', 'TUITION_FOR_STUDENT',
                                      'STUDENT_TRANSCRIPT', 'COURSE_REPORT'))
   LOOP
      EXECUTE IMMEDIATE 'DROP ' || obj.object_type || ' ' || obj.object_name;
      DBMS_OUTPUT.PUT_LINE('Dropped ' || obj.object_type || ' ' || obj.object_name);
   END LOOP;
END;
/

-- 4c. Objects after the clean-up
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type, object_name;
