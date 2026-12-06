-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition, transcript, course and audit reports
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report,
--           audit_report (new in Assignment 6)
-- Author  : Melissa Fred | ID: 20251SEN184
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION  tuition_for_credits (p_credits NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student (p_student_id NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript  (p_student_id IN NUMBER);
  PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report        (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- -----------------------------------------
  -- tuition_for_credits
  -- Purpose : tuition for a number of credits
  -- Param   : p_credits
  -- Rule    : R10 (rate from reg_constants_pkg)
  -- -----------------------------------------
  FUNCTION tuition_for_credits (p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- -----------------------------------------
  -- tuition_for_student
  -- Purpose : tuition over the student's Active enrollments
  -- Param   : p_student_id
  -- Rule    : R10; calls tuition_for_credits
  -- -----------------------------------------
  FUNCTION tuition_for_student (p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
    INTO   v_credits
    FROM   enrollments e
           JOIN courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enrollment_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- -----------------------------------------
  -- student_transcript
  -- Purpose : one line per course, then GPA, credits, tuition
  -- Param   : p_student_id
  -- Rules   : R6, R10 (cursor FOR loop)
  -- -----------------------------------------
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_name    VARCHAR2(200) := reg_util_pkg.student_name(p_student_id);
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || v_name || ' (ID ' || p_student_id || ')');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.status
              FROM   enrollments e
                     JOIN courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code)
    LOOP
      DBMS_OUTPUT.PUT_LINE(
           RPAD(r.course_code, 8) || RPAD(r.course_name, 28)
        || LPAD(r.credits, 3) || ' cr  '
        || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 11)
        || NVL(reg_util_pkg.letter_grade(r.score), '-')
        || '  [' || r.status || ']');
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_gpa := NULL;
    END;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits || ' (Active enrollments)');
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
        || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END student_transcript;

  -- -----------------------------------------
  -- course_report
  -- Purpose : seats left and grade distribution per course
  -- Param   : p_department - department name, NULL = all
  -- Rules   : R3, R6 (outer explicit cursor, inner cursor with parameter)
  -- -----------------------------------------
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT c.course_id, c.course_code, c.course_name
      FROM   courses c
             LEFT JOIN departments d ON d.department_id = c.department_id
      WHERE  p_department IS NULL
         OR  UPPER(d.department_name) = UPPER(p_department)
      ORDER  BY c.course_code;

    CURSOR c_enr (p_course_id NUMBER) IS
      SELECT score FROM enrollments WHERE course_id = p_course_id;

    v_course c_courses%ROWTYPE;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_u NUMBER;
  BEGIN
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_u := 0;

      FOR e IN c_enr(v_course.course_id) LOOP
        CASE reg_util_pkg.letter_grade(e.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE          v_u := v_u + 1;      -- NULL score = ungraded
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8)
        || RPAD(v_course.course_name, 28)
        || 'seats left: ' || NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'n/a')
        || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
        || ' D=' || v_d || ' F=' || v_f || ' ungraded=' || v_u);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  -- -----------------------------------------
  -- audit_report
  -- Purpose : changes recorded in ENROLLMENT_AUDIT since a time
  -- Param   : p_since - default: start of today
  -- Rule    : R7 (outer explicit cursor, inner cursor with
  --           parameter in a cursor FOR loop)
  -- -----------------------------------------
  PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    CURSOR c_enrollments IS
      SELECT DISTINCT a.enrollment_id, a.student_id, c.course_code
      FROM   enrollment_audit a
             LEFT JOIN courses c ON c.course_id = a.course_id
      WHERE  a.changed_at >= p_since
      ORDER  BY a.enrollment_id;

    CURSOR c_audit (p_enrollment_id NUMBER) IS
      SELECT action, old_score, new_score, old_grade, new_grade,
             changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER  BY audit_id;                 -- order they happened

    v_enr      c_enrollments%ROWTYPE;
    v_inserts  NUMBER := 0;
    v_updates  NUMBER := 0;
    v_deletes  NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since '
        || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));

    OPEN c_enrollments;
    LOOP
      FETCH c_enrollments INTO v_enr;
      EXIT WHEN c_enrollments%NOTFOUND;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
          || reg_util_pkg.student_name(v_enr.student_id) || ' | '
          || NVL(v_enr.course_code, 'n/a'));

      FOR r IN c_audit(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || r.action
            || ' | score ' || NVL(TO_CHAR(r.old_score), '-')
            || ' -> '      || NVL(TO_CHAR(r.new_score), '-')
            || ' | grade ' || NVL(r.old_grade, '-')
            || ' -> '      || NVL(r.new_grade, '-')
            || ' | by '    || r.changed_by
            || ' at '      || TO_CHAR(r.changed_at, 'HH24:MI:SS'));

        v_inserts := v_inserts + CASE r.action WHEN 'I' THEN 1 ELSE 0 END;
        v_updates := v_updates + CASE r.action WHEN 'U' THEN 1 ELSE 0 END;
        v_deletes := v_deletes + CASE r.action WHEN 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enrollments;

    DBMS_OUTPUT.PUT_LINE('Reported: inserts=' || v_inserts
        || ', updates=' || v_updates || ', deletes=' || v_deletes);
  END audit_report;

END report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg