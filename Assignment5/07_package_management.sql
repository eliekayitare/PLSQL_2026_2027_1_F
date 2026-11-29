-- ===========================================
-- SCRIPT  : 07_package_management.sql
-- Phase   : 5 - Package management
-- Purpose : retires the twelve Assignment 4 standalone objects, then
--           recompiles and verifies the four packages
-- Objects : drops FN_* / PR_* left-overs; compiles REG_CONSTANTS_PKG,
--           REG_UTIL_PKG, REGISTRAR_PKG, REPORT_PKG
-- Rules   : R9 (nothing here touches data)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- Oracle has no DROP IF EXISTS, so every drop is guarded by a
-- USER_OBJECTS check; running this script twice is harmless.
-- Drop order matters: the procedures that call other standalone
-- objects go first, then their helpers, so no object is left
-- depending on something already removed.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF

COLUMN object_name FORMAT A26 HEADING 'OBJECT'
COLUMN object_type FORMAT A14 HEADING 'TYPE'
COLUMN status      FORMAT A10 HEADING 'STATUS'


-- ---------------------------------------------------------------
-- 1. Before: the data must be untouched by this script
-- ---------------------------------------------------------------
SELECT (SELECT COUNT(*) FROM students)      AS students,
       (SELECT COUNT(*) FROM courses)       AS courses,
       (SELECT COUNT(*) FROM enrollments)   AS enrollments,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows
FROM   dual;

-- The old standalone objects, if this schema still has them.
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN (
           'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
           'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
           'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_type, object_name;


-- ---------------------------------------------------------------
-- 2. Conditional drops, dependents first
-- ---------------------------------------------------------------
DECLARE
    TYPE t_obj IS RECORD (
        obj_type VARCHAR2(30),
        obj_name VARCHAR2(30)
    );
    TYPE t_objs IS TABLE OF t_obj INDEX BY PLS_INTEGER;

    v_list   t_objs;
    v_exists NUMBER;
BEGIN
    v_list(1).obj_type  := 'PROCEDURE';
    v_list(1).obj_name  := 'PR_RECALCULATE_ALL_GPAS';
    v_list(2).obj_type  := 'PROCEDURE';
    v_list(2).obj_name  := 'PR_COURSE_REPORT';
    v_list(3).obj_type  := 'PROCEDURE';
    v_list(3).obj_name  := 'PR_ENROLL_STUDENT';
    v_list(4).obj_type  := 'PROCEDURE';
    v_list(4).obj_name  := 'PR_RECORD_SCORE';
    v_list(5).obj_type  := 'PROCEDURE';
    v_list(5).obj_name  := 'PR_RECALCULATE_GPA';
    v_list(6).obj_type  := 'PROCEDURE';
    v_list(6).obj_name  := 'PR_LOG_ACTION';
    v_list(7).obj_type  := 'PROCEDURE';
    v_list(7).obj_name  := 'PR_ROUND_SCORE';
    v_list(8).obj_type  := 'FUNCTION';
    v_list(8).obj_name  := 'FN_CAN_ENROLL';
    v_list(9).obj_type  := 'FUNCTION';
    v_list(9).obj_name  := 'FN_SEATS_LEFT';
    v_list(10).obj_type := 'FUNCTION';
    v_list(10).obj_name := 'FN_STUDENT_AVERAGE';
    v_list(11).obj_type := 'FUNCTION';
    v_list(11).obj_name := 'FN_STUDENT_NAME';
    v_list(12).obj_type := 'FUNCTION';
    v_list(12).obj_name := 'FN_LETTER_GRADE';

    FOR i IN 1 .. v_list.COUNT LOOP
        SELECT COUNT(*)
        INTO   v_exists
        FROM   user_objects
        WHERE  object_name = v_list(i).obj_name
        AND    object_type = v_list(i).obj_type;

        IF v_exists > 0 THEN
            EXECUTE IMMEDIATE 'DROP ' || v_list(i).obj_type || ' ' ||
                              v_list(i).obj_name;
            DBMS_OUTPUT.PUT_LINE('Dropped          ' ||
                                 v_list(i).obj_type || ' ' ||
                                 v_list(i).obj_name);
        ELSE
            DBMS_OUTPUT.PUT_LINE('Already absent   ' ||
                                 v_list(i).obj_type || ' ' ||
                                 v_list(i).obj_name);
        END IF;
    END LOOP;
END;
/


-- ---------------------------------------------------------------
-- 3. Recompile the four packages
-- ---------------------------------------------------------------
-- A package that referenced a dropped object would now be INVALID;
-- compiling it again resolves the new dependency graph. In this
-- design the packages never called the old objects, so they are
-- expected to stay VALID, but the compile step proves it.
ALTER PACKAGE reg_constants_pkg COMPILE SPECIFICATION;
ALTER PACKAGE reg_util_pkg COMPILE;
ALTER PACKAGE registrar_pkg COMPILE;
ALTER PACKAGE report_pkg COMPILE;


-- ---------------------------------------------------------------
-- 4. After: retirement complete, nothing invalid, data unchanged
-- ---------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN (
           'REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
           'REGISTRAR_PKG', 'REPORT_PKG',
           'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
           'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
           'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_type, object_name;

-- The four packages must exist, and be VALID: expected 4.
SELECT COUNT(*) AS valid_packages
FROM   user_objects
WHERE  object_type = 'PACKAGE'
AND    status = 'VALID'
AND    object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                       'REGISTRAR_PKG', 'REPORT_PKG');

-- The twelve old objects must be gone: expected 0.
SELECT COUNT(*) AS remaining_old_objects
FROM   user_objects
WHERE  object_name IN (
           'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
           'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
           'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT');

-- Nothing of ours may be INVALID: expected 0.
SELECT COUNT(*) AS invalid_our_objects
FROM   user_objects
WHERE  status <> 'VALID'
AND    (object_name LIKE 'REG\_%' ESCAPE '\'
        OR object_name LIKE 'REPORT\_PKG' ESCAPE '\'
        OR object_name LIKE 'REGISTRAR\_PKG' ESCAPE '\');

-- Same figures as before the drops.
SELECT (SELECT COUNT(*) FROM students)      AS students,
       (SELECT COUNT(*) FROM courses)       AS courses,
       (SELECT COUNT(*) FROM enrollments)   AS enrollments,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows
FROM   dual;

-- ---------------------------------------------------------------
-- Removing the module itself (reference only, not executed)
-- ---------------------------------------------------------------
-- Correct order: body first, then specification. Use DROP PACKAGE
-- to remove both in one statement, or:
--   DROP PACKAGE BODY report_pkg;
--   DROP PACKAGE report_pkg;
-- Dropping only the body leaves the specification callable but every
-- call fails until the body is rebuilt, so the two steps above keep
-- the schema consistent between statements.
