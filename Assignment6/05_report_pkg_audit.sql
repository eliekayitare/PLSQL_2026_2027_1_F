-- ============================================================
-- Assignment 6 | Phase 4 : report_pkg.audit_report
-- Author   : Uwera Justine | ID: 28866
-- Includes Assignment 5 report_pkg procedures + Assignment 6 audit_report
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE report_pkg AS
  -- Assignment 5 procedures and functions
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

  -- Assignment 6 audit report procedure
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
  -- Tuition is calculated using the rate in reg_constants_pkg
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enr_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_credits NUMBER := 0;
    v_gpa     students.gpa%TYPE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));
    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 9) || RPAD(r.course_name, 32) ||
                           LPAD(r.credits, 3) || ' ' ||
                           RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 11) ||
                           NVL(reg_util_pkg.letter_grade(r.score), '-'));
      IF r.status = reg_constants_pkg.c_enr_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a') ||
                         ' | Total credits: ' || v_credits ||
                         ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('Unknown student ' || p_student_id);
  END student_transcript;

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT c.course_id, c.course_code, c.course_name
      FROM   courses c
      JOIN   departments d ON d.department_name = c.department
      WHERE  p_department IS NULL OR d.department_name = p_department
      ORDER BY c.course_code;

    CURSOR c_enr(p_course NUMBER) IS
      SELECT score FROM enrollments WHERE course_id = p_course;

    v_course c_courses%ROWTYPE;
    v_a PLS_INTEGER; v_b PLS_INTEGER; v_c PLS_INTEGER;
    v_d PLS_INTEGER; v_f PLS_INTEGER; v_u PLS_INTEGER;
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
          ELSE          v_u := v_u + 1;
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 9) || RPAD(v_course.course_name, 30) ||
                           'Seats left: ' || reg_util_pkg.seats_left(v_course.course_id) ||
                           ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d ||
                           ' F:' || v_f || ' Ungraded:' || v_u);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  -- Assignment 6: Audit Report
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    -- Outer cursor: one row per enrollment that has audit rows since p_since
    CURSOR c_enr IS
      SELECT a.enrollment_id,
             MIN(s.first_name || ' ' || s.last_name) AS student_name,
             MIN(c.course_code)                      AS course_code
      FROM   enrollment_audit a
      LEFT JOIN students s ON s.student_id = a.student_id
      LEFT JOIN courses  c ON c.course_id  = a.course_id
      WHERE  a.changed_at >= p_since
      GROUP BY a.enrollment_id
      ORDER BY a.enrollment_id;

    -- Inner cursor with a parameter: the changes of one enrollment, in chronological order
    CURSOR c_aud (p_enrollment_id NUMBER) IS
      SELECT audit_id, action, old_score, new_score, old_grade, new_grade, changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER BY changed_at, audit_id;

    r_enr    c_enr%ROWTYPE;
    v_ins    PLS_INTEGER := 0;
    v_upd    PLS_INTEGER := 0;
    v_del    PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------');

    OPEN c_enr;
    LOOP
      FETCH c_enr INTO r_enr;
      EXIT WHEN c_enr%NOTFOUND;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_enr.enrollment_id || ' | '
                           || NVL(r_enr.student_name, '?') || ' | ' || NVL(r_enr.course_code, '?'));

      FOR r_aud IN c_aud(r_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || r_aud.action
          || ' | score ' || NVL(TO_CHAR(r_aud.old_score), '-') || ' -> ' || NVL(TO_CHAR(r_aud.new_score), '-')
          || ' | grade ' || NVL(r_aud.old_grade, '-')          || ' -> ' || NVL(r_aud.new_grade, '-')
          || ' | by ' || r_aud.changed_by
          || ' at ' || TO_CHAR(r_aud.changed_at, 'HH24:MI:SS'));

        v_ins := v_ins + CASE WHEN r_aud.action = 'I' THEN 1 ELSE 0 END;
        v_upd := v_upd + CASE WHEN r_aud.action = 'U' THEN 1 ELSE 0 END;
        v_del := v_del + CASE WHEN r_aud.action = 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE('------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_ins || ' | Updates: ' || v_upd || ' | Deletes: ' || v_del);
  END audit_report;
END report_pkg;
/
SHOW ERRORS
