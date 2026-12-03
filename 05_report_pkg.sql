 -- ===========================================
-- PACKAGE : report_pkg   Phase 4
-- Purpose : tuition (R10), student transcript and course report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Author  : [Uwase cathy] | ID: [29078]
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION  tuition_for_credits (p_credits    IN NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript  (p_student_id IN NUMBER);
  PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- -----------------------------------------------------------------
  -- tuition_for_credits : credits * tuition rate. Read-only.
  -- Parameters : p_credits (IN NUMBER)
  -- Rules      : R10 (rate comes from reg_constants_pkg)
  -- -----------------------------------------------------------------
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- -----------------------------------------------------------------
  -- tuition_for_student : credits of the student's Active enrollments,
  -- priced by calling tuition_for_credits. 0 when nothing is enrolled.
  -- Parameters : p_student_id (IN NUMBER)
  -- Rules      : R10
  -- -----------------------------------------------------------------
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

  -- -----------------------------------------------------------------
  -- student_transcript : one line per course (cursor FOR loop), then GPA,
  -- total credits (Active enrollments) and tuition.
  -- Parameters : p_student_id (IN NUMBER)
  -- Rules      : R6 (letter grade computed from the score), R10
  -- -----------------------------------------------------------------
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
    v_lines   NUMBER := 0;
  BEGIN
    BEGIN
      SELECT gpa INTO v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found');
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('========== TRANSCRIPT ==========');
    DBMS_OUTPUT.PUT_LINE('Student: ' || reg_util_pkg.student_name(p_student_id) ||
                         ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE('--------------------------------');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.status
              FROM   enrollments e
                     JOIN courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      v_lines := v_lines + 1;
      DBMS_OUTPUT.PUT_LINE(
           RPAD(r.course_code, 8) || ' ' || RPAD(r.course_name, 30) ||
           ' credits: ' || r.credits ||
           ' | score: ' || NVL(TO_CHAR(r.score), 'Not graded') ||
           ' | grade: ' || NVL(reg_util_pkg.letter_grade(r.score), '-') ||
           ' | ' || r.status);
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    IF v_lines = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No enrollments');
    END IF;

    DBMS_OUTPUT.PUT_LINE('--------------------------------');
    DBMS_OUTPUT.PUT_LINE('GPA            : ' || NVL(TO_CHAR(v_gpa), 'none'));
    DBMS_OUTPUT.PUT_LINE('Total credits  : ' || v_credits || ' (Active enrollments)');
    DBMS_OUTPUT.PUT_LINE('Tuition        : ' ||
                         reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    DBMS_OUTPUT.PUT_LINE('================================');
  END student_transcript;

  -- -----------------------------------------------------------------
  -- course_report : explicit OUTER cursor over the courses (one department
  -- or all when NULL) and an INNER cursor with a parameter over each
  -- course's enrollments. Prints seats left and the grade distribution.
  -- Parameters : p_department (IN VARCHAR2 DEFAULT NULL)
  -- Rules      : R3 (seats), R6 (letter_grade)
  -- -----------------------------------------------------------------
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    -- outer cursor: the courses
    CURSOR cur_courses IS
      SELECT course_id, course_code, course_name, department, max_students
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER  BY department, course_code;

    -- inner cursor with a parameter: the enrollments of one course
    CURSOR cur_enrollments (p_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id;

    v_course   cur_courses%ROWTYPE;
    v_score    enrollments.score%TYPE;
    v_grade    VARCHAR2(2);
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_none NUMBER;
    v_found    NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('========== COURSE REPORT: ' ||
                         NVL(p_department, 'ALL DEPARTMENTS') || ' ==========');

    OPEN cur_courses;
    LOOP
      FETCH cur_courses INTO v_course;
      EXIT WHEN cur_courses%NOTFOUND;
      v_found := v_found + 1;
      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_none := 0;

      OPEN cur_enrollments(v_course.course_id);
      LOOP
        FETCH cur_enrollments INTO v_score;
        EXIT WHEN cur_enrollments%NOTFOUND;

        IF v_score IS NULL THEN
          v_none := v_none + 1;
        ELSE
          v_grade := reg_util_pkg.letter_grade(v_score);
          CASE v_grade
            WHEN 'A' THEN v_a := v_a + 1;
            WHEN 'B' THEN v_b := v_b + 1;
            WHEN 'C' THEN v_c := v_c + 1;
            WHEN 'D' THEN v_d := v_d + 1;
            ELSE          v_f := v_f + 1;
          END CASE;
        END IF;
      END LOOP;
      CLOSE cur_enrollments;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8) || ' ' ||
                           RPAD(v_course.course_name, 30) ||
                           ' [' || v_course.department || ']');
      DBMS_OUTPUT.PUT_LINE('   Max students: ' || v_course.max_students ||
                           ' | Seats left: ' ||
                           NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'n/a'));
      DBMS_OUTPUT.PUT_LINE('   Grades: A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                           ' D=' || v_d || ' F=' || v_f || ' | Ungraded=' || v_none);
    END LOOP;
    CLOSE cur_courses;

    IF v_found = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || p_department);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      -- close any cursor left open, then pass the error on to the caller
      IF cur_enrollments%ISOPEN THEN CLOSE cur_enrollments; END IF;
      IF cur_courses%ISOPEN     THEN CLOSE cur_courses;     END IF;
      RAISE;
  END course_report;

END report_pkg;
/
SHOW ERRORS

PROMPT --- 4.1 tuition_for_student in a SELECT, compared with the Phase 0 baseline ---
SELECT b.student_id,
       b.full_name,
       b.baseline_tuition,
       report_pkg.tuition_for_student(b.student_id)         AS package_tuition,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(b.student_id)) AS formatted,
       CASE WHEN b.baseline_tuition = report_pkg.tuition_for_student(b.student_id)
            THEN 'MATCH' ELSE 'DIFFERENT' END                AS check_result
FROM  (SELECT s.student_id,
              s.first_name || ' ' || s.last_name AS full_name,
              NVL(SUM(c.credits), 0) * 150000    AS baseline_tuition
       FROM   students s
              LEFT JOIN enrollments e ON e.student_id = s.student_id
                                     AND e.status = 'Active'
              LEFT JOIN courses c     ON c.course_id  = e.course_id
       WHERE  s.student_id BETWEEN 1001 AND 1010
       GROUP  BY s.student_id, s.first_name, s.last_name) b
ORDER BY b.student_id;

PROMPT --- 4.2 transcripts ---
BEGIN
  report_pkg.student_transcript(1001);
  report_pkg.student_transcript(1010);
END;
/

PROMPT --- 4.3 course report: Computer Science (compare with the Phase 0 distribution) ---
BEGIN
  report_pkg.course_report('Computer Science');
END;
/

PROMPT --- 4.3 course report: all departments ---
BEGIN
  report_pkg.course_report;
END;
/
