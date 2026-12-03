-- ===========================================================
-- Author : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- Project: Assignment 6 - Guarding the Registrar Data (Triggers)
-- ===========================================================

-- PHASE 5.1: GO-LIVE TEST. Plain SQL DML only; no registrar_pkg calls.
-- Run in a test session. The script rolls back its transaction at the end.
SET SERVEROUTPUT ON
DECLARE
  l_student_id students.student_id%TYPE;
  l_enrollment_id enrollments.enrollment_id%TYPE;
  l_name students.first_name%TYPE;
  l_email students.email%TYPE;
  l_date enrollments.enrollment_date%TYPE;
  l_status enrollments.status%TYPE;
  l_score enrollments.score%TYPE;
  l_grade enrollments.grade%TYPE;
  l_count NUMBER;

  PROCEDURE result(p_test VARCHAR2,p_expected NUMBER) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_test||': FAIL - no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=p_expected THEN DBMS_OUTPUT.PUT_LINE(p_test||': PASS');
    ELSE DBMS_OUTPUT.PUT_LINE(p_test||': FAIL '||SQLCODE||' '||SQLERRM); END IF;
  END;
BEGIN
  -- G1
  UPDATE enrollments SET score=score WHERE score IS NOT NULL;
  DBMS_OUTPUT.PUT_LINE('G1 rows updated='||SQL%ROWCOUNT);

  -- G2
  SELECT NVL(MAX(student_id),1000)+1 INTO l_student_id FROM students;
  INSERT INTO students(student_id,first_name,last_name,email)
  VALUES(l_student_id,'   jane ',' DOE','Jane.Doe@Email.com');
  SELECT first_name,email,status INTO l_name,l_email,l_status
  FROM students WHERE student_id=l_student_id;
  DBMS_OUTPUT.PUT_LINE('G2 stored student='||l_name||' / '||l_email||' / '||l_status);

  -- G3
  BEGIN
    INSERT INTO students(student_id,first_name,last_name,email)
    VALUES(l_student_id+1,'Jane','Doe','jane.doe-at-email');
    DBMS_OUTPUT.PUT_LINE('G3 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('G3 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G3 FAIL '||SQLERRM); END IF;
  END;

  -- G4
  BEGIN
    UPDATE students SET status='Expelled' WHERE student_id=1001;
    DBMS_OUTPUT.PUT_LINE('G4 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('G4 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G4 FAIL '||SQLERRM); END IF;
  END;

  -- G5
  SELECT NVL(MAX(enrollment_id),0)+1 INTO l_enrollment_id FROM enrollments;
  INSERT INTO enrollments(enrollment_id,student_id,course_id)
  VALUES(l_enrollment_id,1010,103);
  SELECT enrollment_date,status INTO l_date,l_status
  FROM enrollments WHERE enrollment_id=l_enrollment_id;
  DBMS_OUTPUT.PUT_LINE('G5 date='||TO_CHAR(l_date,'YYYY-MM-DD')||' status='||l_status);

  -- G6
  BEGIN
    INSERT INTO enrollments(enrollment_id,student_id,course_id)
    VALUES(l_enrollment_id+1,1016,110);
    DBMS_OUTPUT.PUT_LINE('G6 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_gpa_too_low THEN DBMS_OUTPUT.PUT_LINE('G6 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G6 FAIL '||SQLERRM); END IF;
  END;

  -- G7
  UPDATE students SET status='Suspended' WHERE student_id=1049;
  SELECT COUNT(*) INTO l_count FROM enrollments
  WHERE student_id=1049 AND status='Dropped';
  DBMS_OUTPUT.PUT_LINE('G7 dropped='||l_count);

  -- G8
  BEGIN
    INSERT INTO enrollments(enrollment_id,student_id,course_id)
    VALUES(l_enrollment_id+2,1049,105);
    DBMS_OUTPUT.PUT_LINE('G8 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_student_not_active THEN DBMS_OUTPUT.PUT_LINE('G8 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G8 FAIL '||SQLERRM); END IF;
  END;

  -- G9
  UPDATE courses SET max_students=3 WHERE course_id=115;
  DBMS_OUTPUT.PUT_LINE('G9 capacity set to 3');

  -- G10
  BEGIN
    INSERT INTO enrollments(enrollment_id,student_id,course_id)
    VALUES(l_enrollment_id+3,1020,115);
    DBMS_OUTPUT.PUT_LINE('G10 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_course_full THEN DBMS_OUTPUT.PUT_LINE('G10 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G10 FAIL '||SQLERRM); END IF;
  END;

  -- G11
  BEGIN
    UPDATE courses SET max_students=2 WHERE course_id=115;
    DBMS_OUTPUT.PUT_LINE('G11 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_capacity_too_low THEN DBMS_OUTPUT.PUT_LINE('G11 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G11 FAIL '||SQLERRM); END IF;
  END;

  -- G12
  UPDATE enrollments SET score=87.3 WHERE enrollment_id=l_enrollment_id;
  SELECT score,grade INTO l_score,l_grade FROM enrollments WHERE enrollment_id=l_enrollment_id;
  DBMS_OUTPUT.PUT_LINE('G12 score='||l_score||' grade='||l_grade);

  -- G13
  BEGIN
    UPDATE enrollments SET score=105 WHERE enrollment_id=5;
    DBMS_OUTPUT.PUT_LINE('G13 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_invalid_score THEN DBMS_OUTPUT.PUT_LINE('G13 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G13 FAIL '||SQLERRM); END IF;
  END;

  -- G14
  BEGIN
    UPDATE enrollments SET grade='A' WHERE enrollment_id=5;
    DBMS_OUTPUT.PUT_LINE('G14 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_grade_change THEN DBMS_OUTPUT.PUT_LINE('G14 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G14 FAIL '||SQLERRM); END IF;
  END;

  -- G15
  BEGIN
    DELETE FROM courses WHERE course_id=101;
    DBMS_OUTPUT.PUT_LINE('G15 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_course_in_use THEN DBMS_OUTPUT.PUT_LINE('G15 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G15 FAIL '||SQLERRM); END IF;
  END;

  -- G16
  trg_support_pkg.set_maintenance_mode(TRUE);
  BEGIN
    DELETE FROM enrollments WHERE enrollment_id=75;
    DBMS_OUTPUT.PUT_LINE('G16 FAIL');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE=trg_support_pkg.c_err_maintenance_mode THEN DBMS_OUTPUT.PUT_LINE('G16 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G16 FAIL '||SQLERRM); END IF;
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);

  -- G17
  FOR r IN (SELECT action,COUNT(*) n FROM enrollment_audit
            WHERE changed_at>=TRUNC(SYSTIMESTAMP)
            GROUP BY action ORDER BY action) LOOP
    DBMS_OUTPUT.PUT_LINE('G17 '||r.action||'='||r.n);
  END LOOP;

  report_pkg.audit_report(TRUNC(SYSTIMESTAMP));
  ROLLBACK;

  -- G18 verification after rollback.
  SELECT COUNT(*) INTO l_count FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('G18 enrollment rows='||l_count);
  SELECT COUNT(*) INTO l_count FROM students;
  DBMS_OUTPUT.PUT_LINE('G18 student rows='||l_count);
  SELECT COUNT(*) INTO l_count FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('G18 audit rows='||l_count);
EXCEPTION WHEN OTHERS THEN
  trg_support_pkg.set_maintenance_mode(FALSE);
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Test aborted: '||SQLCODE||' '||SQLERRM);
  RAISE;
END;
/
