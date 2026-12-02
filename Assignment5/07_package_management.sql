-- ===========================================
-- SCRIPT  : 07_package_management.sql   (Phase 5.2)
-- Purpose : DBA script - inspect, recompile and tidy the Registrar Module 2.0
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100
COLUMN object_name FORMAT A25
COLUMN name        FORMAT A25
COLUMN type        FORMAT A15
COLUMN referenced_name FORMAT A25

PROMPT ===== 1. The four packages: specification, body, status, source lines =====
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

PROMPT ===== 2. Who depends on reg_constants_pkg and reg_util_pkg? =====
SELECT name, type, referenced_name, referenced_type
FROM   user_dependencies
WHERE  referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
AND    name IN ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
ORDER  BY referenced_name, name, type;

PROMPT ===== 3. Recompile the registrar_pkg body and check it is still VALID =====
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status, last_ddl_time
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

PROMPT ===== 4a. Standalone functions/procedures that still exist =====
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;

PROMPT ===== 4b. Does any package still use them? (expected: no rows) =====
SELECT d.name AS package_name, d.type, d.referenced_name, d.referenced_type
FROM   user_dependencies d
WHERE  d.type            IN ('PACKAGE', 'PACKAGE BODY')
AND    d.referenced_type IN ('FUNCTION', 'PROCEDURE')
AND    d.referenced_owner = USER;

PROMPT ===== 4c. Drop the old standalone objects =====

DECLARE
  TYPE t_names IS TABLE OF VARCHAR2(128);
  v_keep    t_names := t_names();            
  v_used    NUMBER;
  v_skip    BOOLEAN;
  v_dropped NUMBER := 0;
BEGIN
  FOR o IN (SELECT object_name, object_type
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            ORDER  BY object_type, object_name) LOOP

    v_skip := FALSE;
    FOR i IN 1 .. v_keep.COUNT LOOP
      IF UPPER(v_keep(i)) = o.object_name THEN
        v_skip := TRUE;
      END IF;
    END LOOP;

    SELECT COUNT(*) INTO v_used
    FROM   user_dependencies
    WHERE  referenced_name = o.object_name
    AND    referenced_type = o.object_type
    AND    type IN ('PACKAGE', 'PACKAGE BODY');

    IF v_skip THEN
      DBMS_OUTPUT.PUT_LINE('KEPT    : ' || o.object_type || ' ' || o.object_name);
    ELSIF v_used > 0 THEN
      DBMS_OUTPUT.PUT_LINE('SKIPPED : ' || o.object_type || ' ' || o.object_name ||
                           ' (a package still uses it)');
    ELSE
      EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name;
      v_dropped := v_dropped + 1;
      DBMS_OUTPUT.PUT_LINE('DROPPED : ' || o.object_type || ' ' || o.object_name);
    END IF;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Objects dropped: ' || v_dropped);
END;
/

PROMPT ===== 4d. USER_OBJECTS again =====
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
ORDER  BY object_type, object_name;
