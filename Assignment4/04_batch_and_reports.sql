-- ============================================================
-- SCRIPT : 04_batch_and_reports.sql  (Phase 3)
-- Author : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 100

-- ============================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of all Active students that have
--           at least p_min_graded graded courses
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed    OUT NUMBER,
--           p_unchanged  OUT NUMBER
-- Rules   : R7, R8, R9 (via pr_recalculate_gpa)
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
)
IS
  v_graded NUMBER;
  v_old    students.gpa%TYPE;
  v_new    students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;

  FOR r IN (SELECT student_id
            FROM   students
            WHERE  status = 'Active'
            ORDER  BY student_id)
  LOOP
    SELECT COUNT(*)
    INTO   v_graded
    FROM   enrollments
    WHERE  student_id = r.student_id
    AND    score IS NOT NULL;

    IF v_graded >= p_min_graded THEN
      pr_recalculate_gpa(r.student_id, v_old, v_new);
      IF NVL(v_old, -1) = NVL(v_new, -1) THEN
        p_unchanged := p_unchanged + 1;
      ELSE
        p_changed := p_changed + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/

-- ============================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a report per course (instructor, seats left,
--           graded count, average, A-F distribution) + total line
-- Params  : p_department IN courses.department%TYPE
--           DEFAULT NULL (NULL = all departments)
-- Rules   : R3, R6 (via fn_seats_left / fn_letter_grade), R9
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN courses.department%TYPE DEFAULT NULL
)
IS
  CURSOR c_courses IS
    SELECT c.course_id, c.course_code, c.course_name,
           NVL(c.instructor, 'Not assigned') AS instructor
    FROM   courses c
    WHERE  p_department IS NULL
       OR  c.department = p_department
    ORDER  BY c.course_code;

  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id;

  v_course  c_courses%ROWTYPE;
  v_graded  NUMBER;
  v_sum     NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
  t_courses NUMBER := 0;
  t_graded  NUMBER := 0;
  t_sum     NUMBER := 0;
  t_a NUMBER := 0; t_b NUMBER := 0; t_c NUMBER := 0; t_d NUMBER := 0; t_f NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS') || ' ===');

  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;

    v_graded := 0; v_sum := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    FOR r IN c_enr(v_course.course_id) LOOP
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        CASE fn_letter_grade(r.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE          v_f := v_f + 1;
        END CASE;
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
      || ' | Instructor: ' || v_course.instructor
      || ' | Seats left: ' || fn_seats_left(v_course.course_id)
      || ' | Graded: ' || v_graded
      || ' | Avg: ' || CASE WHEN v_graded > 0 THEN TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') ELSE 'n/a' END
      || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c || ' D=' || v_d || ' F=' || v_f);

    t_courses := t_courses + 1;
    t_graded  := t_graded + v_graded;
    t_sum     := t_sum + v_sum;
    t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
    t_d := t_d + v_d; t_f := t_f + v_f;
  END LOOP;
  CLOSE c_courses;

  DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL DEPARTMENTS')
    || ' | Courses: ' || t_courses
    || ' | Graded: ' || t_graded
    || ' | Avg: ' || CASE WHEN t_graded > 0 THEN TO_CHAR(ROUND(t_sum / t_graded, 2), 'FM990.00') ELSE 'n/a' END
    || ' | A=' || t_a || ' B=' || t_b || ' C=' || t_c || ' D=' || t_d || ' F=' || t_f);
END pr_course_report;
/

-- ------------------------------------------------------------
-- Tests (each followed by ROLLBACK so the data stays untouched
-- for Phase 4 and both runs start from the same stored GPAs)
-- ------------------------------------------------------------
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  -- default p_min_graded (=1): OUT parameters passed by name
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed=' || v_changed || ', unchanged=' || v_unchanged);
  ROLLBACK;

  -- named notation with p_min_graded => 3
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min 3 graded)  : changed=' || v_changed || ', unchanged=' || v_unchanged);
  ROLLBACK;
END;
/

BEGIN
  pr_course_report('Computer Science');            -- positional
  pr_course_report(p_department => 'English');     -- named
  pr_course_report;                                -- no argument
END;
/
