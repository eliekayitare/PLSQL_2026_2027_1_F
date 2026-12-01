-- Phase 5.1: Go-Live test. Plain SQL only (no registrar_pkg procedures).



DECLARE
  v_start        TIMESTAMP := SYSTIMESTAMP;
  v_enr_before   NUMBER;
  v_stu_before   NUMBER;
  v_seats_before NUMBER;
  v_audit_before NUMBER;
  v_cnt          NUMBER;
  v_g1_rows      NUMBER;
  v_g5           NUMBER;
  v_student      NUMBER;
  v_active_b     NUMBER;
  v_active_a     NUMBER;
  v_i NUMBER; v_u NUMBER; v_d NUMBER; v_exp_u NUMBER;
  v_first VARCHAR2(50); v_last VARCHAR2(50); v_email VARCHAR2(100); v_status VARCHAR2(20);
  v_score NUMBER; v_grade VARCHAR2(2); v_date DATE;
  v_stu_after NUMBER; v_seats_after NUMBER; v_audit_after NUMBER;

  PROCEDURE pass_fail(p_id VARCHAR2, p_ok BOOLEAN, p_detail VARCHAR2 DEFAULT NULL) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_id, 5) || CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END ||
                         CASE WHEN p_detail IS NOT NULL THEN '  ' || p_detail END);
  END pass_fail;
BEGIN
  -- state before the test
  SELECT COUNT(*) INTO v_enr_before   FROM enrollments;
  SELECT COUNT(*) INTO v_stu_before   FROM students;
  SELECT max_students INTO v_seats_before FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO v_audit_before FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('Before: enrollments=' || v_enr_before || ', students=' || v_stu_before ||
                       ', course 115 max_students=' || v_seats_before ||
                       ', audit rows=' || v_audit_before);
  DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');

  
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_g1_rows := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments e
    WHERE  e.score IS NOT NULL
    AND    NVL(e.grade, '~') <> CASE WHEN e.score >= 90 THEN 'A'
                                     WHEN e.score >= 80 THEN 'B'
                                     WHEN e.score >= 70 THEN 'C'
                                     WHEN e.score >= 60 THEN 'D'
                                     ELSE 'F' END;
    pass_fail('G1', v_cnt = 0, v_g1_rows || ' rows updated; grade mismatches left: ' || v_cnt);
  EXCEPTION WHEN OTHERS THEN
    pass_fail('G1', FALSE, SQLERRM);
  END;

  
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, ' jane ', ' DOE', 'Jane.Doe@Email.com')
    RETURNING student_id INTO v_student;
    SELECT first_name, last_name, email, status
    INTO   v_first, v_last, v_email, v_status
    FROM   students WHERE student_id = v_student;
    pass_fail('G2', v_first = 'Jane' AND v_last = 'Doe'
                    AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
              v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
  EXCEPTION WHEN OTHERS THEN
    pass_fail('G2', FALSE, SQLERRM);
  END;

  
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, 'Bad', 'Email', 'jane.doe-at-email');
    pass_fail('G3', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
      pass_fail('G3', TRUE, SQLERRM);
    ELSE
      pass_fail('G3', FALSE, SQLERRM);
    END IF;
  END;

  
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    pass_fail('G4', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
      pass_fail('G4', TRUE, SQLERRM);
    ELSE
      pass_fail('G4', FALSE, SQLERRM);
    END IF;
  END;

 
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103)
    RETURNING enrollment_id INTO v_g5;
    SELECT enrollment_date, status INTO v_date, v_status
    FROM   enrollments WHERE enrollment_id = v_g5;
    pass_fail('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
              'enrollment ' || v_g5 || ', date ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ', status ' || v_status);
  EXCEPTION WHEN OTHERS THEN
    pass_fail('G5', FALSE, SQLERRM);
  END;

  
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1016, 110);
    pass_fail('G6', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
      pass_fail('G6', TRUE, SQLERRM);
    ELSE
      pass_fail('G6', FALSE, SQLERRM);
    END IF;
  END;

  
  BEGIN
    SELECT COUNT(*) INTO v_active_b FROM enrollments
    WHERE  student_id = 1049 AND status = 'Active';
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_active_a FROM enrollments
    WHERE  student_id = 1049 AND status = 'Active';
    pass_fail('G7', v_active_a = 0,
              v_active_b || ' Active enrollment(s) before, ' || v_active_a || ' after');
  EXCEPTION WHEN OTHERS THEN
    pass_fail('G7', FALSE, SQLERRM);
  END;

 
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1049, 105);
    pass_fail('G8', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
      pass_fail('G8', TRUE, SQLERRM);
    ELSE
      pass_fail('G8', FALSE, SQLERRM);
    END IF;
  END;


  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    pass_fail('G9', SQL%ROWCOUNT = 1, SQL%ROWCOUNT || ' row updated');
  EXCEPTION WHEN OTHERS THEN
    pass_fail('G9', FALSE, SQLERRM);
  END;

  
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1020, 115);
    pass_fail('G10', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_full THEN
      pass_fail('G10', TRUE, SQLERRM);
    ELSE
      pass_fail('G10', FALSE, SQLERRM);
    END IF;
  END;
  SELECT COUNT(*) INTO v_cnt FROM enrollments WHERE student_id = 1020 AND course_id = 115;
  pass_fail('G10b', v_cnt = 0, 'rows left from the rejected insert: ' || v_cnt);

  
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    pass_fail('G11', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
      pass_fail('G11', TRUE, SQLERRM);
    ELSE
      pass_fail('G11', FALSE, SQLERRM);
    END IF;
  END;

  
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5;
    SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5;
    pass_fail('G12', v_score = 87.5 AND v_grade = 'B', 'score ' || v_score || ', grade ' || v_grade);
  EXCEPTION WHEN OTHERS THEN
    pass_fail('G12', FALSE, SQLERRM);
  END;

 
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    pass_fail('G13', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
      pass_fail('G13', TRUE, SQLERRM);
    ELSE
      pass_fail('G13', FALSE, SQLERRM);
    END IF;
  END;

 
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    pass_fail('G14', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
      pass_fail('G14', TRUE, SQLERRM);
    ELSE
      pass_fail('G14', FALSE, SQLERRM);
    END IF;
  END;

  
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    pass_fail('G15', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
      pass_fail('G15', TRUE, SQLERRM);
    ELSE
      pass_fail('G15', FALSE, SQLERRM);
    END IF;
  END;

  
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    DELETE FROM enrollments WHERE enrollment_id = 75;
    pass_fail('G16', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
      pass_fail('G16', TRUE, SQLERRM);
    ELSE
      pass_fail('G16', FALSE, SQLERRM);
    END IF;
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);

  
  SELECT NVL(SUM(CASE action WHEN 'I' THEN 1 END), 0),
         NVL(SUM(CASE action WHEN 'U' THEN 1 END), 0),
         NVL(SUM(CASE action WHEN 'D' THEN 1 END), 0)
  INTO   v_i, v_u, v_d
  FROM   enrollment_audit
  WHERE  changed_at >= v_start;
  v_exp_u := NVL(v_g1_rows, 0) + NVL(v_active_b, 0) + 1;   -- G1 rows + G7 cascade + G12
  pass_fail('G17', v_i = 1 AND v_u = v_exp_u AND v_d = 0,
            'I=' || v_i || ' U=' || v_u || ' D=' || v_d ||
            ' (expected I=1, U=' || v_exp_u || ', D=0)');

  DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
  report_pkg.audit_report(v_start);
  DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');


  ROLLBACK;
  SELECT COUNT(*) INTO v_cnt        FROM enrollments;
  SELECT COUNT(*) INTO v_stu_after  FROM students;
  SELECT max_students INTO v_seats_after FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO v_audit_after FROM enrollment_audit;
  pass_fail('G18', v_cnt = v_enr_before AND v_stu_after = v_stu_before
                   AND v_seats_after = v_seats_before AND v_audit_after = v_audit_before,
            'enrollments=' || v_cnt || ', students=' || v_stu_after ||
            ', course 115 max_students=' || v_seats_after || ', audit rows=' || v_audit_after);
END;
/


SELECT (SELECT COUNT(*) FROM enrollments)       AS enrollments,
       (SELECT COUNT(*) FROM students)          AS students,
       (SELECT max_students FROM courses WHERE course_id = 115) AS course_115_max_students,
       (SELECT COUNT(*) FROM enrollment_audit)  AS audit_rows
FROM   dual;


SELECT COUNT(*) AS grade_mismatches
FROM   enrollments e
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '~') <> CASE WHEN e.score >= 90 THEN 'A'
                                 WHEN e.score >= 80 THEN 'B'
                                 WHEN e.score >= 70 THEN 'C'
                                 WHEN e.score >= 60 THEN 'D'
                                 ELSE 'F' END;
