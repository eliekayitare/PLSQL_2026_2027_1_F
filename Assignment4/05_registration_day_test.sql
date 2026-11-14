SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 200

--Phase 4
---- ===========================================
----author:[Umuhire Kevine],[28877]
---- Registration Day integration test
---- One transaction, no COMMIT, ends with ROLLBACK so it can be re-run
---- ===========================================
DECLARE
v_msg VARCHAR2(400);
v_old_gpa students.gpa%TYPE;
v_new_gpa students.gpa%TYPE;
v_enroll_id enrollments.enrollment_id%TYPE;
v_cnt NUMBER;
v_max_log NUMBER;
BEGIN
SELECT NVL(MAX(log_id), 0) INTO v_max_log FROM registrar_log;
DBMS_OUTPUT.PUT_LINE('===== REGISTRATION DAY TEST =====');
  ----------------------------------------------------------------------------
  -- Step 1: test conditions
  ----------------------------------------------------------------------------
DBMS_OUTPUT.PUT_LINE('--- Step 1: test conditions');
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
  ----------------------------------------------------------------------------
  -- Step 2: enrollment requests (T1 to T7)
  ----------------------------------------------------------------------------
DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests');
FOR req IN (select n, sid, cid from
(SELECT 1 AS n, 1010 AS sid, 103 AS cid FROM dual UNION ALL
SELECT 2, 1001, 101 FROM dual UNION ALL
SELECT 3, 1016, 110 FROM dual UNION ALL
SELECT 4, 1049, 104 FROM dual UNION ALL
SELECT 5, 1020, 115 FROM dual UNION ALL
SELECT 6, 9999, 101 FROM dual UNION ALL
SELECT 7, 1030, 999 FROM dual)
ORDER BY n asc) LOOP
pr_enroll_student(req.sid, req.cid, v_msg);
DBMS_OUTPUT.PUT_LINE('T' || req.n || ' (student ' || req.sid || ', course '
|| req.cid || '): ' || v_msg);
END LOOP;
  ----------------------------------------------------------------------------
  -- Step 3: scores (T8 to T11)
  ----------------------------------------------------------------------------
DBMS_OUTPUT.PUT_LINE('--- Step 3: scores');
SELECT enrollment_id INTO v_enroll_id FROM enrollments
WHERE student_id = 1010 AND course_id  = 103;
pr_record_score(v_enroll_id, 87.3, v_msg);
DBMS_OUTPUT.PUT_LINE('T8  (1010 in 103, 87.3): ' || v_msg);
pr_record_score(3, 91.2, v_msg);
DBMS_OUTPUT.PUT_LINE('T9  (enrollment 3, 91.2): ' || v_msg);
pr_record_score(5, 105, v_msg);
DBMS_OUTPUT.PUT_LINE('T10 (enrollment 5, 105): ' || v_msg);
pr_record_score(9999, 80, v_msg);
DBMS_OUTPUT.PUT_LINE('T11 (enrollment 9999, 80): ' || v_msg);
  ----------------------------------------------------------------------------
  -- Step 4: GPA (T12, T13)
  ----------------------------------------------------------------------------
DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA');
pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
DBMS_OUTPUT.PUT_LINE('T12 (1001): ' || v_old_gpa || ' -> ' || v_new_gpa);
pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
DBMS_OUTPUT.PUT_LINE('T13 (1010): ' || v_old_gpa || ' -> ' || v_new_gpa);
  ----------------------------------------------------------------------------
  -- Step 5: report
  ----------------------------------------------------------------------------
DBMS_OUTPUT.PUT_LINE('--- Step 5: course report');
pr_course_report('Computer Science');
  ----------------------------------------------------------------------------
  -- Step 6: verification (T14)
  ----------------------------------------------------------------------------
DBMS_OUTPUT.PUT_LINE('--- Step 6: log rows per action for this run');
FOR r IN (SELECT action, COUNT(*) AS cnt FROM registrar_log
WHERE log_id > v_max_log GROUP BY action
ORDER BY action) LOOP
DBMS_OUTPUT.PUT_LINE(RPAD(r.action, 18) || r.cnt);
END LOOP;
DBMS_OUTPUT.PUT_LINE('--- Step 6: status of the module objects');
FOR o IN (SELECT object_name, object_type, status FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
AND (object_name LIKE 'FN\_%' ESCAPE '\'
OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER BY object_type, object_name) LOOP
DBMS_OUTPUT.PUT_LINE(RPAD(o.object_type, 11) || RPAD(o.object_name, 28) || o.status);
END LOOP;
  ----------------------------------------------------------------------------
  -- Step 7: clean up (T15)
  ----------------------------------------------------------------------------
ROLLBACK;
DBMS_OUTPUT.PUT_LINE('--- Step 7: after ROLLBACK');
SELECT COUNT(*) INTO v_cnt FROM enrollments;
DBMS_OUTPUT.PUT_LINE('Rows in ENROLLMENTS: ' || v_cnt);
SELECT COUNT(*) INTO v_cnt FROM registrar_log WHERE log_id > v_max_log;
DBMS_OUTPUT.PUT_LINE('Test rows in REGISTRAR_LOG: ' || v_cnt);
END;
/
-- Plain SQL proof after the ROLLBACK (screenshot these two)
--SELECT COUNT(*) AS enrollments_rows FROM enrollments;
--SELECT COUNT(*) AS registrar_log_rows FROM registrar_log;
