-- =====================================================================
-- PACKAGE: report_pkg
-- Purpose: tuition calculation (R10), student transcript and
--          course report
-- Public : tuition_for_credits, tuition_for_student,
--          student_transcript, course_report
-- Author : isingizwe hugue christopher ID: 28541
-- =====================================================================
CREATE OR REPLACE PACKAGE report_pkg AS

  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

  PROCEDURE student_transcript (p_student_id IN NUMBER);

  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  ---------------------------------------------------------------------
  -- tuition_for_credits
  -- Purpose : tuition for a number of credits
  -- Params  : p_credits (IN); NULL is treated as 0
  -- Rules   : R10 (rate comes from reg_constants_pkg)
  ---------------------------------------------------------------------
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  ---------------------------------------------------------------------
  -- tuition_for_student
  -- Purpose : tuition of a student over his/her Active enrollments
  -- Params  : p_student_id (IN); 0 if the student has no Active courses
  -- Rules   : R10; calls tuition_for_credits (rate used in one place)
  ---------------------------------------------------------------------
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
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

  ---------------------------------------------------------------------
  -- student_transcript
  -- Purpose : print one line per enrolled course, then GPA, total
  --           credits and tuition
  -- Params  : p_student_id (IN)
  -- Rules   : R6 (grade), R10 (credits and tuition count Active
  --           enrollments only). Uses a cursor FOR loop.
  ---------------------------------------------------------------------
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
    v_lines   PLS_INTEGER := 0;
  BEGIN
    BEGIN
      SELECT gpa
      INTO   v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Unknown student: ' || p_student_id);
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                         || ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 9) || RPAD('Course', 32) || RPAD('Cr', 4)
                         || RPAD('Score', 12) || RPAD('Grade', 6) || 'Status');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 75, '-'));

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.status
              FROM   enrollments e
                     JOIN courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP

      DBMS_OUTPUT.PUT_LINE(
           RPAD(r.course_code, 9)
        || RPAD(SUBSTR(r.course_name, 1, 30), 32)
        || RPAD(NVL(TO_CHAR(r.credits), '-'), 4)
        || RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 12)
        || RPAD(NVL(reg_util_pkg.letter_grade(r.score), '-'), 6)
        || r.status);

      v_lines := v_lines + 1;
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + NVL(r.credits, 0);
      END IF;
    END LOOP;

    IF v_lines = 0 THEN
      DBMS_OUTPUT.PUT_LINE('(no enrollments)');
    END IF;

    DBMS_OUTPUT.PUT_LINE(RPAD('-', 75, '-'));
    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits || ' (Active enrollments)');
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
                         || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END student_transcript;

  ---------------------------------------------------------------------
  -- course_report
  -- Purpose : for each course of a department (all when NULL) print
  --           seats left and the grade distribution
  -- Params  : p_department (IN, DEFAULT NULL = all departments)
  -- Rules   : R6 (letters via reg_util_pkg.letter_grade), R3 (seats).
  --           Explicit outer cursor + parameterized inner cursor.
  --           Counts ALL enrollments of the course (same as Phase 0).
  ---------------------------------------------------------------------
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL
         OR  UPPER(department) = UPPER(TRIM(p_department))
      ORDER  BY course_code;

    CURSOR c_enr (cp_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = cp_course_id;

    v_course  c_courses%ROWTYPE;
    v_a       PLS_INTEGER;
    v_b       PLS_INTEGER;
    v_c       PLS_INTEGER;
    v_d       PLS_INTEGER;
    v_f       PLS_INTEGER;
    v_ungr    PLS_INTEGER;
    v_courses PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - department: '
                         || NVL(p_department, 'ALL'));

    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;
      v_courses := v_courses + 1;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungr := 0;

      FOR r IN c_enr(v_course.course_id) LOOP
        CASE reg_util_pkg.letter_grade(r.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE          v_ungr := v_ungr + 1;   -- NULL score = ungraded
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
                           || ' | seats left: '
                           || reg_util_pkg.seats_left(v_course.course_id));
      DBMS_OUTPUT.PUT_LINE('    A=' || v_a || '  B=' || v_b || '  C=' || v_c
                           || '  D=' || v_d || '  F=' || v_f
                           || '  Ungraded=' || v_ungr);
    END LOOP;
    CLOSE c_courses;

    IF v_courses = 0 THEN
      DBMS_OUTPUT.PUT_LINE('(no courses found)');
    END IF;
  END course_report;

END report_pkg;
/

SHOW ERRORS PACKAGE report_pkg
SHOW ERRORS PACKAGE BODY report_pkg



SET SERVEROUTPUT ON

-- Verification 1: both parts VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG'
ORDER  BY object_type;

-- Verification 2 (4.1): tuition from the package, next to the Phase 0 baseline
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                         AS full_name,
       report_pkg.tuition_for_student(s.student_id)                    AS pkg_tuition,
       (SELECT NVL(SUM(c.credits), 0) * 150000
        FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
        WHERE  e.student_id = s.student_id AND e.status = 'Active')    AS baseline_tuition
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- Verification 3 (4.2): transcript for students 1001 and 1010
BEGIN
  report_pkg.student_transcript(1001);
  DBMS_OUTPUT.PUT_LINE(' ');
  report_pkg.student_transcript(1010);
END;
/

-- Verification 4 (4.3): Computer Science report, then all departments
BEGIN
  report_pkg.course_report('Computer Science');
END;
/
BEGIN
  report_pkg.course_report;
END;
/