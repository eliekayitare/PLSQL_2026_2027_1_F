Section A: Recap of Previous Chapters
-- TASK A1: Top graded students ranked by average score

-- Approach: join students to their enrollments, keep only graded rows (WHERE),
-- group per student, keep averages >= 85 (HAVING), then rank with RANK().
-- RANK() is evaluated after GROUP BY/HAVING, so it ranks only the surviving students.
SELECT s.first_name || ' ' || s.last_name        AS full_name,
       COUNT(e.score)                            AS graded_courses,
       ROUND(AVG(e.score), 1)                    AS avg_score,
       MAX(e.score)                              AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC)  AS score_rank
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER  BY score_rank;


-- TASK A2: Course fill rate with CASE and IF counters

SET SERVEROUTPUT ON
DECLARE
  v_code      courses.course_code%TYPE;
  v_credits   courses.credits%TYPE;
  v_max       courses.max_students%TYPE;
  v_enrolled  PLS_INTEGER;
  v_rate      NUMBER(5,1);
  v_label     VARCHAR2(20);
  v_low       PLS_INTEGER := 0;   -- counters, one per label
  v_moderate  PLS_INTEGER := 0;
  v_high      PLS_INTEGER := 0;
BEGIN
  FOR i IN 101 .. 115 LOOP
    -- Query 1: course details (single row, so SELECT INTO is safe)
    SELECT course_code, credits, max_students
    INTO   v_code, v_credits, v_max
    FROM   courses WHERE course_id = i;

    -- Query 2: how many students are enrolled in this course
    SELECT COUNT(*) INTO v_enrolled
    FROM   enrollments WHERE course_id = i;

    v_rate := ROUND(v_enrolled / v_max * 100, 1);

    -- CASE picks the label from the fill rate
    v_label := CASE WHEN v_rate < 20 THEN 'Low Demand'
                    WHEN v_rate < 50 THEN 'Moderate Demand'
                    ELSE 'High Demand' END;

    -- IF/ELSIF updates the matching counter
    IF    v_label = 'Low Demand'      THEN v_low      := v_low + 1;
    ELSIF v_label = 'Moderate Demand' THEN v_moderate := v_moderate + 1;
    ELSE                                   v_high     := v_high + 1;
    END IF;

    DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
      ' | Enrolled: ' || v_enrolled || '/' || v_max ||
      ' | Fill: ' || v_rate || '% | ' || v_label);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate);
  DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high);
END;
/
3.
-- TASK B1: Implicit cursor attributes after an UPDATE

SET SERVEROUTPUT ON
BEGIN
  -- One UPDATE for all graded enrollments in Mathematics courses.
  -- The subquery finds the course IDs, so none are typed by hand.
  UPDATE enrollments
  SET    status = 'Completed'
  WHERE  score IS NOT NULL
  AND    course_id IN (SELECT course_id
                       FROM   courses
                       WHERE  department = 'Mathematics');

  -- Check the implicit cursor right away, before any other SQL statement
  -- resets SQL%FOUND and SQL%ROWCOUNT.
  IF SQL%FOUND THEN
    DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;

  -- COMMIT would have made the update permanent and released the row locks.
  -- ROLLBACK undoes it so the lab data stays unchanged for the other tasks.
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/
4.

-- TASK B2: Implicit cursor
SET SERVEROUTPUT ON
DECLARE
  v_student_id enrollments.student_id%TYPE := 105;  -- RUN 1: 1050 / 999 | RUN 2: 1050 / 105
  v_course_id  enrollments.course_id%TYPE  := 999;
BEGIN
  -- Delete the enrollment that matches BOTH the student and the course.
  DELETE FROM enrollments
  WHERE  student_id = v_student_id
  AND    course_id  = v_course_id;

  -- SQL%NOTFOUND is TRUE when the DELETE affected zero rows.
  IF SQL%NOTFOUND THEN
    DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                         ' in course ' || v_course_id);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment removed');
  END IF;

  -- ROLLBACK restores the deleted row (COMMIT would have kept the deletion).
  ROLLBACK;

  -- Why SQL%ISOPEN is always FALSE: Oracle opens an implicit cursor, executes the
  -- statement and closes the cursor automatically. By the time our code can
  -- test it, the cursor is already closed, so SQL%ISOPEN is always FALSE.
END;
/


-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE

SET SERVEROUTPUT ON
DECLARE
  -- Cursor over the 2024-09-01 cohort, best GPA first.
  -- The alias full_name becomes a field name in the %ROWTYPE record.
  CURSOR c_cohort IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           email,
           gpa
    FROM   students
    WHERE  enrollment_date = DATE '2024-09-01'
    ORDER  BY gpa DESC;

  v_stu      c_cohort%ROWTYPE;      -- one record that matches the cursor columns
  v_count    PLS_INTEGER := 0;      -- running total of students
  v_gpa_sum  NUMBER      := 0;      -- running total of GPA (used instead of AVG)
BEGIN
  OPEN c_cohort;
  LOOP
    FETCH c_cohort INTO v_stu;
    EXIT WHEN c_cohort%NOTFOUND;    -- stop when the fetch returns no row

    v_count   := v_count + 1;
    v_gpa_sum := v_gpa_sum + v_stu.gpa;

    DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_stu.full_name || ' (' ||
      v_stu.student_id || ') | ' || v_stu.email ||
      ' | GPA ' || TO_CHAR(v_stu.gpa, 'FM0.0'));
  END LOOP;
  CLOSE c_cohort;

  -- Guard against dividing by zero if the cohort is empty
  IF v_count = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No students found in this cohort');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Average GPA: ' || ROUND(v_gpa_sum / v_count, 2));
  END IF;

EXCEPTION
  WHEN OTHERS THEN
    -- Close the cursor if an error happened while it was open
    IF c_cohort%ISOPEN THEN CLOSE c_cohort; END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/


-- TASK C2: Cursor attributes %ISOPEN and %ROWCOUNT

SET SERVEROUTPUT ON
DECLARE
  CURSOR c_emp IS
    SELECT first_name || ' ' || last_name AS full_name, salary
    FROM   employees
    ORDER  BY salary DESC;

  v_emp c_emp%ROWTYPE;

  -- Small helper: DBMS_OUTPUT cannot print a BOOLEAN directly,
  -- so we convert the %ISOPEN result to text.
  FUNCTION state_text (p_open BOOLEAN) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE WHEN p_open THEN 'OPEN' ELSE 'CLOSED' END;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before OPEN: ' || state_text(c_emp%ISOPEN));
  OPEN c_emp;
  DBMS_OUTPUT.PUT_LINE('After OPEN: '  || state_text(c_emp%ISOPEN));

  LOOP
    FETCH c_emp INTO v_emp;
    EXIT WHEN c_emp%NOTFOUND;       -- safety if the table has fewer than 5 rows

    -- %ROWCOUNT = number of rows fetched so far, so it numbers each line
    DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.full_name ||
                         ' - ' || v_emp.salary);

    EXIT WHEN c_emp%ROWCOUNT = 5;   -- %ROWCOUNT also stops the loop at 5 rows
  END LOOP;

  -- Why this is not the table size: %ROWCOUNT counts only the rows FETCHED
  -- so far. We stopped after 5 fetches, so it shows 5, not the 40 employees.
  DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after loop: ' || c_emp%ROWCOUNT);

  CLOSE c_emp;
  DBMS_OUTPUT.PUT_LINE('After CLOSE: ' || state_text(c_emp%ISOPEN));

EXCEPTION
  WHEN OTHERS THEN
    IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

7.
-- TASK D1: Course roster with a parameterised cursor and cursor FOR loop

SET SERVEROUTPUT ON
DECLARE
  -- One cursor definition reused for every course through the parameter.
  -- NULLS LAST puts ungraded students at the bottom.
  CURSOR c_roster (p_course_id enrollments.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST;

  -- The three course IDs to process, held in a small collection
  TYPE t_ids IS TABLE OF courses.course_id%TYPE;
  v_ids      t_ids := t_ids(101, 103, 110);

  v_name     courses.course_name%TYPE;
  v_total    PLS_INTEGER;     -- students in the course
  v_graded   PLS_INTEGER;     -- students with a score
  v_sum      NUMBER;          -- sum of graded scores (for the average)
BEGIN
  FOR i IN 1 .. v_ids.COUNT LOOP
    -- Reset the counters for each course
    v_total := 0;  v_graded := 0;  v_sum := 0;

    SELECT course_name INTO v_name FROM courses WHERE course_id = v_ids(i);
    DBMS_OUTPUT.PUT_LINE('=== ' || v_name || ' (Course ' || v_ids(i) || ') ===');

    -- Cursor FOR loop: opens, fetches and closes automatically
    FOR r IN c_roster(v_ids(i)) LOOP
      v_total := v_total + 1;

      IF r.score IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | Not graded');
      ELSE
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | ' || r.score || ' | ' || r.grade);
      END IF;
    END LOOP;

    IF v_total = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Students: ' || v_total || ' | Graded: ' || v_graded ||
        ' | Average: ' ||
        CASE WHEN v_graded = 0 THEN 'N/A'
             ELSE TO_CHAR(ROUND(v_sum / v_graded, 1)) END);
    END IF;
  END LOOP;
END;
/

8.

-- TASK D2: Nested cursors with parameters (two-parameter cursor)

SET SERVEROUTPUT ON
DECLARE
  -- Inner cursor with TWO parameters. EMPLOYEES stores the department NAME
  -- (not an ID), so the filter compares names.
  CURSOR c_staff (p_department employees.department%TYPE,
                  p_min_salary employees.salary%TYPE) IS
    SELECT first_name || ' ' || last_name AS full_name, salary
    FROM   employees
    WHERE  department = p_department
    AND    salary > p_min_salary
    ORDER  BY salary DESC;

  v_avg      NUMBER;
  v_dept_cnt PLS_INTEGER;        -- employees listed in the current department
  v_total    PLS_INTEGER := 0;   -- employees listed across all departments
BEGIN
  -- Outer cursor FOR loop over every department
  FOR d IN (SELECT department_name FROM departments
            ORDER BY department_name) LOOP

    DBMS_OUTPUT.PUT_LINE('--- ' || d.department_name || ' ---');

    -- AVG returns NULL (not an error) when the department has no employees
    SELECT AVG(salary) INTO v_avg
    FROM   employees
    WHERE  department = d.department_name;

    IF v_avg IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('  No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Average salary: ' || ROUND(v_avg, 2));
      v_dept_cnt := 0;

      -- The department's average is passed in as p_min_salary
      FOR e IN c_staff(d.department_name, v_avg) LOOP
        v_dept_cnt := v_dept_cnt + 1;
        v_total    := v_total + 1;
        DBMS_OUTPUT.PUT_LINE('  ' || e.full_name || ' | Salary: ' || e.salary ||
                             ' | Above average by ' || ROUND(e.salary - v_avg, 2));
      END LOOP;

      IF v_dept_cnt = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  No employee earns above the average');
      END IF;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/


-- TASK E1: Cursor variable (SYS_REFCURSOR) with three reports

SET SERVEROUTPUT ON
DECLARE
  v_cur     SYS_REFCURSOR;              -- weak cursor variable, no query attached yet
  v_report  VARCHAR2(20) := 'HONOURS';  -- CHANGE per run: HONOURS / PROBATION / NEW_INTAKE / anything else

  -- A weak REF CURSOR has no fixed row shape, so we define a record that
  -- matches the four columns every query below returns (same order and types).
  TYPE t_student IS RECORD (
    student_id      students.student_id%TYPE,
    full_name       VARCHAR2(101),
    gpa             students.gpa%TYPE,
    enrollment_date students.enrollment_date%TYPE
  );
  v_stu t_student;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);

  -- Open the SAME variable for a DIFFERENT query depending on the report type
  IF v_report = 'HONOURS' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER  BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER  BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN v_cur FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER  BY enrollment_date DESC;
  ELSE
    -- Invalid type: the cursor is never opened
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
  END IF;

  -- One common loop for all three reports. It only runs if a branch opened the cursor.
  IF v_cur%ISOPEN THEN
    LOOP
      FETCH v_cur INTO v_stu;
      EXIT WHEN v_cur%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_stu.student_id || ' | ' || v_stu.full_name ||
        ' | GPA ' || TO_CHAR(v_stu.gpa, 'FM0.0') ||
        ' | Enrolled ' || TO_CHAR(v_stu.enrollment_date, 'YYYY-MM-DD'));
    END LOOP;

    -- %ROWCOUNT must be read BEFORE CLOSE (afterwards the cursor is closed)
    DBMS_OUTPUT.PUT_LINE('Rows fetched: ' || v_cur%ROWCOUNT);
    CLOSE v_cur;
  END IF;

EXCEPTION
  WHEN OTHERS THEN
    IF v_cur%ISOPEN THEN CLOSE v_cur; END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- TASK F1: FOR UPDATE and WHERE CURRENT OF (score curve, course 101)
SELECT student_id, score, grade FROM enrollments
   WHERE course_id = 101 AND score IS NOT NULL AND score < 80 ORDER BY student_id;
   
SET SERVEROUTPUT ON
DECLARE
  -- Graded enrollments of course 101 scoring below 80.
  -- FOR UPDATE OF score, grade locks these rows and names the columns we will change.
  CURSOR c_curve IS
    SELECT student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    ORDER  BY student_id
    FOR UPDATE OF score, grade;

  v_new_score enrollments.score%TYPE;
  v_new_grade enrollments.grade%TYPE;
  v_count     PLS_INTEGER := 0;   -- number of enrollments curved
BEGIN
  -- Cursor FOR loop: opens, fetches and closes the cursor automatically
  FOR r IN c_curve LOOP
    -- Add 3 points, capped at 100 (LEAST keeps the lower of the two values)
    v_new_score := LEAST(r.score + 3, 100);

    -- Recalculate the letter grade with the Assignment 2 scale
    v_new_grade := CASE WHEN v_new_score >= 90 THEN 'A'
                        WHEN v_new_score >= 80 THEN 'B'
                        WHEN v_new_score >= 70 THEN 'C'
                        WHEN v_new_score >= 60 THEN 'D'
                        ELSE 'F' END;

    -- Update exactly the row the loop is currently on
    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_new_grade
    WHERE CURRENT OF c_curve;

    v_count := v_count + 1;
    DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' || r.score || ' (' ||
                         r.grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);

  -- COMMIT would have saved the curved scores permanently.
  -- ROLLBACK restores the original data so the lab database stays unchanged.
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');

  -- What FOR UPDATE protects against: while we read and change these rows, it locks
  -- them so no other session can update or delete them. This prevents lost updates
  -- (another user overwriting our curve, or us overwriting theirs) between our read
  -- and our write. The locks are released when the transaction ends, i.e. at the
  -- COMMIT or ROLLBACK, not when the cursor closes.
END;
/

-- ===========================================
-- TASK G1: Computer Science Course Performance Report

SET SERVEROUTPUT ON
DECLARE
  -- OUTER explicit cursor: Computer Science courses in course_code order.
  -- (COURSES.department stores the department NAME.)
  CURSOR c_course IS
    SELECT course_id, course_code, course_name, instructor, max_students
    FROM   courses
    WHERE  department = 'Computer Science'
    ORDER  BY course_code;

  v_course c_course%ROWTYPE;

  -- INNER cursor with a parameter: every enrollment of one course
  CURSOR c_enr (p_course_id enrollments.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY full_name;

  -- Per-course figures (reset for every course)
  v_enrolled  PLS_INTEGER;
  v_graded    PLS_INTEGER;
  v_sum       NUMBER;
  v_min       NUMBER;
  v_max       NUMBER;
  v_avg       NUMBER;
  v_label     VARCHAR2(20);
  v_below     PLS_INTEGER;

  -- Summary figures (kept across all courses)
  v_courses     PLS_INTEGER := 0;
  v_below_total PLS_INTEGER := 0;
  v_best_avg    NUMBER;                       -- NULL until a graded course is found
  v_best_code   courses.course_code%TYPE;
  v_best_name   courses.course_name%TYPE;
BEGIN
  OPEN c_course;
  LOOP
    FETCH c_course INTO v_course;
    EXIT WHEN c_course%NOTFOUND;

    v_courses  := v_courses + 1;
    v_enrolled := 0;  v_graded := 0;  v_sum := 0;
    v_min := NULL;    v_max := NULL;  v_avg := NULL;  v_below := 0;

    -- PASS 1: cursor FOR loop collects count, min, max and sum
    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
        IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
      END IF;
    END LOOP;

    -- Average is only known after pass 1 (guard against dividing by zero)
    IF v_graded > 0 THEN v_avg := v_sum / v_graded; END IF;

    -- CASE labels the course; NULL average means nothing is graded
    v_label := CASE WHEN v_avg IS NULL THEN 'No results yet'
                    WHEN v_avg >= 85   THEN 'Strong'
                    WHEN v_avg >= 75   THEN 'Satisfactory'
                    ELSE 'Needs Attention' END;

    -- Remember the course with the highest average
    IF v_avg IS NOT NULL AND (v_best_avg IS NULL OR v_avg > v_best_avg) THEN
      v_best_avg  := v_avg;
      v_best_code := v_course.course_code;
      v_best_name := v_course.course_name;
    END IF;

    DBMS_OUTPUT.PUT_LINE('=== ' || v_course.course_code || ' - ' || v_course.course_name || ' ===');
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
    DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded);
    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('Min: ' || v_min || ' | Max: ' || v_max ||
                           ' | Average: ' || ROUND(v_avg, 2));
    ELSE
      DBMS_OUTPUT.PUT_LINE('Min / Max / Average: N/A');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);

    -- PASS 2: same parameterised cursor, now that the average is known
    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('Students below the course average:');
      FOR r IN c_enr(v_course.course_id) LOOP
        IF r.score IS NOT NULL AND r.score < v_avg THEN
          v_below       := v_below + 1;
          v_below_total := v_below_total + 1;
          DBMS_OUTPUT.PUT_LINE('   - ' || r.full_name || ' (' || r.score || ')');
        END IF;
      END LOOP;
      IF v_below = 0 THEN DBMS_OUTPUT.PUT_LINE('   None'); END IF;
    END IF;
    DBMS_OUTPUT.PUT_LINE('');
  END LOOP;
  CLOSE c_course;

  -- Summary after the last course
  DBMS_OUTPUT.PUT_LINE('########## SUMMARY ##########');
  DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
  IF v_best_avg IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('Highest average: N/A (no graded course)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' - ' || v_best_name ||
                         ' (' || ROUND(v_best_avg, 2) || ')');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_below_total);

EXCEPTION
  WHEN OTHERS THEN
    -- The outer cursor must be closed if an error occurs while it is open
    IF c_course%ISOPEN THEN CLOSE c_course; END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

SELECT COUNT(*) AS total_rows, COUNT(score) AS graded_rows,
       MIN(score) AS lowest, MAX(score) AS highest,
       ROUND(AVG(score), 1) AS overall_avg
FROM   enrollments;

-- Does the join to students match?
SELECT COUNT(*) FROM enrollments e JOIN students s ON s.student_id = e.student_id;

-- Student averages without the 85 cutoff
SELECT s.student_id, COUNT(e.score) AS graded, ROUND(AVG(e.score), 1) AS avg_score
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id
ORDER  BY avg_score DESC
FETCH FIRST 10 ROWS ONLY;

