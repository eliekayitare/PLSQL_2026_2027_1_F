-- INSY 8311 Database Development with PL/SQL
-- Assignment 3: Cursors and Advanced Data Processing (Group Assignment)
-- Group: Lorie Altessa UGANJE (28820) | INEMA SENTAMA Laure (28954)
-- Schema: lecturer @ XEPDB1 (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS)

-- DBMS_OUTPUT only shows text when server output is switched on.
SET SERVEROUTPUT ON;

--------------------------------------SECTION A-------------------------------------------------------------

-- ===========================================
-- TASK A1: Top students by average score (plain SQL)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Joined STUDENTS to ENROLLMENTS, kept graded rows with WHERE score IS NOT
--   NULL, grouped by student, filtered with HAVING AVG(score) >= 85, and
--   ranked the remaining groups with RANK() OVER (ORDER BY AVG(score) DESC).
--
-- WHERE e.score IS NOT NULL keeps only graded enrollments, so COUNT, AVG
-- and MAX are all calculated over graded courses only.
-- HAVING filters the groups after aggregation (AVG >= 85).
-- RANK() is an analytic function evaluated after GROUP BY/HAVING, so it
-- ranks only the students that survived the HAVING filter. Ties share a
-- rank and the next rank is skipped (1, 2, 2, 4 ...).
SELECT s.first_name || ' ' || s.last_name        AS full_name,
       COUNT(e.score)                            AS graded_courses,
       ROUND(AVG(e.score), 1)                    AS avg_score,
       MAX(e.score)                              AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC)  AS score_rank
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank, full_name;

-- ===========================================
-- TASK A2: Course demand with a numeric FOR loop (no cursors)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   A numeric FOR loop over 101..115 runs two SELECT INTO statements per
--   course (course details and an enrollment COUNT). A searched CASE assigns
--   the demand label from the unrounded fill rate, and IF/ELSIF keeps one
--   counter per label.
--
-- The numeric FOR loop walks course_id 101..115. For each id, one
-- SELECT INTO reads the course row and a second SELECT INTO counts its
-- enrollments (COUNT(*) always returns one row, never NO_DATA_FOUND).
-- The label is chosen from the unrounded fill rate so a value such as
-- 19.96% is not pushed into the next band by rounding; the rounded value
-- is only used for display.
-- The inner BEGIN/EXCEPTION block lets the loop continue if an id in the
-- range does not exist.
DECLARE
  v_course_code  courses.course_code%TYPE;
  v_credits      courses.credits%TYPE;
  v_max_students courses.max_students%TYPE;
  v_enrolled     NUMBER;
  v_fill_rate    NUMBER;
  v_label        VARCHAR2(20);
  v_low_count    PLS_INTEGER := 0;
  v_mod_count    PLS_INTEGER := 0;
  v_high_count   PLS_INTEGER := 0;
BEGIN
  FOR i IN 101 .. 115 LOOP
    BEGIN
      SELECT course_code, credits, max_students
      INTO   v_course_code, v_credits, v_max_students
      FROM   courses
      WHERE  course_id = i;

      SELECT COUNT(*)
      INTO   v_enrolled
      FROM   enrollments
      WHERE  course_id = i;

      v_fill_rate := v_enrolled / v_max_students * 100;

      v_label := CASE
                   WHEN v_fill_rate < 20 THEN 'Low Demand'
                   WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                   ELSE 'High Demand'
                 END;

      -- IF statements keep a running total for each label.
      IF v_label = 'Low Demand' THEN
        v_low_count := v_low_count + 1;
      ELSIF v_label = 'Moderate Demand' THEN
        v_mod_count := v_mod_count + 1;
      ELSE
        v_high_count := v_high_count + 1;
      END IF;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course_code, 10) ||
        ' | Credits: ' || v_credits ||
        ' | Enrolled: ' || LPAD(v_enrolled, 2) || '/' || v_max_students ||
        ' | Fill: ' || TO_CHAR(ROUND(v_fill_rate, 1), 'FM990.0') || '%' ||
        ' | ' || v_label);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course ' || i || ' does not exist, skipped');
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Low Demand courses:      ' || v_low_count);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand courses: ' || v_mod_count);
  DBMS_OUTPUT.PUT_LINE('High Demand courses:     ' || v_high_count);
END;
/

--------------------------------------SECTION B-------------------------------------------------------------

-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   One UPDATE with an IN subquery on COURSES.department. SQL%ROWCOUNT is
--   saved straight after the UPDATE and SQL%FOUND decides which message to
--   print, then ROLLBACK.
--
-- One UPDATE changes every graded enrollment in a Mathematics course.
-- The course ids are found with a subquery on COURSES.department, so no
-- id is typed by hand.
-- SQL% attributes always describe the MOST RECENT implicit SQL statement,
-- so they are read immediately after the UPDATE, before any other SQL.
-- ROLLBACK undoes the update. A COMMIT here would instead make the new
-- 'Completed' statuses permanent and visible to every other session.
DECLARE
  v_rows NUMBER;
BEGIN
  UPDATE enrollments
  SET    status = 'Completed'
  WHERE  score IS NOT NULL
  AND    course_id IN (SELECT course_id
                       FROM   courses
                       WHERE  department = 'Mathematics');

  v_rows := SQL%ROWCOUNT;   -- captured straight away

  IF SQL%FOUND THEN
    DBMS_OUTPUT.PUT_LINE(v_rows || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- ===========================================
-- TASK B2: SQL%NOTFOUND (run 1: student 1050, course 999)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   DELETE filtered by two %TYPE variables, with SQL%NOTFOUND choosing the
--   message. The block is run twice (course 999, then course 105), each
--   ending in ROLLBACK.
--
-- SQL%NOTFOUND is TRUE when the DELETE touched zero rows. Course 999 does
-- not exist, so this run prints the "No enrollment found" message.
-- Why SQL%ISOPEN is always FALSE: Oracle opens the implicit cursor itself
-- for the DML statement and closes it automatically as soon as the
-- statement finishes, so by the time our code can test it, it is closed.
-- ROLLBACK keeps the lab data intact. COMMIT would make the deletion
-- permanent (the enrollment row would be gone for good).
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

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- ===========================================
-- TASK B2: SQL%NOTFOUND (run 2: student 1050, course 105)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Same DELETE block as run 1, now with course 105 where student 1050 is
--   enrolled, so a row is deleted and SQL%NOTFOUND is FALSE. Ends with
--   ROLLBACK so the row is restored.
--
-- Same block with course 105, where student 1050 is enrolled, so the
-- DELETE removes a row and SQL%NOTFOUND is FALSE.
-- ROLLBACK restores the row; COMMIT would have deleted it permanently.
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
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

--------------------------------------SECTION C-------------------------------------------------------------

-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Explicit cursor with OPEN, a basic LOOP with FETCH and EXIT WHEN
--   %NOTFOUND, and CLOSE. The record is declared as c_cohort%ROWTYPE.
--   A running sum and count produce the average GPA without AVG.
--
-- c_cohort returns the 2024-09-01 cohort, best GPA first.
-- r_student is declared with c_cohort%ROWTYPE, so it has exactly the four
-- fields the cursor selects (student_id, full_name, email, gpa).
-- The average GPA is built inside the loop (running sum / count) instead
-- of with AVG. Students with a NULL GPA are listed but not averaged.
-- The EXCEPTION section closes the cursor if an error happens while it
-- is still open, then re-raises the error.
DECLARE
  CURSOR c_cohort IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           email,
           gpa
    FROM   students
    WHERE  enrollment_date = DATE '2024-09-01'
    ORDER BY gpa DESC NULLS LAST;

  r_student   c_cohort%ROWTYPE;
  v_count     PLS_INTEGER := 0;
  v_gpa_count PLS_INTEGER := 0;
  v_gpa_sum   NUMBER      := 0;
BEGIN
  OPEN c_cohort;
  LOOP
    FETCH c_cohort INTO r_student;
    EXIT WHEN c_cohort%NOTFOUND;

    v_count := v_count + 1;
    IF r_student.gpa IS NOT NULL THEN
      v_gpa_sum   := v_gpa_sum + r_student.gpa;
      v_gpa_count := v_gpa_count + 1;
    END IF;

    DBMS_OUTPUT.PUT_LINE(v_count || '. ' || r_student.full_name ||
      ' (' || r_student.student_id || ') | ' || r_student.email ||
      ' | GPA ' || NVL(TO_CHAR(r_student.gpa, 'FM90.0'), 'N/A'));
  END LOOP;
  CLOSE c_cohort;

  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
  IF v_gpa_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Cohort average GPA: ' ||
      TO_CHAR(v_gpa_sum / v_gpa_count, 'FM90.00'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('Cohort average GPA: N/A');
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_cohort%ISOPEN THEN
      CLOSE c_cohort;
    END IF;
    RAISE;
END;
/

-- ===========================================
-- TASK C2: Cursor Attributes (%ISOPEN, %ROWCOUNT)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   %ISOPEN is printed before OPEN, after OPEN and after CLOSE. %ROWCOUNT
--   both numbers each line and stops the loop at 5, and it is printed
--   before CLOSE.
--
-- %ISOPEN is printed before OPEN, after OPEN and after CLOSE.
-- %ROWCOUNT is the number of rows fetched SO FAR, so it numbers each line
-- and stops the loop at 5 - no separate counter is needed.
-- Why %ROWCOUNT after the loop is 5 and not 40: %ROWCOUNT does not count
-- the rows in the table or in the result set; it only counts how many
-- rows this cursor has FETCHED. We stopped fetching after 5 rows, so the
-- remaining 35 rows were never fetched and are not counted.
-- %ROWCOUNT is read before CLOSE because reading it on a closed cursor
-- raises INVALID_CURSOR.
DECLARE
  CURSOR c_top_paid IS
    SELECT employee_id,
           first_name || ' ' || last_name AS full_name,
           department,
           salary
    FROM   employees
    ORDER BY salary DESC;

  r_emp c_top_paid%ROWTYPE;

  -- %ISOPEN is a BOOLEAN, which PUT_LINE cannot print, so this local
  -- procedure tests it with IF and prints OPEN or CLOSED.
  PROCEDURE print_state (p_when VARCHAR2) IS
  BEGIN
    IF c_top_paid%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE(p_when || ': cursor is OPEN');
    ELSE
      DBMS_OUTPUT.PUT_LINE(p_when || ': cursor is CLOSED');
    END IF;
  END print_state;
BEGIN
  print_state('Before OPEN ');

  OPEN c_top_paid;
  print_state('After OPEN  ');

  LOOP
    FETCH c_top_paid INTO r_emp;
    EXIT WHEN c_top_paid%NOTFOUND;

    DBMS_OUTPUT.PUT_LINE(c_top_paid%ROWCOUNT || '. ' || r_emp.full_name ||
      ' (' || r_emp.department || ') - ' ||
      TO_CHAR(r_emp.salary, 'FM999,999,990.00'));

    EXIT WHEN c_top_paid%ROWCOUNT >= 5;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after loop: ' || c_top_paid%ROWCOUNT);

  CLOSE c_top_paid;
  print_state('After CLOSE ');
EXCEPTION
  WHEN OTHERS THEN
    IF c_top_paid%ISOPEN THEN
      CLOSE c_top_paid;
    END IF;
    RAISE;
END;
/

--------------------------------------SECTION D-------------------------------------------------------------

-- ===========================================
-- TASK D1: Course Roster (cursor with a parameter + cursor FOR loop)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Parameterised cursor c_roster(p_course_id) processed with a cursor FOR
--   loop for each of the three course ids. Counters inside the loop give
--   the student count, the graded count and the average.
--
-- c_roster takes p_course_id, so the same cursor is reused for each course.
-- NULLS LAST puts ungraded students at the bottom of the list.
-- The cursor FOR loop opens, fetches and closes the cursor automatically.
-- The three course ids from the task are kept in a small collection.
-- The course name comes from COURSES by primary key (exactly one row).
DECLARE
  TYPE t_course_ids IS TABLE OF courses.course_id%TYPE;
  v_course_ids  t_course_ids := t_course_ids(101, 103, 110);

  CURSOR c_roster (p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER BY e.score DESC NULLS LAST, full_name;

  v_course_name courses.course_name%TYPE;
  v_students    PLS_INTEGER;
  v_graded      PLS_INTEGER;
  v_score_sum   NUMBER;
BEGIN
  FOR i IN 1 .. v_course_ids.COUNT LOOP
    SELECT course_name
    INTO   v_course_name
    FROM   courses
    WHERE  course_id = v_course_ids(i);

    DBMS_OUTPUT.PUT_LINE('=== ' || v_course_ids(i) || ' - ' || v_course_name || ' ===');

    v_students  := 0;
    v_graded    := 0;
    v_score_sum := 0;

    FOR r IN c_roster(v_course_ids(i)) LOOP
      v_students := v_students + 1;

      IF r.score IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 25) || ' Not graded');
      ELSE
        v_graded    := v_graded + 1;
        v_score_sum := v_score_sum + r.score;
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.full_name, 25) || ' ' ||
          TO_CHAR(r.score, 'FM990.0') || ' (' || NVL(r.grade, '-') || ')');
      END IF;
    END LOOP;

    IF v_students = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Students: ' || v_students ||
        ' | Graded: ' || v_graded ||
        ' | Average: ' ||
        CASE WHEN v_graded > 0
             THEN TO_CHAR(v_score_sum / v_graded, 'FM990.00')
             ELSE 'N/A' END);
    END IF;
    DBMS_OUTPUT.PUT_LINE('');
  END LOOP;
END;
/

-- ===========================================
-- TASK D2: Staff Above Their Department Average
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Outer cursor FOR loop over DEPARTMENTS. An aggregate SELECT INTO gives
--   each department average (NULL means no staff), which is passed as
--   p_min_salary to the two-parameter cursor c_above.
--
-- Outer cursor FOR loop: one iteration per department.
-- The department average is calculated with one aggregate SELECT INTO
-- (an aggregate without GROUP BY always returns exactly one row; AVG is
-- NULL when the department has no employees).
-- The inner cursor c_above takes two parameters and returns only the
-- employees earning more than the average that is passed in.
-- p_min_salary is a plain NUMBER (not employees.salary%TYPE): a %TYPE
-- parameter keeps the column's precision, so the exact average (e.g.
-- 72333.3333) would be rounded to 2 decimals before the comparison.
DECLARE
  CURSOR c_dept IS
    SELECT department_name
    FROM   departments
    ORDER BY department_name;

  CURSOR c_above (p_department employees.department%TYPE,
                  p_min_salary NUMBER) IS
    SELECT first_name || ' ' || last_name AS full_name,
           salary
    FROM   employees
    WHERE  department = p_department
    AND    salary > p_min_salary
    ORDER BY salary DESC;

  v_avg_salary  NUMBER;
  v_dept_listed PLS_INTEGER;
  v_total       PLS_INTEGER := 0;
BEGIN
  FOR d IN c_dept LOOP
    DBMS_OUTPUT.PUT_LINE('=== ' || d.department_name || ' ===');

    SELECT AVG(salary)
    INTO   v_avg_salary
    FROM   employees
    WHERE  department = d.department_name;

    IF v_avg_salary IS NULL THEN
      DBMS_OUTPUT.PUT_LINE('  No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Average salary: ' ||
        TO_CHAR(v_avg_salary, 'FM999,999,990.00'));

      v_dept_listed := 0;
      FOR e IN c_above(d.department_name, v_avg_salary) LOOP
        v_dept_listed := v_dept_listed + 1;
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(e.full_name, 25) ||
          TO_CHAR(e.salary, 'FM999,999,990.00') ||
          '  (+' || TO_CHAR(e.salary - v_avg_salary, 'FM999,999,990.00') ||
          ' above average)');
      END LOOP;

      IF v_dept_listed = 0 THEN
        DBMS_OUTPUT.PUT_LINE('  Nobody earns more than the average');
      END IF;
      v_total := v_total + v_dept_listed;
    END IF;
    DBMS_OUTPUT.PUT_LINE('');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/

--------------------------------------SECTION E-------------------------------------------------------------

-- ===========================================
-- TASK E1: One Cursor, Three Reports (run 1: HONOURS)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   A SYS_REFCURSOR is opened FOR a different query in each IF/ELSIF branch.
--   All three queries return the same columns, so one record type and one
--   fetch loop serve every report. The unknown value skips the OPEN.
--
-- c_report is a cursor VARIABLE (SYS_REFCURSOR): it is not tied to one
-- query, so the IF/ELSIF opens it FOR a different SELECT depending on
-- v_report. All three queries return the same four columns, so one
-- record and ONE common fetch loop handle every report.
-- c_shape is never opened; it only describes those four columns so the
-- fetch record can be declared with %ROWTYPE.
-- The same block is run four times below, changing only v_report.
-- This run: students with GPA >= 3.7, highest GPA first.
DECLARE
  CURSOR c_shape IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           gpa,
           enrollment_date
    FROM   students;

  c_report SYS_REFCURSOR;
  r_row    c_shape%ROWTYPE;
  v_report VARCHAR2(20) := 'HONOURS';
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Report: ' || v_report || ' ===');

  IF v_report = 'HONOURS' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER BY enrollment_date DESC;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
  END IF;

  -- The cursor is only open when one of the three known reports matched.
  IF c_report%ISOPEN THEN
    -- One common fetch loop for every report.
    LOOP
      FETCH c_report INTO r_row;
      EXIT WHEN c_report%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE('  ' || r_row.student_id || ' | ' ||
        RPAD(r_row.full_name, 25) || ' | GPA ' ||
        NVL(TO_CHAR(r_row.gpa, 'FM90.00'), 'N/A') || ' | Enrolled ' ||
        TO_CHAR(r_row.enrollment_date, 'DD-MON-YYYY'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || c_report%ROWCOUNT);
    CLOSE c_report;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_report%ISOPEN THEN
      CLOSE c_report;
    END IF;
    RAISE;
END;
/

-- ===========================================
-- TASK E1: One Cursor, Three Reports (run 2: PROBATION)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Same SYS_REFCURSOR block as run 1 with v_report = 'PROBATION', so the
--   cursor is opened FOR the GPA < 3.0 query and the shared fetch loop
--   prints those students, lowest GPA first.
--
-- Same block as run 1; only v_report changes.
-- This run: students with GPA < 3.0, lowest GPA first.
DECLARE
  CURSOR c_shape IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           gpa,
           enrollment_date
    FROM   students;

  c_report SYS_REFCURSOR;
  r_row    c_shape%ROWTYPE;
  v_report VARCHAR2(20) := 'PROBATION';
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Report: ' || v_report || ' ===');

  IF v_report = 'HONOURS' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER BY enrollment_date DESC;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
  END IF;

  -- The cursor is only open when one of the three known reports matched.
  IF c_report%ISOPEN THEN
    -- One common fetch loop for every report.
    LOOP
      FETCH c_report INTO r_row;
      EXIT WHEN c_report%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE('  ' || r_row.student_id || ' | ' ||
        RPAD(r_row.full_name, 25) || ' | GPA ' ||
        NVL(TO_CHAR(r_row.gpa, 'FM90.00'), 'N/A') || ' | Enrolled ' ||
        TO_CHAR(r_row.enrollment_date, 'DD-MON-YYYY'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || c_report%ROWCOUNT);
    CLOSE c_report;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_report%ISOPEN THEN
      CLOSE c_report;
    END IF;
    RAISE;
END;
/

-- ===========================================
-- TASK E1: One Cursor, Three Reports (run 3: NEW_INTAKE)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Same SYS_REFCURSOR block as run 1 with v_report = 'NEW_INTAKE', so the
--   cursor is opened FOR the enrollment_date >= 01-SEP-2024 query and the
--   shared fetch loop prints those students, most recent first.
--
-- Same block as run 1; only v_report changes.
-- This run: students enrolled on or after 01-SEP-2024, most recent first.
DECLARE
  CURSOR c_shape IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           gpa,
           enrollment_date
    FROM   students;

  c_report SYS_REFCURSOR;
  r_row    c_shape%ROWTYPE;
  v_report VARCHAR2(20) := 'NEW_INTAKE';
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Report: ' || v_report || ' ===');

  IF v_report = 'HONOURS' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER BY enrollment_date DESC;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
  END IF;

  -- The cursor is only open when one of the three known reports matched.
  IF c_report%ISOPEN THEN
    -- One common fetch loop for every report.
    LOOP
      FETCH c_report INTO r_row;
      EXIT WHEN c_report%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE('  ' || r_row.student_id || ' | ' ||
        RPAD(r_row.full_name, 25) || ' | GPA ' ||
        NVL(TO_CHAR(r_row.gpa, 'FM90.00'), 'N/A') || ' | Enrolled ' ||
        TO_CHAR(r_row.enrollment_date, 'DD-MON-YYYY'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || c_report%ROWCOUNT);
    CLOSE c_report;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_report%ISOPEN THEN
      CLOSE c_report;
    END IF;
    RAISE;
END;
/

-- ===========================================
-- TASK E1: One Cursor, Three Reports (run 4: ALUMNI)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Same SYS_REFCURSOR block as run 1 with an unknown value ('ALUMNI'). No
--   IF/ELSIF branch matches, so the ELSE prints 'Unknown report type', the
--   cursor is never opened and the %ISOPEN check skips the fetch loop.
--
-- Same block as run 1; only v_report changes.
-- This run: an unknown value, so 'Unknown report type' is printed and the cursor is never opened.
DECLARE
  CURSOR c_shape IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           gpa,
           enrollment_date
    FROM   students;

  c_report SYS_REFCURSOR;
  r_row    c_shape%ROWTYPE;
  v_report VARCHAR2(20) := 'ALUMNI';
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Report: ' || v_report || ' ===');

  IF v_report = 'HONOURS' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa >= 3.7
      ORDER BY gpa DESC;
  ELSIF v_report = 'PROBATION' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  gpa < 3.0
      ORDER BY gpa ASC;
  ELSIF v_report = 'NEW_INTAKE' THEN
    OPEN c_report FOR
      SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
      FROM   students
      WHERE  enrollment_date >= DATE '2024-09-01'
      ORDER BY enrollment_date DESC;
  ELSE
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
  END IF;

  -- The cursor is only open when one of the three known reports matched.
  IF c_report%ISOPEN THEN
    -- One common fetch loop for every report.
    LOOP
      FETCH c_report INTO r_row;
      EXIT WHEN c_report%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE('  ' || r_row.student_id || ' | ' ||
        RPAD(r_row.full_name, 25) || ' | GPA ' ||
        NVL(TO_CHAR(r_row.gpa, 'FM90.00'), 'N/A') || ' | Enrolled ' ||
        TO_CHAR(r_row.enrollment_date, 'DD-MON-YYYY'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Rows returned: ' || c_report%ROWCOUNT);
    CLOSE c_report;
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    IF c_report%ISOPEN THEN
      CLOSE c_report;
    END IF;
    RAISE;
END;
/

--------------------------------------SECTION F-------------------------------------------------------------

-- ===========================================
-- TASK F1: Score Curve (FOR UPDATE + WHERE CURRENT OF)
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Cursor with FOR UPDATE OF score, grade, processed in a cursor FOR loop.
--   LEAST(score + 3, 100) caps the score, a CASE recalculates the grade, and
--   UPDATE ... WHERE CURRENT OF changes the fetched row. Ends with ROLLBACK.
--
-- FOR UPDATE OF score, grade locks every row in the cursor's result set
-- when the cursor is opened. This protects against "lost updates": no
-- other session can change or delete these enrollment rows between the
-- moment we read the score and the moment we write the curved score.
-- WHERE CURRENT OF c_curve updates exactly the row just fetched, without
-- repeating the WHERE condition or the primary key.
-- The locks are released only when the transaction ends, i.e. at COMMIT
-- or ROLLBACK (closing the cursor does NOT release them).
-- LEAST(score + 3, 100) caps the curved score at 100.
-- ROLLBACK undoes the curve and releases the locks. COMMIT would have
-- saved the new scores and grades permanently (and also released locks).
DECLARE
  CURSOR c_curve IS
    SELECT student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    FOR UPDATE OF score, grade;

  v_new_score enrollments.score%TYPE;
  v_new_grade enrollments.grade%TYPE;
  v_curved    PLS_INTEGER := 0;
BEGIN
  FOR r IN c_curve LOOP
    v_new_score := LEAST(r.score + 3, 100);

    -- Grade scale from Assignment 2.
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
    WHERE CURRENT OF c_curve;

    v_curved := v_curved + 1;
    DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' ||
      r.score || ' (' || NVL(r.grade, '-') || ') -> ' ||
      v_new_score || ' (' || v_new_grade || ')');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_curved);

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

--------------------------------------SECTION G-------------------------------------------------------------

-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Students: Lorie Altessa UGANJE | ID: 28820 and INEMA SENTAMA Laure | ID: 28954
-- ===========================================
-- APPROACH:
--   Explicit outer cursor (OPEN/FETCH/CLOSE) over Computer Science courses.
--   The inner parameterised cursor runs twice per course: the first pass
--   builds the count, min, max and sum, and the second lists students below
--   the average. The summary is tracked in variables.
--
-- Outer cursor c_cs (explicit OPEN / FETCH / CLOSE) walks the Computer
-- Science courses in course_code order.
-- Inner cursor c_enr(p_course_id) is processed with cursor FOR loops:
--   pass 1 counts enrolled/graded students and builds min, max and sum;
--   pass 2 (after the average is known) lists the students below it.
-- Every figure is computed inside the loops - no aggregate query is used.
-- The summary tracks courses processed, the best average and the total
-- number of below-average students.
DECLARE
  -- Some instructor names in the lab data contain a line feed (CHR(10))
  -- instead of a space, so it is replaced to keep each name on one line.
  CURSOR c_cs IS
    SELECT course_id, course_code, course_name,
           REPLACE(instructor, CHR(10), ' ') AS instructor,
           max_students
    FROM   courses
    WHERE  department = 'Computer Science'
    ORDER BY course_code;

  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER BY e.score NULLS LAST;

  r_course       c_cs%ROWTYPE;
  v_enrolled     PLS_INTEGER;
  v_graded       PLS_INTEGER;
  v_min          enrollments.score%TYPE;
  v_max          enrollments.score%TYPE;
  v_sum          NUMBER;
  v_avg          NUMBER;
  v_label        VARCHAR2(20);
  v_below        PLS_INTEGER;

  v_courses      PLS_INTEGER := 0;
  v_total_below  PLS_INTEGER := 0;
  v_best_avg     NUMBER;
  v_best_course  VARCHAR2(150);
BEGIN
  OPEN c_cs;
  LOOP
    FETCH c_cs INTO r_course;
    EXIT WHEN c_cs%NOTFOUND;

    v_courses  := v_courses + 1;
    v_enrolled := 0;
    v_graded   := 0;
    v_sum      := 0;
    v_min      := NULL;
    v_max      := NULL;
    v_avg      := NULL;
    v_below    := 0;

    -- Pass 1: statistics.
    FOR e IN c_enr(r_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF e.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + e.score;
        IF v_min IS NULL OR e.score < v_min THEN v_min := e.score; END IF;
        IF v_max IS NULL OR e.score > v_max THEN v_max := e.score; END IF;
      END IF;
    END LOOP;

    IF v_graded > 0 THEN
      v_avg := v_sum / v_graded;
    END IF;

    v_label := CASE
                 WHEN v_graded = 0 THEN 'No results yet'
                 WHEN v_avg >= 85  THEN 'Strong'
                 WHEN v_avg >= 75  THEN 'Satisfactory'
                 ELSE 'Needs Attention'
               END;

    DBMS_OUTPUT.PUT_LINE('=== ' || r_course.course_code || ' - ' || r_course.course_name || ' ===');
    DBMS_OUTPUT.PUT_LINE('  Instructor : ' || r_course.instructor);
    DBMS_OUTPUT.PUT_LINE('  Enrolled   : ' || v_enrolled || ' / ' || r_course.max_students);
    DBMS_OUTPUT.PUT_LINE('  Graded     : ' || v_graded);

    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('  Min / Max  : ' || v_min || ' / ' || v_max);
      DBMS_OUTPUT.PUT_LINE('  Average    : ' || TO_CHAR(v_avg, 'FM990.00'));
      DBMS_OUTPUT.PUT_LINE('  Label      : ' || v_label);
      DBMS_OUTPUT.PUT_LINE('  Below average:');

      -- Pass 2: students below the course average.
      FOR e IN c_enr(r_course.course_id) LOOP
        IF e.score IS NOT NULL AND e.score < v_avg THEN
          v_below := v_below + 1;
          DBMS_OUTPUT.PUT_LINE('    - ' || e.full_name || ' (' || e.score || ')');
        END IF;
      END LOOP;
      IF v_below = 0 THEN
        DBMS_OUTPUT.PUT_LINE('    (none)');
      END IF;

      -- Track the best average across courses.
      IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
        v_best_avg    := v_avg;
        v_best_course := r_course.course_code || ' - ' || r_course.course_name;
      END IF;
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Min / Max  : N/A');
      DBMS_OUTPUT.PUT_LINE('  Average    : N/A');
      DBMS_OUTPUT.PUT_LINE('  Label      : ' || v_label);
    END IF;

    v_total_below := v_total_below + v_below;
    DBMS_OUTPUT.PUT_LINE('');
  END LOOP;
  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('================ SUMMARY ================');
  DBMS_OUTPUT.PUT_LINE('Courses processed          : ' || v_courses);
  DBMS_OUTPUT.PUT_LINE('Highest average            : ' ||
    CASE WHEN v_best_course IS NULL THEN 'N/A'
         ELSE v_best_course || ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')' END);
  DBMS_OUTPUT.PUT_LINE('Below-average students     : ' || v_total_below);
EXCEPTION
  WHEN OTHERS THEN
    IF c_cs%ISOPEN THEN
      CLOSE c_cs;
    END IF;
    RAISE;
END;
/
