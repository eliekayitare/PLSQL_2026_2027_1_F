-- ===================================
-- SCRIPT  : 06_go_live_test.sql
-- Purpose : Phase 5 - Go-Live Test (G1-G18)
-- Author  : Uwase Quesie | ID: 29208
-- ===================================
SET SERVEROUTPUT ON;
SET FEEDBACK OFF;
DECLARE
  v_enrollment_id NUMBER;
  v_count NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- STARTING GO-LIVE TEST ---');
  -- G1
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    DBMS_OUTPUT.PUT_LINE('G1: PASS (' || SQL%ROWCOUNT || ' rows updated)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1: FAIL - ' || SQLERRM); END;
  -- G2
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email, status) VALUES (9999, 'jane', 'DOE', 'Jane.Doe@Email.com', NULL);
    SELECT first_name || '/' || last_name || '/' || email || '/' || status INTO v_count FROM students WHERE student_id = 9999;
    DBMS_OUTPUT.PUT_LINE('G2: PASS (' || v_count || ')');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G2: FAIL - ' || SQLERRM); END;
  -- G3
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email, status) VALUES (9998, 'test', 'user', 'jane.doe-at-email', 'Active');
    DBMS_OUTPUT.PUT_LINE('G3: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('G3: PASS (-20101)'); ELSE DBMS_OUTPUT.PUT_LINE('G3: FAIL - Wrong error'); END IF; END;
  -- G4
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('G4: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('G4: PASS (-20101)'); ELSE DBMS_OUTPUT.PUT_LINE('G4: FAIL - Wrong error'); END IF; END;
  -- G5
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id, status) VALUES (9999, 1010, 103, NULL);
    DBMS_OUTPUT.PUT_LINE('G5: PASS (Inserted)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G5: FAIL - ' || SQLERRM); END;
  -- G6
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id, status) VALUES (9998, 1016, 110, 'Active');
    DBMS_OUTPUT.PUT_LINE('G6: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN DBMS_OUTPUT.PUT_LINE('G6: PASS (-20109)'); ELSE DBMS_OUTPUT.PUT_LINE('G6: FAIL - Wrong error'); END IF; END;
  -- G7
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    DBMS_OUTPUT.PUT_LINE('G7: PASS');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G7: FAIL - ' || SQLERRM); END;
  -- G8
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id, status) VALUES (9997, 1049, 105, 'Active');
    DBMS_OUTPUT.PUT_LINE('G8: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN DBMS_OUTPUT.PUT_LINE('G8: PASS (-20102)'); ELSE DBMS_OUTPUT.PUT_LINE('G8: FAIL - Wrong error'); END IF; END;
  -- G9
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G9: PASS');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G9: FAIL - ' || SQLERRM); END;
  -- G10
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id, status) VALUES (9996, 1020, 115, 'Active');
    DBMS_OUTPUT.PUT_LINE('G10: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_course_full THEN DBMS_OUTPUT.PUT_LINE('G10: PASS (-20103)'); ELSE DBMS_OUTPUT.PUT_LINE('G10: FAIL - Wrong error'); END IF; END;
  -- G11
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G11: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN DBMS_OUTPUT.PUT_LINE('G11: PASS (-20107)'); ELSE DBMS_OUTPUT.PUT_LINE('G11: FAIL - Wrong error'); END IF; END;
  -- G12
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = 9999;
    SELECT score || '/' || grade INTO v_count FROM enrollments WHERE enrollment_id = 9999;
    DBMS_OUTPUT.PUT_LINE('G12: PASS (Stored as ' || v_count || ')');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G12: FAIL - ' || SQLERRM); END;
  -- G13
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G13: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN DBMS_OUTPUT.PUT_LINE('G13: PASS (-20104)'); ELSE DBMS_OUTPUT.PUT_LINE('G13: FAIL - Wrong error'); END IF; END;
  -- G14
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G14: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_grade_change THEN DBMS_OUTPUT.PUT_LINE('G14: PASS (-20105)'); ELSE DBMS_OUTPUT.PUT_LINE('G14: FAIL - Wrong error'); END IF; END;
  -- G15
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    DBMS_OUTPUT.PUT_LINE('G15: FAIL (Did not throw error)');
  EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN DBMS_OUTPUT.PUT_LINE('G15: PASS (-20106)'); ELSE DBMS_OUTPUT.PUT_LINE('G15: FAIL - Wrong error'); END IF; END;
  -- G16
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
      DELETE FROM enrollments WHERE enrollment_id = 75;
      DBMS_OUTPUT.PUT_LINE('G16: FAIL (Did not throw error)');
    EXCEPTION WHEN OTHERS THEN IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN DBMS_OUTPUT.PUT_LINE('G16: PASS (-20108)'); ELSE DBMS_OUTPUT.PUT_LINE('G16: FAIL - Wrong error'); END IF; END;
    trg_support_pkg.set_maintenance_mode(FALSE);
  END;
  DBMS_OUTPUT.PUT_LINE('--- Audit Report ---');
  report_pkg.audit_report(TRUNC(SYSTIMESTAMP));
END;
/
SELECT action, COUNT(*) AS cnt FROM enrollment_audit GROUP BY action ORDER BY action;
ROLLBACK;
SELECT COUNT(*) AS enrollments_count FROM enrollments;
SELECT COUNT(*) AS audit_count FROM enrollment_audit;