----Phase 5 – 06_go_live_test.sql----
SET SERVEROUTPUT ON
DECLARE
  v_n        PLS_INTEGER;
  v_g5_id    enrollments.enrollment_id%TYPE;
  v_mismatch PLS_INTEGER;
BEGIN
  -- G1
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_n := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_mismatch FROM enrollments
     WHERE score IS NOT NULL AND grade <>
       CASE WHEN score>=90 THEN 'A' WHEN score>=80 THEN 'B' WHEN score>=70 THEN 'C'
            WHEN score>=60 THEN 'D' ELSE 'F' END;
    DBMS_OUTPUT.PUT_LINE('G1 '||CASE WHEN v_n=71 AND v_mismatch=0 THEN 'PASS' ELSE 'FAIL' END||
                         ': rows='||v_n||', mismatches='||v_mismatch);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1 FAIL '||SQLERRM);
  END;

  -- G3 (expects error)
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (9001, 'Bad', 'Mail', 'jane.doe-at-email');
    DBMS_OUTPUT.PUT_LINE('G3 FAIL: no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
      DBMS_OUTPUT.PUT_LINE('G3 PASS');
    ELSE DBMS_OUTPUT.PUT_LINE('G3 FAIL '||SQLERRM); END IF;
  END;

  -- G5 (expects success; find the new id with SQL, don't type it)
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT NVL(MAX(enrollment_id),0)+1 FROM enrollments), 1010, 103);
    SELECT MAX(enrollment_id) INTO v_g5_id FROM enrollments;
    DBMS_OUTPUT.PUT_LINE('G5 PASS id='||v_g5_id);
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G5 FAIL '||SQLERRM);
  END;

  -- G12
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;
    SELECT COUNT(*) INTO v_n FROM enrollments
     WHERE enrollment_id = v_g5_id AND score = 87.5 AND grade = 'B';
    DBMS_OUTPUT.PUT_LINE('G12 '||CASE WHEN v_n=1 THEN 'PASS' ELSE 'FAIL' END);
  END;

  -- G16 (always switch it off again)
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
      DELETE FROM enrollments WHERE enrollment_id = 75;
      DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN DBMS_OUTPUT.PUT_LINE('G16 PASS');
      ELSE DBMS_OUTPUT.PUT_LINE('G16 FAIL '||SQLERRM); END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
  END;

  -- ... G2, G4, G6–G11, G13–G15 follow the same pattern as G3, G5 and G12 ...

  -- G17
  FOR r IN (SELECT action, COUNT(*) n FROM enrollment_audit GROUP BY action ORDER BY action) LOOP
    DBMS_OUTPUT.PUT_LINE('G17 '||r.action||' = '||r.n);
  END LOOP;

  report_pkg.audit_report;
  ROLLBACK;
END;
/
-- G18: prove the original state is back
SELECT (SELECT COUNT(*) FROM enrollments)       AS enrollments,
       (SELECT COUNT(*) FROM students)          AS students,
       (SELECT max_students FROM courses WHERE course_id = 115) AS c115_seats,
       (SELECT COUNT(*) FROM enrollment_audit)  AS audit_rows
FROM dual;