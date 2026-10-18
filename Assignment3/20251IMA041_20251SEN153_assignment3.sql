-- ============================================
-- TASK A1: High-Scoring Student Ranking
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
SELECT s.first_name || ' ' || s.last_name  AS full_name,
       COUNT(e.score)                      AS graded_courses,
       ROUND(AVG(e.score), 1)              AS avg_score,
       MAX(e.score)                        AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER  BY score_rank, full_name;
-- Lists students with at least one graded enrollment whose unrounded average score is 85 or above,
-- showing graded course count, rounded average, highest score and RANK() by average (best first).
-- ============================================
-- TASK A2: Course Demand Labels (Numeric FOR Loop)
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  v_code      courses.course_code%TYPE;
  v_credits   courses.credits%TYPE;
  v_max       courses.max_students%TYPE;
  v_enrolled  NUMBER;
  v_rate      NUMBER;
  v_label     VARCHAR2(20);
  v_low       NUMBER := 0;
  v_moderate  NUMBER := 0;
  v_high      NUMBER := 0;
BEGIN
  FOR i IN 101 .. 115 LOOP
    BEGIN
      SELECT c.course_code,
             c.credits,
             c.max_students,
             (SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id)
      INTO   v_code, v_credits, v_max, v_enrolled
      FROM   courses c
      WHERE  c.course_id = i;

      v_rate := v_enrolled / NULLIF(v_max, 0) * 100;

      v_label := CASE
                   WHEN v_rate IS NULL THEN 'Unknown'
                   WHEN v_rate < 20    THEN 'Low Demand'
                   WHEN v_rate < 50    THEN 'Moderate Demand'
                   ELSE 'High Demand'
                 END;

      IF v_label = 'Low Demand' THEN
        v_low := v_low + 1;
      ELSIF v_label = 'Moderate Demand' THEN
        v_moderate := v_moderate + 1;
      ELSIF v_label = 'High Demand' THEN
        v_high := v_high + 1;
      END IF;

      DBMS_OUTPUT.PUT_LINE('Course ' || i || ' (' || v_code || ') | Credits: ' || v_credits
        || ' | Enrolled: ' || v_enrolled
        || ' | Fill rate: ' || NVL(TO_CHAR(ROUND(v_rate, 1), 'FM990.0'), 'N/A') || '%'
        || ' | ' || v_label);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course ' || i || ' not found');
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Low Demand: '      || v_low);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate);
  DBMS_OUTPUT.PUT_LINE('High Demand: '     || v_high);
END;
/
-- Loops over course_id 101 to 115, fetches each course with SELECT INTO (one row per primary key),
-- computes fill rate = enrolled / max_students * 100, labels it with CASE, counts each label with IF,
-- and prints the three counts after the loop. NULLIF prevents divide-by-zero.

-- ============================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND (Mathematics Update)
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  v_rows NUMBER;
BEGIN
  UPDATE enrollments
  SET    status = 'Completed'
  WHERE  score IS NOT NULL
  AND    course_id IN (SELECT course_id
                       FROM   courses
                       WHERE  department = 'Mathematics');

  v_rows := SQL%ROWCOUNT;

  IF SQL%FOUND THEN
    DBMS_OUTPUT.PUT_LINE(v_rows || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/
-- One UPDATE marks graded enrollments in Mathematics courses as Completed (course IDs come from a
-- subquery, not typed). SQL%FOUND and SQL%ROWCOUNT report the result. A COMMIT here would have made
-- the change permanent, so ROLLBACK is used to keep the database identical to the lab setup.

-- ============================================
-- TASK B2: SQL%NOTFOUND (Delete Enrollment)
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;

  PROCEDURE run_delete IS
  BEGIN
    DELETE FROM enrollments
    WHERE  student_id = v_student_id
    AND    course_id  = v_course_id;

    IF SQL%NOTFOUND THEN
      DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id
                           || ' in course ' || v_course_id);
    ELSE
      DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;
  END run_delete;
BEGIN
  v_student_id := 1050;
  v_course_id  := 105;
  run_delete;

  v_student_id := 1050;
  v_course_id  := 999;
  run_delete;
END;
/
-- Runs the same DELETE twice (student 1050 in course 105, then in course 999) and uses SQL%NOTFOUND
-- to print whether a row was removed. Each run ends with ROLLBACK; a COMMIT would have made the
-- delete permanent. SQL%ISOPEN is always FALSE because Oracle opens, executes and closes the implicit
-- cursor automatically before control returns to the code, so it can never be observed open.

-- ============================================
-- TASK C1: Explicit Cursor - 2024-09-01 Cohort
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_cohort IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           email,
           gpa
    FROM   students
    WHERE  enrollment_date = DATE '2024-09-01'
    ORDER  BY gpa DESC;

  v_row     c_cohort%ROWTYPE;
  v_count   NUMBER := 0;
  v_gpa_sum NUMBER := 0;
  v_gpa_cnt NUMBER := 0;
BEGIN
  OPEN c_cohort;
  LOOP
    FETCH c_cohort INTO v_row;
    EXIT WHEN c_cohort%NOTFOUND;

    v_count := v_count + 1;
    IF v_row.gpa IS NOT NULL THEN
      v_gpa_sum := v_gpa_sum + v_row.gpa;
      v_gpa_cnt := v_gpa_cnt + 1;
    END IF;

    DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_row.full_name || ' (' || v_row.student_id || ') | '
      || v_row.email || ' | GPA ' || NVL(TO_CHAR(v_row.gpa, 'FM0.0'), 'N/A'));
  END LOOP;
  CLOSE c_cohort;

  DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
  IF v_gpa_cnt > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average GPA: ' || TO_CHAR(ROUND(v_gpa_sum / v_gpa_cnt, 2), 'FM0.00'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('Average GPA: N/A');
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_cohort%ISOPEN THEN
      CLOSE c_cohort;
    END IF;
    RAISE;
END;
/
-- Explicit cursor (OPEN, FETCH, CLOSE) over the 2024-09-01 cohort ordered by GPA descending, fetched into
-- a %ROWTYPE record. Prints a numbered list, then the total and the average GPA, which is accumulated
-- inside the loop. The EXCEPTION section closes the cursor if an error occurs while it is still open.

-- ============================================
-- TASK C2: Cursor Attributes - Top 5 Earners
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_emp IS
    SELECT employee_id, first_name, last_name, salary
    FROM   employees
    ORDER  BY salary DESC;

  v_row c_emp%ROWTYPE;

  FUNCTION state_txt(p_open BOOLEAN) RETURN VARCHAR2 IS
  BEGIN
    IF p_open THEN RETURN 'OPEN'; ELSE RETURN 'CLOSED'; END IF;
  END state_txt;
BEGIN
  DBMS_OUTPUT.PUT_LINE('State before OPEN: ' || state_txt(c_emp%ISOPEN));
  OPEN c_emp;
  DBMS_OUTPUT.PUT_LINE('State after OPEN: '  || state_txt(c_emp%ISOPEN));

  LOOP
    FETCH c_emp INTO v_row;
    EXIT WHEN c_emp%NOTFOUND;

    DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_row.first_name || ' ' || v_row.last_name
                         || ' - ' || v_row.salary);

    EXIT WHEN c_emp%ROWCOUNT >= 5;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after loop: ' || c_emp%ROWCOUNT);
  CLOSE c_emp;
  DBMS_OUTPUT.PUT_LINE('State after CLOSE: ' || state_txt(c_emp%ISOPEN));
EXCEPTION
  WHEN OTHERS THEN
    IF c_emp%ISOPEN THEN
      CLOSE c_emp;
    END IF;
    RAISE;
END;
/
-- Prints the cursor state (%ISOPEN) before OPEN, after OPEN and after CLOSE, and uses %ROWCOUNT to stop
-- after the top 5 earners. %ROWCOUNT after the loop is 5, not the number of employees in the table,
-- because it only counts rows fetched so far and we exited early, so the remaining rows were never fetched.

-- ============================================
-- TASK D1: Course Roster (Parameterised Cursor)
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_roster(p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST, full_name;

  v_total  NUMBER;
  v_graded NUMBER;
  v_sum    NUMBER;
BEGIN
  FOR c IN (SELECT course_id, course_name
            FROM   courses
            WHERE  course_id IN (101, 103, 110)
            ORDER  BY course_id) LOOP

    DBMS_OUTPUT.PUT_LINE('=== ' || c.course_name || ' ===');
    v_total := 0; v_graded := 0; v_sum := 0;

    FOR r IN c_roster(c.course_id) LOOP
      v_total := v_total + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum := v_sum + r.score;
      END IF;
      DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | Score: '
        || NVL(TO_CHAR(r.score), 'Not graded') || ' | Grade: ' || NVL(r.grade, '-'));
    END LOOP;

    IF v_total = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Students: ' || v_total || ' | Graded: ' || v_graded
        || ' | Average: ' ||
        CASE WHEN v_graded > 0 THEN TO_CHAR(ROUND(v_sum / v_graded, 1)) ELSE 'N/A' END);
    END IF;
  END LOOP;
END;
/
-- A cursor with one parameter (p_course_id) returns each student's score and grade, ordered by score
-- highest first with ungraded last. A cursor FOR loop prints the roster for courses 101, 103 and 110,
-- followed by the number of students, the number graded and the average of the graded scores
-- (or "No students enrolled").

-- ============================================
-- TASK D2: Staff Above Department Average
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_dept IS
    SELECT department_name
    FROM   departments
    ORDER  BY department_name;

  CURSOR c_staff(p_department employees.department%TYPE,
                 p_min_salary employees.salary%TYPE) IS
    SELECT first_name || ' ' || last_name AS full_name,
           salary
    FROM   employees
    WHERE  department = p_department
    AND    salary > p_min_salary
    ORDER  BY salary DESC;

  v_avg       NUMBER;
  v_emp_count NUMBER;
  v_listed    NUMBER;
  v_total     NUMBER := 0;
BEGIN
  FOR d IN c_dept LOOP
    SELECT AVG(salary), COUNT(*)
    INTO   v_avg, v_emp_count
    FROM   employees
    WHERE  department = d.department_name;

    IF v_emp_count = 0 THEN
      DBMS_OUTPUT.PUT_LINE(d.department_name || ': No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE(d.department_name || ' (average salary: ' || ROUND(v_avg, 2) || ')');
      v_listed := 0;
      FOR s IN c_staff(d.department_name, v_avg) LOOP
        v_listed := v_listed + 1;
        v_total  := v_total + 1;
        DBMS_OUTPUT.PUT_LINE('  ' || s.full_name || ' | ' || s.salary
                             || ' | +' || ROUND(s.salary - v_avg, 2) || ' above average');
      END LOOP;
      IF v_listed = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  No staff above the average');
      END IF;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/
-- An outer cursor FOR loop goes through each department and computes its average salary (an aggregate
-- SELECT INTO always returns one row). A second cursor with two parameters (p_department, p_min_salary)
-- lists employees earning more than that average and how far above it they are. Departments with no
-- employees print "No staff in this department", and the total employees listed is printed at the end.

-- ============================================
-- TASK E1: SYS_REFCURSOR with Three Reports
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  TYPE t_rec IS RECORD (
    student_id      students.student_id%TYPE,
    full_name       VARCHAR2(101),
    gpa             students.gpa%TYPE,
    enrollment_date students.enrollment_date%TYPE
  );
  v_row    t_rec;
  v_cursor SYS_REFCURSOR;
  v_report VARCHAR2(20) := 'HONOURS';
BEGIN
  IF v_report = 'HONOURS' THEN
    OPEN v_cursor FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER  BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cursor FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER  BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cursor FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER  BY enrollment_date DESC;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
  END IF;

  IF v_cursor%ISOPEN THEN
    DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);
    LOOP
      FETCH v_cursor INTO v_row;
      EXIT WHEN v_cursor%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_row.student_id || ' | ' || v_row.full_name
        || ' | GPA ' || NVL(TO_CHAR(v_row.gpa, 'FM0.00'), 'N/A')
        || ' | ' || TO_CHAR(v_row.enrollment_date, 'YYYY-MM-DD'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows: ' || v_cursor%ROWCOUNT);
    CLOSE v_cursor;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF v_cursor%ISOPEN THEN
      CLOSE v_cursor;
    END IF;
    RAISE;
END;
/
-- One SYS_REFCURSOR is opened with a different query depending on v_report (HONOURS, PROBATION or
-- NEW_INTAKE), and any other value prints "Unknown report type" without opening the cursor. All three
-- reports return the same columns, so one common loop prints the rows, then the row count from
-- %ROWCOUNT, then the cursor is closed. Change v_report and rerun the block for each of the four cases.

-- ============================================
-- TASK F1: Score Curve (FOR UPDATE / WHERE CURRENT OF)
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_curve IS
    SELECT enrollment_id, student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    FOR UPDATE OF score, grade;

  v_new_score enrollments.score%TYPE;
  v_new_grade enrollments.grade%TYPE;
  v_curved    NUMBER := 0;
BEGIN
  FOR r IN c_curve LOOP
    v_new_score := LEAST(r.score + 3, 100);

    v_new_grade := CASE
                     WHEN v_new_score >= 90 THEN 'A'
                     WHEN v_new_score >= 80 THEN 'B'
                     WHEN v_new_score >= 70 THEN 'C'
                     WHEN v_new_score >= 60 THEN 'D'
                     ELSE 'F'
                   END;

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_new_grade
    WHERE  CURRENT OF c_curve;

    v_curved := v_curved + 1;

    DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': '
      || TO_CHAR(r.score, 'FM990.0#') || ' (' || r.grade || ') -> '
      || TO_CHAR(v_new_score, 'FM990.0#') || ' (' || v_new_grade || ')');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_curved);
  ROLLBACK;
END;
/
-- Applies the +3 curve (capped at 100) to graded scores below 80 in course 101 and recalculates the letter
-- grade, updating each row with WHERE CURRENT OF. Prints each change and the number curved, then ROLLBACK
-- restores the lab data (a COMMIT would have saved the curve permanently). FOR UPDATE protects against
-- another session changing or deleting these rows between our SELECT and our UPDATE (lost updates); the
-- row locks are held until the transaction ends, i.e. at COMMIT or ROLLBACK.

-- ============================================
-- TASK F1: Score Curve (FOR UPDATE / WHERE CURRENT OF)
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_curve IS
    SELECT enrollment_id, student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    FOR UPDATE OF score, grade;

  v_new_score enrollments.score%TYPE;
  v_new_grade enrollments.grade%TYPE;
  v_curved    NUMBER := 0;
BEGIN
  FOR r IN c_curve LOOP
    v_new_score := LEAST(r.score + 3, 100);

    v_new_grade := CASE
                     WHEN v_new_score >= 90 THEN 'A'
                     WHEN v_new_score >= 80 THEN 'B'
                     WHEN v_new_score >= 70 THEN 'C'
                     WHEN v_new_score >= 60 THEN 'D'
                     ELSE 'F'
                   END;

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_new_grade
    WHERE  CURRENT OF c_curve;

    v_curved := v_curved + 1;

    DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': '
      || TO_CHAR(r.score) || ' (' || r.grade || ') -> '
      || TO_CHAR(v_new_score) || ' (' || v_new_grade || ')');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_curved);
  ROLLBACK;
END;
/
-- Applies the +3 curve (capped at 100) to graded scores below 80 in course 101 and recalculates the letter
-- grade, updating each row with WHERE CURRENT OF. Prints each change and the number curved, then ROLLBACK
-- restores the lab data (a COMMIT would have saved the curve permanently). FOR UPDATE protects against
-- another session changing or deleting these rows between our SELECT and our UPDATE (lost updates); the
-- row locks are held until the transaction ends, i.e. at COMMIT or ROLLBACK.


-- ============================================
-- TASK G1: Computer Science Course Performance Report
-- Student IDs: 2025-1-SEN-153 | 2025-1-IMA-041
-- ============================================
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_course IS
    SELECT course_id, course_code, course_name, instructor, max_students
    FROM   courses
    WHERE  department = 'Computer Science'
    ORDER  BY course_code;

  CURSOR c_enr(p_course_id courses.course_id%TYPE) IS
    SELECT e.score,
           s.first_name || ' ' || s.last_name AS full_name
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id;

  v_course      c_course%ROWTYPE;
  v_enrolled    NUMBER;
  v_graded      NUMBER;
  v_min         NUMBER;
  v_max         NUMBER;
  v_sum         NUMBER;
  v_avg         NUMBER;
  v_label       VARCHAR2(20);
  v_names       VARCHAR2(4000);
  v_below       NUMBER;

  v_courses     NUMBER := 0;
  v_total_below NUMBER := 0;
  v_best_avg    NUMBER;
  v_best_code   courses.course_code%TYPE;
BEGIN
  OPEN c_course;
  LOOP
    FETCH c_course INTO v_course;
    EXIT WHEN c_course%NOTFOUND;

    v_courses  := v_courses + 1;
    v_enrolled := 0; v_graded := 0; v_sum := 0;
    v_min := NULL; v_max := NULL; v_avg := NULL;
    v_names := NULL; v_below := 0;

    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum := v_sum + r.score;
        IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
        IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
      END IF;
    END LOOP;

    IF v_graded > 0 THEN
      v_avg := v_sum / v_graded;

      FOR r IN c_enr(v_course.course_id) LOOP
        IF r.score IS NOT NULL AND r.score < v_avg THEN
          v_below := v_below + 1;
          v_names := v_names || CASE WHEN v_names IS NULL THEN '' ELSE ', ' END || r.full_name;
        END IF;
      END LOOP;
      v_total_below := v_total_below + v_below;

      IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
        v_best_avg  := v_avg;
        v_best_code := v_course.course_code;
      END IF;
    END IF;

    v_label := CASE
                 WHEN v_graded = 0 THEN 'No results yet'
                 WHEN v_avg >= 85  THEN 'Strong'
                 WHEN v_avg >= 75  THEN 'Satisfactory'
                 ELSE 'Needs Attention'
               END;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
      || ' | Instructor: ' || NVL(v_course.instructor, 'N/A'));
    DBMS_OUTPUT.PUT_LINE('  Enrolled: ' || v_enrolled || '/' || v_course.max_students
      || ' | Graded: ' || v_graded);
    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('  Min: ' || v_min || ' | Max: ' || v_max
        || ' | Avg: ' || ROUND(v_avg, 1) || ' | ' || v_label);
      DBMS_OUTPUT.PUT_LINE('  Below average (' || v_below || '): '
        || NVL(v_names, 'none'));
    ELSE
      DBMS_OUTPUT.PUT_LINE('  ' || v_label);
    END IF;
  END LOOP;
  CLOSE c_course;

  DBMS_OUTPUT.PUT_LINE('--- Summary ---');
  DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
  DBMS_OUTPUT.PUT_LINE('Highest average: ' || NVL(v_best_code, 'N/A')
    || CASE WHEN v_best_avg IS NOT NULL THEN ' (' || ROUND(v_best_avg, 1) || ')' END);
  DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
EXCEPTION
  WHEN OTHERS THEN
    IF c_course%ISOPEN THEN
      CLOSE c_course;
    END IF;
    RAISE;
END;
/
-- An explicit outer cursor (OPEN, FETCH, CLOSE) walks the Computer Science courses in course_code order.
-- For each course a parameterised inner cursor FOR loop runs twice: pass 1 counts students and computes
-- min, max and sum of scores; pass 2 (once the average is known) collects the below-average students.
-- CASE labels the course Strong (85+), Satisfactory (75 to 84.99), Needs Attention (below 75) or
-- No results yet. All figures are computed inside the loops, and the final summary shows courses
-- processed, the course with the highest average and the total below-average students.