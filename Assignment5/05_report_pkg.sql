-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), student transcript, course report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Private : total_credits
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION  tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/
CREATE OR REPLACE PACKAGE BODY report_pkg IS
  -- -------------------------------------------
  -- total_credits (private)
  -- Purpose : credits of a student's Active enrollments
  -- Params  : p_student_id (IN NUMBER)
  -- Rules   : R10
  -- -------------------------------------------
  FUNCTION total_credits(p_student_id NUMBER) RETURN NUMBER IS
    v_total NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
    INTO   v_total
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enroll_active;
    RETURN v_total;
  END total_credits;

  -- -------------------------------------------
  -- tuition_for_credits
  -- Purpose : tuition for a number of credits
  -- Params  : p_credits (IN NUMBER)
  -- Rules   : R10 (rate from reg_constants_pkg)
  -- -------------------------------------------
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- -------------------------------------------
  -- tuition_for_student
  -- Purpose : tuition of a student; calls tuition_for_credits
  -- Params  : p_student_id (IN NUMBER)
  -- Rules   : R10
  -- -------------------------------------------
  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN tuition_for_credits(total_credits(p_student_id));
  END tuition_for_student;

  -- -------------------------------------------
  -- student_transcript
  -- Purpose : print every course of a student, then GPA, credits, tuition
  -- Params  : p_student_id (IN NUMBER)
  -- Rules   : R6, R10; cursor FOR loop
  -- -------------------------------------------
  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_gpa students.gpa%TYPE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Transcript: '
                         || reg_util_pkg.student_name(p_student_id));

    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(
        RPAD(r.course_code, 8) || RPAD(r.course_name, 30) ||
        LPAD(r.credits, 3) || '  ' ||
        RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 12) ||
        NVL(reg_util_pkg.letter_grade(r.score), '-'));
    END LOOP;

    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_gpa := NULL;
    END;

    DBMS_OUTPUT.PUT_LINE('GPA          : '
                         || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits: ' || total_credits(p_student_id));
    DBMS_OUTPUT.PUT_LINE('Tuition      : '
        || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  -- -------------------------------------------
  -- course_report
  -- Purpose : seats left and grade distribution per course
  -- Params  : p_department (IN VARCHAR2 DEFAULT NULL = all departments)
  -- Rules   : R3, R6; explicit outer cursor, inner cursor with parameter
  -- -------------------------------------------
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

END report_pkg;
/
-- 4.1: compare with the Phase 0 tuition baseline (Query 1)
SELECT s.student_id,NVL(SUM(c.credits), 0) * 150000 AS baseline,
report_pkg.tuition_for_student(s.student_id) AS from_package,
reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS formatted
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
LEFT JOIN courses c ON c.course_id  = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id
ORDER BY s.student_id;

-- 4.2 and 4.3 and all departments demonstrations
SET SERVEROUTPUT ON
EXEC report_pkg.student_transcript(1001)
EXEC report_pkg.course_report('Computer Science')
EXEC report_pkg.course_report;