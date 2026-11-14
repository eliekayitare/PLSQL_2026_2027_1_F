-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : Recalculates the GPA of every Active student who has enough graded
--           courses, and counts how many GPAs changed and how many stayed the same.
-- Params  : p_min_graded IN NUMBER DEFAULT 1, p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Rules   : R7, R8 (through pr_recalculate_gpa), R9
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
) IS
  v_graded NUMBER;
  v_old    NUMBER;
  v_new    NUMBER;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;

  FOR rec IN (SELECT student_id
              FROM   students
              WHERE  status = 'Active') LOOP

    SELECT COUNT(score)
    INTO   v_graded
    FROM   enrollments
    WHERE  student_id = rec.student_id;

    IF v_graded >= p_min_graded THEN
      pr_recalculate_gpa(rec.student_id, v_old, v_new);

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
-- Purpose : Prints a report per course (instructor, seats left, graded count,
--           average score, grade distribution) and a department total.
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules   : R3 (seats), R6 (letter grades), R9
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN VARCHAR2 DEFAULT NULL
) IS
  -- outer cursor: the courses of the department
  CURSOR c_courses IS
    SELECT course_id,
           course_code,
           course_name,
           instructor
    FROM   courses
    WHERE  p_department IS NULL
       OR  UPPER(department) = UPPER(p_department)
    ORDER  BY course_code;

  -- inner cursor with a parameter: the enrollments of one course
  CURSOR c_enr (p_course_id NUMBER) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id;

  v_course  c_courses%ROWTYPE;
  v_enr     c_enr%ROWTYPE;

  v_graded  NUMBER;
  v_sum     NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

  t_courses NUMBER := 0;
  t_graded  NUMBER := 0;
  t_sum     NUMBER := 0;
  t_a NUMBER := 0; t_b NUMBER := 0; t_c NUMBER := 0;
  t_d NUMBER := 0; t_f NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 60, '='));

  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;

    v_graded := 0; v_sum := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    OPEN c_enr(v_course.course_id);
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;

      IF v_enr.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + v_enr.score;

        CASE fn_letter_grade(v_enr.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE          v_f := v_f + 1;
        END CASE;
      END IF;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('  Instructor : ' || NVL(TO_CHAR(v_course.instructor), 'Not assigned'));
    DBMS_OUTPUT.PUT_LINE('  Seats left : ' || fn_seats_left(v_course.course_id));
    DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded
        || ' | Average: ' || NVL(TO_CHAR(ROUND(v_sum / NULLIF(v_graded, 0), 2), 'FM990.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('  Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c
                         || ' D=' || v_d || ' F=' || v_f);
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 60, '-'));

    t_courses := t_courses + 1;
    t_graded  := t_graded + v_graded;
    t_sum     := t_sum + v_sum;
    t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
    t_d := t_d + v_d; t_f := t_f + v_f;
  END LOOP;
  CLOSE c_courses;

  DBMS_OUTPUT.PUT_LINE('TOTAL (' || NVL(p_department, 'All departments') || '): '
      || t_courses || ' courses | graded: ' || t_graded
      || ' | average: ' || NVL(TO_CHAR(ROUND(t_sum / NULLIF(t_graded, 0), 2), 'FM990.00'), 'n/a')
      || ' | A=' || t_a || ' B=' || t_b || ' C=' || t_c || ' D=' || t_d || ' F=' || t_f);
END pr_course_report;
/