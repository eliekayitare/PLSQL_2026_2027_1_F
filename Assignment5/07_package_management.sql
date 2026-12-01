SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
  AND object_name IN (
      'REG_CONSTANTS_PKG',
      'REG_UTIL_PKG',
      'REGISTRAR_PKG',
      'REPORT_PKG'
  )
ORDER BY object_name, object_type;


SELECT name, type, COUNT(*) AS source_lines
FROM user_source
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
GROUP BY name, type
ORDER BY name, type;

---------------
SELECT name, type, referenced_name, referenced_type
FROM user_dependencies
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY name, referenced_name;
-------------

ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;
------------------------
SELECT name, type, line, position, text
FROM user_errors
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY name, sequence;
----------
SELECT name, type, referenced_name, referenced_type
FROM user_dependencies
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
AND referenced_type IN ('PROCEDURE', 'FUNCTION')
AND referenced_name NOT IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY name, referenced_name;
------------

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('PROCEDURE', 'FUNCTION')
ORDER BY object_type, object_name;

DROP FUNCTION fn_can_enroll;
DROP FUNCTION fn_letter_grade;
DROP FUNCTION fn_seats_left;
DROP FUNCTION fn_student_average;
DROP FUNCTION fn_student_name;
DROP FUNCTION get_employee;

DROP PROCEDURE proc_calculations;
DROP PROCEDURE proc_swap;
DROP PROCEDURE pr_course_report;
DROP PROCEDURE pr_enroll_student;
DROP PROCEDURE pr_log_action;
DROP PROCEDURE pr_recalculate_all_gpas;
DROP PROCEDURE pr_recalculate_gpa;
DROP PROCEDURE pr_record_score;
DROP PROCEDURE pr_round_score;

----------------

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN (
    'PACKAGE',
    'PACKAGE BODY',
    'PROCEDURE',
    'FUNCTION'
)
ORDER BY object_type, object_name;