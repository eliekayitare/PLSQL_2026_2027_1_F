-- ============================================================
-- Project : INSY 8311 - Assignment 5: Registrar Module 2.0
-- File    : 07_package_management.sql
-- Phase   : 5 - Package management (for the database administrator)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- Note    : run this script LAST. It drops the old standalone
--           Assignment 4 functions and procedures.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- ------------------------------------------------------------
-- 1. The four packages (specification and body) with their
--    status and the number of source lines
-- ------------------------------------------------------------
SELECT o.object_name,
       o.object_type,
       o.status,
       COUNT(s.line) AS source_lines
FROM   user_objects o
       LEFT JOIN user_source s
              ON s.name = o.object_name
             AND s.type = o.object_type
WHERE  o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
AND    o.object_type IN ('PACKAGE', 'PACKAGE BODY')
GROUP  BY o.object_name, o.object_type, o.status
ORDER  BY o.object_name, o.object_type;

-- ------------------------------------------------------------
-- 2. Which packages depend on reg_constants_pkg and reg_util_pkg
--    (a body always depends on its own specification: left out)
-- ------------------------------------------------------------
SELECT d.referenced_name AS depends_on,
       d.name            AS dependent_object,
       d.type            AS dependent_type
FROM   user_dependencies d
WHERE  d.referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    d.type IN ('PACKAGE', 'PACKAGE BODY')
AND    d.name <> d.referenced_name
ORDER  BY d.referenced_name, d.name, d.type;

-- ------------------------------------------------------------
-- 3. Recompile the body of registrar_pkg and show it is VALID.
--    Only the body is compiled: the specification, and so every
--    program that calls the package, is not affected.
-- ------------------------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name,
       object_type,
       status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

-- ------------------------------------------------------------
-- 4. Retire the old standalone Assignment 4 routines
-- ------------------------------------------------------------

-- 4a. Does any package still use them? (expected: no rows selected)
SELECT d.name            AS package_object,
       d.type            AS package_type,
       d.referenced_name AS old_routine,
       d.referenced_type AS old_type
FROM   user_dependencies d
WHERE  d.type IN ('PACKAGE', 'PACKAGE BODY')
AND    d.referenced_type IN ('FUNCTION', 'PROCEDURE')
AND    d.referenced_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                             'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
                             'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
                             'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS',
                             'PR_COURSE_REPORT')
ORDER  BY d.name, d.referenced_name;

-- 4b. Drop them (a routine that is already gone is skipped, so the
--     script also runs on a database that never had Assignment 4)
DECLARE
    TYPE t_names IS TABLE OF VARCHAR2(30);
    v_names t_names := t_names('PR_COURSE_REPORT', 'PR_RECALCULATE_ALL_GPAS',
                               'PR_RECALCULATE_GPA', 'PR_RECORD_SCORE',
                               'PR_ENROLL_STUDENT', 'PR_ROUND_SCORE', 'PR_LOG_ACTION',
                               'FN_CAN_ENROLL', 'FN_STUDENT_AVERAGE', 'FN_SEATS_LEFT',
                               'FN_STUDENT_NAME', 'FN_LETTER_GRADE');
    v_type  user_objects.object_type%TYPE;
BEGIN
    FOR i IN 1 .. v_names.COUNT LOOP
        BEGIN
            SELECT object_type
            INTO   v_type
            FROM   user_objects
            WHERE  object_name = v_names(i)
            AND    object_type IN ('FUNCTION', 'PROCEDURE');

            EXECUTE IMMEDIATE 'DROP ' || v_type || ' ' || v_names(i);
            DBMS_OUTPUT.PUT_LINE('Dropped ' || v_type || ' ' || v_names(i));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Not found (already retired): ' || v_names(i));
        END;
    END LOOP;
END;
/

-- 4c. List the objects again: no standalone function or procedure
--     is left, only the packages
SELECT object_name,
       object_type,
       status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;
