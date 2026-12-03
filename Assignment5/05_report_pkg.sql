-- ===========================================
-- PACKAGE : report_pkg   (Phase 4)
-- Purpose : tuition (R10), student transcript and course report
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Uses    : reg_constants_pkg, reg_util_pkg
-- Author  : Rwigamba Irakoze Corban | 20251SEN254
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

  PROCEDURE student_transcript(p_student_id IN NUMBER);

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg

CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- -------------------------------------------
  -- tuition_for_credits
  -- Purpose : tuition for a number of credits
  -- Params  : p_credits IN
  -- Rules   : R10 (credits * rate constant)
  -- -------------------------------------------
  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- -------------------------------------------
  -- tuition_for_student
  -- Purpose : tuition of one student
  -- Params  : p_student_id IN
  -- Rules   : R10, credits of Active enrollments only;
  --           calls tuition_for_credits
  -- -------------------------------------------
  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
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

  -- -------------------------------------------
  -- student_transcript
  -- Purpose : print one line per course, then GPA, credits, tuition
  -- Params  : p_student_id IN
  -- Uses    : cursor FOR loop
  -- -------------------------------------------
  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found');
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id)
     || ' (' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 8) || RPAD('Course', 32) || RPAD('Cr', 4)
     || RPAD('Score', 12) || 'Grade');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8)
    || RPAD(SUBSTR(r.course_name, 1, 30), 32)
      || RPAD(r.credits, 4)
    || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
    || NVL(reg_util_pkg.letter_grade(r.score), '-'));
      IF r.status = reg_constants_pkg.c_enroll_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
                         || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  -- -------------------------------------------
  -- course_report
  -- Purpose : seats left and grade distribution of each course
  -- Params  : p_department IN (NULL = all departments)
  -- Uses    : explicit outer cursor (OPEN/FETCH/CLOSE) and an inner
  --           cursor with a parameter; grades via letter_grade (R6)
  -- -------------------------------------------
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name, department
      FROM   courses
      WHERE  p_department IS NULL
         OR  UPPER(department) = UPPER(TRIM(p_department))
      ORDER  BY department, course_code;

    CURSOR c_enrollments (p_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id;

    v_course c_courses%ROWTYPE;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_none NUMBER;
    v_found  BOOLEAN := FALSE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Course report: ' || NVL(p_department, 'all departments'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 8) || RPAD('Department', 22) || RPAD('Seats', 7)
                         || 'A  B  C  D  F  Ungraded');

    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;
      v_found := TRUE;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_none := 0;

      FOR e IN c_enrollments(v_course.course_id) LOOP
        CASE reg_util_pkg.letter_grade(e.score)
          WHEN reg_constants_pkg.c_grade_a THEN v_a := v_a + 1;
          WHEN reg_constants_pkg.c_grade_b THEN v_b := v_b + 1;
          WHEN reg_constants_pkg.c_grade_c THEN v_c := v_c + 1;
          WHEN reg_constants_pkg.c_grade_d THEN v_d := v_d + 1;
          WHEN reg_constants_pkg.c_grade_f THEN v_f := v_f + 1;
          ELSE v_none := v_none + 1;          -- NULL score: not graded
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8)
                           || RPAD(SUBSTR(v_course.department, 1, 20), 22)
                           || RPAD(reg_util_pkg.seats_left(v_course.course_id), 7)
                           || RPAD(v_a, 3) || RPAD(v_b, 3) || RPAD(v_c, 3)
                           || RPAD(v_d, 3) || RPAD(v_f, 3) || v_none);
    END LOOP;
    CLOSE c_courses;

    IF NOT v_found THEN
      DBMS_OUTPUT.PUT_LINE('No courses found for ' || p_department);
    END IF;
  END course_report;

END report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG';

-- -------------------------------------------
-- 4.1 Compare with the Phase 0 tuition baseline
-- -------------------------------------------
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                          AS full_name,
       report_pkg.tuition_for_student(s.student_id)                     AS tuition,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_text
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- -------------------------------------------
-- 4.2 / 4.3 Reports
-- -------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  report_pkg.student_transcript(1001);
  DBMS_OUTPUT.PUT_LINE('');
  report_pkg.course_report('Computer Science');   -- must match Phase 0 query 0.2b
  DBMS_OUTPUT.PUT_LINE('');
  report_pkg.course_report;                       -- all departments
END;
/
