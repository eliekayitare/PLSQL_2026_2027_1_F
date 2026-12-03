-- ============================================================
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data
-- File    : 06_go_live_test.sql   (Phase 5 - Go-Live test, G1 to G18)
-- Author  : Munezero Sandra | ID: 28759
-- Purpose : run all tests in ONE transaction, then ROLLBACK so the database
--           returns to its original state. No COMMIT anywhere in this file.
-- Output  : every test prints one line:  G<n> | PASS/FAIL | what happened
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET AUTOCOMMIT OFF
SET LINESIZE 200

-- Start from a clean transaction and remember the starting state (used by G18)
ROLLBACK;

VARIABLE b_enr_before   NUMBER
VARIABLE b_stu_before   NUMBER
VARIABLE b_max115_before NUMBER
VARIABLE b_audit_before NUMBER

BEGIN
  SELECT COUNT(*) INTO :b_enr_before   FROM enrollments;
  SELECT COUNT(*) INTO :b_stu_before   FROM students;
  SELECT max_students INTO :b_max115_before FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO :b_audit_before FROM enrollment_audit;
END;
/

PROMPT === State before the test ===
SELECT 'ENROLLMENTS' AS what, COUNT(*) AS n FROM enrollments
UNION ALL SELECT 'STUDENTS', COUNT(*) FROM students
UNION ALL SELECT 'COURSES.max_students (115)', max_students FROM courses WHERE course_id = 115
UNION ALL SELECT 'ENROLLMENT_AUDIT', COUNT(*) FROM enrollment_audit;

PROMPT === Tests G1 to G17 (one transaction) ===
DECLARE
  v_start        TIMESTAMP := SYSTIMESTAMP;   -- audit rows of THIS run are those >= v_start
  v_g1_rows      NUMBER;                      -- rows updated by G1
  v_new_student  students.student_id%TYPE;    -- student created in G2
  v_g5_enroll    enrollments.enrollment_id%TYPE; -- enrollment created in G5
  v_g7_dropped   NUMBER;                      -- enrollments dropped by G7

  -- small helpers (local, so the script needs no extra database objects)
  PROCEDURE ok(p_test VARCHAR2, p_msg VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_test || ' | PASS | ' || p_msg);
  END ok;
  PROCEDURE bad(p_test VARCHAR2, p_msg VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_test || ' | FAIL | ' || p_msg);
  END bad;

  -- Used when a test must be REFUSED: compares the error code with the expected one
  PROCEDURE expect_err(p_test VARCHAR2, p_expected PLS_INTEGER, p_code NUMBER, p_msg VARCHAR2) IS
  BEGIN
    IF p_code = p_expected THEN
      ok(p_test, p_msg);
    ELSE
      bad(p_test, 'expected ' || p_expected || ' but got: ' || p_msg);
    END IF;
  END expect_err;
BEGIN
  ------------------------------------------------------------------
  -- G1  Re-save every graded enrollment: R5 must repair the old grades
  ------------------------------------------------------------------
  DECLARE
    v_graded   NUMBER;
    v_mismatch NUMBER;
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_g1_rows := SQL%ROWCOUNT;

    SELECT COUNT(*) INTO v_graded FROM enrollments WHERE score IS NOT NULL;

    SELECT COUNT(*)
      INTO v_mismatch
      FROM enrollments e
     WHERE e.score IS NOT NULL
       AND (e.grade IS NULL OR e.grade <>
            CASE
              WHEN ROUND(e.score * 2) / 2 >= 90 THEN 'A'
              WHEN ROUND(e.score * 2) / 2 >= 80 THEN 'B'
              WHEN ROUND(e.score * 2) / 2 >= 70 THEN 'C'
              WHEN ROUND(e.score * 2) / 2 >= 60 THEN 'D'
              ELSE 'F'
            END);

    IF v_g1_rows = v_graded AND v_mismatch = 0 THEN
      ok('G1', v_g1_rows || ' rows updated; grade mismatches now: ' || v_mismatch);
    ELSE
      bad('G1', v_g1_rows || ' rows updated of ' || v_graded || ' graded; mismatches: ' || v_mismatch);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    bad('G1', SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G2  New student typed carelessly: cleaned + default status
  ------------------------------------------------------------------
  DECLARE
    v_first students.first_name%TYPE;
    v_last  students.last_name%TYPE;
    v_mail  students.email%TYPE;
    v_stat  students.status%TYPE;
  BEGIN
    SELECT MAX(student_id) + 1 INTO v_new_student FROM students;

    INSERT INTO students (student_id, first_name, last_name, email,
                          date_of_birth, enrollment_date, gpa)
    VALUES (v_new_student, ' jane ', ' DOE', 'Jane.Doe@Email.com',
            DATE '2005-05-05', SYSDATE, 3.00);

    SELECT first_name, last_name, email, status
      INTO v_first, v_last, v_mail, v_stat
      FROM students WHERE student_id = v_new_student;

    IF v_first = 'Jane' AND v_last = 'Doe' AND v_mail = 'jane.doe@email.com'
       AND v_stat = 'Active' THEN
      ok('G2', 'stored as ' || v_first || ' | ' || v_last || ' | ' || v_mail || ' | ' || v_stat);
    ELSE
      bad('G2', 'stored as ' || v_first || ' | ' || v_last || ' | ' || v_mail || ' | ' || v_stat);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    bad('G2', SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G3  Invalid e-mail (no '@') must be refused
  ------------------------------------------------------------------
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email,
                          date_of_birth, enrollment_date, gpa)
    VALUES (v_new_student + 1, 'Bad', 'Email', 'bad.email.example.com',
            DATE '2005-05-05', SYSDATE, 3.00);
    bad('G3', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G3', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G4  Invalid status must be refused
  ------------------------------------------------------------------
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    bad('G4', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G4', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G5  Enrol student 1010 in course 103 with no date and no status
  ------------------------------------------------------------------
  DECLARE
    v_date   enrollments.enrollment_date%TYPE;
    v_status enrollments.status%TYPE;
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103)
    RETURNING enrollment_id INTO v_g5_enroll;

    SELECT enrollment_date, status INTO v_date, v_status
      FROM enrollments WHERE enrollment_id = v_g5_enroll;

    IF TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
      ok('G5', 'enrollment ' || v_g5_enroll || ' created: date ' || TO_CHAR(v_date, 'YYYY-MM-DD')
                || ', status ' || v_status);
    ELSE
      bad('G5', 'enrollment ' || v_g5_enroll || ': date ' || TO_CHAR(v_date, 'YYYY-MM-DD')
                || ', status ' || v_status);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    bad('G5', SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G6  Student 1016 (GPA below 3.0) into the 500-level course 110
  ------------------------------------------------------------------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1016, 110);
    bad('G6', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G6', trg_support_pkg.c_err_gpa_too_low, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G7  Suspend student 1049: the cascade drops the active enrollments
  ------------------------------------------------------------------
  DECLARE
    v_active_before NUMBER;
    v_active_after  NUMBER;
    v_dropped_after NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_active_before
      FROM enrollments WHERE student_id = 1049 AND status = 'Active';

    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

    SELECT COUNT(*) INTO v_active_after
      FROM enrollments WHERE student_id = 1049 AND status = 'Active';
    SELECT COUNT(*) INTO v_dropped_after
      FROM enrollments WHERE student_id = 1049 AND status = 'Dropped';

    v_g7_dropped := v_active_before;
    IF v_active_before >= 1 AND v_active_after = 0 AND v_dropped_after >= v_active_before THEN
      ok('G7', v_active_before || ' enrollment(s) set to Dropped; active enrollments left: '
               || v_active_after);
    ELSE
      bad('G7', 'active before ' || v_active_before || ', active after ' || v_active_after);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_g7_dropped := 0;
    bad('G7', SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G8  The now-Suspended student 1049 cannot enrol in course 105
  ------------------------------------------------------------------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1049, 105);
    bad('G8', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G8', trg_support_pkg.c_err_student_not_active, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G9  Lower the capacity of course 115 to 3 (allowed)
  ------------------------------------------------------------------
  DECLARE
    v_active NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_active
      FROM enrollments WHERE course_id = 115 AND status = 'Active';

    UPDATE courses SET max_students = 3 WHERE course_id = 115;

    IF SQL%ROWCOUNT = 1 THEN
      ok('G9', 'capacity of course 115 set to 3 (it has ' || v_active || ' Active enrollment(s))');
    ELSE
      bad('G9', 'course 115 not updated');
    END IF;
  EXCEPTION WHEN OTHERS THEN
    bad('G9', SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G10 Course 115 is now full: student 1020 must be refused and the
  --     whole INSERT undone
  ------------------------------------------------------------------
  DECLARE
    v_before NUMBER;
    v_after  NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_before FROM enrollments;
    BEGIN
      INSERT INTO enrollments (enrollment_id, student_id, course_id)
      VALUES (enrollment_seq.NEXTVAL, 1020, 115);
      bad('G10', 'no error was raised');
    EXCEPTION WHEN OTHERS THEN
      SELECT COUNT(*) INTO v_after FROM enrollments;
      IF SQLCODE = trg_support_pkg.c_err_course_full AND v_after = v_before THEN
        ok('G10', SQLERRM || ' | rows before/after: ' || v_before || '/' || v_after);
      ELSE
        bad('G10', 'code ' || SQLCODE || ', rows before/after ' || v_before || '/' || v_after
                   || ' : ' || SQLERRM);
      END IF;
    END;
  END;

  ------------------------------------------------------------------
  -- G11 Capacity of course 115 below its active enrollments
  ------------------------------------------------------------------
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    bad('G11', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G11', trg_support_pkg.c_err_capacity_too_low, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G12 Record score 87.3 on the enrollment created in G5
  ------------------------------------------------------------------
  DECLARE
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_enroll;

    SELECT score, grade INTO v_score, v_grade
      FROM enrollments WHERE enrollment_id = v_g5_enroll;

    IF v_score = 87.5 AND v_grade = 'B' THEN
      ok('G12', 'score 87.3 stored as ' || v_score || ', grade ' || v_grade);
    ELSE
      bad('G12', 'score ' || v_score || ', grade ' || v_grade);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    bad('G12', SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G13 Score above 100
  ------------------------------------------------------------------
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    bad('G13', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G13', trg_support_pkg.c_err_invalid_score, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G14 Change a grade without changing the score
  ------------------------------------------------------------------
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    bad('G14', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G14', trg_support_pkg.c_err_grade_change, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G15 Delete a course that has enrollments
  ------------------------------------------------------------------
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    bad('G15', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G15', trg_support_pkg.c_err_course_in_use, SQLCODE, SQLERRM);
  END;

  ------------------------------------------------------------------
  -- G16 Maintenance mode ON: deleting an enrollment must be refused
  ------------------------------------------------------------------
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    DELETE FROM enrollments WHERE enrollment_id = 75;
    bad('G16', 'no error was raised');
  EXCEPTION WHEN OTHERS THEN
    expect_err('G16', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);   -- always switch it off again
  DBMS_OUTPUT.PUT_LINE('Maintenance mode switched off again: '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'NO (still on!)' ELSE 'yes' END);

  ------------------------------------------------------------------
  -- G17 Audit counts for this run
  --     Expected: I = 1 (G5), D = 0,
  --               U = rows of G1 + enrollments dropped in G7 + 1 (G12)
  ------------------------------------------------------------------
  DECLARE
    v_i NUMBER;
    v_u NUMBER;
    v_d NUMBER;
    v_expected_u NUMBER := v_g1_rows + v_g7_dropped + 1;
  BEGIN
    SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
           COUNT(CASE WHEN action = 'U' THEN 1 END),
           COUNT(CASE WHEN action = 'D' THEN 1 END)
      INTO v_i, v_u, v_d
      FROM enrollment_audit
     WHERE changed_at >= v_start;

    IF v_i = 1 AND v_u = v_expected_u AND v_d = 0 THEN
      ok('G17', 'audit rows I=' || v_i || ', U=' || v_u || ', D=' || v_d
                || ' (expected U = ' || v_g1_rows || ' + ' || v_g7_dropped || ' + 1 = '
                || v_expected_u || ')');
    ELSE
      bad('G17', 'audit rows I=' || v_i || ', U=' || v_u || ', D=' || v_d
                 || ' (expected I=1, U=' || v_expected_u || ', D=0)');
    END IF;
  END;

  ------------------------------------------------------------------
  -- Audit report for this run (Phase 4)
  ------------------------------------------------------------------
  report_pkg.audit_report(v_start);
END;
/

-- Throw away every change made by the tests
ROLLBACK;

PROMPT === G18 : the database is back to its original state ===
SELECT 'ENROLLMENTS' AS what, COUNT(*) AS n FROM enrollments
UNION ALL SELECT 'STUDENTS', COUNT(*) FROM students
UNION ALL SELECT 'COURSES.max_students (115)', max_students FROM courses WHERE course_id = 115
UNION ALL SELECT 'ENROLLMENT_AUDIT', COUNT(*) FROM enrollment_audit;

BEGIN
  DECLARE
    v_enr   NUMBER;
    v_stu   NUMBER;
    v_max   NUMBER;
    v_audit NUMBER;
    v_g2    NUMBER;
    v_g7    NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_enr   FROM enrollments;
    SELECT COUNT(*) INTO v_stu   FROM students;
    SELECT max_students INTO v_max FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_audit FROM enrollment_audit;
    SELECT COUNT(*) INTO v_g2 FROM students WHERE email = 'jane.doe@email.com';
    SELECT COUNT(*) INTO v_g7 FROM students WHERE student_id = 1049 AND status = 'Suspended';

    IF v_enr = :b_enr_before AND v_stu = :b_stu_before AND v_max = :b_max115_before
       AND v_audit = :b_audit_before AND v_g2 = 0 AND v_g7 = 0 THEN
      DBMS_OUTPUT.PUT_LINE('G18 | PASS | enrollments ' || v_enr || ', students ' || v_stu
        || ', capacity of course 115 ' || v_max || ', audit rows ' || v_audit
        || ' - identical to the start');
    ELSE
      DBMS_OUTPUT.PUT_LINE('G18 | FAIL | enrollments ' || v_enr || '/' || :b_enr_before
        || ', students ' || v_stu || '/' || :b_stu_before
        || ', capacity ' || v_max || '/' || :b_max115_before
        || ', audit ' || v_audit || '/' || :b_audit_before);
    END IF;
  END;
END;
/
