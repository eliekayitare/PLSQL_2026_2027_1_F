-- ===========================================
-- FILE: 06_go_live_test.sql (Phase 5.1)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- Plain SQL only (no registrar_pkg). One transaction, ended with ROLLBACK.
-- No DDL and no COMMIT anywhere in this file. Run the whole file with F5.
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET AUTOCOMMIT OFF

VARIABLE b_enr   NUMBER
VARIABLE b_stu   NUMBER
VARIABLE b_max   NUMBER
VARIABLE b_g5    NUMBER

-- Remember the starting state (used by G18)
BEGIN
  trg_support_pkg.set_maintenance_mode(FALSE);
  SELECT COUNT(*) INTO :b_enr FROM enrollments;
  SELECT COUNT(*) INTO :b_stu FROM students;
  SELECT max_students INTO :b_max FROM courses WHERE course_id = 115;
  DBMS_OUTPUT.PUT_LINE('START: enrollments=' || :b_enr || ', students=' || :b_stu
                       || ', course 115 max=' || :b_max);
END;
/

-- G1: re-save every score; grades must be repaired
DECLARE
  v_rows     NUMBER;
  v_expected NUMBER;
  v_bad      NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_expected FROM enrollments WHERE score IS NOT NULL;
  UPDATE enrollments SET score = score WHERE score IS NOT NULL;
  v_rows := SQL%ROWCOUNT;

  SELECT COUNT(*) INTO v_bad
  FROM   enrollments e
  WHERE  e.score IS NOT NULL
  AND    NVL(e.grade,'~') <> CASE WHEN e.score >= 90 THEN 'A'
                                  WHEN e.score >= 80 THEN 'B'
                                  WHEN e.score >= 70 THEN 'C'
                                  WHEN e.score >= 60 THEN 'D'
                                  ELSE 'F' END;
  DBMS_OUTPUT.PUT_LINE('G1 ' || CASE WHEN v_rows = v_expected AND v_bad = 0
        THEN 'PASS' ELSE 'FAIL' END
        || ' - rows updated=' || v_rows || ', mismatches now=' || v_bad);
END;
/

-- G2: messy student is cleaned
DECLARE
  v_f students.first_name%TYPE; v_l students.last_name%TYPE;
  v_e students.email%TYPE;      v_s students.status%TYPE;
BEGIN
  INSERT INTO students (student_id, first_name, last_name, email)
  VALUES ((SELECT MAX(student_id) + 1 FROM students),
          ' jane ', ' DOE', 'Jane.Doe@Email.com');

  SELECT first_name, last_name, email, status INTO v_f, v_l, v_e, v_s
  FROM   students
  WHERE  student_id = (SELECT MAX(student_id) FROM students);

  DBMS_OUTPUT.PUT_LINE('G2 ' || CASE WHEN v_f = 'Jane' AND v_l = 'Doe'
        AND v_e = 'jane.doe@email.com' AND v_s = 'Active' THEN 'PASS' ELSE 'FAIL' END
        || ' - ' || v_f || ' / ' || v_l || ' / ' || v_e || ' / ' || v_s);
END;
/

-- G3: bad e-mail
BEGIN
  INSERT INTO students (student_id, first_name, last_name, email)
  VALUES ((SELECT MAX(student_id) + 1 FROM students), 'Jane', 'Doe', 'jane.doe-at-email');
  DBMS_OUTPUT.PUT_LINE('G3 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
    DBMS_OUTPUT.PUT_LINE('G3 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G3 FAIL - ' || SQLERRM); END IF;
END;
/

-- G4: bad status
BEGIN
  UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
  DBMS_OUTPUT.PUT_LINE('G4 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
    DBMS_OUTPUT.PUT_LINE('G4 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G4 FAIL - ' || SQLERRM); END IF;
END;
/

-- G5: defaults for date and status
DECLARE
  v_date enrollments.enrollment_date%TYPE;
  v_stat enrollments.status%TYPE;
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1010, 103);

  SELECT MAX(enrollment_id) INTO :b_g5
  FROM   enrollments WHERE student_id = 1010 AND course_id = 103;

  SELECT enrollment_date, status INTO v_date, v_stat
  FROM   enrollments WHERE enrollment_id = :b_g5;

  DBMS_OUTPUT.PUT_LINE('G5 ' || CASE WHEN TRUNC(v_date) = TRUNC(SYSDATE)
        AND v_stat = 'Active' THEN 'PASS' ELSE 'FAIL' END
        || ' - enrollment ' || :b_g5 || ', date ' || TO_CHAR(v_date, 'YYYY-MM-DD')
        || ', status ' || v_stat);
END;
/

-- G6: GPA too low for a 500-level course
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1016, 110);
  DBMS_OUTPUT.PUT_LINE('G6 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
    DBMS_OUTPUT.PUT_LINE('G6 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G6 FAIL - ' || SQLERRM); END IF;
END;
/

-- G7: suspending a student drops the Active enrollment
DECLARE
  v_dropped NUMBER;
BEGIN
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

  SELECT COUNT(*) INTO v_dropped
  FROM   enrollment_audit
  WHERE  student_id = 1049 AND action = 'U'
  AND    old_status = 'Active' AND new_status = 'Dropped';

  DBMS_OUTPUT.PUT_LINE('G7 ' || CASE WHEN v_dropped = 1 THEN 'PASS' ELSE 'FAIL' END
        || ' - enrollments set to Dropped: ' || v_dropped);
END;
/

-- G8: suspended student cannot enroll
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1049, 105);
  DBMS_OUTPUT.PUT_LINE('G8 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
    DBMS_OUTPUT.PUT_LINE('G8 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G8 FAIL - ' || SQLERRM); END IF;
END;
/

-- G9: lower capacity to exactly the Active count
DECLARE
  v_max courses.max_students%TYPE;
BEGIN
  UPDATE courses SET max_students = 3 WHERE course_id = 115;
  SELECT max_students INTO v_max FROM courses WHERE course_id = 115;
  DBMS_OUTPUT.PUT_LINE('G9 ' || CASE WHEN v_max = 3 THEN 'PASS' ELSE 'FAIL' END
        || ' - max_students is now ' || v_max);
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('G9 FAIL - ' || SQLERRM);
END;
/

-- G10: course 115 is full, insert must be undone
DECLARE
  v_active NUMBER;
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments), 1020, 115);
  DBMS_OUTPUT.PUT_LINE('G10 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  SELECT COUNT(*) INTO v_active FROM enrollments
  WHERE course_id = 115 AND status = 'Active';
  IF SQLCODE = trg_support_pkg.c_err_course_full AND v_active = 3 THEN
    DBMS_OUTPUT.PUT_LINE('G10 PASS - ' || SQLERRM || ' | active now ' || v_active);
  ELSE DBMS_OUTPUT.PUT_LINE('G10 FAIL - ' || SQLERRM); END IF;
END;
/

-- G11: capacity below Active count
BEGIN
  UPDATE courses SET max_students = 2 WHERE course_id = 115;
  DBMS_OUTPUT.PUT_LINE('G11 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
    DBMS_OUTPUT.PUT_LINE('G11 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G11 FAIL - ' || SQLERRM); END IF;
END;
/

-- G12: score rounding and derived grade on the G5 enrollment
DECLARE
  v_score enrollments.score%TYPE;
  v_grade enrollments.grade%TYPE;
BEGIN
  UPDATE enrollments SET score = 87.3 WHERE enrollment_id = :b_g5;
  SELECT score, grade INTO v_score, v_grade
  FROM   enrollments WHERE enrollment_id = :b_g5;
  DBMS_OUTPUT.PUT_LINE('G12 ' || CASE WHEN v_score = 87.5 AND v_grade = 'B'
        THEN 'PASS' ELSE 'FAIL' END || ' - score ' || v_score || ', grade ' || v_grade);
END;
/

-- G13: score out of range
BEGIN
  UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('G13 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
    DBMS_OUTPUT.PUT_LINE('G13 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G13 FAIL - ' || SQLERRM); END IF;
END;
/

-- G14: grade changed without score
BEGIN
  UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('G14 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
    DBMS_OUTPUT.PUT_LINE('G14 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G14 FAIL - ' || SQLERRM); END IF;
END;
/

-- G15: delete a course that has enrollments
BEGIN
  DELETE FROM courses WHERE course_id = 101;
  DBMS_OUTPUT.PUT_LINE('G15 FAIL - no error raised');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
    DBMS_OUTPUT.PUT_LINE('G15 PASS - ' || SQLERRM);
  ELSE DBMS_OUTPUT.PUT_LINE('G15 FAIL - ' || SQLERRM); END IF;
END;
/

-- G16: maintenance mode on, delete, maintenance mode off
BEGIN
  trg_support_pkg.set_maintenance_mode(TRUE);
  BEGIN
    DELETE FROM enrollments WHERE enrollment_id = 75;
    DBMS_OUTPUT.PUT_LINE('G16 FAIL - no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
      DBMS_OUTPUT.PUT_LINE('G16 PASS - ' || SQLERRM);
    ELSE DBMS_OUTPUT.PUT_LINE('G16 FAIL - ' || SQLERRM); END IF;
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);
END;
/

-- G17: audit rows by action for this run
DECLARE
  v_i NUMBER; v_u NUMBER; v_d NUMBER;
BEGIN
  SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 END), 0),
         NVL(SUM(CASE WHEN action = 'U' THEN 1 END), 0),
         NVL(SUM(CASE WHEN action = 'D' THEN 1 END), 0)
  INTO   v_i, v_u, v_d
  FROM   enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('G17 ' || CASE WHEN v_i = 1 AND v_u = 73 AND v_d = 0
        THEN 'PASS' ELSE 'FAIL' END
        || ' - I=' || v_i || ', U=' || v_u || ', D=' || v_d);
END;
/

-- Audit report before the end of the transaction
BEGIN
  report_pkg.audit_report;
END;
/

-- End of the test: undo everything
ROLLBACK;

-- G18: prove the data is back to its original state
DECLARE
  v_enr NUMBER; v_stu NUMBER; v_max NUMBER; v_aud NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_enr FROM enrollments;
  SELECT COUNT(*) INTO v_stu FROM students;
  SELECT max_students INTO v_max FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO v_aud FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('G18 ' || CASE WHEN v_enr = :b_enr AND v_stu = :b_stu
        AND v_max = :b_max AND v_aud = 0 THEN 'PASS' ELSE 'FAIL' END
        || ' - enrollments=' || v_enr || ', students=' || v_stu
        || ', course 115 max=' || v_max || ', audit rows=' || v_aud);
END;
/