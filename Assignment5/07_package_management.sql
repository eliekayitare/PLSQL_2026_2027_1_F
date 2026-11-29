SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 60 COLUMN object_name FORMAT A28 COLUMN object_type FORMAT A14 COLUMN name FORMAT A28 COLUMN type FORMAT A14 COLUMN referenced_name FORMAT A22 COLUMN referenced_type FORMAT A14
SELECT o.object_name,
    o.object_type,
    o.status,
    (
        SELECT COUNT(*)
        FROM user_source s
        WHERE s.name = o.object_name
            AND s.type = o.object_type
    ) AS source_lines
FROM user_objects o
WHERE o.object_type IN ('PACKAGE', 'PACKAGE BODY')
    AND o.object_name IN (
        'REG_CONSTANTS_PKG',
        'REG_UTIL_PKG',
        'REGISTRAR_PKG',
        'REPORT_PKG'
    )
ORDER BY o.object_name,
    o.object_type;
SELECT referenced_name,
    name,
    type,
    referenced_type
FROM user_dependencies
WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
    AND type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY referenced_name,
    name,
    type;
ALTER PACKAGE registrar_pkg COMPILE BODY;
SELECT object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;
SELECT name,
    type,
    referenced_name,
    referenced_type
FROM user_dependencies
WHERE type IN ('PACKAGE', 'PACKAGE BODY')
    AND referenced_name IN (
        'FN_CAN_ENROLL',
        'FN_LETTER_GRADE',
        'FN_SEATS_LEFT',
        'FN_STUDENT_AVERAGE',
        'FN_STUDENT_NAME',
        'PR_COURSE_REPORT',
        'PR_ENROLL_STUDENT',
        'PR_LOG_ACTION',
        'PR_RECALCULATE_ALL_GPAS',
        'PR_RECALCULATE_GPA',
        'PR_RECORD_SCORE',
        'PR_ROUND_SCORE'
    )
ORDER BY name,
    referenced_name;
DECLARE v_dropped NUMBER := 0;
BEGIN FOR r IN (
    SELECT object_name,
        object_type
    FROM user_objects
    WHERE object_type IN ('FUNCTION', 'PROCEDURE')
        AND object_name IN (
            'FN_CAN_ENROLL',
            'FN_LETTER_GRADE',
            'FN_SEATS_LEFT',
            'FN_STUDENT_AVERAGE',
            'FN_STUDENT_NAME',
            'PR_COURSE_REPORT',
            'PR_ENROLL_STUDENT',
            'PR_LOG_ACTION',
            'PR_RECALCULATE_ALL_GPAS',
            'PR_RECALCULATE_GPA',
            'PR_RECORD_SCORE',
            'PR_ROUND_SCORE'
        )
    ORDER BY object_type,
        object_name
) LOOP EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
DBMS_OUTPUT.PUT_LINE(
    'Dropped ' || r.object_type || ' ' || r.object_name
);
v_dropped := v_dropped + 1;
END LOOP;
DBMS_OUTPUT.PUT_LINE(
    v_dropped || ' Assignment 4 object(s) dropped, ' || (12 - v_dropped) || ' were already retired.'
);
END;
/
SELECT object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN (
        'FUNCTION',
        'PROCEDURE',
        'PACKAGE',
        'PACKAGE BODY'
    )
ORDER BY object_type,
    object_name;