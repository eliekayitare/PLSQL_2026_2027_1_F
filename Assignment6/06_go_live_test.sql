-- =====================================================
-- 06_go_live_test.sql  |  Phase 5.1
-- Go-Live test: plain SQL attacks on the tables (no registrar_pkg)
-- All tests run in ONE transaction, then ROLLBACK.
-- Author: Sharangabo Marvin Joseph | ID: 29729
-- =====================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ---------- State BEFORE the test (compare with G18) ----------
SELECT (SELECT COUNT(*) FROM enrollments)                          AS enrollments,
       (SELECT COUNT(*) FROM students)                             AS students,
       (SELECT max_students FROM courses WHERE course_id = 115)    AS course_115_seats,
       (SELECT COUNT(*) FROM enrollment_audit)                     AS audit_rows
FROM   dual;

DECLARE
  v_start  TIMESTAMP := SYSTIMESTAMP;     -- start of this run
  v_rows   NUMBER;
  v_cnt    NUMBER;
  v_id     NUMBER;                        -- new IDs found with SQL
  v_g5_id  enrollments.enrollment_id%TYPE;
  v_first  students.first_name%TYPE;
  v_last   students.last_name%TYPE;
  v_email  students.email%TYPE;
  v_status students.status%TYPE;
  v_date   enrollments.enrollment_date%TYPE;
  v_score  enrollments.score%TYPE;
  v_grade  enrollments.grade%TYPE;
  v_i      NUMBER;
  v_u      NUMBER;
  v_d      NUMBER;

  -- small helpers to print the result
  PROCEDURE show_pass(p_test VARCHAR2, p_msg VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_test || ' PASS | ' || p_msg);
  END;

  PROCEDURE show_fail(p_test VARCHAR2, p_msg VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_test || ' FAIL | ' || p_msg);
  END;

BEGIN
  DBMS_OUTPUT.PUT_LINE('===== GO-LIVE TEST =====');

  -- G1: score = score fixes every grade
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_rows := SQL%ROWCOUNT;

    -- same grade-mismatch check as Phase 0
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments
    WHERE  score IS NOT NULL
    AND    ( grade IS NULL
             OR grade <> CASE
                           WHEN score >= 90 THEN 'A'
                           WHEN score >= 80 THEN 'B'
                           WHEN score >= 70 THEN 'C'
                           WHEN score >= 60 THEN 'D'
                           ELSE 'F'
                         END );

    IF v_cnt = 0 THEN
      show_pass('G1', v_rows || ' rows updated, mismatches now ' || v_cnt);
    ELSE
      show_fail('G1', v_rows || ' rows updated, mismatches still ' || v_cnt);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    show_fail('G1', SQLERRM);
  END;

  -- G2: new student is cleaned and gets status Active
  BEGIN
    SELECT MAX(student_id) + 1 INTO v_id FROM students;

    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');

    SELECT first_name, last_name, email, status
    INTO   v_first, v_last, v_email, v_status
    FROM   students
    WHERE  student_id = v_id;

    IF v_first = 'Jane' AND v_last = 'Doe'
       AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
      show_pass('G2', v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
    ELSE
      show_fail('G2', v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    show_fail('G2', SQLERRM);
  END;

  -- G3: bad e-mail -> -20101
  BEGIN
    SELECT MAX(student_id) + 1 INTO v_id FROM students;

    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_id, 'Jane', 'Doe', 'jane.doe-at-email');

    show_fail('G3', 'insert was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
      show_pass('G3', SQLERRM);
    ELSE
      show_fail('G3', SQLERRM);
    END IF;
  END;

  -- G4: bad status -> -20101
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    show_fail('G4', 'update was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
      show_pass('G4', SQLERRM);
    ELSE
      show_fail('G4', SQLERRM);
    END IF;
  END;

  -- G5: enrollment without date/status -> today + Active
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_g5_id FROM enrollments;

    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_g5_id, 1010, 103);

    SELECT enrollment_date, status INTO v_date, v_status
    FROM   enrollments
    WHERE  enrollment_id = v_g5_id;

    IF TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
      show_pass('G5', 'enrollment ' || v_g5_id || ' | ' ||
                      TO_CHAR(v_date, 'YYYY-MM-DD') || ' | ' || v_status);
    ELSE
      show_fail('G5', TO_CHAR(v_date, 'YYYY-MM-DD') || ' | ' || v_status);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    show_fail('G5', SQLERRM);
  END;

  -- G6: GPA too low for a 500-level course -> -20109
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;

    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1016, 110);

    show_fail('G6', 'insert was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
      show_pass('G6', SQLERRM);
    ELSE
      show_fail('G6', SQLERRM);
    END IF;
  END;

  -- G7: suspend student 1049 -> cascade drops 1 enrollment
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

    -- count the Active -> Dropped changes written by the audit trigger
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollment_audit
    WHERE  student_id = 1049
    AND    old_status = 'Active'
    AND    new_status = 'Dropped'
    AND    changed_at >= v_start;

    IF v_cnt = 1 THEN
      show_pass('G7', v_cnt || ' enrollment set to Dropped');
    ELSE
      show_fail('G7', v_cnt || ' enrollments set to Dropped');
    END IF;
  EXCEPTION WHEN OTHERS THEN
    show_fail('G7', SQLERRM);
  END;

  -- G8: student 1049 is no longer Active -> -20102
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;

    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1049, 105);

    show_fail('G8', 'insert was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
      show_pass('G8', SQLERRM);
    ELSE
      show_fail('G8', SQLERRM);
    END IF;
  END;

  -- G9: course 115 max_students = 3 -> allowed
  BEGIN
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments
    WHERE  course_id = 115 AND status = 'Active';

    UPDATE courses SET max_students = 3 WHERE course_id = 115;

    show_pass('G9', 'max_students = 3 allowed (' || v_cnt || ' Active enrollments)');
  EXCEPTION WHEN OTHERS THEN
    show_fail('G9', SQLERRM);
  END;

  -- G10: course 115 is now full -> -20103, insert undone
  BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;

    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1020, 115);

    show_fail('G10', 'insert was allowed');
  EXCEPTION WHEN OTHERS THEN
    -- prove the row is gone
    SELECT COUNT(*) INTO v_cnt FROM enrollments WHERE enrollment_id = v_id;

    IF SQLCODE = trg_support_pkg.c_err_course_full AND v_cnt = 0 THEN
      show_pass('G10', SQLERRM || ' | row undone');
    ELSE
      show_fail('G10', SQLERRM);
    END IF;
  END;

  -- G11: max_students = 2 is below 3 Active -> -20107
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    show_fail('G11', 'update was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
      show_pass('G11', SQLERRM);
    ELSE
      show_fail('G11', SQLERRM);
    END IF;
  END;

  -- G12: score 87.3 on the G5 enrollment -> 87.5, grade B
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;

    SELECT score, grade INTO v_score, v_grade
    FROM   enrollments
    WHERE  enrollment_id = v_g5_id;

    IF v_score = 87.5 AND v_grade = 'B' THEN
      show_pass('G12', 'stored as ' || v_score || ', grade ' || v_grade);
    ELSE
      show_fail('G12', 'stored as ' || v_score || ', grade ' || v_grade);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    show_fail('G12', SQLERRM);
  END;

  -- G13: score 105 -> -20104
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    show_fail('G13', 'update was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
      show_pass('G13', SQLERRM);
    ELSE
      show_fail('G13', SQLERRM);
    END IF;
  END;

  -- G14: grade alone -> -20105
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    show_fail('G14', 'update was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
      show_pass('G14', SQLERRM);
    ELSE
      show_fail('G14', SQLERRM);
    END IF;
  END;

  -- G15: delete a course in use -> -20106
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    show_fail('G15', 'delete was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
      show_pass('G15', SQLERRM);
    ELSE
      show_fail('G15', SQLERRM);
    END IF;
  END;

  -- G16: maintenance mode on -> delete blocked -> mode off
  trg_support_pkg.set_maintenance_mode(TRUE);
  BEGIN
    DELETE FROM enrollments WHERE enrollment_id = 75;
    show_fail('G16', 'delete was allowed');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
      show_pass('G16', SQLERRM);
    ELSE
      show_fail('G16', SQLERRM);
    END IF;
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);   -- always switch it off again

  -- G17: count audit rows of this run by action
  SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
         COUNT(CASE WHEN action = 'U' THEN 1 END),
         COUNT(CASE WHEN action = 'D' THEN 1 END)
  INTO   v_i, v_u, v_d
  FROM   enrollment_audit
  WHERE  changed_at >= v_start;

  IF v_i = 1 AND v_u = 73 AND v_d = 0 THEN
    show_pass('G17', 'I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
  ELSE
    show_fail('G17', 'I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
  END IF;

  -- Audit report of this run (before the ROLLBACK)
  DBMS_OUTPUT.PUT_LINE(' ');
  report_pkg.audit_report(v_start);
END;
/

-- ---------- Undo everything ----------
ROLLBACK;

-- ---------- G18: prove the data is back to the start ----------
-- Expected: 75 enrollments, 50 students, course 115 = 35 seats, 0 audit rows
SELECT (SELECT COUNT(*) FROM enrollments)                          AS enrollments,
       (SELECT COUNT(*) FROM students)                             AS students,
       (SELECT max_students FROM courses WHERE course_id = 115)    AS course_115_seats,
       (SELECT COUNT(*) FROM enrollment_audit)                     AS audit_rows
FROM   dual;