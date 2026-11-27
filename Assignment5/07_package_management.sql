-- ============================================================================
-- SCRIPT: 07_package_management.sql
-- PHASE : Phase 5.2 - Package management (for the database administrator)
-- Author: Hirwa Elysee | ID: 29058
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- 1. The four packages (specification and body), status and source lines
-- ============================================================================
SELECT o.object_name,
       o.object_type,
       o.status,
       o.last_ddl_time,
       (SELECT COUNT(*)
          FROM user_source s
         WHERE s.name = o.object_name
           AND s.type = o.object_type) AS source_lines
  FROM user_objects o
 WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
 ORDER BY o.object_name, o.object_type;

-- ============================================================================
-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
-- ============================================================================
SELECT name            AS dependent_object,
       type            AS dependent_type,
       referenced_name AS depends_on
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
   AND referenced_type = 'PACKAGE'
   AND name <> referenced_name
 ORDER BY referenced_name, name, type;

-- ============================================================================
-- 3. Recompile the body of registrar_pkg and check it is still VALID
-- ============================================================================
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status, last_ddl_time
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

-- ============================================================================
-- 4. Retire the old standalone Assignment 4 functions and procedures
-- ============================================================================

-- 4a. The old objects that still exist
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
   AND object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                       'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
 ORDER BY object_type, object_name;

-- 4b. No package uses them (this query must return no rows)
SELECT name AS package_name, type, referenced_name AS old_object
  FROM user_dependencies
 WHERE type IN ('PACKAGE', 'PACKAGE BODY')
   AND referenced_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                           'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                           'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT');

-- 4c. Drop them. I loop over USER_OBJECTS so the script does not fail
--     on a database where some of them were never created.
BEGIN
    FOR r IN (SELECT object_name, object_type
                FROM user_objects
               WHERE object_type IN ('FUNCTION', 'PROCEDURE')
                 AND object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                                     'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                                     'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                                     'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                                     'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'))
    LOOP
        EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
    END LOOP;
END;
/

-- 4d. USER_OBJECTS again: the old objects are gone, the packages remain
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type, object_name;
