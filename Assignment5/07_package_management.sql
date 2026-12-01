-- ============================================================
-- SCRIPT: 07_package_management.sql
-- PROJECT: Registrar Module 2.0 - Packages
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 5 (Task 5.2) - Package Administration & Retirement
-- ============================================================

SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- 1. List all four packages (Spec & Body) with status and
--    source line counts from USER_OBJECTS and USER_SOURCE
-- ------------------------------------------------------------
SELECT 
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM 
    user_objects o
LEFT JOIN 
    user_source s 
    ON o.object_name = s.name 
   AND o.object_type = s.type
WHERE 
    o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
GROUP BY 
    o.object_name,
    o.object_type,
    o.status
ORDER BY 
    o.object_name,
    o.object_type;


-- ------------------------------------------------------------
-- 2. Inspect USER_DEPENDENCIES to see which objects depend on
--    REG_CONSTANTS_PKG and REG_UTIL_PKG
-- ------------------------------------------------------------
SELECT 
    referenced_name AS referenced_package,
    name AS dependent_object,
    type AS dependent_type,
    dependency_type
FROM 
    user_dependencies
WHERE 
    referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
ORDER BY 
    referenced_name,
    name,
    type;


-- ------------------------------------------------------------
-- 3. Recompile REGISTRAR_PKG body and verify VALID status
-- ------------------------------------------------------------
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT 
    object_name,
    object_type,
    status
FROM 
    user_objects
WHERE 
    object_name = 'REGISTRAR_PKG'
ORDER BY 
    object_type;


-- ------------------------------------------------------------
-- 4. Retire old standalone Assignment 4 functions and procedures
--    First verify via USER_DEPENDENCIES that no package uses them
-- ------------------------------------------------------------
SELECT 
    name AS dependent_object,
    type AS dependent_type,
    referenced_name AS old_standalone_object,
    referenced_type
FROM 
    user_dependencies
WHERE 
    referenced_name IN (
        'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
        'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
        'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
        'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
    );

-- Drop the 12 standalone Assignment 4 objects safely
DECLARE
    TYPE t_obj_rec IS RECORD (
        obj_name VARCHAR2(50),
        obj_type VARCHAR2(20)
    );
    TYPE t_obj_list IS TABLE OF t_obj_rec;
    v_old_objects t_obj_list := t_obj_list(
        t_obj_rec('FN_LETTER_GRADE', 'FUNCTION'),
        t_obj_rec('FN_STUDENT_NAME', 'FUNCTION'),
        t_obj_rec('FN_SEATS_LEFT', 'FUNCTION'),
        t_obj_rec('FN_STUDENT_AVERAGE', 'FUNCTION'),
        t_obj_rec('FN_CAN_ENROLL', 'FUNCTION'),
        t_obj_rec('PR_LOG_ACTION', 'PROCEDURE'),
        t_obj_rec('PR_ROUND_SCORE', 'PROCEDURE'),
        t_obj_rec('PR_ENROLL_STUDENT', 'PROCEDURE'),
        t_obj_rec('PR_RECORD_SCORE', 'PROCEDURE'),
        t_obj_rec('PR_RECALCULATE_GPA', 'PROCEDURE'),
        t_obj_rec('PR_RECALCULATE_ALL_GPAS', 'PROCEDURE'),
        t_obj_rec('PR_COURSE_REPORT', 'PROCEDURE')
    );
    v_exists NUMBER;
BEGIN
    FOR i IN 1 .. v_old_objects.COUNT LOOP
        SELECT COUNT(*)
        INTO v_exists
        FROM user_objects
        WHERE object_name = v_old_objects(i).obj_name
          AND object_type = v_old_objects(i).obj_type;

        IF v_exists > 0 THEN
            EXECUTE IMMEDIATE 'DROP ' || v_old_objects(i).obj_type || ' ' || v_old_objects(i).obj_name;
            DBMS_OUTPUT.PUT_LINE('Dropped ' || v_old_objects(i).obj_type || ': ' || v_old_objects(i).obj_name);
        ELSE
            DBMS_OUTPUT.PUT_LINE('Already removed: ' || v_old_objects(i).obj_name);
        END IF;
    END LOOP;
END;
/

-- Final USER_OBJECTS listing confirming packages are VALID and old routines are gone
SELECT 
    object_name,
    object_type,
    status
FROM 
    user_objects
WHERE 
    object_type IN ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE')
ORDER BY 
    object_type,
    object_name;