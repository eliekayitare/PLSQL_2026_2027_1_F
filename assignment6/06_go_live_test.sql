-- ===========================================
-- Assignment 6 - Phase 5: Go-Live test (plain SQL, one transaction)
-- Author : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- All tests use plain SQL (not registrar_pkg) and run in ONE transaction
DECLARE
  v_start    TIMESTAMP := SYSTIMESTAMP;
  v_enr0     NUMBER;
  v_stu0     NUMBER;
  v_max115_0 NUMBER;
  v_aud0     NUMBER;

  v_g1_rows  NUMBER;
  v_g5       NUMBER;
  v_casc     NUMBER := 0;
  v_id       NUMBER;
  v_sid      NUMBER;
  v_n        NUMBER;
  v_n2       NUMBER;
  v_fn  students.first_name%TYPE;
  v_ln  students.last_name%TYPE;
  v_em  students.email%TYPE;
  v_st  students.status%TYPE;
  v_ed  enrollments.enrollment_date%TYPE;
  v_sc  enrollments.score%TYPE;
  v_gr  enrollments.grade%TYPE;

  PROCEDURE pr(p_test VARCHAR2, p_ok BOOLEAN, p_info VARCHAR2 DEFAULT NULL) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_test || ' ' || CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END ||
                         CASE WHEN p_info IS NOT NULL THEN ' - ' || p_info END);
  END pr;

  FUNCTION next_enr_id RETURN NUMBER IS
    n NUMBER;
  BEGIN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO n FROM enrollments;
    RETURN n;
  END;

  FUNCTION next_stu_id RETURN NUMBER IS
    n NUMBER;
  BEGIN
    SELECT NVL(MAX(student_id), 0) + 1 INTO n FROM students;
    RETURN n;
  END;
BEGIN

  SELECT COUNT(*) INTO v_enr0 FROM enrollments;
  SELECT COUNT(*) INTO v_stu0 FROM students;
  SELECT max_students INTO v_max115_0 FROM courses WHERE course_id = 115;
  SELECT COUNT(*) INTO v_aud0 FROM enrollment_audit;
  DBMS_OUTPUT.PUT_LINE('Start: enrollments=' || v_enr0 || ' students=' || v_stu0 ||
                       ' course115 max=' || v_max115_0 || ' audit rows=' || v_aud0);

  -- G1: re-save every score; the grades must now all match (R5)
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_g1_rows := SQL%ROWCOUNT;
    SELECT COUNT(*) INTO v_n
    FROM   enrollments e
    WHERE  e.score IS NOT NULL
    AND    NVL(e.grade,'?') <> CASE WHEN e.score >= 90 THEN 'A'
                                    WHEN e.score >= 80 THEN 'B'
                                    WHEN e.score >= 70 THEN 'C'
                                    WHEN e.score >= 60 THEN 'D'
                                    ELSE 'F' END;
    pr('G1', v_n = 0, v_g1_rows || ' rows updated, grade mismatches now = ' || v_n);
  EXCEPTION WHEN OTHERS THEN
    pr('G1', FALSE, SQLERRM);
  END;

  -- G2: names and e-mail are cleaned, status defaults to Active (R1)
  BEGIN
    v_sid := next_stu_id;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_sid, ' jane ', ' DOE', 'Jane.Doe@Email.com');
    SELECT first_name, last_name, email, status
    INTO   v_fn, v_ln, v_em, v_st
    FROM   students WHERE student_id = v_sid;
    pr('G2', v_fn = 'Jane' AND v_ln = 'Doe' AND v_em = 'jane.doe@email.com' AND v_st = 'Active',
       'stored as ' || v_fn || ' / ' || v_ln || ' / ' || v_em || ' / ' || v_st);
  EXCEPTION WHEN OTHERS THEN
    pr('G2', FALSE, SQLERRM);
  END;

  -- G3: invalid e-mail -> -20101
  BEGIN
    v_id := next_stu_id;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_id, 'Bad', 'Email', 'jane.doe-at-email');
    pr('G3', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN pr('G3', TRUE, SQLERRM);
    ELSE pr('G3', FALSE, SQLERRM); END IF;
  END;

  -- G4: invalid status -> -20101
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    pr('G4', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN pr('G4', TRUE, SQLERRM);
    ELSE pr('G4', FALSE, SQLERRM); END IF;
  END;

  -- G5: date and status default (R2)
  BEGIN
    v_g5 := next_enr_id;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_g5, 1010, 103);
    SELECT enrollment_date, status INTO v_ed, v_st
    FROM   enrollments WHERE enrollment_id = v_g5;
    pr('G5', TRUNC(v_ed) = TRUNC(SYSDATE) AND v_st = 'Active',
       'enrollment ' || v_g5 || ' date=' || TO_CHAR(v_ed, 'YYYY-MM-DD') || ' status=' || v_st);
  EXCEPTION WHEN OTHERS THEN
    pr('G5', FALSE, SQLERRM);
  END;

  -- G6: GPA too low for a 500-level course -> -20109 (R11)
  BEGIN
    v_id := next_enr_id;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1016, 110);
    pr('G6', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN pr('G6', TRUE, SQLERRM);
    ELSE pr('G6', FALSE, SQLERRM); END IF;
  END;

  -- G7: Active -> Suspended drops the Active enrollments (R8)
  BEGIN
    SELECT COUNT(*) INTO v_n FROM enrollments
    WHERE student_id = 1049 AND status = 'Active';
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_n2 FROM enrollments
    WHERE student_id = 1049 AND status = 'Active';
    v_casc := v_n - v_n2;
    pr('G7', v_n2 = 0 AND v_casc > 0, v_casc || ' enrollment(s) set to Dropped');
  EXCEPTION WHEN OTHERS THEN
    pr('G7', FALSE, SQLERRM);
  END;

  -- G8: student no longer Active -> -20102 (R3)
  BEGIN
    v_id := next_enr_id;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1049, 105);
    pr('G8', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN pr('G8', TRUE, SQLERRM);
    ELSE pr('G8', FALSE, SQLERRM); END IF;
  END;

  -- G9: allowed, course 115 has 3 Active enrollments
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    pr('G9', SQL%ROWCOUNT = 1, 'course 115 max_students set to 3');
  EXCEPTION WHEN OTHERS THEN
    pr('G9', FALSE, SQLERRM);
  END;

  -- G10: course full -> -20103, the INSERT is undone (R4)
  BEGIN
    v_id := next_enr_id;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1020, 115);
    pr('G10', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    DECLARE
      v_code NUMBER := SQLCODE;
      v_msg  VARCHAR2(500) := SQLERRM;
    BEGIN
      SELECT COUNT(*) INTO v_n FROM enrollments WHERE enrollment_id = v_id;
      IF v_code = trg_support_pkg.c_err_course_full AND v_n = 0 THEN
        pr('G10', TRUE, v_msg || ' | insert undone');
      ELSE
        pr('G10', FALSE, v_msg || ' | rows found=' || v_n);
      END IF;
    END;
  END;

  -- G11: capacity below the Active enrollments -> -20107 (R9)
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    pr('G11', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN pr('G11', TRUE, SQLERRM);
    ELSE pr('G11', FALSE, SQLERRM); END IF;
  END;

  -- G12: score rounded to 87.5, grade B (R5)
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5;
    SELECT score, grade INTO v_sc, v_gr FROM enrollments WHERE enrollment_id = v_g5;
    pr('G12', v_sc = 87.5 AND v_gr = 'B', 'stored as ' || v_sc || ', grade ' || v_gr);
  EXCEPTION WHEN OTHERS THEN
    pr('G12', FALSE, SQLERRM);
  END;

  -- G13: score outside 0-100 -> -20104
  BEGIN
    SELECT enrollment_id INTO v_id FROM enrollments WHERE enrollment_id = 5;
    UPDATE enrollments SET score = 105 WHERE enrollment_id = v_id;
    pr('G13', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN pr('G13', TRUE, SQLERRM);
    ELSE pr('G13', FALSE, SQLERRM); END IF;
  END;

  -- G14: grade changed on its own -> -20105 (R6)
  BEGIN
    SELECT enrollment_id INTO v_id FROM enrollments WHERE enrollment_id = 5;
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = v_id;
    pr('G14', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_grade_change THEN pr('G14', TRUE, SQLERRM);
    ELSE pr('G14', FALSE, SQLERRM); END IF;
  END;

  -- G15: course with enrollments cannot be deleted -> -20106
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    pr('G15', FALSE, 'no error raised');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN pr('G15', TRUE, SQLERRM);
    ELSE pr('G15', FALSE, SQLERRM); END IF;
  END;

  -- G16: maintenance mode on -> DELETE rejected with -20108, then switched off (R10)
  BEGIN
    SELECT enrollment_id INTO v_id FROM enrollments WHERE enrollment_id = 75;
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
      DELETE FROM enrollments WHERE enrollment_id = v_id;
      pr('G16', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN pr('G16', TRUE, SQLERRM);
      ELSE pr('G16', FALSE, SQLERRM); END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
  EXCEPTION WHEN OTHERS THEN
    trg_support_pkg.set_maintenance_mode(FALSE);
    pr('G16', FALSE, SQLERRM);
  END;

  -- G17: audit rows of this run by action
  DECLARE
    v_i NUMBER := 0;
    v_u NUMBER := 0;
    v_d NUMBER := 0;
  BEGIN
    FOR r IN (SELECT action, COUNT(*) AS n
              FROM   enrollment_audit
              WHERE  changed_at >= v_start
              GROUP  BY action) LOOP
      IF r.action = 'I' THEN v_i := r.n;
      ELSIF r.action = 'U' THEN v_u := r.n;
      ELSIF r.action = 'D' THEN v_d := r.n;
      END IF;
    END LOOP;

    pr('G17', v_i = 1 AND v_u = v_g1_rows + v_casc + 1 AND v_d = 0,
       'I=' || v_i || ' U=' || v_u || ' D=' || v_d ||
       ' (expected U = ' || (v_g1_rows + v_casc + 1) || ')');
  END;

  -- Audit report before the ROLLBACK
  DBMS_OUTPUT.PUT_LINE('--- report_pkg.audit_report ---');
  report_pkg.audit_report(v_start);

  -- G18: ROLLBACK, then prove the data is back to its original state
  ROLLBACK;
  DECLARE
    v_e NUMBER; v_s NUMBER; v_m NUMBER; v_a NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_e FROM enrollments;
    SELECT COUNT(*) INTO v_s FROM students;
    SELECT max_students INTO v_m FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_a FROM enrollment_audit;
    pr('G18', v_e = v_enr0 AND v_s = v_stu0 AND v_m = v_max115_0 AND v_a = v_aud0,
       'enrollments=' || v_e || ' students=' || v_s ||
       ' course115 max=' || v_m || ' audit rows=' || v_a);
  END;
END;
/
