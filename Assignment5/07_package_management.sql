SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 120
SET LINESIZE 220

-- ============================================================
-- 1. The four packages (specification and body) and their status
-- ============================================================
SELECT object_name, object_type, status, last_ddl_time
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY object_name, object_type;

-- ============================================================
-- 2. Number of source lines in each package object
-- ============================================================
SELECT name, type, COUNT(*) AS source_lines
FROM   user_source
WHERE  name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                'REGISTRAR_PKG', 'REPORT_PKG')
GROUP  BY name, type
ORDER  BY name, type;

-- ============================================================
-- 3. Which packages depend on the two shared packages
-- ============================================================
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER  BY referenced_name, name, type;

-- ============================================================
-- 4. Recompile registrar_pkg body and confirm it is still VALID
-- ============================================================
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

-- ============================================================
-- 5. Retire the Assignment 4 standalone objects.
-- First prove that no package still uses them: this query must
-- return no rows before anything is dropped.
-- ============================================================
SELECT name, type, referenced_name
FROM   user_dependencies
WHERE  type IN ('PACKAGE', 'PACKAGE BODY')
  AND  referenced_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME',
                           'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
                           'FN_CAN_ENROLL', 'PR_LOG_ACTION',
                           'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY referenced_name, name;

-- Drop them. ORA-04043 is ignored so the script is safe to run
-- again on a database where they were already retired.
DECLARE
  TYPE t_object_names IS TABLE OF VARCHAR2(30);
  v_objects t_object_names := t_object_names(
    'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
    'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
    'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
    'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT');
  v_kind VARCHAR2(10);
BEGIN
  FOR i IN 1 .. v_objects.COUNT LOOP
    IF v_objects(i) LIKE 'FN_%' THEN
      v_kind := 'FUNCTION ';
    ELSE
      v_kind := 'PROCEDURE ';
    END IF;

    BEGIN
      EXECUTE IMMEDIATE 'DROP ' || v_kind || v_objects(i);
      DBMS_OUTPUT.PUT_LINE('Dropped ' || v_kind || v_objects(i));
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE != -4043 THEN
          RAISE;
        END IF;
        DBMS_OUTPUT.PUT_LINE('Already gone: ' || v_objects(i));
    END;
  END LOOP;
END;
/

-- ============================================================
-- 6. Final list: the packages remain, the old objects are gone
-- ============================================================
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG',
                       'FN_LETTER_GRADE', 'FN_STUDENT_NAME',
                       'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE',
                       'FN_CAN_ENROLL', 'PR_LOG_ACTION',
                       'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_name, object_type;
