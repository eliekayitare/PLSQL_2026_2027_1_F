-- =====================================================================
-- Assignment 6 - Phase 5 : Go-Live test (plain SQL, one transaction)
-- Author : Qketzia Mpole | ID: 29027
-- Branch : 29027_qketzia_mpole_assignment6
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
  v_run_start      TIMESTAMP := SYSTIMESTAMP;
  v_original_enr   NUMBER;
  v_original_stu   NUMBER;
  v_original_audit NUMBER;
  v_original_max   NUMBER;

  v_new_enr_id     NUMBER;
  v_new_stu_id     NUMBER;
  v_bad_enr_id     NUMBER;
  v_stu_ok         NUMBER;
  v_course_ok      NUMBER;
  v_stu_for_cap    NUMBER;
  v_stu_low        NUMBER;
  v_course_500     NUMBER;
  v_stu_susp       NUMBER;
  v_course_cap     NUMBER;
  v_course_in_use  NUMBER;

  v_rows           NUMBER;
  v_cnt            NUMBER;
  v_fn             VARCHAR2(30);
  v_ln             VARCHAR2(30);
  v_email          VARCHAR2(100);
  v_status         VARCHAR2(10);
  v_score          NUMBER;
  v_grade          VARCHAR2(2);
  v_date           DATE;
  v_i              NUMBER;
  v_u              NUMBER;
  v_d              NUMBER;

  PROCEDURE report(p_test IN VARCHAR2, p_ok IN BOOLEAN, p_msg IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    IF p_ok THEN
      DBMS_OUTPUT.PUT_LINE(p_test || ': PASS' ||
        CASE WHEN p_msg IS NOT NULL THEN ' | ' || p_msg ELSE NULL END);
    ELSE
      DBMS_OUTPUT.PUT_LINE(p_test || ': FAIL' ||
        CASE WHEN p_msg IS NOT NULL THEN ' | ' || p_msg ELSE NULL END);
    END IF;
  END;

BEGIN
  SELECT COUNT(*) INTO v_original_enr   FROM enrollments;
  SELECT COUNT(*) INTO v_original_stu   FROM students;
  SELECT COUNT(*) INTO v_original_audit FROM enrollment_audit;

  -- Find every required id with SQL (no hard-coded ids).
  -- The lab enforces UNIQUE(student_id, course_id), so each chosen student
  -- must not already be enrolled in the chosen course. The capacity course
  -- is selected first and excluded from the ordinary G5 insert.
  SELECT MIN(student_id) INTO v_stu_susp
  FROM (
    SELECT student_id
    FROM   enrollments
    WHERE  status = 'Active'
    GROUP  BY student_id
    HAVING COUNT(*) = 1
  );

  SELECT MIN(course_id) INTO v_course_cap
  FROM (
    SELECT e.course_id
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.status = 'Active'
    AND    e.student_id <> v_stu_susp
    GROUP  BY e.course_id, c.max_students
    HAVING COUNT(*) = 3 AND c.max_students >= 3
  );

  SELECT MIN(student_id) INTO v_stu_for_cap
  FROM   students s
  WHERE  s.status = 'Active'
  AND    NVL(s.gpa, 0) >= 3.0
  AND    NOT EXISTS (
           SELECT 1 FROM enrollments e
           WHERE  e.student_id = s.student_id AND e.course_id = v_course_cap
         );

  SELECT MIN(course_id) INTO v_course_ok
  FROM   courses
  WHERE  SUBSTR(course_code, -3, 1) <> '5'
  AND    course_id <> v_course_cap;

  SELECT MIN(student_id) INTO v_stu_ok
  FROM   students s
  WHERE  s.status = 'Active'
  AND    NVL(s.gpa, 0) >= 3.0
  AND    NOT EXISTS (
           SELECT 1 FROM enrollments e
           WHERE  e.student_id = s.student_id AND e.course_id = v_course_ok
         );

  SELECT MIN(student_id) INTO v_stu_low
  FROM   students
  WHERE  NVL(gpa, 0) < 3.0;

  SELECT MIN(course_id) INTO v_course_500
  FROM   courses
  WHERE  SUBSTR(course_code, -3, 1) = '5';

  SELECT MAX(max_students) INTO v_original_max
  FROM   courses
  WHERE  course_id = v_course_cap;

  SELECT MIN(course_id) INTO v_course_in_use FROM enrollments;
  SELECT MIN(enrollment_id) INTO v_bad_enr_id FROM enrollments WHERE score IS NOT NULL;

  DBMS_OUTPUT.PUT_LINE('Go-Live started at ' || TO_CHAR(v_run_start, 'DD-MON-YYYY HH24:MI:SS'));
  DBMS_OUTPUT.PUT_LINE('Dynamic ids -> student_ok=' || v_stu_ok ||
    ', course_ok=' || v_course_ok || ', low_gpa_student=' || v_stu_low ||
    ', course_500=' || v_course_500 || ', susp_student=' || v_stu_susp ||
    ', cap_course=' || v_course_cap || ', cap_student=' || v_stu_for_cap ||
    ', in_use_course=' || v_course_in_use ||
    ', bad_enrollment=' || v_bad_enr_id);

  -- ---------------- G1 ----------------
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_rows := SQL%ROWCOUNT;
    report('G1', v_rows = 71, 'rows=' || v_rows);

    SELECT COUNT(*) INTO v_cnt
    FROM (
      SELECT NVL(stored_grade, '#') sg, NVL(correct_grade, '#') cg
      FROM (
        SELECT e.grade AS stored_grade,
               CASE WHEN e.score >= 90 THEN 'A'
                    WHEN e.score >= 80 THEN 'B'
                    WHEN e.score >= 70 THEN 'C'
                    WHEN e.score >= 60 THEN 'D'
                    ELSE 'F' END AS correct_grade
        FROM   enrollments e
        WHERE  e.score IS NOT NULL
      )
    )
    WHERE sg <> cg;
    report('G1-mismatch', v_cnt = 0, 'mismatches=' || v_cnt);
  EXCEPTION
    WHEN OTHERS THEN report('G1', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G2 ----------------
  BEGIN
    SELECT NVL(MAX(student_id), 0) + 1 INTO v_new_stu_id FROM students;
    INSERT INTO students(student_id, first_name, last_name, email, gpa)
    VALUES (v_new_stu_id, '  jane ', ' DOE', 'Jane.Doe@Email.com', 3.0);

    SELECT first_name, last_name, email, status
    INTO   v_fn, v_ln, v_email, v_status
    FROM   students
    WHERE  student_id = v_new_stu_id;

    report('G2',
      v_fn = 'Jane' AND v_ln = 'Doe' AND
      v_email = 'jane.doe@email.com' AND v_status = 'Active',
      v_fn || '/' || v_ln || '/' || v_email || '/' || v_status);
  EXCEPTION
    WHEN OTHERS THEN report('G2', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G3 ----------------
  BEGIN
    INSERT INTO students(student_id, first_name, last_name, email)
    VALUES ((SELECT NVL(MAX(student_id), 0) + 1 FROM students),
            'Bad', 'Mail', 'jane.doe-at-email');
    report('G3', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G3', SQLCODE = trg_support_pkg.c_err_invalid_student,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G4 (dynamically resolved, originally student 1001) ----------------
  BEGIN
    UPDATE students SET status = 'Expelled'
    WHERE  student_id = (SELECT MIN(student_id) FROM students);
    report('G4', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G4', SQLCODE = trg_support_pkg.c_err_invalid_student,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G5 ----------------
  BEGIN
    IF v_stu_ok IS NULL OR v_course_ok IS NULL THEN
      report('G5', FALSE, 'no eligible student/course pair in lab data');
    ELSE
      INSERT INTO enrollments(enrollment_id, student_id, course_id)
      VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
              v_stu_ok, v_course_ok)
      RETURNING enrollment_id INTO v_new_enr_id;

      SELECT enrollment_date, status INTO v_date, v_status
      FROM   enrollments
      WHERE  enrollment_id = v_new_enr_id;

      report('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
             'id=' || v_new_enr_id || ' date=' || TO_CHAR(v_date, 'DD-MON-YYYY') ||
             ' status=' || v_status);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN report('G5', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G6 ----------------
  BEGIN
    IF v_course_500 IS NULL OR v_stu_low IS NULL THEN
      report('G6', FALSE, 'no 500-level course or low-GPA student in lab data; test skipped');
    ELSE
      INSERT INTO enrollments(enrollment_id, student_id, course_id)
      VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
              v_stu_low, v_course_500);
      report('G6', FALSE, 'no error raised');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      report('G6', SQLCODE = trg_support_pkg.c_err_gpa_too_low,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G7 ----------------
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = v_stu_susp;
    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments
    WHERE  student_id = v_stu_susp AND status = 'Dropped';
    report('G7', v_cnt = 1, 'dropped=' || v_cnt || ' for student ' || v_stu_susp);
  EXCEPTION
    WHEN OTHERS THEN report('G7', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G8 ----------------
  BEGIN
    INSERT INTO enrollments(enrollment_id, student_id, course_id)
    VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            v_stu_susp, v_course_ok);
    report('G8', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G8', SQLCODE = trg_support_pkg.c_err_student_not_active,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G9 ----------------
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = v_course_cap;
    report('G9', SQL%ROWCOUNT = 1, 'course=' || v_course_cap || ' max_students=3');
  EXCEPTION
    WHEN OTHERS THEN report('G9', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G10 ----------------
  BEGIN
    IF v_stu_for_cap IS NULL OR v_course_cap IS NULL THEN
      report('G10', FALSE, 'no eligible student/course pair for capacity test');
    ELSE
      INSERT INTO enrollments(enrollment_id, student_id, course_id)
      VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
              v_stu_for_cap, v_course_cap);
      report('G10', FALSE, 'no error raised');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      report('G10', SQLCODE = trg_support_pkg.c_err_course_full,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G11 ----------------
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = v_course_cap;
    report('G11', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G11', SQLCODE = trg_support_pkg.c_err_capacity_too_low,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G12 ----------------
  BEGIN
    IF v_new_enr_id IS NULL THEN
      report('G12', FALSE, 'G5 enrollment id not available; test skipped');
      GOTO after_g12;
    END IF;

    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_new_enr_id;
    SELECT score, grade INTO v_score, v_grade
    FROM   enrollments
    WHERE  enrollment_id = v_new_enr_id;
    report('G12', v_score = 87.5 AND v_grade = 'B',
           'score=' || v_score || ' grade=' || v_grade);
  EXCEPTION
    WHEN OTHERS THEN report('G12', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  <<after_g12>>

  -- ---------------- G13 ----------------
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = v_bad_enr_id;
    report('G13', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G13', SQLCODE = trg_support_pkg.c_err_invalid_score,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G14 ----------------
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = v_bad_enr_id;
    report('G14', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G14', SQLCODE = trg_support_pkg.c_err_grade_change,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G15 ----------------
  BEGIN
    DELETE FROM courses WHERE course_id = v_course_in_use;
    report('G15', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G15', SQLCODE = trg_support_pkg.c_err_course_in_use,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  -- ---------------- G16 ----------------
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    DELETE FROM enrollments
    WHERE  enrollment_id = (SELECT MIN(enrollment_id) FROM enrollments);
    report('G16', FALSE, 'no error raised');
  EXCEPTION
    WHEN OTHERS THEN
      report('G16', SQLCODE = trg_support_pkg.c_err_maintenance_mode,
             'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;
  trg_support_pkg.set_maintenance_mode(FALSE);

  -- ---------------- G17 ----------------
  BEGIN
    SELECT COUNT(*) INTO v_i FROM enrollment_audit
    WHERE  action = 'I' AND changed_at >= v_run_start;
    SELECT COUNT(*) INTO v_u FROM enrollment_audit
    WHERE  action = 'U' AND changed_at >= v_run_start;
    SELECT COUNT(*) INTO v_d FROM enrollment_audit
    WHERE  action = 'D' AND changed_at >= v_run_start;
    report('G17', v_i = 1 AND v_u = 73 AND v_d = 0,
           'I=' || v_i || ' U=' || v_u || ' D=' || v_d);
  EXCEPTION
    WHEN OTHERS THEN report('G17', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('--- report_pkg.audit_report for this run ---');
  report_pkg.audit_report(v_run_start);

  ROLLBACK;

  -- ---------------- G18 ----------------
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM enrollments;
    report('G18-enrollments', v_cnt = v_original_enr,
           'count=' || v_cnt || ' expected=' || v_original_enr);

    SELECT COUNT(*) INTO v_cnt FROM students;
    report('G18-students', v_cnt = v_original_stu,
           'count=' || v_cnt || ' expected=' || v_original_stu);

    SELECT MAX(max_students) INTO v_cnt FROM courses WHERE course_id = v_course_cap;
    report('G18-course', v_cnt = v_original_max,
           'max_students=' || v_cnt || ' expected=' || v_original_max);

    SELECT COUNT(*) INTO v_cnt FROM enrollment_audit;
    report('G18-audit', v_cnt = v_original_audit,
           'count=' || v_cnt || ' expected=' || v_original_audit);
  EXCEPTION
    WHEN OTHERS THEN report('G18', FALSE, 'SQLCODE=' || SQLCODE || ' ' || SQLERRM);
  END;
END;
/
