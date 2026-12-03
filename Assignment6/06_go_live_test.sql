-- ===========================================
-- Assignment 6 - Phase 5.1 : Go-Live test (plain SQL, one transaction)
-- Author : Karinijabo Lynda  | ID: 20251SIMA041
-- No COMMIT anywhere: everything is undone by the ROLLBACK at the end.
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v_start TIMESTAMP := SYSTIMESTAMP;
  v_enr_before NUMBER;
  v_stu_before NUMBER;
  v_max115_before NUMBER;
  v_aud_before NUMBER;

  v_rows NUMBER;
  v_cnt NUMBER;
  v_cnt2 NUMBER;
  v_expected NUMBER := 0;     -- rows with a score (G1)
  v_g7_dropped NUMBER := 0;     -- enrollments dropped by G7
  v_active_before NUMBER;
  v_active_after NUMBER;
  v_dropped_before NUMBER;
  v_dropped_after NUMBER;

  v_new_student students.student_id%TYPE;
  v_g5_id enrollments.enrollment_id%TYPE;
  v_first VARCHAR2(100);
  v_last VARCHAR2(100);
  v_email VARCHAR2(100);
  v_status VARCHAR2(20);
  v_date DATE;
  v_score NUMBER;
  v_grade VARCHAR2(2);
  v_i NUMBER; v_u NUMBER; v_d NUMBER;

  PROCEDURE show (p_id VARCHAR2, p_text VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_id, 5) || p_text);
  END show;

  -- compares the SQLCODE caught in a handler with the expected constant
  PROCEDURE expect_error (p_id VARCHAR2, p_expected PLS_INTEGER,
                          p_code PLS_INTEGER, p_msg VARCHAR2) IS
  BEGIN
    IF p_code = p_expected THEN
      show(p_id, 'PASS - error ' || p_code || ' raised');
    ELSE
      show(p_id, 'FAIL - expected ' || p_expected || ' but got ' || p_code || ' ' || p_msg);
    END IF;
  END expect_error;

BEGIN
  -- starting state, used again in G18
  SELECT COUNT(*) INTO v_enr_before FROM enrollments;
  SELECT COUNT(*) INTO v_stu_before FROM students;
  SELECT max_students INTO v_max115_before FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO v_aud_before FROM enrollment_audit;
  show('PRE', 'enrollments=' || v_enr_before || ' students=' || v_stu_before
              || ' max_students(115)=' || v_max115_before || ' audit rows=' || v_aud_before);
  trg_support_pkg.set_maintenance_mode(FALSE);

  -- G1: re-save every score; grades must all become correct
  BEGIN
    SELECT COUNT(*) INTO v_expected FROM enrollments WHERE score IS NOT NULL;
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_rows := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_cnt
    FROM (SELECT e.grade AS stored_grade,
                 CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                      WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
                      ELSE 'F' END AS correct_grade
          FROM   enrollments e
          WHERE  e.score IS NOT NULL)
    WHERE stored_grade IS NULL OR stored_grade <> correct_grade;
    IF v_rows = v_expected AND v_cnt = 0 THEN
      show('G1', 'PASS - ' || v_rows || ' rows updated, grade mismatches = ' || v_cnt);
    ELSE
      show('G1', 'FAIL - rows updated ' || v_rows || ' (expected ' || v_expected
                 || '), grade mismatches ' || v_cnt);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show('G1', 'FAIL - ' || SQLERRM);
  END;

  -- G2: messy student, no status
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES ((SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            ' jane ', ' DOE', 'Jane.Doe@Email.com')
    RETURNING student_id INTO v_new_student;

    SELECT first_name, last_name, email, status
    INTO   v_first, v_last, v_email, v_status
    FROM   students
    WHERE  student_id = v_new_student;

    IF v_first = 'Jane' AND v_last = 'Doe'
       AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
      show('G2', 'PASS - stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
    ELSE
      show('G2', 'FAIL - stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show('G2', 'FAIL - ' || SQLERRM);
  END;

  -- G3: bad e-mail
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES ((SELECT NVL(MAX(student_id), 1000) + 1 FROM students),
            'Bad', 'Email', 'jane.doe-at-email');
    show('G3', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G3', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
  END;

  -- G4: invalid status. Student 1001 does not exist in my data
  --     (an UPDATE of no rows fires no row trigger), so I take the first student.
  BEGIN
    UPDATE students SET status = 'Expelled'
    WHERE  student_id = (SELECT MIN(student_id) FROM students);
    show('G4', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G4', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
  END;

  -- G5: enrollment without date and status
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103)
    RETURNING enrollment_id INTO v_g5_id;

    SELECT enrollment_date, status INTO v_date, v_status
    FROM   enrollments
    WHERE  enrollment_id = v_g5_id;

    IF TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
      show('G5', 'PASS - enrollment ' || v_g5_id || ' has date ' || TO_CHAR(v_date, 'YYYY-MM-DD')
                 || ' and status ' || v_status);
    ELSE
      show('G5', 'FAIL - date ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ', status ' || v_status);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show('G5', 'FAIL - ' || SQLERRM);
  END;

  -- G6: 500-level course, GPA too low
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1016, 110);
    show('G6', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G6', trg_support_pkg.c_err_gpa_too_low, SQLCODE, SQLERRM);
  END;

  -- G7: suspending a student drops his or her Active enrollments
  BEGIN
    SELECT COUNT(*) INTO v_active_before  FROM enrollments
    WHERE  student_id = 1049 AND status = reg_constants_pkg.c_enroll_active;
    SELECT COUNT(*) INTO v_dropped_before FROM enrollments
    WHERE  student_id = 1049 AND status = 'Dropped';

    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

    SELECT COUNT(*) INTO v_active_after  FROM enrollments
    WHERE  student_id = 1049 AND status = reg_constants_pkg.c_enroll_active;
    SELECT COUNT(*) INTO v_dropped_after FROM enrollments
    WHERE  student_id = 1049 AND status = 'Dropped';

    v_g7_dropped := v_dropped_after - v_dropped_before;
    IF v_active_before > 0 AND v_active_after = 0 AND v_g7_dropped = v_active_before THEN
      show('G7', 'PASS - ' || v_g7_dropped || ' enrollment(s) set to Dropped');
    ELSE
      show('G7', 'FAIL - active before ' || v_active_before || ', active after '
                 || v_active_after || ', dropped ' || v_g7_dropped);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show('G7', 'FAIL - ' || SQLERRM);
  END;

  -- G8: enrolling a student who is no longer Active
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1049, 105);
    show('G8', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G8', trg_support_pkg.c_err_student_not_active, SQLCODE, SQLERRM);
  END;

  -- G9: lowering the capacity to the current number of Active enrollments
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM enrollments
    WHERE  course_id = 115 AND status = reg_constants_pkg.c_enroll_active;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    IF SQL%ROWCOUNT = 1 THEN
      show('G9', 'PASS - allowed, course 115 has ' || v_cnt || ' Active enrollments');
    ELSE
      show('G9', 'FAIL - ' || SQL%ROWCOUNT || ' rows updated');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show('G9', 'FAIL - ' || SQLERRM);
  END;

  -- G10: course 115 is now full, the insert must be undone
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM enrollments WHERE course_id = 115;
    BEGIN
      INSERT INTO enrollments (enrollment_id, student_id, course_id)
      VALUES (enrollment_seq.NEXTVAL, 1020, 115);
      show('G10', 'FAIL - no error raised');
    EXCEPTION
      WHEN OTHERS THEN
        expect_error('G10', trg_support_pkg.c_err_course_full, SQLCODE, SQLERRM);
    END;
    SELECT COUNT(*) INTO v_cnt2 FROM enrollments WHERE course_id = 115;
    IF v_cnt2 = v_cnt THEN
      show('G10', 'PASS - insert undone (' || v_cnt2 || ' enrollments in course 115)');
    ELSE
      show('G10', 'FAIL - insert was not undone');
    END IF;
  END;

  -- G11: capacity below the current Active enrollments
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    show('G11', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G11', trg_support_pkg.c_err_capacity_too_low, SQLCODE, SQLERRM);
  END;

  -- G12: score is rounded and the grade is derived (enrollment found with SQL, from G5)
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;
    SELECT score, grade INTO v_score, v_grade
    FROM   enrollments
    WHERE  enrollment_id = v_g5_id;
    IF v_score = 87.5 AND v_grade = 'B' THEN
      show('G12', 'PASS - stored as ' || v_score || ', grade ' || v_grade);
    ELSE
      show('G12', 'FAIL - stored as ' || v_score || ', grade ' || v_grade);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show('G12', 'FAIL - ' || SQLERRM);
  END;

  -- G13: score out of range
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    show('G13', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G13', trg_support_pkg.c_err_invalid_score, SQLCODE, SQLERRM);
  END;

  -- G14: grade changed without the score
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    show('G14', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G14', trg_support_pkg.c_err_grade_change, SQLCODE, SQLERRM);
  END;

  -- G15: course that still has enrollments
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    show('G15', 'FAIL - no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      expect_error('G15', trg_support_pkg.c_err_course_in_use, SQLCODE, SQLERRM);
  END;

  -- G16: maintenance mode on, DELETE, maintenance mode off
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
      DELETE FROM enrollments WHERE enrollment_id = 75;
      show('G16', 'FAIL - no error raised');
    EXCEPTION
      WHEN OTHERS THEN
        expect_error('G16', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
  END;

  -- G17: audit rows written by this run
  BEGIN
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
    INTO   v_i, v_u, v_d
    FROM   enrollment_audit
    WHERE  changed_at >= v_start;
    -- expected: 1 insert (G5), updates = G1 rows + G7 cascade + G12, no delete
    IF v_i = 1 AND v_d = 0 AND v_u = v_expected + v_g7_dropped + 1 THEN
      show('G17', 'PASS - I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
    ELSE
      show('G17', 'FAIL - I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d
                  || ' (expected U = ' || (v_expected + v_g7_dropped + 1) || ')');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN show('G17', 'FAIL - ' || SQLERRM);
  END;

  -- audit report before the end of the transaction
  show('--', 'Audit report for this run:');
  report_pkg.audit_report(v_start);

  -- G18: undo everything and compare with the starting state
  ROLLBACK;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM enrollments;
    SELECT COUNT(*) INTO v_rows FROM students;
    SELECT max_students INTO v_score FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_cnt2 FROM enrollment_audit;
    IF v_cnt = v_enr_before AND v_rows = v_stu_before
       AND v_score = v_max115_before AND v_cnt2 = v_aud_before THEN
      show('G18', 'PASS - enrollments=' || v_cnt || ' students=' || v_rows
                  || ' max_students(115)=' || v_score || ' audit rows=' || v_cnt2);
    ELSE
      show('G18', 'FAIL - enrollments=' || v_cnt || ' students=' || v_rows
                  || ' max_students(115)=' || v_score || ' audit rows=' || v_cnt2);
    END IF;
  END;

EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    trg_support_pkg.set_maintenance_mode(FALSE);
    DBMS_OUTPUT.PUT_LINE('TEST ABORTED, rolled back: ' || SQLERRM);
    RAISE;
END;
/

-- Proof with plain SQL that the data is back to its original state
SELECT (SELECT COUNT(*) FROM enrollments)                          AS enrollments,
       (SELECT COUNT(*) FROM students)                             AS students,
       (SELECT max_students FROM courses WHERE course_id = 115)    AS max_students_course_115,
       (SELECT COUNT(*) FROM enrollment_audit)                     AS audit_rows
FROM dual;