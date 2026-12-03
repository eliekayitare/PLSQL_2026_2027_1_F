-- ===========================================
-- FILE    : 06_go_live_test.sql   (Phase 5.1)
-- Purpose : attack the tables with plain SQL (no registrar_pkg) and
--           prove every rule holds; one transaction, ROLLBACK at the end
-- Run as  : lecturer, F5 (Run Script), Dbms Output on
-- Author  : Rwigamba Irakoze Corban 20251sen254
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET AUTOCOMMIT OFF
SET LINESIZE 200

-- last audit row before the test (G17 and G18 only count newer rows)
VARIABLE v_last_audit NUMBER
BEGIN
  SELECT NVL(MAX(audit_id), 0) INTO :v_last_audit FROM enrollment_audit;
END;
/

DECLARE
  v_start  TIMESTAMP := SYSTIMESTAMP;
  v_rows   NUMBER;
  v_count  NUMBER;
  v_eid    enrollments.enrollment_id%TYPE;
  v_sid    students.student_id%TYPE;
  v_first  students.first_name%TYPE;
  v_last   students.last_name%TYPE;
  v_email  students.email%TYPE;
  v_status students.status%TYPE;
  v_date   DATE;
  v_score  enrollments.score%TYPE;
  v_grade  enrollments.grade%TYPE;
  v_i NUMBER; v_u NUMBER; v_d NUMBER;

  -- prints PASS or FAIL for one test
  PROCEDURE show_result(p_test VARCHAR2, p_ok BOOLEAN, p_detail VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5)
                         || CASE WHEN p_ok THEN 'PASS  ' ELSE 'FAIL  ' END || p_detail);
  END show_result;
BEGIN
  -- ---------- G1: re-save every score; triggers fix every grade ----------
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_rows := SQL%ROWCOUNT;

    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  score IS NOT NULL
    AND    NVL(grade, '-') <> CASE WHEN score >= 90 THEN 'A'
                                   WHEN score >= 80 THEN 'B'
                                   WHEN score >= 70 THEN 'C'
                                   WHEN score >= 60 THEN 'D'
                                   ELSE 'F' END;
    show_result('G1', v_rows = 71 AND v_count = 0,
           v_rows || ' rows updated, grade mismatches now ' || v_count);
  EXCEPTION
    WHEN OTHERS THEN show_result('G1', FALSE, SQLERRM);
  END;

  -- ---------- G2: messy new student is cleaned ----------
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, ' jane ', ' DOE', 'Jane.Doe@Email.com')
    RETURNING student_id INTO v_sid;

    SELECT first_name, last_name, email, status
    INTO   v_first, v_last, v_email, v_status
    FROM   students WHERE student_id = v_sid;

    show_result('G2', v_first = 'Jane' AND v_last = 'Doe'
                 AND v_email = 'jane.doe@email.com' AND v_status = 'Active',
           'Stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
  EXCEPTION
    WHEN OTHERS THEN show_result('G2', FALSE, SQLERRM);
  END;

  -- ---------- G3: invalid e-mail ----------
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (student_seq.NEXTVAL, 'John', 'Roe', 'jane.doe-at-email');
    show_result('G3', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G3', SQLCODE = trg_support_pkg.c_err_invalid_student, SQLERRM);
  END;

  -- ---------- G4: invalid status ----------
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    show_result('G4', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G4', SQLCODE = trg_support_pkg.c_err_invalid_student, SQLERRM);
  END;

  -- ---------- G5: enrollment without date or status ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1010, 103);

    SELECT enrollment_id, enrollment_date, status
    INTO   v_eid, v_date, v_status
    FROM   enrollments
    WHERE  student_id = 1010 AND course_id = 103;

    show_result('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
           'Enrollment ' || v_eid || ' inserted on ' || TO_CHAR(v_date, 'YYYY-MM-DD')
           || ', status ' || v_status);
  EXCEPTION
    WHEN OTHERS THEN show_result('G5', FALSE, SQLERRM);
  END;

  -- ---------- G6: GPA too low for CS501 ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1016, 110);
    show_result('G6', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G6', SQLCODE = trg_support_pkg.c_err_gpa_too_low, SQLERRM);
  END;

  -- ---------- G7: suspension drops the student's enrollments ----------
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

    SELECT COUNT(*) INTO v_count
    FROM   enrollments WHERE student_id = 1049 AND status = 'Dropped';

    show_result('G7', v_count = 1, v_count || ' enrollment set to Dropped');
  EXCEPTION
    WHEN OTHERS THEN show_result('G7', FALSE, SQLERRM);
  END;

  -- ---------- G8: student not active ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1049, 105);
    show_result('G8', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G8', SQLCODE = trg_support_pkg.c_err_student_not_active, SQLERRM);
  END;

  -- ---------- G9: lower ENG101 to its current number of students ----------
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    v_rows := SQL%ROWCOUNT;

    SELECT COUNT(*) INTO v_count
    FROM   enrollments WHERE course_id = 115 AND status = 'Active';

    show_result('G9', v_rows = 1, 'Allowed (' || v_count || ' Active enrollments, 3 seats)');
  EXCEPTION
    WHEN OTHERS THEN show_result('G9', FALSE, SQLERRM);
  END;

  -- ---------- G10: course full, the insert is undone ----------
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (enrollment_seq.NEXTVAL, 1020, 115);
    show_result('G10', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      SELECT COUNT(*) INTO v_count
      FROM   enrollments WHERE student_id = 1020 AND course_id = 115;
      show_result('G10', SQLCODE = trg_support_pkg.c_err_course_full AND v_count = 0,
             SQLERRM || ' (rows left: ' || v_count || ')');
  END;

  -- ---------- G11: capacity below the current students ----------
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    show_result('G11', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G11', SQLCODE = trg_support_pkg.c_err_capacity_too_low, SQLERRM);
  END;

  -- ---------- G12: score is rounded and graded ----------
  BEGIN
    SELECT enrollment_id INTO v_eid
    FROM   enrollments WHERE student_id = 1010 AND course_id = 103;

    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_eid;

    SELECT score, grade INTO v_score, v_grade
    FROM   enrollments WHERE enrollment_id = v_eid;

    show_result('G12', v_score = 87.5 AND v_grade = 'B',
           'Stored as ' || TO_CHAR(v_score, 'FM990.0') || ', grade ' || v_grade);
  EXCEPTION
    WHEN OTHERS THEN show_result('G12', FALSE, SQLERRM);
  END;

  -- ---------- G13: score out of range ----------
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    show_result('G13', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G13', SQLCODE = trg_support_pkg.c_err_invalid_score, SQLERRM);
  END;

  -- ---------- G14: grade changed on its own ----------
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    show_result('G14', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G14', SQLCODE = trg_support_pkg.c_err_grade_change, SQLERRM);
  END;

  -- ---------- G15: course still in use ----------
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    show_result('G15', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      show_result('G15', SQLCODE = trg_support_pkg.c_err_course_in_use, SQLERRM);
  END;

  -- ---------- G16: maintenance mode blocks the delete ----------
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    DELETE FROM enrollments WHERE enrollment_id = 75;
    trg_support_pkg.set_maintenance_mode(FALSE);
    show_result('G16', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      trg_support_pkg.set_maintenance_mode(FALSE);      -- always switch it off
      show_result('G16', SQLCODE = trg_support_pkg.c_err_maintenance_mode, SQLERRM);
  END;

  -- ---------- G17: audit rows written by this run ----------
  BEGIN
    SELECT NVL(SUM(CASE action WHEN 'I' THEN 1 ELSE 0 END), 0),
           NVL(SUM(CASE action WHEN 'U' THEN 1 ELSE 0 END), 0),
           NVL(SUM(CASE action WHEN 'D' THEN 1 ELSE 0 END), 0)
    INTO   v_i, v_u, v_d
    FROM   enrollment_audit
    WHERE  audit_id > :v_last_audit;

    show_result('G17', v_i = 1 AND v_u = 73 AND v_d = 0,
           'I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
  EXCEPTION
    WHEN OTHERS THEN show_result('G17', FALSE, SQLERRM);
  END;

  -- ---------- audit report of this run ----------
  DBMS_OUTPUT.PUT_LINE('');
  report_pkg.audit_report(v_start);
END;
/

-- ---------- end of the transaction ----------
ROLLBACK;

-- ---------- G18: everything is back ----------
SELECT (SELECT COUNT(*) FROM enrollments)                             AS enrollments,  -- 75
       (SELECT COUNT(*) FROM students)                                AS students,     -- 50
       (SELECT max_students FROM courses WHERE course_id = 115)       AS eng101_seats, -- 35
       (SELECT COUNT(*) FROM enrollment_audit WHERE audit_id > :v_last_audit)
                                                                      AS test_audit_rows, -- 0
       (SELECT status FROM students WHERE student_id = 1049)          AS status_1049   -- Active
FROM   dual;
