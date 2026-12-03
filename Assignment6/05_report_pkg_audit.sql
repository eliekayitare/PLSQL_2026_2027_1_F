-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), transcript, course report, audit report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
-- Private : total_credits, course_code_of
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION  tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/
CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- total_credits (private): credits of a student's Active enrollments (R10)
  FUNCTION total_credits(p_student_id NUMBER) RETURN NUMBER IS
    v_total NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_total
    FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enroll_active;
    RETURN v_total;
  END total_credits;

  -- course_code_of (private): course code by ID, '?' if the course is gone
  FUNCTION course_code_of(p_course_id NUMBER) RETURN VARCHAR2 IS
    v_code courses.course_code%TYPE;
  BEGIN
    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    RETURN v_code;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN '?';
  END course_code_of;

  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN tuition_for_credits(total_credits(p_student_id));
  END tuition_for_student;

  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_gpa students.gpa%TYPE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));
    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score
     FROM   enrollments e JOIN courses c ON c.course_id = e.course_id WHERE  e.student_id = p_student_id ORDER  BY c.course_code) 
     LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8) || RPAD(r.course_name, 30) || LPAD(r.credits, 3) || '  ' ||
     RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 12) || NVL(reg_util_pkg.letter_grade(r.score), '-'));
    END LOOP;
    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_gpa := NULL;
    END;
    DBMS_OUTPUT.PUT_LINE('GPA          : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits: ' || total_credits(p_student_id));
    DBMS_OUTPUT.PUT_LINE('Tuition      : ' ||
        reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER  BY course_code;
    CURSOR c_enr(p_course_id NUMBER) IS
      SELECT score FROM enrollments WHERE course_id = p_course_id;
    v_course c_courses%ROWTYPE;
    v_grade  VARCHAR2(2);
    v_a PLS_INTEGER; v_b PLS_INTEGER; v_c PLS_INTEGER;
    v_d PLS_INTEGER; v_f PLS_INTEGER; v_u PLS_INTEGER;
  BEGIN
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;
      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_u := 0;
      FOR e IN c_enr(v_course.course_id) LOOP
        v_grade := reg_util_pkg.letter_grade(e.score);
        CASE v_grade
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE          v_u := v_u + 1;
        END CASE;
      END LOOP;
      DBMS_OUTPUT.PUT_LINE(
        RPAD(v_course.course_code, 8) || RPAD(v_course.course_name, 28) ||
        'Seats left: ' || reg_util_pkg.seats_left(v_course.course_id) ||
        ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
        ' D=' || v_d || ' F=' || v_f || ' Ungraded=' || v_u);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  -- -------------------------------------------
  -- audit_report
  -- Purpose : print every audited enrollment since p_since, with its changes
  -- Params  : p_since (IN TIMESTAMP, default = start of today)
  -- Rules   : R7; explicit outer cursor, inner cursor with parameter,
  --           counters kept with CASE
  -- -------------------------------------------
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    CURSOR c_enr IS
      SELECT enrollment_id, MIN(student_id) AS student_id, MIN(course_id) AS course_id
      FROM   enrollment_audit
      WHERE  changed_at >= p_since
      GROUP  BY enrollment_id
      ORDER  BY enrollment_id;

    CURSOR c_aud(p_enrollment_id NUMBER) IS
      SELECT action, old_status, new_status, old_score, new_score, old_grade, new_grade, changed_by, changed_at
 FROM   enrollment_audit WHERE  enrollment_id = p_enrollment_id
 AND    changed_at   >= p_since ORDER  BY audit_id;

    v_enr c_enr%ROWTYPE;
    v_i PLS_INTEGER := 0;
    v_u PLS_INTEGER := 0;
    v_d PLS_INTEGER := 0;
  BEGIN
    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | ' || reg_util_pkg.student_name(v_enr.student_id) || ' | '
    || course_code_of(v_enr.course_id));
FOR a IN c_aud(v_enr.enrollment_id) LOOP
 DBMS_OUTPUT.PUT_LINE('  ' || a.action || ' | status '  || NVL(a.old_status, '-') || ' -> ' || NVL(a.new_status, '-')
 || ' | score ' || NVL(TO_CHAR(a.old_score, 'FM990.0'), '-') || ' -> ' || NVL(TO_CHAR(a.new_score, 'FM990.0'), '-')
 || ' | grade '   || NVL(a.old_grade, '-') || ' -> ' || NVL(a.new_grade, '-')
 || ' | by ' || a.changed_by || ' at ' || TO_CHAR(a.changed_at, 'HH24:MI:SS'));
        CASE a.action
          WHEN 'I' THEN v_i := v_i + 1;
          WHEN 'U' THEN v_u := v_u + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE NULL;
        END CASE;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE('Reported: inserts=' || v_i || ', updates=' || v_u || ', deletes=' || v_d);
  END audit_report;

END report_pkg;
/

SELECT object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG';

BEGIN
    UPDATE enrollments SET score = score WHERE enrollment_id = 16;
    report_pkg.audit_report;
END;
/
ROLLBACK;

EXEC report_pkg.student_transcript(1001);