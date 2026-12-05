SET SERVEROUTPUT ON
SET LINESIZE 180
COLUMN object_name FORMAT A24
COLUMN object_type FORMAT A16
COLUMN name FORMAT A24
COLUMN referenced_name FORMAT A24
COLUMN referenced_type FORMAT A16
PROMPT === Packages, validity and source lines ===
SELECT o.object_name,o.object_type,o.status,
 (SELECT COUNT(*) FROM user_source s WHERE s.name=o.object_name
   AND s.type=o.object_type) AS source_lines
FROM user_objects o WHERE o.object_name IN
 ('REG_CONSTANTS_PKG','REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG')
ORDER BY o.object_name,o.object_type;
PROMPT === Package dependencies ===
SELECT name,type,referenced_name,referenced_type
FROM user_dependencies WHERE referenced_name IN
 ('REG_CONSTANTS_PKG','REG_UTIL_PKG') AND type IN ('PACKAGE','PACKAGE BODY')
ORDER BY referenced_name,name;
ALTER PACKAGE registrar_pkg COMPILE BODY;
SHOW ERRORS PACKAGE BODY registrar_pkg
SELECT object_name,object_type,status FROM user_objects
WHERE object_name='REGISTRAR_PKG';

PROMPT === Old standalone dependencies (review before retirement) ===
SELECT name,type,referenced_name FROM user_dependencies
WHERE type IN ('PACKAGE','PACKAGE BODY') AND referenced_name IN
('FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT','FN_STUDENT_AVERAGE',
 'FN_CAN_ENROLL','PR_LOG_ACTION','PR_ROUND_SCORE','PR_ENROLL_STUDENT',
 'PR_RECORD_SCORE','PR_RECALCULATE_GPA','PR_RECALCULATE_ALL_GPAS','PR_COURSE_REPORT');
-- Drops are conditional and abort if any package still depends on an old routine.
DECLARE
  v_deps NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_deps FROM user_dependencies
  WHERE type IN ('PACKAGE','PACKAGE BODY') AND referenced_name IN
  ('FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT','FN_STUDENT_AVERAGE',
   'FN_CAN_ENROLL','PR_LOG_ACTION','PR_ROUND_SCORE','PR_ENROLL_STUDENT',
   'PR_RECORD_SCORE','PR_RECALCULATE_GPA','PR_RECALCULATE_ALL_GPAS','PR_COURSE_REPORT');
  IF v_deps>0 THEN RAISE_APPLICATION_ERROR(-20051,'Old routine still used by a package'); END IF;
  FOR r IN (SELECT object_name,object_type FROM user_objects
            WHERE (object_type='FUNCTION' AND object_name IN
                   ('FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT',
                    'FN_STUDENT_AVERAGE','FN_CAN_ENROLL'))
               OR (object_type='PROCEDURE' AND object_name IN
                   ('PR_LOG_ACTION','PR_ROUND_SCORE','PR_ENROLL_STUDENT',
                    'PR_RECORD_SCORE','PR_RECALCULATE_GPA',
                    'PR_RECALCULATE_ALL_GPAS','PR_COURSE_REPORT'))) LOOP
    EXECUTE IMMEDIATE 'DROP '||r.object_type||' '||r.object_name;
    dbms_output.put_line('Dropped '||r.object_type||' '||r.object_name);
  END LOOP;
END;
/
SELECT object_name,object_type,status FROM user_objects
WHERE object_type IN ('PACKAGE','PACKAGE BODY','FUNCTION','PROCEDURE')
ORDER BY object_type,object_name;
