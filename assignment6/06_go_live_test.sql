-- ============================================================
-- Assignment 6 | Phase 5 : Go-Live test (plain SQL, one transaction)
-- Author   : Uwera Justine| ID: 28866
-- Nothing is committed: everything is rolled back at the end (G18).
-- If your ENROLLMENT_ID / STUDENT_ID columns are generated automatically,
-- remove the id from the INSERT statements of G2, G3, G5.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v_start      TIMESTAMP := SYSTIMESTAMP;

  -- snapshot of the original state (G18)
  v_enr0       NUMBER;
  v_stu0       NUMBER;
  v_max115_0   courses.max_students%TYPE;
  v_mis0       NUMBER;

  v_n          NUMBER;
  v_m          NUMBER;
  v_new_stu    NUMBER;
  v_new_enr    NUMBER;
  v_g5_id      NUMBER;
  v_g1_rows    NUMBER := 0;
  v_g7_before  NUMBER := 0;
  v_code       NUMBER;
  v_msg        VARCHAR2(4000);
  v_first      students.first_name%TYPE;
  v_last       students.last_name%TYPE;
  v_email      students.email%TYPE;
  v_status     students.status%TYPE;
  v_date       DATE;
  v_score      enrollments.score%TYPE;
  v_grade      enrollments.grade%TYPE;
  v_i NUMBER; v_u NUMBER; v_d NUMBER;

  PROCEDURE report(p_id VARCHAR2, p_ok BOOLEAN, p_msg VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_id, 4) || CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END
                         || ' | ' || SUBSTR(p_msg, 1, 300));
  END report;

  FUNCTION mismatches RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v
    FROM   enrollments e
    WHERE  e.score IS NOT NULL
    AND    NVL(e.grade, '?') <> CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                                     WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D' ELSE 'F' END;
    RETURN v;
  END mismatches;
BEGIN
  -- snapshot
  SELECT COUNT(*) INTO v_enr0 FROM enrollments;
  SELECT COUNT(*) INTO v_stu0 FROM students;
  SELECT max_students INTO v_max115_0 FROM courses WHERE course_id = 115;
  v_mis0 := mismatches;
  DBMS_OUTPUT.PUT_LINE('Start: enrollments=' || v_enr0 || ', students=' || v_stu0
                       || ', course 115 seats=' || v_max115_0 || ', grade mismatches=' || v_mis0);

  -- G1 ------------------------------------------------------
  BEGIN
    SELECT COUNT(*) INTO v_n FROM enrollments WHERE score IS NOT NULL;
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_g1_rows := SQL%ROWCOUNT;
    v_m := mismatches;
    report('G1', v_g1_rows = v_n AND v_m = 0,
           v_g1_rows || ' rows updated; grade mismatches now ' || v_m);
  EXCEPTION WHEN OTHERS THEN
    report('G1', FALSE, SQLERRM);
  END;

  -- G2 ------------------------------------------------------
  BEGIN
    SELECT MAX(student_id) + 1 INTO v_new_stu FROM students;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_new_stu, ' jane ', ' DOE', 'Jane.Doe@Email.com');
    SELECT first_name, last_name, email, status
    INTO   v_first, v_last, v_email, v_status
    FROM   students WHERE student_id = v_new_stu;
    report('G2', v_first = 'Jane' AND v_last = 'Doe' AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
           v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
  EXCEPTION WHEN OTHERS THEN
    report('G2', FALSE, SQLERRM);
  END;

  -- G3 ------------------------------------------------------
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_new_stu + 1, 'Bad', 'Email', 'jane.doe-at-email');
    report('G3', FALSE, 'expected -20101 but the insert succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G3', SQLCODE = trg_support_pkg.c_err_invalid_student, SQLERRM);
  END;

  -- G4 ------------------------------------------------------
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    report('G4', FALSE, 'expected -20101 but the update succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G4', SQLCODE = trg_support_pkg.c_err_invalid_student, SQLERRM);
  END;

  -- G5 ------------------------------------------------------
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_new_enr FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_new_enr, 1010, 103);
    v_g5_id := v_new_enr;
    SELECT enrollment_date, status INTO v_date, v_status
    FROM   enrollments WHERE enrollment_id = v_g5_id;
    report('G5', v_date = TRUNC(SYSDATE) AND v_status = 'Active',
           'enrollment ' || v_g5_id || ' date ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ' status ' || v_status);
  EXCEPTION WHEN OTHERS THEN
    report('G5', FALSE, SQLERRM);
  END;

  -- G6 ------------------------------------------------------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT MAX(enrollment_id) + 1 FROM enrollments), 1016, 110);
    report('G6', FALSE, 'expected -20109 but the insert succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G6', SQLCODE = trg_support_pkg.c_err_gpa_too_low, SQLERRM);
  END;

  -- G7 ------------------------------------------------------
  BEGIN
    SELECT COUNT(*) INTO v_g7_before FROM enrollments WHERE student_id = 1049 AND status = 'Active';
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_n FROM enrollments WHERE student_id = 1049 AND status = 'Active';
    SELECT COUNT(*) INTO v_m FROM enrollments WHERE student_id = 1049 AND status = 'Dropped';
    report('G7', v_n = 0 AND v_g7_before = 1,
           v_g7_before || ' Active enrollment(s) before, ' || v_n || ' Active after, ' || v_m || ' Dropped in total');
  EXCEPTION WHEN OTHERS THEN
    report('G7', FALSE, SQLERRM);
  END;

  -- G8 ------------------------------------------------------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT MAX(enrollment_id) + 1 FROM enrollments), 1049, 105);
    report('G8', FALSE, 'expected -20102 but the insert succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G8', SQLCODE = trg_support_pkg.c_err_student_not_active, SQLERRM);
  END;

  -- G9 ------------------------------------------------------
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    v_m := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_n FROM enrollments WHERE course_id = 115 AND status = 'Active';
    report('G9', v_m = 1, 'allowed; course 115 has ' || v_n || ' Active enrollments, max_students = 3');
  EXCEPTION WHEN OTHERS THEN
    report('G9', FALSE, SQLERRM);
  END;

  -- G10 -----------------------------------------------------
  BEGIN
    SELECT COUNT(*) INTO v_n FROM enrollments WHERE course_id = 115;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT MAX(enrollment_id) + 1 FROM enrollments), 1020, 115);
    report('G10', FALSE, 'expected -20103 but the insert succeeded');
  EXCEPTION WHEN OTHERS THEN
    v_code := SQLCODE;  v_msg := SQLERRM;
    SELECT COUNT(*) INTO v_m FROM enrollments WHERE course_id = 115;
    report('G10', v_code = trg_support_pkg.c_err_course_full AND v_m = v_n,
           v_msg || ' | rows in course 115 before/after: ' || v_n || '/' || v_m);
  END;

  -- G11 -----------------------------------------------------
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    report('G11', FALSE, 'expected -20107 but the update succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G11', SQLCODE = trg_support_pkg.c_err_capacity_too_low, SQLERRM);
  END;

  -- G12 -----------------------------------------------------
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;
    SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5_id;
    report('G12', v_score = 87.5 AND v_grade = 'B', 'stored ' || v_score || ' / grade ' || v_grade);
  EXCEPTION WHEN OTHERS THEN
    report('G12', FALSE, SQLERRM);
  END;

  -- G13 -----------------------------------------------------
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    report('G13', FALSE, 'expected -20104 but the update succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G13', SQLCODE = trg_support_pkg.c_err_invalid_score, SQLERRM);
  END;

  -- G14 -----------------------------------------------------
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    report('G14', FALSE, 'expected -20105 but the update succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G14', SQLCODE = trg_support_pkg.c_err_grade_change, SQLERRM);
  END;

  -- G15 -----------------------------------------------------
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    report('G15', FALSE, 'expected -20106 but the delete succeeded');
  EXCEPTION WHEN OTHERS THEN
    report('G15', SQLCODE = trg_support_pkg.c_err_course_in_use, SQLERRM);
  END;

  -- G16 -----------------------------------------------------
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    DELETE FROM enrollments WHERE enrollment_id = 75;
    trg_support_pkg.set_maintenance_mode(FALSE);
    report('G16', FALSE, 'expected -20108 but the delete succeeded');
  EXCEPTION WHEN OTHERS THEN
    v_code := SQLCODE;  v_msg := SQLERRM;
    trg_support_pkg.set_maintenance_mode(FALSE);      -- always switch it off again
    report('G16', v_code = trg_support_pkg.c_err_maintenance_mode, v_msg);
  END;

  -- G17 -----------------------------------------------------
  BEGIN
    SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 END), 0),
           NVL(SUM(CASE WHEN action = 'U' THEN 1 END), 0),
           NVL(SUM(CASE WHEN action = 'D' THEN 1 END), 0)
    INTO   v_i, v_u, v_d
    FROM   enrollment_audit
    WHERE  changed_at >= v_start;
    -- expected U = G1 rows + G7 cascade rows + G12 (1)
    report('G17', v_i = 1 AND v_d = 0 AND v_u = v_g1_rows + v_g7_before + 1,
           'I=' || v_i || ' U=' || v_u || ' D=' || v_d);
  EXCEPTION WHEN OTHERS THEN
    report('G17', FALSE, SQLERRM);
  END;

  -- audit report before the end of the transaction
  DBMS_OUTPUT.PUT_LINE('--- report_pkg.audit_report ---');
  report_pkg.audit_report(v_start);

  -- G18 -----------------------------------------------------
  ROLLBACK;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM enrollments;
    SELECT COUNT(*) INTO v_m FROM students;
    SELECT COUNT(*) INTO v_i FROM enrollment_audit WHERE changed_at >= v_start;
    SELECT max_students INTO v_d FROM courses WHERE course_id = 115;
    report('G18',
           v_n = v_enr0 AND v_m = v_stu0 AND v_i = 0 AND v_d = v_max115_0
             AND mismatches = v_mis0 AND NOT trg_support_pkg.is_maintenance_mode,
           'enrollments=' || v_n || ', students=' || v_m || ', audit rows=' || v_i
           || ', course 115 seats=' || v_d || ', grade mismatches=' || mismatches);
  END;
END;
/
