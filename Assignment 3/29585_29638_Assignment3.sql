SET SERVEROUTPUT ON
-- ===========================================
-- TASK A1: Top graded students with RANK()
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
-- Only graded enrollments are counted; HAVING keeps students averaging 85+.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       COUNT(*)                           AS graded_courses,
       ROUND(AVG(e.score), 1)             AS avg_score,
       MAX(e.score)                       AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER  BY score_rank;

-- ===========================================
-- TASK A2: Fill rate per course (numeric FOR loop, no cursors)
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
DECLARE
  v_code      courses.course_code%TYPE;
  v_credits   courses.credits%TYPE;
  v_max       courses.max_students%TYPE;
  v_enrolled  NUMBER;
  v_rate      NUMBER;
  v_label     VARCHAR2(20);
  v_low       NUMBER := 0;
  v_mod       NUMBER := 0;
  v_high      NUMBER := 0;
BEGIN
  FOR i IN 101..115 LOOP
    -- query 1 for this course: its details
    SELECT course_code, credits, max_students
    INTO   v_code, v_credits, v_max
    FROM   courses
    WHERE  course_id = i;
 
    -- query 2 for this course: number of enrolled students
    SELECT COUNT(*) INTO v_enrolled
    FROM   enrollments
    WHERE  course_id = i;
 
    v_rate := ROUND(v_enrolled / v_max * 100, 1);
 
    -- CASE decides the label from the fill rate
    v_label := CASE
                 WHEN v_rate < 20 THEN 'Low Demand'
                 WHEN v_rate < 50 THEN 'Moderate Demand'
                 ELSE 'High Demand'
               END;
 
    -- IF statements keep one counter per label
    IF v_label = 'Low Demand' THEN
      v_low := v_low + 1;
    ELSIF v_label = 'Moderate Demand' THEN
      v_mod := v_mod + 1;
    ELSE
      v_high := v_high + 1;
    END IF;
 
    DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
                         ' | Enrolled: ' || v_enrolled ||
                         ' | Fill rate: ' || v_rate || '% | ' || v_label);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_mod);
  DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high);
END;
/

-- ===========================================
-- TASK B1: SQL%FOUND and SQL%ROWCOUNT after an UPDATE
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
BEGIN
  -- One UPDATE; the Mathematics courses are found with a subquery (no typed IDs)
  UPDATE enrollments
  SET    status = 'Completed'
  WHERE  score IS NOT NULL
  AND    course_id IN (SELECT course_id
                       FROM   courses
                       WHERE  department = 'Mathematics');

  -- the attributes must be checked straight after the UPDATE
  IF SQL%FOUND THEN
    DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;

  -- COMMIT would have saved the update permanently for every session.
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- ===========================================
-- TASK B2 (RUN 1): SQL%NOTFOUND on DELETE - student 1050, course 999
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
-- SQL%ISOPEN is always FALSE: Oracle opens the implicit cursor, runs the
-- statement and closes it automatically, so it is never open when we test it.
DECLARE
  v_student_id enrollments.student_id%TYPE := 1050;
  v_course_id  enrollments.course_id%TYPE  := 999;
BEGIN
  DELETE FROM enrollments
  WHERE  student_id = v_student_id
  AND    course_id  = v_course_id;

  IF SQL%NOTFOUND THEN
    DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                         ' in course ' || v_course_id);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment removed');
  END IF;

  -- COMMIT would have made the deletion permanent.
  ROLLBACK;
END;
/

-- ===========================================
-- TASK B2 (RUN 2): same block with student 1050, course 105
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
DECLARE
  v_student_id enrollments.student_id%TYPE := 1050;
  v_course_id  enrollments.course_id%TYPE  := 105;
BEGIN
  DELETE FROM enrollments
  WHERE  student_id = v_student_id
  AND    course_id  = v_course_id;

  IF SQL%NOTFOUND THEN
    DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                         ' in course ' || v_course_id);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment removed');
  END IF;

  ROLLBACK;
END;
/

-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
DECLARE
  CURSOR cohort_cursor IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           email,
           gpa
    FROM   students
    WHERE  enrollment_date = DATE '2024-09-01'
    ORDER  BY gpa DESC;

  cohort_rec cohort_cursor%ROWTYPE;   -- one record that matches the cursor's columns
  v_count    NUMBER := 0;
  v_gpa_sum  NUMBER := 0;
BEGIN
  OPEN cohort_cursor;

  LOOP
    FETCH cohort_cursor INTO cohort_rec;
    EXIT WHEN cohort_cursor%NOTFOUND;

    v_count   := v_count + 1;
    v_gpa_sum := v_gpa_sum + cohort_rec.gpa;     -- running total, no AVG function

    DBMS_OUTPUT.PUT_LINE(v_count || '. ' || cohort_rec.full_name ||
                         ' (' || cohort_rec.student_id || ') | ' ||
                         cohort_rec.email || ' | GPA ' || cohort_rec.gpa);
  END LOOP;

  CLOSE cohort_cursor;

  DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Cohort average GPA: ' || ROUND(v_gpa_sum / v_count, 2));
  ELSE
    DBMS_OUTPUT.PUT_LINE('No students in this cohort');
  END IF;

EXCEPTION
  WHEN OTHERS THEN
    -- make sure the cursor is not left open after an error
    IF cohort_cursor%ISOPEN THEN
      CLOSE cohort_cursor;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/
     

 -- ===========================================
-- TASK C2: Cursor attributes %ISOPEN and %ROWCOUNT
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
-- %ROWCOUNT after the loop is 5, not 40: it only counts the rows FETCHED so far,
-- and we stop fetching after the 5th row. It says nothing about the table size.
DECLARE
  CURSOR emp_salary_cursor IS
    SELECT employee_id,
           first_name || ' ' || last_name AS full_name,
           salary
    FROM   employees
    ORDER  BY salary DESC;

  emp_rec emp_salary_cursor%ROWTYPE;
BEGIN
  IF emp_salary_cursor%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('State before OPEN: OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('State before OPEN: CLOSED');
  END IF;

  OPEN emp_salary_cursor;

  IF emp_salary_cursor%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('State after OPEN: OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('State after OPEN: CLOSED');
  END IF;

  LOOP
    FETCH emp_salary_cursor INTO emp_rec;
    EXIT WHEN emp_salary_cursor%NOTFOUND;

    -- %ROWCOUNT numbers the line (no separate counter variable)
    DBMS_OUTPUT.PUT_LINE(emp_salary_cursor%ROWCOUNT || '. ' ||
                         emp_rec.full_name || ' - ' || emp_rec.salary);

    EXIT WHEN emp_salary_cursor%ROWCOUNT >= 5;   -- %ROWCOUNT also stops the loop
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('ROWCOUNT after the loop: ' || emp_salary_cursor%ROWCOUNT);

  CLOSE emp_salary_cursor;

  IF emp_salary_cursor%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('State after CLOSE: OPEN');
  ELSE
    DBMS_OUTPUT.PUT_LINE('State after CLOSE: CLOSED');
  END IF;

EXCEPTION
  WHEN OTHERS THEN
    IF emp_salary_cursor%ISOPEN THEN
      CLOSE emp_salary_cursor;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK D1: Course roster (cursor with parameter + cursor FOR loops)
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
DECLARE
  -- parameterised cursor: one roster per course, ungraded students last
  CURSOR roster_cursor (p_course_id NUMBER) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST;

  v_total   NUMBER;
  v_graded  NUMBER;
  v_sum     NUMBER;
BEGIN
  -- outer cursor FOR loop: the three requested courses
  FOR crs IN (SELECT course_id, course_name
              FROM   courses
              WHERE  course_id IN (101, 103, 110)
              ORDER  BY course_id) LOOP

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Course: ' || crs.course_name);
    DBMS_OUTPUT.PUT_LINE('=========================');

    v_total  := 0;
    v_graded := 0;
    v_sum    := 0;

    -- inner cursor FOR loop uses the parameterised cursor
    FOR stu IN roster_cursor(crs.course_id) LOOP
      v_total := v_total + 1;

      IF stu.score IS NULL THEN
        DBMS_OUTPUT.PUT_LINE(stu.full_name || ' | Not graded');
      ELSE
        v_graded := v_graded + 1;
        v_sum    := v_sum + stu.score;
        DBMS_OUTPUT.PUT_LINE(stu.full_name || ' | ' || stu.score || ' | ' || stu.grade);
      END IF;
    END LOOP;

    IF v_total = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Students: ' || v_total || ' | Graded: ' || v_graded);
      IF v_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average of graded scores: ' || ROUND(v_sum / v_graded, 1));
      ELSE
        DBMS_OUTPUT.PUT_LINE('Average of graded scores: no graded scores yet');
      END IF;
    END IF;
  END LOOP;
END;
/



-- ===========================================
-- TASK D2: Staff above their department average (two parameters)
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
-- EMPLOYEES.department stores the department NAME, so we match on department_name.
DECLARE
  -- outer cursor over the departments
  CURSOR dept_cursor IS
    SELECT department_id, department_name
    FROM   departments
    ORDER  BY department_id;

  -- inner cursor with two parameters
  CURSOR above_avg_cursor (p_department VARCHAR2, p_min_salary NUMBER) IS
    SELECT first_name || ' ' || last_name AS full_name,
           salary
    FROM   employees
    WHERE  department = p_department
    AND    salary > p_min_salary
    ORDER  BY salary DESC;

  v_staff_count NUMBER;
  v_avg_salary  NUMBER;
  v_listed      NUMBER;
  v_total       NUMBER := 0;
BEGIN
  FOR dept_rec IN dept_cursor LOOP
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Department: ' || dept_rec.department_name);

    -- average salary of this department
    SELECT COUNT(*), NVL(AVG(salary), 0)
    INTO   v_staff_count, v_avg_salary
    FROM   employees
    WHERE  department = dept_rec.department_name;

    IF v_staff_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Average salary: ' || ROUND(v_avg_salary, 2));
      v_listed := 0;

      -- pass the department name and its average to the inner cursor
      FOR emp_rec IN above_avg_cursor(dept_rec.department_name, v_avg_salary) LOOP
        v_listed := v_listed + 1;
        v_total  := v_total + 1;
        DBMS_OUTPUT.PUT_LINE('  ' || emp_rec.full_name || ' | Salary: ' || emp_rec.salary ||
                             ' | Above average by: ' || ROUND(emp_rec.salary - v_avg_salary, 2));
      END LOOP;

      IF v_listed = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  No employee earns above the average');
      END IF;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('');
  DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/

-- ===========================================
-- TASK E1: One cursor variable, three reports
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
-- RUN FOUR TIMES: change v_report to 'HONOURS', 'PROBATION', 'NEW_INTAKE', then 'ANYTHING_ELSE'.
DECLARE
  report_cv   SYS_REFCURSOR;
  v_report    VARCHAR2(20) := 'HONOURS';
  v_known     BOOLEAN := TRUE;     -- becomes FALSE for an unknown report type

  v_id        students.student_id%TYPE;
  v_name      VARCHAR2(100);
  v_gpa       students.gpa%TYPE;
  v_enrolled  students.enrollment_date%TYPE;
BEGIN
  -- the same cursor variable is opened for a different query in each case
  IF v_report = 'HONOURS' THEN
    OPEN report_cv FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER  BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN report_cv FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER  BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN report_cv FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER  BY enrollment_date DESC;
  ELSE
    v_known := FALSE;
    DBMS_OUTPUT.PUT_LINE('Unknown report type');   -- cursor was never opened
  END IF;

  IF v_known THEN
    DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);

    -- one common loop for all three queries (same columns in each)
    LOOP
      FETCH report_cv INTO v_id, v_name, v_gpa, v_enrolled;
      EXIT WHEN report_cv%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' || v_gpa ||
                           ' | ' || TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Rows fetched: ' || report_cv%ROWCOUNT);
    CLOSE report_cv;
  END IF;

EXCEPTION
  WHEN OTHERS THEN
    IF report_cv%ISOPEN THEN
      CLOSE report_cv;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK F1: Score curve with FOR UPDATE and WHERE CURRENT OF
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
-- FOR UPDATE locks the selected rows so that no other session can change them
-- while we are working on them (it prevents lost or conflicting updates).
-- The locks are released when the transaction ends (COMMIT or ROLLBACK),
-- not when the cursor loop finishes.
DECLARE+
  CURSOR curve_cursor IS
    SELECT student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    FOR UPDATE OF score, grade;

  v_new_score enrollments.score%TYPE;
  v_new_grade enrollments.grade%TYPE;
  v_count     NUMBER := 0;
BEGIN
  FOR rec IN curve_cursor LOOP
    -- 3 extra points, never above 100
    v_new_score := LEAST(rec.score + 3, 100);

    -- letter grade with the Assignment 2 scale
    IF v_new_score >= 90 THEN
      v_new_grade := 'A';
    ELSIF v_new_score >= 80 THEN
      v_new_grade := 'B';
    ELSIF v_new_score >= 70 THEN
      v_new_grade := 'C';
    ELSIF v_new_score >= 60 THEN
      v_new_grade := 'D';
    ELSE
      v_new_grade := 'F';
    END IF;

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_new_grade
    WHERE  CURRENT OF curve_cursor;

    v_count := v_count + 1;
    DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id || ': ' || rec.score ||
                         ' (' || rec.grade || ') -> ' || v_new_score ||
                         ' (' || v_new_grade || ')');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);

  -- COMMIT would have saved the curve and released the row locks.
  ROLLBACK;
END;
/

-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: Uwamariya Henriette & Munana Leslie | ID: 29585_29638
-- ===========================================
-- No aggregate query is used: every figure is computed inside the loops.
-- The inner cursor is looped twice per course: pass 1 builds the statistics,
-- pass 2 lists the students below the average (the average is only known after pass 1).
DECLARE
  -- outer explicit cursor (OPEN / FETCH / CLOSE)
  CURSOR cs_course_cursor IS
    SELECT course_id, course_code, course_name, instructor, max_students
    FROM   courses
    WHERE  department = 'Computer Science'
    ORDER  BY course_code;

  course_rec cs_course_cursor%ROWTYPE;

  -- inner cursor with a parameter
  CURSOR enr_cursor (p_course_id NUMBER) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST;

  v_enrolled     NUMBER;
  v_graded       NUMBER;
  v_sum          NUMBER;
  v_min          NUMBER;
  v_max          NUMBER;
  v_avg          NUMBER;
  v_label        VARCHAR2(20);
  v_below        NUMBER;

  v_courses      NUMBER := 0;
  v_total_below  NUMBER := 0;
  v_best_avg     NUMBER := NULL;
  v_best_code    courses.course_code%TYPE;
BEGIN
  OPEN cs_course_cursor;

  LOOP
    FETCH cs_course_cursor INTO course_rec;
    EXIT WHEN cs_course_cursor%NOTFOUND;

    v_courses  := v_courses + 1;
    v_enrolled := 0;
    v_graded   := 0;
    v_sum      := 0;
    v_min      := NULL;
    v_max      := NULL;
    v_avg      := NULL;
    v_below    := 0;

    -- PASS 1: count students, graded students, sum, min and max
    FOR enr IN enr_cursor(course_rec.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF enr.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + enr.score;
        IF v_min IS NULL OR enr.score < v_min THEN
          v_min := enr.score;
        END IF;
        IF v_max IS NULL OR enr.score > v_max THEN
          v_max := enr.score;
        END IF;
      END IF;
    END LOOP;

    IF v_graded > 0 THEN
      v_avg := v_sum / v_graded;
    END IF;

    -- CASE label
    v_label := CASE
                 WHEN v_graded = 0 THEN 'No results yet'
                 WHEN v_avg >= 85  THEN 'Strong'
                 WHEN v_avg >= 75  THEN 'Satisfactory'
                 ELSE 'Needs Attention'
               END;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== ' || course_rec.course_code || ' - ' || course_rec.course_name || ' ===');
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || course_rec.instructor);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || course_rec.max_students);
    DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded);

    IF v_graded = 0 THEN
      DBMS_OUTPUT.PUT_LINE('Result: ' || v_label);
    ELSE
      DBMS_OUTPUT.PUT_LINE('Min: ' || v_min || ' | Max: ' || v_max ||
                           ' | Average: ' || ROUND(v_avg, 2));
      DBMS_OUTPUT.PUT_LINE('Result: ' || v_label);
      DBMS_OUTPUT.PUT_LINE('Students below the course average:');

      -- PASS 2: now that the average is known, list the students below it
      FOR enr IN enr_cursor(course_rec.course_id) LOOP
        IF enr.score IS NOT NULL AND enr.score < v_avg THEN
          v_below := v_below + 1;
          DBMS_OUTPUT.PUT_LINE('   - ' || enr.full_name || ' (' || enr.score || ')');
        END IF;
      END LOOP;

      IF v_below = 0 THEN
        DBMS_OUTPUT.PUT_LINE('   (none)');
      END IF;

      v_total_below := v_total_below + v_below;

      -- remember the course with the highest average
      IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
        v_best_avg  := v_avg;
        v_best_code := course_rec.course_code;
      END IF;
    END IF;
  END LOOP;

  CLOSE cs_course_cursor;

  DBMS_OUTPUT.PUT_LINE('');
  DBMS_OUTPUT.PUT_LINE('========== SUMMARY ==========');
  DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
  IF v_best_avg IS NOT NULL THEN
    DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' (' || ROUND(v_best_avg, 2) || ')');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Highest average: no graded courses');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);

EXCEPTION
  WHEN OTHERS THEN
    IF cs_course_cursor%ISOPEN THEN
      CLOSE cs_course_cursor;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/
