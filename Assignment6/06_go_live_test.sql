-- ===========================================
-- SCRIPT  : 06_go_live_test.sql
-- Purpose : Go-Live test - plain SQL attacks on STUDENTS,
--           COURSES and ENROLLMENTS (R1-R11)
-- Note    : one transaction, ends with ROLLBACK.
--           No registrar_pkg calls; no DDL.
-- Author  : Melissa Fred | ID: 20251SEN184
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
VARIABLE v_audit_start NUMBER

DECLARE
  v_start_ts      TIMESTAMP := SYSTIMESTAMP;
  v_enr_before    NUMBER;
  v_stu_before    NUMBER;
  v_seats_before  NUMBER;
  v_last_enr      NUMBER;          -- highest original enrollment id
  v_id            NUMBER;
  v_n             NUMBER;
  v_n2            NUMBER;
  v_new_student   students.student_id%TYPE;
  v_g5_enr        enrollments.enrollment_id%TYPE;
  v_first   students.first_name%TYPE;
  v_last    students.last_name%TYPE;
  v_email   students.email%TYPE;
  v_status  students.status%TYPE;
  v_score   enrollments.score%TYPE;
  v_grade   enrollments.grade%TYPE;
  v_date    DATE;
  v_i NUMBER; v_u NUMBER; v_d NUMBER;

  -- ---------- helpers ----------
  PROCEDURE report (p_test VARCHAR2, p_ok BOOLEAN, p_detail VARCHAR2 DEFAULT NULL) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_test || ' ' || CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END
                         || CASE WHEN p_detail IS NOT NULL THEN ' - ' || p_detail END);
  END report;

  -- called from a WHEN OTHERS handler: compares SQLCODE with the constant
  PROCEDURE expect_error (p_test VARCHAR2, p_expected PLS_INTEGER,
                          p_code PLS_INTEGER, p_msg VARCHAR2) IS
  BEGIN
    IF p_code = p_expected THEN
      DBMS_OUTPUT.PUT_LINE(p_test || ' PASS - ' || p_code);
    ELSE
      DBMS_OUTPUT.PUT_LINE(p_test || ' FAIL - ' || p_msg);
    END IF;
  END expect_error;

  FUNCTION mismatches RETURN NUMBER IS      -- independent check, literals on purpose
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v
    FROM   enrollments
    WHERE  score IS NOT NULL
    AND    NVL(grade, '?') <> CASE WHEN score >= 90 THEN 'A'
                                   WHEN score >= 80 THEN 'B'
                                   WHEN score >= 70 THEN 'C'
                                   WHEN score >= 60 THEN 'D'
                                   ELSE 'F' END;
    RETURN v;
  END mismatches;

BEGIN
  -- ---------- starting state (for G17 and G18) ----------
  SELECT NVL(MAX(audit_id), 0) INTO :v_audit_start FROM enrollment_audit;
  SELECT COUNT(*), MAX(enrollment_id) INTO v_enr_before, v_last_enr FROM enrollments;
  SELECT COUNT(*) INTO v_stu_before FROM students;
  v_seats_before := reg_util_pkg.seats_left(115);
  DBMS_OUTPUT.PUT_LINE('START: enrollments=' || v_enr_before || ', students=' || v_stu_before
      || ', seats_left(115)=' || v_seats_before
      || ', grade mismatches=' || mismatches);

  -- G1 ---------------------------------------------------
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_n := SQL%ROWCOUNT;
    report('G1', v_n = 71 AND mismatches = 0,
           v_n || ' rows updated, mismatches now ' || mismatches);
  EXCEPTION WHEN OTHERS THEN report('G1', FALSE, SQLERRM);
  END;

  -- G2 ---------------------------------------------------
  BEGIN
    SELECT NVL(MAX(student_id), 0) + 1 INTO v_id FROM students;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_id, ' jane ', ' DOE', 'Jane.Doe@Email.com')
    RETURNING student_id INTO v_new_student;

    SELECT first_name, last_name, email, status
    INTO   v_first, v_last, v_email, v_status
    FROM   students WHERE student_id = v_new_student;
    report('G2', v_first = 'Jane' AND v_last = 'Doe'
                 AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
           v_first || '/' || v_last || '/' || v_email || '/' || v_status);
  EXCEPTION WHEN OTHERS THEN report('G2', FALSE, SQLERRM);
  END;

  -- G3 ---------------------------------------------------
  BEGIN
    SELECT NVL(MAX(student_id), 0) + 1 INTO v_id FROM students;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_id, 'Bad', 'Email', 'jane.doe-at-email');
    report('G3', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G3', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
  END;

  -- G4 ---------------------------------------------------
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    report('G4', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G4', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
  END;

  -- G5 ---------------------------------------------------
  BEGIN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1010, 103)
    RETURNING enrollment_id INTO v_g5_enr;

    SELECT enrollment_date, status INTO v_date, v_status
    FROM   enrollments WHERE enrollment_id = v_g5_enr;
    report('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
           'enrollment ' || v_g5_enr || ', ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ', ' || v_status);
  EXCEPTION WHEN OTHERS THEN report('G5', FALSE, SQLERRM);
  END;

  -- G6 ---------------------------------------------------
  BEGIN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1016, 110);
    report('G6', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G6', trg_support_pkg.c_err_gpa_too_low, SQLCODE, SQLERRM);
  END;

  -- G7 ---------------------------------------------------
  BEGIN
    SELECT COUNT(*) INTO v_n FROM enrollments
    WHERE  student_id = 1049 AND status = 'Active';
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_n2 FROM enrollments
    WHERE  student_id = 1049 AND status = 'Active';
    report('G7', v_n - v_n2 = 1,
           (v_n - v_n2) || ' enrollment(s) set to Dropped');
  EXCEPTION WHEN OTHERS THEN report('G7', FALSE, SQLERRM);
  END;

  -- G8 ---------------------------------------------------
  BEGIN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1049, 105);
    report('G8', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G8', trg_support_pkg.c_err_student_not_active, SQLCODE, SQLERRM);
  END;

  -- G9 ---------------------------------------------------
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    report('G9', SQL%ROWCOUNT = 1, 'allowed, seats_left(115)=' || reg_util_pkg.seats_left(115));
  EXCEPTION WHEN OTHERS THEN report('G9', FALSE, SQLERRM);
  END;

  -- G10 --------------------------------------------------
  BEGIN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_id FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1020, 115);
    report('G10', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G10', trg_support_pkg.c_err_course_full, SQLCODE, SQLERRM);
    SELECT COUNT(*) INTO v_n FROM enrollments WHERE student_id = 1020 AND course_id = 115;
    report('G10 (insert undone)', v_n = 0, 'rows for 1020/115 = ' || v_n);
  END;

  -- G11 --------------------------------------------------
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    report('G11', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G11', trg_support_pkg.c_err_capacity_too_low, SQLCODE, SQLERRM);
  END;

  -- G12 --------------------------------------------------
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_enr;
    SELECT score, grade INTO v_score, v_grade
    FROM   enrollments WHERE enrollment_id = v_g5_enr;
    report('G12', v_score = 87.5 AND v_grade = 'B', v_score || ' / ' || v_grade);
  EXCEPTION WHEN OTHERS THEN report('G12', FALSE, SQLERRM);
  END;

  -- G13 --------------------------------------------------
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    report('G13', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G13', trg_support_pkg.c_err_invalid_score, SQLCODE, SQLERRM);
  END;

  -- G14 --------------------------------------------------
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    report('G14', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G14', trg_support_pkg.c_err_grade_change, SQLCODE, SQLERRM);
  END;

  -- G15 --------------------------------------------------
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    report('G15', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G15', trg_support_pkg.c_err_course_in_use, SQLCODE, SQLERRM);
  END;

  -- G16 --------------------------------------------------
  trg_support_pkg.set_maintenance_mode(TRUE);
  BEGIN
    DELETE FROM enrollments WHERE enrollment_id = v_last_enr;   -- highest original id (75)
    report('G16', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    expect_error('G16', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);

  -- G17 --------------------------------------------------
  SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
         COUNT(CASE WHEN action = 'U' THEN 1 END),
         COUNT(CASE WHEN action = 'D' THEN 1 END)
  INTO   v_i, v_u, v_d
  FROM   enrollment_audit
  WHERE  audit_id > :v_audit_start;
  report('G17', v_i = 1 AND v_u = 73 AND v_d = 0,
         'I=' || v_i || ', U=' || v_u || ', D=' || v_d);

  -- audit report before the end (Phase 4)
  report_pkg.audit_report(v_start_ts);
END;
/

-- ---------------------------------------------------
-- G18: undo everything, then prove it with SQL
-- ---------------------------------------------------
ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments)                      AS enrollments,
       (SELECT COUNT(*) FROM students)                         AS students,
       reg_util_pkg.seats_left(115)                            AS seats_left_115,
       (SELECT COUNT(*) FROM enrollment_audit
        WHERE  audit_id > :v_audit_start)                      AS audit_rows_from_run,
       (SELECT status FROM students WHERE student_id = 1049)   AS status_1049,
       (SELECT COUNT(*) FROM students
        WHERE  email = 'jane.doe@email.com')                   AS jane_rows
FROM   dual;

-- maintenance mode must be off again
BEGIN
  DBMS_OUTPUT.PUT_LINE('Maintenance mode is '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON (problem!)' ELSE 'OFF' END);
END;
/