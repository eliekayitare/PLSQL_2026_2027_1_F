SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 120
SET LINESIZE 220

-- ===========================================================
-- PACKAGE : report_pkg
-- Purpose : transcripts, course reports and tuition (R3, R6, R10)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Private : none - every routine is called from outside the
--           package; the two tuition routines are pure functions
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================================
CREATE OR REPLACE PACKAGE report_pkg AS

  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

  PROCEDURE student_transcript(p_student_id IN NUMBER);

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- =========================================================
  -- FUNCTION: tuition_for_credits
  -- Purpose : apply the single tuition rate to a credit count
  -- Params  : p_credits IN NUMBER - number of credits
  -- Returns : NUMBER, credits * c_tuition_per_credit
  -- Rules   : R10; no DML, so it can be called from SQL
  -- =========================================================
  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, reg_constants_pkg.c_zero) *
           reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- =========================================================
  -- FUNCTION: tuition_for_student
  -- Purpose : tuition over the student's Active enrollments
  -- Params  : p_student_id IN NUMBER - the student ID
  -- Returns : NUMBER, zero when there are no Active enrollments
  -- Rules   : R10; calls tuition_for_credits, never repeats the
  --           rate, and performs no DML
  -- =========================================================
  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), reg_constants_pkg.c_zero)
    INTO   v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
      AND  e.status = reg_constants_pkg.c_enrollment_status_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- =========================================================
  -- PROCEDURE: student_transcript
  -- Purpose : print one line per course and a summary line
  -- Params  : p_student_id IN NUMBER - the student ID
  -- Returns : none (DBMS_OUTPUT only)
  -- Rules   : R6, R7, R10; uses reg_util_pkg for name, grade and
  --           the formatted tuition
  -- =========================================================
  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    CURSOR c_enrollments IS
      SELECT c.course_code, c.course_name, c.credits, e.score
      FROM   enrollments e
      JOIN   courses c ON c.course_id = e.course_id
      WHERE  e.student_id = p_student_id
      ORDER  BY c.course_code;

    v_gpa         students.gpa%TYPE;
    v_total_credits NUMBER;
  BEGIN
    BEGIN
      SELECT gpa
      INTO   v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_gpa := NULL;
    END;

    SELECT NVL(SUM(c.credits), reg_constants_pkg.c_zero)
    INTO   v_total_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
      AND  e.status = reg_constants_pkg.c_enrollment_status_active;

    DBMS_OUTPUT.PUT_LINE('Transcript for ' ||
                         reg_util_pkg.student_name(p_student_id) ||
                         ' (ID ' || p_student_id || ')');

    FOR r_enroll IN c_enrollments LOOP
      DBMS_OUTPUT.PUT_LINE(
        RPAD(r_enroll.course_code, 10) ||
        RPAD(r_enroll.course_name, 32) ||
        ' cr ' || LPAD(r_enroll.credits, 2) ||
        ' | score ' ||
        RPAD(NVL(TO_CHAR(r_enroll.score), reg_constants_pkg.c_not_graded), 11) ||
        ' | grade ' ||
        NVL(reg_util_pkg.letter_grade(r_enroll.score),
            reg_constants_pkg.c_not_available));
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
      'GPA: ' || NVL(TO_CHAR(v_gpa, 'FM990.00'), reg_constants_pkg.c_not_available) ||
      ' | Total credits: ' || v_total_credits ||
      ' | Tuition: ' ||
      reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  -- =========================================================
  -- PROCEDURE: course_report
  -- Purpose : print seats and grade counts for each course
  -- Params  : p_department IN VARCHAR2 DEFAULT NULL - department
  --           name, or NULL for every department
  -- Returns : none (DBMS_OUTPUT only)
  -- Rules   : R3, R6; explicit outer cursor with OPEN/FETCH/CLOSE
  --           and a parameterized inner cursor; grades come from
  --           reg_util_pkg.letter_grade, not from the stored grade
  -- =========================================================
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER  BY course_code;

    CURSOR c_enrollments(p_course_id IN NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id;

    r_course c_courses%ROWTYPE;
    r_enroll c_enrollments%ROWTYPE;

    v_a PLS_INTEGER;
    v_b PLS_INTEGER;
    v_c PLS_INTEGER;
    v_d PLS_INTEGER;
    v_f PLS_INTEGER;
    v_ungraded PLS_INTEGER;
  BEGIN
    OPEN c_courses;

    LOOP
      FETCH c_courses INTO r_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0;
      v_b := 0;
      v_c := 0;
      v_d := 0;
      v_f := 0;
      v_ungraded := 0;

      OPEN c_enrollments(r_course.course_id);

      LOOP
        FETCH c_enrollments INTO r_enroll;
        EXIT WHEN c_enrollments%NOTFOUND;

        CASE reg_util_pkg.letter_grade(r_enroll.score)
          WHEN reg_constants_pkg.c_letter_a THEN v_a := v_a + 1;
          WHEN reg_constants_pkg.c_letter_b THEN v_b := v_b + 1;
          WHEN reg_constants_pkg.c_letter_c THEN v_c := v_c + 1;
          WHEN reg_constants_pkg.c_letter_d THEN v_d := v_d + 1;
          WHEN reg_constants_pkg.c_letter_f THEN v_f := v_f + 1;
          ELSE v_ungraded := v_ungraded + 1;
        END CASE;
      END LOOP;

      CLOSE c_enrollments;

      DBMS_OUTPUT.PUT_LINE(
        RPAD(r_course.course_code, 10) ||
        RPAD(r_course.course_name, 32) ||
        ' | seats left ' ||
        LPAD(NVL(TO_CHAR(reg_util_pkg.seats_left(r_course.course_id)),
                 reg_constants_pkg.c_not_available), 3) ||
        ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
        ' D:' || v_d || ' F:' || v_f ||
        ' | ungraded:' || v_ungraded);
    END LOOP;

    CLOSE c_courses;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_courses%ISOPEN THEN
        CLOSE c_courses;
      END IF;
      IF c_enrollments%ISOPEN THEN
        CLOSE c_enrollments;
      END IF;
      RAISE;
  END course_report;

END report_pkg;
/

-- Tuition from the package, compared with the Phase 0 baseline.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       report_pkg.tuition_for_student(s.student_id) AS tuition,
       reg_util_pkg.format_rwf(
         report_pkg.tuition_for_student(s.student_id)) AS tuition_text
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- Short demonstrations of the two report procedures.
BEGIN
  report_pkg.student_transcript(1010);
  report_pkg.course_report('Computer Science');
END;
/
