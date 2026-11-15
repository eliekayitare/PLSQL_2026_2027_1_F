-- =====================================================================
-- FILE    : 04_batch_and_reports.sql
-- PHASE   : 3 - Batch processing and reports with cursors (20 points)
-- PROJECT : Assignment 4 - AUCA Registrar Module
-- COURSE  : INSY 8311 - Database Development with PL/SQL
-- AUTHOR  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- SUMMARY : pr_recalculate_all_gpas loops over the Active students with a
--           cursor FOR loop and counts changed and unchanged GPAs.
--           pr_course_report uses an explicit outer cursor (OPEN, FETCH,
--           CLOSE) and a parameterised inner cursor to print one report
--           per course, then a department total.
-- RUN     : Run Script (F5) after 03_procedures.sql.
-- =====================================================================
SET SERVEROUTPUT ON

-- ============================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student who has at
--           least p_min_graded graded courses
-- Params  : p_min_graded IN  NUMBER DEFAULT 1
--           p_changed    OUT NUMBER (GPAs that changed)
--           p_unchanged  OUT NUMBER (GPAs that stayed the same)
-- Returns : the two counts
-- Rules   : R7, R8
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
) IS
  CURSOR c_active_students IS
    SELECT student_id
      FROM students
     WHERE status = 'Active';

  v_graded NUMBER;
  v_old    students.gpa%TYPE;
  v_new    students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;

  FOR s IN c_active_students LOOP
    SELECT COUNT(score)
      INTO v_graded
      FROM enrollments
     WHERE student_id = s.student_id;

    IF v_graded >= p_min_graded THEN
      pr_recalculate_gpa(s.student_id, v_old, v_new);

      IF NVL(v_new, -1) <> NVL(v_old, -1) THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/

-- ============================================
-- PROCEDURE: pr_course_report
-- Purpose : prints one line block per course of a department, then a
--           department total
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Returns : printed output (DBMS_OUTPUT)
-- Rules   : R6 (grade distribution uses fn_letter_grade)
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN VARCHAR2 DEFAULT NULL
) IS
  -- Outer explicit cursor: the courses of one department (NULL = all)
  CURSOR c_courses (cp_department VARCHAR2) IS
    SELECT c.course_id,
           c.course_code,
           c.course_name,
           NVL(c.instructor, 'Not assigned') AS instructor_name
      FROM courses c
     WHERE cp_department IS NULL
        OR c.department = cp_department
     ORDER BY c.course_code;

  -- Inner cursor with a parameter: the scored enrollments of one course
  CURSOR c_scores (p_course_id NUMBER) IS
    SELECT score
      FROM enrollments
     WHERE course_id = p_course_id
       AND score IS NOT NULL;

  r_course      c_courses%ROWTYPE;
  v_courses     NUMBER := 0;
  v_graded      NUMBER;
  v_total       NUMBER;
  v_avg         NUMBER;
  v_a NUMBER;
  v_b NUMBER;
  v_c NUMBER;
  v_d NUMBER;
  v_f NUMBER;

  v_dept_graded NUMBER := 0;
  v_dept_total  NUMBER := 0;
  v_dept_a      NUMBER := 0;
  v_dept_b      NUMBER := 0;
  v_dept_c      NUMBER := 0;
  v_dept_d      NUMBER := 0;
  v_dept_f      NUMBER := 0;
  v_dept_avg    NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Course report: '
                       || NVL(p_department, 'All departments') || ' ===');

  OPEN c_courses(p_department);
  LOOP
    FETCH c_courses INTO r_course;
    EXIT WHEN c_courses%NOTFOUND;

    v_courses := v_courses + 1;
    v_graded  := 0;
    v_total   := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    -- Inner loop: one pass over this course's scores, counting grades with CASE
    FOR g IN c_scores(r_course.course_id) LOOP
      v_graded := v_graded + 1;
      v_total  := v_total + g.score;

      CASE fn_letter_grade(g.score)
        WHEN 'A' THEN v_a := v_a + 1;
        WHEN 'B' THEN v_b := v_b + 1;
        WHEN 'C' THEN v_c := v_c + 1;
        WHEN 'D' THEN v_d := v_d + 1;
        ELSE          v_f := v_f + 1;
      END CASE;
    END LOOP;

    v_avg := CASE WHEN v_graded > 0 THEN ROUND(v_total / v_graded, 2) END;

    DBMS_OUTPUT.PUT_LINE(r_course.course_code || ' ' || r_course.course_name
                         || ' | Instructor: ' || r_course.instructor_name);
    DBMS_OUTPUT.PUT_LINE('   Seats left: '
                         || NVL(TO_CHAR(fn_seats_left(r_course.course_id)), 'N/A')
                         || ' | Graded: ' || v_graded
                         || ' | Average: ' || NVL(TO_CHAR(v_avg), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('   Grades  A: ' || v_a || '  B: ' || v_b
                         || '  C: ' || v_c || '  D: ' || v_d || '  F: ' || v_f);

    v_dept_graded := v_dept_graded + v_graded;
    v_dept_total  := v_dept_total + v_total;
    v_dept_a := v_dept_a + v_a;
    v_dept_b := v_dept_b + v_b;
    v_dept_c := v_dept_c + v_c;
    v_dept_d := v_dept_d + v_d;
    v_dept_f := v_dept_f + v_f;
  END LOOP;
  CLOSE c_courses;

  IF v_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No courses found for '
                         || NVL(p_department, 'the database') || '.');
  END IF;

  v_dept_avg := CASE WHEN v_dept_graded > 0
                     THEN ROUND(v_dept_total / v_dept_graded, 2) END;

  DBMS_OUTPUT.PUT_LINE('--- Department total: ' || v_courses || ' courses | Graded: '
                       || v_dept_graded || ' | Average: '
                       || NVL(TO_CHAR(v_dept_avg), 'N/A'));
  DBMS_OUTPUT.PUT_LINE('    Grades  A: ' || v_dept_a || '  B: ' || v_dept_b
                       || '  C: ' || v_dept_c || '  D: ' || v_dept_d
                       || '  F: ' || v_dept_f);
END pr_course_report;
/

-- =====================================================================
-- TESTS. Everything below is undone at the end.
-- =====================================================================

-- TEST 3.1: batch GPA recalculation, once with the default and once with
-- named notation. The second run starts from the GPAs the first run changed.
-- OUT parameters are named in the default call, because the first positional
-- parameter is the IN parameter with a default.
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min 1): changed = ' || v_changed
                       || ', unchanged = ' || v_unchanged);

  pr_recalculate_all_gpas(p_min_graded => 3,
                          p_changed    => v_changed,
                          p_unchanged  => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min 3):   changed = ' || v_changed
                       || ', unchanged = ' || v_unchanged);
END;
/

-- TEST 3.2: course reports with positional, named and no argument
BEGIN
  pr_course_report('Computer Science');          -- positional notation
  pr_course_report(p_department => 'English');   -- named notation
  pr_course_report;                              -- no argument: all departments
END;
/

ROLLBACK;
