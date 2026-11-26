create or replace PACKAGE report_pkg AS

    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );
PROCEDURE audit_report(
    p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
);
END report_pkg;
create or replace PACKAGE BODY report_pkg AS

  -- tuition_for_credits
  -- Purpose: credits * tuition rate
  -- Params : p_credits (IN)
  -- Rule   : R10 (rate comes from reg_constants_pkg)
  FUNCTION tuition_for_credits (p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;
   -- tuition_for_student
  -- Purpose: tuition over the student's Active enrollments
  -- Params : p_student_id (IN)
  -- Rule   : R10; calls tuition_for_credits; no DML (SQL-callable)
  FUNCTION tuition_for_student (p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
    INTO   v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status = reg_constants_pkg.c_enroll_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;
 -- student_transcript
  -- Purpose: one line per enrollment, then GPA, credits, tuition
  -- Params : p_student_id (IN)
  -- Uses   : cursor FOR loop, reg_util_pkg.letter_grade / format_rwf
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_credits NUMBER := 0;
    v_gpa     students.gpa%TYPE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.status
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER BY c.course_code)
    LOOP
      DBMS_OUTPUT.PUT_LINE(
           RPAD(r.course_code, 8) || RPAD(r.course_name, 30)
        || LPAD(r.credits, 3) || '  '
        || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
        || NVL(reg_util_pkg.letter_grade(r.score), '-'));

      IF r.status = reg_constants_pkg.c_enroll_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_gpa := NULL;
    END;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
        || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END student_transcript;
   -- course_report
  -- Purpose: seats left and grade distribution per course
  -- Params : p_department (IN, DEFAULT NULL = all departments)
  -- Uses   : explicit outer cursor, inner cursor with a parameter
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER BY course_code;

    CURSOR c_enr (p_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id;

    v_course c_courses%ROWTYPE;
    v_grade  VARCHAR2(1);
    v_a PLS_INTEGER; v_b PLS_INTEGER; v_c PLS_INTEGER;
    v_d PLS_INTEGER; v_f PLS_INTEGER; v_ung PLS_INTEGER;
  BEGIN
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ung := 0;

      FOR r IN c_enr(v_course.course_id) LOOP
        v_grade := reg_util_pkg.letter_grade(r.score);
        CASE v_grade
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE          v_ung := v_ung + 1;   -- NULL grade = ungraded
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(
           RPAD(v_course.course_code, 8)
        || 'Seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
        || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c
        || ' D:' || v_d || ' F:' || v_f || ' Ungraded:' || v_ung);
    END LOOP;
    CLOSE c_courses;
  END course_report;
PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
  CURSOR c_enr IS
    SELECT DISTINCT a.enrollment_id,
           s.first_name || ' ' || s.last_name AS student_name,
           c.course_code
    FROM enrollment_audit a
    JOIN students s ON s.student_id = a.student_id
    JOIN courses  c ON c.course_id  = a.course_id
    WHERE a.changed_at >= p_since
    ORDER BY a.enrollment_id;

  CURSOR c_aud(p_enrollment_id NUMBER) IS
    SELECT * FROM enrollment_audit
    WHERE enrollment_id = p_enrollment_id AND changed_at >= p_since
    ORDER BY audit_id;

  v_enr c_enr%ROWTYPE;
  v_i PLS_INTEGER := 0; v_u PLS_INTEGER := 0; v_d PLS_INTEGER := 0;
BEGIN
  OPEN c_enr;
  LOOP
    FETCH c_enr INTO v_enr;
    EXIT WHEN c_enr%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | ' ||
                         v_enr.student_name || ' | ' || v_enr.course_code);
    FOR a IN c_aud(v_enr.enrollment_id) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || a.action ||
        ' | score ' || a.old_score || ' -> ' || a.new_score ||
        ' | grade ' || a.old_grade || ' -> ' || a.new_grade ||
        ' | by ' || a.changed_by || ' at ' || TO_CHAR(a.changed_at, 'HH24:MI:SS'));
      CASE a.action
        WHEN 'I' THEN v_i := v_i + 1;
        WHEN 'U' THEN v_u := v_u + 1;
        WHEN 'D' THEN v_d := v_d + 1;
      END CASE;
    END LOOP;
  END LOOP;
  CLOSE c_enr;
  DBMS_OUTPUT.PUT_LINE('Inserts: '||v_i||'  Updates: '||v_u||'  Deletes: '||v_d);
END audit_report;
END report_pkg;
