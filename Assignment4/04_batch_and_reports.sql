--============================================================
-- Phase 3: Batch processing and reports with cursors
-- ============================================================
SET SERVEROUTPUT ON
 
-- ============================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student that has
--            at least p_min_graded graded courses
-- Params   : p_min_graded IN  NUMBER DEFAULT 1
--            p_changed    OUT NUMBER   (GPAs that changed)
--            p_unchanged  OUT NUMBER   (GPAs that stayed the same)
-- Rules    : R1 (Active only), R7, R8, R9
-- Author   : Karinijabo Lynda | ID: 20251IMA041
-- ============================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
) IS
  c_active_status CONSTANT students.status%TYPE := 'Active';
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;
 
  FOR r IN (SELECT s.student_id
            FROM   students s
            WHERE  s.status = c_active_status
            AND   (SELECT COUNT(*)
                   FROM   enrollments e
                   WHERE  e.student_id = s.student_id
                   AND    e.score IS NOT NULL) >= p_min_graded
            ORDER BY s.student_id)
  LOOP
    pr_recalculate_gpa(r.student_id, v_old, v_new);
    IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
      p_changed := p_changed + 1;
    ELSE
      p_unchanged := p_unchanged + 1;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/
-- ============================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints, per course, seats left, graded count, average and
--            A/B/C/D/F distribution, then a department total
-- Params   : p_department IN courses.department%TYPE DEFAULT NULL
--            (NULL = all departments)
-- Rules    : R3 (seats), R6 (letters), R9
-- Author   : Karinijabo Lynda / 20251IMA041
-- ============================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN courses.department%TYPE DEFAULT NULL
) IS
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL OR department = p_department
    ORDER BY course_code;
 
  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id;
 
  v_course c_courses%ROWTYPE;
  v_grade  VARCHAR2(1);
  v_graded NUMBER;
  v_sum    NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
 
  v_tot_courses NUMBER := 0;
  v_tot_enrol   NUMBER := 0;
  v_tot_graded  NUMBER := 0;
  v_enrol       NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
  DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
 
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;
 
    v_graded := 0; v_sum := 0; v_enrol := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
 
    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrol := v_enrol + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        v_grade  := fn_letter_grade(r.score);
        CASE v_grade
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE          v_f := v_f + 1;
        END CASE;
      END IF;
    END LOOP;
 
    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name ||
                         ' | Instructor: ' || NVL(v_course.instructor, 'n/a'));
    DBMS_OUTPUT.PUT_LINE('   Seats left: ' || fn_seats_left(v_course.course_id) ||
                         ' | Graded: ' || v_graded ||
                         ' | Average: ' ||
                         CASE WHEN v_graded = 0 THEN 'n/a'
                              ELSE TO_CHAR(ROUND(v_sum / v_graded, 2)) END);
    DBMS_OUTPUT.PUT_LINE('   Grades  A:' || v_a || '  B:' || v_b || '  C:' || v_c ||
                         '  D:' || v_d || '  F:' || v_f);
 
    v_tot_courses := v_tot_courses + 1;
    v_tot_enrol   := v_tot_enrol + v_enrol;
    v_tot_graded  := v_tot_graded + v_graded;
  END LOOP;
  CLOSE c_courses;
 
  DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'All departments') ||
                       ': ' || v_tot_courses || ' courses, ' ||
                       v_tot_enrol || ' enrollments, ' ||
                       v_tot_graded || ' graded');
END pr_course_report;
/
-- ------------------------------------------------------------
-- 3.1 Calls: default vs named notation (rolled back after each
--     call so both calls start from the same data)
-- ------------------------------------------------------------
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min graded 1) -> changed: ' || v_changed ||
                       ', unchanged: ' || v_unchanged);
  ROLLBACK;
 
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min graded 3)   -> changed: ' || v_changed ||
                       ', unchanged: ' || v_unchanged);
  ROLLBACK;
END;
/
-- ------------------------------------------------------------
-- 3.2 Calls: positional, named, and no argument
-- ------------------------------------------------------------
BEGIN
  pr_course_report('Computer Science');          -- positional
  pr_course_report(p_department => 'English');  -- named
  pr_course_report;                              -- no argument
END;
/