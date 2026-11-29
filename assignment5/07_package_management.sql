-- ===========================================
-- Phase 5.2 : Package management (DBA script)
-- Author    : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- 1. The four packages: status and number of source lines
SELECT o.object_name, o.object_type, o.status,
       (SELECT COUNT(*) FROM user_source s
        WHERE  s.name = o.object_name AND s.type = o.object_type) AS source_lines
FROM   user_objects o
WHERE  o.object_type IN ('PACKAGE', 'PACKAGE BODY')
AND    o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                         'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY o.object_name, o.object_type;

-- 2. Who depends on reg_constants_pkg and reg_util_pkg
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    name IN ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY referenced_name, name, type;

-- 3. Recompile the registrar body and show it is still VALID
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG';

-- 4a. Does any package still use a standalone function/procedure?
SELECT d.name, d.type, d.referenced_name, d.referenced_type
FROM   user_dependencies d
WHERE  d.type IN ('PACKAGE', 'PACKAGE BODY')
AND    d.referenced_type IN ('FUNCTION', 'PROCEDURE')
AND    d.referenced_owner = USER;

-- 4b. Standalone objects before the drop
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;

-- 4c. Drop only the Assignment 4 standalone objects (explicit list)
DECLARE
  TYPE t_list IS TABLE OF VARCHAR2(60);
  v_old t_list := t_list(
    'FUNCTION:FN_CAN_ENROLL',            'FUNCTION:FN_LETTER_GRADE',
    'FUNCTION:FN_SEATS_LEFT',            'FUNCTION:FN_STUDENT_AVERAGE',
    'FUNCTION:FN_STUDENT_NAME',          'PROCEDURE:PR_COURSE_REPORT',
    'PROCEDURE:PR_ENROLL_STUDENT',       'PROCEDURE:PR_LOG_ACTION',
    'PROCEDURE:PR_RECALCULATE_ALL_GPAS', 'PROCEDURE:PR_RECALCULATE_GPA',
    'PROCEDURE:PR_RECORD_SCORE',         'PROCEDURE:PR_ROUND_SCORE');
  v_cnt  NUMBER;
  v_type VARCHAR2(30);
  v_name VARCHAR2(30);
BEGIN
  FOR i IN 1 .. v_old.COUNT LOOP
    v_type := SUBSTR(v_old(i), 1, INSTR(v_old(i), ':') - 1);
    v_name := SUBSTR(v_old(i), INSTR(v_old(i), ':') + 1);
    SELECT COUNT(*) INTO v_cnt
    FROM   user_objects
    WHERE  object_type = v_type AND object_name = v_name;
    IF v_cnt = 1 THEN
      EXECUTE IMMEDIATE 'DROP ' || v_type || ' ' || v_name;
      DBMS_OUTPUT.PUT_LINE('Dropped ' || v_type || ' ' || v_name);
    END IF;
  END LOOP;
END;
/

-- 4d. List the objects again
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;
