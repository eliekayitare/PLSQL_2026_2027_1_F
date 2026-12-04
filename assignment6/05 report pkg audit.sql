-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition calculation and printed reports + audit report (Assignment 6)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION  tuition_for_student (p_student_id NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_credits (p_credits NUMBER)    RETURN NUMBER;
  PROCEDURE student_transcript  (p_student_id IN NUMBER);
  PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report        (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- ---------------------------------------------------------
  -- tuition_for_credits | Purpose: credits * rate | Param: p_credits | Rule: R10
  -- ---------------------------------------------------------
  FUNCTION tuition_for_credits (p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- ---------------------------------------------------------
  -- tuition_for_student | Purpose: tuition over Active enrollments
  -- Param: p_student_id | Rule: R10 | Calls tuition_for_credits
  -- ---------------------------------------------------------
  FUNCTION tuition_for_student (p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
    INTO   v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enroll_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- ---------------------------------------------------------
  -- student_transcript | Purpose: one line per Active enrollment + totals
  -- Param: p_student_id | Uses a cursor FOR loop
  -- ---------------------------------------------------------
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    BEGIN
      SELECT gpa INTO v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Unknown student: ' || p_student_id);
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                         || ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('CODE', 10) || RPAD('COURSE', 34) || LPAD('CR', 3)
                         || '  ' || RPAD('SCORE', 12) || 'GRADE');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              AND    e.status     = reg_constants_pkg.c_enroll_active
              ORDER  BY c.course_code) LOOP
      v_credits := v_credits + NVL(r.credits, 0);
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 10)
                           || RPAD(SUBSTR(r.course_name, 1, 32), 34)
                           || LPAD(r.credits, 3) || '  '
                           || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
                           || NVL(reg_util_pkg.letter_grade(r.score), '-'));
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('GPA          : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition      : ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  -- ---------------------------------------------------------
  -- course_report | Purpose: seats left + grade distribution per course
  -- Param: p_department (NULL = all) | Explicit outer cursor + parameterised inner cursor
  -- ---------------------------------------------------------
  PROCEDURE course_report (p_department IN VARCHAR2) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL
         OR  UPPER(department) = UPPER(p_department)
      ORDER  BY course_code;

    CURSOR c_scores (p_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id;

    v_course    c_courses%ROWTYPE;
    v_grade     VARCHAR2(2);
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_ungraded NUMBER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - '
                         || NVL(p_department, 'All departments'));
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

      FOR s IN c_scores(v_course.course_id) LOOP
        v_grade := reg_util_pkg.letter_grade(s.score);
        IF v_grade IS NULL THEN
          v_ungraded := v_ungraded + 1;
        ELSE
          CASE v_grade
            WHEN 'A' THEN v_a := v_a + 1;
            WHEN 'B' THEN v_b := v_b + 1;
            WHEN 'C' THEN v_c := v_c + 1;
            WHEN 'D' THEN v_d := v_d + 1;
            ELSE          v_f := v_f + 1;
          END CASE;
        END IF;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 10)
                           || RPAD(SUBSTR(v_course.course_name, 1, 30), 32)
                           || 'Seats left: ' || NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'n/a')
                           || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c
                           || ' D:' || v_d || ' F:' || v_f || ' Ungraded:' || v_ungraded);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  -- ---------------------------------------------------------
  -- audit_report | Phase 4.1
  -- outer cursor : explicit (OPEN / FETCH / CLOSE), one row per enrollment
  -- inner cursor : has a parameter, used in a cursor FOR loop
  -- ---------------------------------------------------------
  PROCEDURE audit_report (p_since IN TIMESTAMP) IS
    CURSOR c_enr IS
      SELECT DISTINCT enrollment_id
      FROM   enrollment_audit
      WHERE  changed_at >= p_since
      ORDER BY enrollment_id;

    CURSOR c_audit (p_enrollment_id NUMBER) IS
      SELECT action, old_status, new_status, old_score, new_score,
             old_grade, new_grade, changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER BY changed_at, audit_id;

    v_enrollment_id enrollment_audit.enrollment_id%TYPE;
    v_student_id    enrollment_audit.student_id%TYPE;
    v_course_id     enrollment_audit.course_id%TYPE;
    v_code          courses.course_code%TYPE;
    v_inserts NUMBER := 0;
    v_updates NUMBER := 0;
    v_deletes NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));

    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enrollment_id;
      EXIT WHEN c_enr%NOTFOUND;

      -- student and course come from the audit rows, so deleted enrollments work too
      SELECT MAX(student_id), MAX(course_id)
      INTO   v_student_id, v_course_id
      FROM   enrollment_audit
      WHERE  enrollment_id = v_enrollment_id;

      BEGIN
        SELECT course_code INTO v_code
        FROM   courses
        WHERE  course_id = v_course_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN v_code := '?';
      END;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enrollment_id || ' | '
                           || reg_util_pkg.student_name(v_student_id) || ' | ' || v_code);

      FOR a IN c_audit(v_enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || a.action
          || ' | score '  || NVL(TO_CHAR(a.old_score, 'FM990.0'), '-') || ' -> ' || NVL(TO_CHAR(a.new_score, 'FM990.0'), '-')
          || ' | grade '  || NVL(a.old_grade, '-')  || ' -> ' || NVL(a.new_grade, '-')
          || ' | status ' || NVL(a.old_status, '-') || ' -> ' || NVL(a.new_status, '-')
          || ' | by ' || a.changed_by || ' at ' || TO_CHAR(a.changed_at, 'HH24:MI:SS'));

        CASE a.action
          WHEN 'I' THEN v_inserts := v_inserts + 1;
          WHEN 'U' THEN v_updates := v_updates + 1;
          WHEN 'D' THEN v_deletes := v_deletes + 1;
        END CASE;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE('Reported: ' || v_inserts || ' insert(s), '
                         || v_updates || ' update(s), ' || v_deletes || ' delete(s)');
  END audit_report;

END report_pkg;
/

SHOW ERRORS PACKAGE BODY report_pkg

-- 4.1 Compare with the Phase 0 tuition baseline
SELECT s.student_id,
       s.first_name || ' ' || s.last_name             AS full_name,
       report_pkg.tuition_for_student(s.student_id)   AS tuition_rwf
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- 4.2 Transcript
BEGIN
  report_pkg.student_transcript(1001);
END;
/

-- 4.3 Course report 
BEGIN
  report_pkg.course_report('Computer Science');
  report_pkg.course_report;      -- all departments
END;
/

-- 4.4 Audit report (prints only the header and zero counts until there are audit rows)
BEGIN
  report_pkg.audit_report;
END;
/