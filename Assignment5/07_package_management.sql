SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1. Package status and line counts from USER_OBJECTS and USER_SOURCE
SELECT o.object_name,
       o.object_type,
       o.status,
       COUNT(s.line) AS source_lines
  FROM user_objects o
  LEFT JOIN user_source s
    ON s.name = o.object_name
   AND s.type = o.object_type
 WHERE o.object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
   AND o.object_type IN ('PACKAGE', 'PACKAGE BODY')
 GROUP BY o.object_name, o.object_type, o.status
 ORDER BY o.object_name, o.object_type;

-- 2. Dependencies on REG_CONSTANTS_PKG and REG_UTIL_PKG
SELECT name,
       type,
       referenced_name,
       referenced_type
  FROM user_dependencies
 WHERE referenced_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
 ORDER BY referenced_name, name, type;

-- 3. Compile REGISTRAR_PKG body and verify VALID status
ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

-- 4. Check if any package still depends on standalone functions/procedures
SELECT d.name,
       d.type,
       d.referenced_name,
       d.referenced_type
  FROM user_dependencies d
  JOIN user_objects o
    ON o.object_name = d.referenced_name
   AND o.object_type = d.referenced_type
 WHERE o.object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY d.referenced_name, d.name;

-- 5. Drop old standalone functions and procedures (uncomment after verifying your exact old names)
/*
BEGIN
    FOR r_obj IN (
        SELECT object_name, object_type
          FROM user_objects
         WHERE object_type IN ('FUNCTION', 'PROCEDURE')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP ' || r_obj.object_type || ' ' || r_obj.object_name;
        DBMS_OUTPUT.PUT_LINE('Dropped ' || r_obj.object_type || ' ' || r_obj.object_name);
    END LOOP;
END;
/
*/

-- 6. Final check of remaining functions, procedures, and packages in USER_OBJECTS
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
 ORDER BY object_type, object_name;