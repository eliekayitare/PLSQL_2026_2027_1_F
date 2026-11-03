-- INSY 8311 Database Development with PL/SQL
-- Assignment 4 (Project): The AUCA Registrar Module
-- Phase 3: Batch Processing and Reports with Cursors
-- Lorie Altessa UGANJE - 28820

SET SERVEROUTPUT ON;

--------------------------------------PHASE 3: BATCH AND REPORTS-----------------------------------------
-----------3.1 pr_recalculate_all_gpas---------------------------
-- A cursor FOR loop over the Active students; a scalar subquery counts
-- each student's graded courses (COUNT(score) skips NULL scores). Only
-- students with at least p_min_graded graded courses are passed to
-- pr_recalculate_gpa, and its OUT values tell whether the GPA changed.
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student with at least
--           p_min_graded graded courses and counts changed / unchanged
-- Params  : p_min_graded IN  NUMBER DEFAULT 1
--           p_changed    OUT NUMBER
--           p_unchanged  OUT NUMBER
-- Rules   : R1 (Active students only), R7 and R8 (through
--           pr_recalculate_gpa), R9
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN NUMBER DEFAULT 1,
  p_changed OUT NUMBER,
  p_unchanged OUT NUMBER
)
IS
  CURSOR c_students IS
    SELECT s.student_id,
      (SELECT COUNT(e.score)
       FROM enrollments e
       WHERE e.student_id = s.student_id) AS graded_count
    FROM students s
    WHERE s.status = 'Active'
    ORDER BY s.student_id;

  v_old_gpa students.gpa%TYPE;
  v_new_gpa students.gpa%TYPE;
BEGIN
  p_changed := 0;
  p_unchanged := 0;

  FOR r_student IN c_students LOOP
    IF r_student.graded_count >= p_min_graded THEN
      pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

      IF (v_old_gpa IS NULL AND v_new_gpa IS NOT NULL) OR v_old_gpa <> v_new_gpa THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/

-----------3.2 pr_course_report---------------------------
-- Outer explicit cursor (OPEN / FETCH / CLOSE) over the courses, ordered
-- by department so a department total can be printed whenever the
-- department changes. Inner cursor with a parameter over one course's
-- enrollments; a CASE on fn_letter_grade counts A to F, so the R6 grade
-- bands are not written a second time. Seats left come from fn_seats_left.
-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints, for each course of a department, the instructor,
--           seats left, number graded, average score and grade
--           distribution, followed by a department total line
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules   : R3 (fn_seats_left), R6 (fn_letter_grade)
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN VARCHAR2 DEFAULT NULL
)
IS
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor, department
    FROM courses
    WHERE p_department IS NULL
      OR department = p_department
    ORDER BY department, course_code;

  CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
    SELECT score
    FROM enrollments
    WHERE course_id = p_course_id;

  r_course c_courses%ROWTYPE;
  v_current_dept courses.department%TYPE;
  v_seats_left NUMBER;

  -- per course
  v_graded PLS_INTEGER;
  v_sum NUMBER;
  v_a PLS_INTEGER;
  v_b PLS_INTEGER;
  v_c PLS_INTEGER;
  v_d PLS_INTEGER;
  v_f PLS_INTEGER;

  -- per department
  v_dept_courses PLS_INTEGER := 0;
  v_dept_seats NUMBER := 0;
  v_dept_graded PLS_INTEGER := 0;
  v_dept_sum NUMBER := 0;
  v_dept_a PLS_INTEGER := 0;
  v_dept_b PLS_INTEGER := 0;
  v_dept_c PLS_INTEGER := 0;
  v_dept_d PLS_INTEGER := 0;
  v_dept_f PLS_INTEGER := 0;

  v_total_courses PLS_INTEGER := 0;

  -- Average as text, or N/A when nothing is graded
  FUNCTION fmt_avg (p_sum NUMBER, p_count PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    IF p_count = 0 THEN
      RETURN 'N/A';
    END IF;
    RETURN TO_CHAR(ROUND(p_sum / p_count, 2), 'FM990.00');
  END fmt_avg;

  -- Prints the department total line, then resets the department counters
  PROCEDURE print_dept_total IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('  ------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('  TOTAL ' || v_current_dept || ': ' || v_dept_courses || ' courses' ||
      ' | Seats left: ' || v_dept_seats ||
      ' | Graded: ' || v_dept_graded ||
      ' | Avg: ' || fmt_avg(v_dept_sum, v_dept_graded) ||
      ' | A:' || v_dept_a || ' B:' || v_dept_b || ' C:' || v_dept_c ||
      ' D:' || v_dept_d || ' F:' || v_dept_f);
    DBMS_OUTPUT.PUT_LINE(' ');

    v_dept_courses := 0;
    v_dept_seats := 0;
    v_dept_graded := 0;
    v_dept_sum := 0;
    v_dept_a := 0;
    v_dept_b := 0;
    v_dept_c := 0;
    v_dept_d := 0;
    v_dept_f := 0;
  END print_dept_total;
BEGIN
  DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: ' || NVL(p_department, 'All departments') || ' =====');

  OPEN c_courses;
  LOOP
    FETCH c_courses INTO r_course;
    EXIT WHEN c_courses%NOTFOUND;

    -- New department: close the previous one first
    IF v_current_dept IS NULL OR v_current_dept <> r_course.department THEN
      IF v_current_dept IS NOT NULL THEN
        print_dept_total;
      END IF;
      v_current_dept := r_course.department;
      DBMS_OUTPUT.PUT_LINE('== Department: ' || v_current_dept || ' ==');
    END IF;

    v_graded := 0;
    v_sum := 0;
    v_a := 0;
    v_b := 0;
    v_c := 0;
    v_d := 0;
    v_f := 0;

    FOR r_enr IN c_enrollments(r_course.course_id) LOOP
      IF r_enr.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum := v_sum + r_enr.score;

        CASE fn_letter_grade(r_enr.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE v_f := v_f + 1;
        END CASE;
      END IF;
    END LOOP;

    v_seats_left := fn_seats_left(r_course.course_id);

    DBMS_OUTPUT.PUT_LINE('  ' || r_course.course_code || ' - ' || r_course.course_name);
    DBMS_OUTPUT.PUT_LINE('    Instructor: ' || NVL(r_course.instructor, 'N/A') ||
      ' | Seats left: ' || v_seats_left ||
      ' | Graded: ' || v_graded ||
      ' | Avg: ' || fmt_avg(v_sum, v_graded) ||
      ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
      ' D:' || v_d || ' F:' || v_f);

    v_dept_courses := v_dept_courses + 1;
    v_dept_seats := v_dept_seats + NVL(v_seats_left, 0);
    v_dept_graded := v_dept_graded + v_graded;
    v_dept_sum := v_dept_sum + v_sum;
    v_dept_a := v_dept_a + v_a;
    v_dept_b := v_dept_b + v_b;
    v_dept_c := v_dept_c + v_c;
    v_dept_d := v_dept_d + v_d;
    v_dept_f := v_dept_f + v_f;
    v_total_courses := v_total_courses + 1;
  END LOOP;
  CLOSE c_courses;

  IF v_total_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No courses found for department ' || NVL(p_department, '(all)'));
  ELSE
    print_dept_total;
    IF p_department IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('Courses reported in all departments: ' || v_total_courses);
    END IF;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_courses%ISOPEN THEN
      CLOSE c_courses;
    END IF;
    DBMS_OUTPUT.PUT_LINE('pr_course_report failed: ' || SQLERRM);
END pr_course_report;
/

--------------------------------------PHASE 3: TESTS-----------------------------------------------------
-----------3.1 test---------------------------
-- First call uses the default p_min_graded (1); the OUT parameters are
-- passed by name because they come after the defaulted one. Second call
-- uses named notation p_min_graded => 3. Each call is rolled back so both
-- start from the same stored GPAs, and Phase 4 still finds the originals.
DECLARE
  v_changed NUMBER;
  v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (p_min_graded = 1): changed ' || v_changed || ', unchanged ' || v_unchanged);
  ROLLBACK;

  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (p_min_graded => 3): changed ' || v_changed || ', unchanged ' || v_unchanged);
  ROLLBACK;
END;
/

-----------3.2 test: positional notation---------------------------
BEGIN
  pr_course_report('Computer Science');
END;
/

-----------3.2 test: named notation---------------------------
BEGIN
  pr_course_report(p_department => 'English');
END;
/

-----------3.2 test: no argument (all departments)---------------------------
BEGIN
  pr_course_report;
END;
/
