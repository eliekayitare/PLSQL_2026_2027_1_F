-- =====================================================================
-- FILE   : 07_package_management.sql
-- PHASE  : 5.2 - Package management (for the database administrator)
-- Author : isingizwe hugue christopher ID: 28541
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
COLUMN object_name     FORMAT A25
COLUMN name            FORMAT A25
COLUMN referenced_name FORMAT A25

-- ---------------------------------------------------------------------
-- 1. The four packages: status and number of source lines
-- ---------------------------------------------------------------------
PROMPT === 1. Packages, status and source lines ===
SELECT o.object_name,
       o.object_type,
       o.status,
       (SELECT COUNT(*)
        FROM   user_source s
        WHERE  s.name = o.object_name
        AND    s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                         'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY o.object_name, o.object_type;

-- ---------------------------------------------------------------------
-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
-- ---------------------------------------------------------------------
PROMPT === 2. Dependencies on reg_constants_pkg and reg_util_pkg ===
SELECT referenced_name,
       name AS dependent_object,
       type AS dependent_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    referenced_type = 'PACKAGE'
AND    type IN ('PACKAGE', 'PACKAGE BODY')
ORDER  BY referenced_name, name, type;

-- ---------------------------------------------------------------------
-- 3. Recompile the body of registrar_pkg and show it is still VALID
-- ---------------------------------------------------------------------
PROMPT === 3. Recompile registrar_pkg body ===
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status, last_ddl_time
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

-- ---------------------------------------------------------------------
-- 4. Retire the old standalone Assignment 4 objects
-- 4a. Does any PACKAGE still use them? (must return NO ROWS)
-- ---------------------------------------------------------------------
PROMPT === 4a. Packages using the old objects (expected: no rows selected) ===
SELECT name AS package_object, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                           'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                           'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                           'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                           'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
AND    referenced_type IN ('FUNCTION', 'PROCEDURE')
AND    type IN ('PACKAGE', 'PACKAGE BODY');

-- 4b. For information: other objects that use them (should only be the
--     old objects themselves, which are dropped as well)
PROMPT === 4b. All dependents of the old objects (for information) ===
SELECT name AS dependent_object, type, referenced_name
FROM   user_dependencies
WHERE  referenced_name IN ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                           'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                           'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                           'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                           'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
AND    referenced_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY referenced_name, name;

-- 4c. Drop them. Safe to re-run: stops if a package still uses them,
--     and only drops objects that exist.
PROMPT === 4c. Dropping the old standalone objects ===
DECLARE
  v_users NUMBER;
BEGIN
  SELECT COUNT(*)
  INTO   v_users
  FROM   user_dependencies
  WHERE  referenced_name IN ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                             'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                             'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                             'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                             'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
  AND    referenced_type IN ('FUNCTION', 'PROCEDURE')
  AND    type IN ('PACKAGE', 'PACKAGE BODY');

  IF v_users > 0 THEN
    RAISE_APPLICATION_ERROR(-20001,
      'A package still depends on an old standalone object - nothing dropped');
  END IF;

  FOR r IN (SELECT object_name, object_type
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            AND    object_name IN ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                                   'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                                   'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT',
                                   'PR_LOG_ACTION', 'PR_RECALCULATE_ALL_GPAS',
                                   'PR_RECALCULATE_GPA', 'PR_RECORD_SCORE',
                                   'PR_ROUND_SCORE')
            ORDER  BY object_type, object_name) LOOP
    EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    DBMS_OUTPUT.PUT_LINE('Dropped ' || r.object_type || ' ' || r.object_name);
  END LOOP;
END;
/

-- 4d. List the objects again
PROMPT === 4d. Remaining functions, procedures and packages ===
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;