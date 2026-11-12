-- ============================================================
-- 04_batch_and_reports.sql   (Phase 3: Batch processing and reports)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- ============================================================
SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student that has at least
--            p_min_graded graded courses, and counts what changed
-- Params   : p_min_graded IN  NUMBER DEFAULT 1
--            p_changed    OUT NUMBER   (GPAs that changed)
--            p_unchanged  OUT NUMBER   (GPAs that stayed the same)
-- Rules    : R7, R8, R9
-- Author   : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
)
IS
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;

  -- Cursor FOR loop: opens, fetches and closes the cursor automatically.
  -- The scalar subquery counts each student's graded courses (score not NULL).
  FOR stu IN (SELECT s.student_id,
                     (SELECT COUNT(e.score)
                      FROM   enrollments e
                      WHERE  e.student_id = s.student_id) AS graded_count
              FROM   students s
              WHERE  s.status = 'Active'
              ORDER  BY s.student_id) LOOP

    IF stu.graded_count >= p_min_graded THEN
      pr_recalculate_gpa(stu.student_id, v_old, v_new);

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
-- Purpose  : prints a report per course (seats, graded count, average,
--            grade distribution) and a department total
-- Params   : p_department IN courses.department%TYPE DEFAULT NULL
--            (NULL = all departments)
-- Rules    : R3 (via fn_seats_left), R6 (via fn_letter_grade)
-- Author   : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN courses.department%TYPE DEFAULT NULL
)
IS
  -- Outer EXPLICIT cursor: the courses of the department (all if p_department is NULL)
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL OR department = p_department
    ORDER  BY course_code;

  -- Inner cursor WITH A PARAMETER: the enrollments of one course
  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id;

  v_course c_courses%ROWTYPE;

  -- per-course counters
  v_graded NUMBER;
  v_sum    NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

  -- department totals
  t_courses NUMBER := 0;
  t_graded  NUMBER := 0;
  t_sum     NUMBER := 0;
  t_a NUMBER := 0; t_b NUMBER := 0; t_c NUMBER := 0; t_d NUMBER := 0; t_f NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('==================================================');
  DBMS_OUTPUT.PUT_LINE(' COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
  DBMS_OUTPUT.PUT_LINE('==================================================');

  OPEN c_courses;                                  
  LOOP
    FETCH c_courses INTO v_course;                 
    EXIT WHEN c_courses%NOTFOUND;

    v_graded := 0; v_sum := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    -- Inner loop over this course's enrollments
    FOR enr IN c_enr(v_course.course_id) LOOP
      IF enr.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + enr.score;

        CASE fn_letter_grade(enr.score)            -- R6 grade, counted with CASE
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE NULL;
        END CASE;
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('  Instructor : ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('  Seats left : ' || fn_seats_left(v_course.course_id));
    DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded
                         || ' | Average: '
                         || CASE WHEN v_graded = 0 THEN 'n/a'
                                 ELSE TO_CHAR(ROUND(v_sum / v_graded, 2), 'FM990.00') END);
    DBMS_OUTPUT.PUT_LINE('  Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c
                         || ' D=' || v_d || ' F=' || v_f);
    DBMS_OUTPUT.PUT_LINE('  --------------------------------------------');

    -- add this course to the department totals
    t_courses := t_courses + 1;
    t_graded  := t_graded + v_graded;
    t_sum     := t_sum + v_sum;
    t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
    t_d := t_d + v_d; t_f := t_f + v_f;
  END LOOP;
  CLOSE c_courses;                                 -- step 4: CLOSE

  IF t_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No courses found for this department.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('TOTAL (' || NVL(p_department, 'ALL DEPARTMENTS') || '): '
                         || t_courses || ' course(s), ' || t_graded || ' graded, average '
                         || CASE WHEN t_graded = 0 THEN 'n/a'
                                 ELSE TO_CHAR(ROUND(t_sum / t_graded, 2), 'FM990.00') END
                         || ' | A=' || t_a || ' B=' || t_b || ' C=' || t_c
                         || ' D=' || t_d || ' F=' || t_f);
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_courses%ISOPEN THEN
      CLOSE c_courses;                             -- never leave a cursor open
    END IF;
    RAISE;                                         -- tell the caller; no hidden errors
END pr_course_report;
/

-- Compile check
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_name;

-- ------------------------------------------------------------
-- TESTS for 3.1
-- ROLLBACK after each call: (1) so the second call starts from the same data as the
-- first, and (2) so the stored GPAs are still the originals for the Phase 4 test.
-- ------------------------------------------------------------
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  -- Call 1: default p_min_graded (1). OUT parameters passed by NAME because the
  -- defaulted parameter before them is skipped.
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Call 1 (default, min graded = 1): changed = ' || v_changed
                       || ', unchanged = ' || v_unchanged);
  ROLLBACK;
END;
/

DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  -- Call 2: named notation, at least 3 graded courses
  pr_recalculate_all_gpas(p_min_graded => 3,
                          p_changed    => v_changed,
                          p_unchanged  => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Call 2 (p_min_graded => 3): changed = ' || v_changed
                       || ', unchanged = ' || v_unchanged);
  ROLLBACK;
END;
/

-- ------------------------------------------------------------
-- TESTS for 3.2
-- ------------------------------------------------------------
BEGIN
  pr_course_report('Computer Science');            
END;
/

BEGIN
  pr_course_report(p_department => 'English');      
END;
/

BEGIN
  pr_course_report;                                 
END;
/
