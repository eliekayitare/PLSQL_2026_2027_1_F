--04_batch_and_reports.sql
-- Phase 3: Batch processing and reports
-- Author: MBABAZI KEZA Fidelis | ID: 20251SEN178

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student with enough graded courses
-- Params : p_min_graded IN NUMBER DEFAULT 1,
-- p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Rules : R7, R8, R9
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN NUMBER DEFAULT 1,
  p_changed OUT NUMBER,
  p_unchanged OUT NUMBER) IS
  v_graded NUMBER;
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  p_changed := 0;
  p_unchanged := 0;
  FOR r IN (SELECT student_id FROM students WHERE status = 'Active') LOOP
    SELECT COUNT(*) INTO v_graded FROM enrollments
     WHERE student_id = r.student_id AND score IS NOT NULL;
    IF v_graded >= p_min_graded THEN
      pr_recalculate_gpa(r.student_id, v_old, v_new);
      IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints enrollment and grade statistics per course
-- Params : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules : R6 (grade distribution)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN VARCHAR2 DEFAULT NULL) IS
  CURSOR c_courses IS
    SELECT c.course_id, c.course_code, c.course_name, c.instructor
    FROM courses c
    WHERE p_department IS NULL OR c.department = p_department
    ORDER BY c.course_code;

  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT score FROM enrollments WHERE course_id = p_course_id;

  v_course c_courses%ROWTYPE;
  v_enr c_enr%ROWTYPE;
  v_graded NUMBER; v_sum NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
  v_t_courses NUMBER := 0; v_t_graded NUMBER := 0; v_t_sum NUMBER := 0;
BEGIN
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;
    v_graded := 0; v_sum := 0; v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    OPEN c_enr(v_course.course_id);
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;
      IF v_enr.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum := v_sum + v_enr.score;
        CASE fn_letter_grade(v_enr.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE v_f := v_f + 1;
        END CASE;
      END IF;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
      || ' | Instructor: ' || NVL(v_course.instructor, 'n/a')
      || ' | Seats left: ' || fn_seats_left(v_course.course_id)
      || ' | Graded: ' || v_graded
      || ' | Avg: ' || CASE WHEN v_graded > 0 THEN TO_CHAR(ROUND(v_sum / v_graded, 2)) ELSE 'n/a' END
      || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f);

    v_t_courses := v_t_courses + 1;
    v_t_graded := v_t_graded + v_graded;
    v_t_sum := v_t_sum + v_sum;
  END LOOP;
  CLOSE c_courses;

  DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'All departments')
    || ': ' || v_t_courses || ' courses, ' || v_t_graded || ' graded, average '
    || CASE WHEN v_t_graded > 0 THEN TO_CHAR(ROUND(v_t_sum / v_t_graded, 2)) ELSE 'n/a' END);
END pr_course_report;
/

-- Tests (each batch is rolled back so the data stays unchanged)
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  v_changed NUMBER; v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min 1): changed=' || v_changed || ' unchanged=' || v_unchanged);
  ROLLBACK;
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min 3): changed=' || v_changed || ' unchanged=' || v_unchanged);
  ROLLBACK;
END;
/
