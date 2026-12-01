-- ===========================================
-- FILE: 05_report_pkg_audit.sql (Phase 4)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- report_pkg from Assignment 5, re-created with audit_report added.
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION  tuition_for_credits (p_credits    IN NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript  (p_student_id IN NUMBER);
  PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report        (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- tuition_for_credits: credits times the rate. Rule R10.
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- tuition_for_student: adds the credits of the active enrollments
  -- and calls tuition_for_credits. Rule R10.
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM enrollments e
    JOIN courses c ON c.course_id = e.course_id
    WHERE e.student_id = p_student_id
      AND e.status = reg_constants_pkg.c_enroll_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- student_transcript: one line per course, then GPA, credits and tuition.
  -- Uses a cursor FOR loop.
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                         || ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 10) || RPAD('Course', 32)
                         || RPAD('Cr', 4) || RPAD('Score', 12) || 'Grade');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.status
              FROM enrollments e
              JOIN courses c ON c.course_id = e.course_id
              WHERE e.student_id = p_student_id
              ORDER BY c.course_code) LOOP

      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 10)
                           || RPAD(SUBSTR(r.course_name, 1, 30), 32)
                           || RPAD(r.credits, 4)
                           || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
                           || NVL(reg_util_pkg.letter_grade(r.score), '-'));

      IF r.status = reg_constants_pkg.c_enroll_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    BEGIN
      SELECT gpa INTO v_gpa
      FROM students
      WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_gpa := NULL;
    END;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
                         || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END student_transcript;

  -- course_report: seats left and grade distribution for each course.
  -- p_department = NULL means all departments.
  -- Outer cursor is opened by hand, inner cursor takes a parameter.
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT c.course_id, c.course_code, c.course_name
      FROM courses c
      WHERE p_department IS NULL OR c.department = p_department
      ORDER BY c.course_code;

    CURSOR c_enr (p_course_id NUMBER) IS
      SELECT score
      FROM enrollments
      WHERE course_id = p_course_id;

    v_course c_courses%ROWTYPE;
    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;
    v_ungraded NUMBER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - department: ' || NVL(p_department, 'All'));

    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

      FOR e IN c_enr(v_course.course_id) LOOP
        CASE reg_util_pkg.letter_grade(e.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE v_ungraded := v_ungraded + 1;
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 9)
                           || RPAD(SUBSTR(v_course.course_name, 1, 28), 30)
                           || 'Seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
                           || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
                           || ' D=' || v_d || ' F=' || v_f
                           || ' Ungraded=' || v_ungraded);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  -- audit_report (Phase 4): changes recorded in ENROLLMENT_AUDIT since p_since.
  -- Outer cursor: opened by hand (OPEN / FETCH / CLOSE).
  -- Inner cursor: takes p_enrollment_id and is used in a cursor FOR loop.
  PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    CURSOR c_enrollments IS
      SELECT DISTINCT enrollment_id, student_id, course_id
      FROM   enrollment_audit
      WHERE  changed_at >= p_since
      ORDER  BY enrollment_id;

    CURSOR c_audit (p_enrollment_id NUMBER) IS
      SELECT action, old_score, new_score, old_grade, new_grade,
             changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER  BY audit_id;

    v_enr    c_enrollments%ROWTYPE;
    v_code   courses.course_code%TYPE;
    v_ins    NUMBER := 0;
    v_upd    NUMBER := 0;
    v_del    NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since '
                         || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));

    OPEN c_enrollments;
    LOOP
      FETCH c_enrollments INTO v_enr;
      EXIT WHEN c_enrollments%NOTFOUND;

      -- the course may be gone, so read the code defensively
      BEGIN
        SELECT course_code INTO v_code
        FROM   courses WHERE course_id = v_enr.course_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN v_code := '?';
      END;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                           || reg_util_pkg.student_name(v_enr.student_id)
                           || ' | ' || v_code);

      FOR a IN c_audit(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || a.action
            || ' | score ' || NVL(TO_CHAR(a.old_score, 'FM990.0'), '-')
            || ' -> '      || NVL(TO_CHAR(a.new_score, 'FM990.0'), '-')
            || ' | grade ' || NVL(a.old_grade, '-')
            || ' -> '      || NVL(a.new_grade, '-')
            || ' | by '    || a.changed_by
            || ' at '      || TO_CHAR(a.changed_at, 'HH24:MI:SS'));

        CASE a.action
          WHEN 'I' THEN v_ins := v_ins + 1;
          WHEN 'U' THEN v_upd := v_upd + 1;
          WHEN 'D' THEN v_del := v_del + 1;
          ELSE NULL;
        END CASE;
      END LOOP;
    END LOOP;
    CLOSE c_enrollments;

    DBMS_OUTPUT.PUT_LINE('Totals: inserts=' || v_ins || ', updates=' || v_upd
                         || ', deletes=' || v_del);
  END audit_report;

END report_pkg;
/
SHOW ERRORS