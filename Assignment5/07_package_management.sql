
-- ==========================================================
-- ASSIGNMENT 5
-- PHASE 5.2: PACKAGE MANAGEMENT (7 PTS)
-- Student: Nurssah Ufitinema
-- ID: 29584
-- ==========================================================

-- 5.2.1: LIST PACKAGES, STATUS AND SOURCE LINE COUNTS

SELECT
    o.object_name,
    o.object_type,
    o.status,
    COUNT(s.line) AS source_lines
FROM user_objects o
LEFT JOIN user_source s
    ON o.object_name = s.name
    AND o.object_type = s.type
WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND o.object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
GROUP BY o.object_name, o.object_type, o.status
ORDER BY o.object_name, o.object_type;



-- ==========================================================
-- 5.2.2: CHECK PACKAGE DEPENDENCIES
-- ==========================================================

SELECT
    name AS dependent_object,
    type AS dependent_type,
    referenced_name,
    referenced_type
FROM user_dependencies
WHERE referenced_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG'
)
ORDER BY referenced_name, name;




-- ==========================================================
-- 5.2.3: RECOMPILE REGISTRAR_PKG BODY
-- ==========================================================

ALTER PACKAGE registrar_pkg COMPILE BODY;

-- check specification and body status

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
AND object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY object_type;


-- ==========================================================
-- 5.2.4: LIST OLD STANDALONE FUNCTIONS AND PROCEDURES
-- ==========================================================

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
AND object_name NOT LIKE 'SYS_%'
ORDER BY object_type, object_name;


-- ==========================================================
-- 5.2.5: CHECK DEPENDENCIES OF STANDALONE OBJECTS
-- ==========================================================

SELECT d.name AS dependent_object, d.type AS dependent_type, d.referenced_name, d.referenced_type
FROM user_dependencies d
WHERE d.referenced_type IN ('FUNCTION', 'PROCEDURE')AND d.referenced_name IN ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME', 'FUNCTION_EVEN_ODD', 'FUNCTION_NAME', 'FUNC_EVEN_ODD', 'FUNC_GREETING', 'CONVERT_TEXT',
'EMP_DETAIL', 'FUNC_OPERATION', 'PROC_DEPARTMENT_EMPLOYEES', 'PROC_DEPARTMENT_EMPLOYEE_LIST', 'PROC_EMP_CATEGORY', 'PROC_GREETING',
'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION', 'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA', 'PR_RECORD_SCORE',
'PR_ROUND_SCORE')ORDER BY d.referenced_name, d.name;
-- check dependencies of standalone functions and procedures
-- to make sure no database objects depend on them
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION','PROCEDURE')
AND object_name NOT LIKE 'SYS_%'
ORDER BY object_type, object_name;

