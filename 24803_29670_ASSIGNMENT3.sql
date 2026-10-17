SET SERVEROUTPUT ON;

-- ###########################################################
-- SECTION A: RECAP OF PREVIOUS CHAPTERS
-- ###########################################################

-- ===========================================
-- TASK A1: Students with graded enrollments and average score >= 85
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- Only graded enrollments (score IS NOT NULL) are counted.
-- HAVING filters on the unrounded average, so 84.96 is excluded even though it displays as 85.0.
-- RANK() runs after GROUP BY, so it can rank the grouped averages.
-- Ranking on the rounded average means students who show the same average share a rank.
SELECT s.first_name || ' ' || s.last_name       AS full_name,
       COUNT(e.score)                           AS graded_courses,
       ROUND(AVG(e.score), 1)                   AS avg_score,
       MAX(e.score)                             AS highest_score,
       RANK() OVER (ORDER BY ROUND(AVG(e.score), 1) DESC) AS score_rank
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
WHERE  e.score IS NOT NULL
GROUP  BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER  BY score_rank, full_name;

-- ===========================================
-- TASK A2: Course fill rate and demand label (numeric FOR loop)
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- No cursors here: a numeric FOR loop over course_id 101..115, with
-- SELECT INTO inside the loop (one query per course).
-- "Enrolled" counts every enrollment row for the course.
-- The block changes no data, so no ROLLBACK is needed.
DECLARE
  v_code      courses.course_code%TYPE;
  v_credits   courses.credits%TYPE;
  v_max       courses.max_students%TYPE;
  v_enrolled  NUMBER;
  v_fill      NUMBER;          -- unrounded fill rate, used for the label
  v_label     VARCHAR2(20);
  v_low       NUMBER := 0;     -- one counter per label
  v_moderate  NUMBER := 0;
  v_high      NUMBER := 0;
BEGIN
  -- Column headings: RPAD pads text on the right, LPAD pads numbers on the left
  DBMS_OUTPUT.PUT_LINE(RPAD('COURSE', 10) || LPAD('CREDITS', 9) ||
                       LPAD('ENROLLED', 10) || LPAD('FILL RATE', 11) ||
                       '  ' || 'DEMAND');
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 56, '-'));

  FOR i IN 101..115 LOOP
    -- Query 1: course details
    SELECT course_code, credits, max_students
    INTO   v_code, v_credits, v_max
    FROM   courses
    WHERE  course_id = i;

    -- Query 2: number of students enrolled (COUNT always returns one row)
    SELECT COUNT(*)
    INTO   v_enrolled
    FROM   enrollments
    WHERE  course_id = i;

    -- Fill rate; guard against max_students = 0 to avoid ZERO_DIVIDE
    IF v_max > 0 THEN
      v_fill := v_enrolled / v_max * 100;
    ELSE
      v_fill := 0;
    END IF;

    -- Searched CASE assigns the demand label from the unrounded rate
    v_label := CASE
                 WHEN v_fill < 20 THEN 'Low Demand'
                 WHEN v_fill < 50 THEN 'Moderate Demand'
                 ELSE 'High Demand'
               END;

    -- IF statements keep a count per label
    IF v_label = 'Low Demand' THEN
      v_low := v_low + 1;
    ELSIF v_label = 'Moderate Demand' THEN
      v_moderate := v_moderate + 1;
    ELSE
      v_high := v_high + 1;
    END IF;

    -- One aligned row per course; TO_CHAR rounds the rate to 1 decimal place
    DBMS_OUTPUT.PUT_LINE(RPAD(v_code, 10) || LPAD(v_credits, 9) ||
                         LPAD(v_enrolled, 10) ||
                         LPAD(TO_CHAR(v_fill, 'FM990.0') || '%', 11) ||
                         '  ' || v_label);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE(RPAD('-', 56, '-'));
  DBMS_OUTPUT.PUT_LINE('Low Demand:      ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate);
  DBMS_OUTPUT.PUT_LINE('High Demand:     ' || v_high);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('A course ID in 101-115 was not found in COURSES');
END;
/

-- ###########################################################
-- SECTION B: IMPLICIT CURSORS
-- ###########################################################

-- ===========================================
-- TASK B1: SQL%FOUND and SQL%ROWCOUNT
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- One UPDATE; the Mathematics course IDs come from a subquery on COURSES.department,
-- so no course ID is typed. "Graded" means score IS NOT NULL.
-- SQL%FOUND / SQL%ROWCOUNT must be read straight after the UPDATE, because the next
-- SQL statement would overwrite them.
BEGIN
  UPDATE enrollments
  SET    status = 'Completed'
  WHERE  score IS NOT NULL
  AND    course_id IN (SELECT course_id
                       FROM   courses
                       WHERE  department = 'Mathematics');

  IF SQL%FOUND THEN
    DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
  ELSE
    DBMS_OUTPUT.PUT_LINE('No enrollments updated');
  END IF;

  -- COMMIT would have made the status change permanent for every session.
  -- ROLLBACK undoes it so the lab data stays unchanged for the other tasks.
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- ===========================================
-- TASK B2: SQL%NOTFOUND (run 1: student 1050 + course 999, run 2: student 1050 + course 105)
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- One block runs the two cases in turn. v_student_id and v_course_id are the two variables
-- the DELETE uses; the loop only changes v_course_id (999 first, then 105).
-- Each run ends with ROLLBACK, so the deleted row comes back and the data stays unchanged.
-- SQL%ISOPEN is always FALSE for an implicit cursor because Oracle opens the implicit
-- cursor (SQL) itself, runs the statement and closes it automatically before the next line
-- of your code runs, so you can never observe it open.
DECLARE
  v_student_id enrollments.student_id%TYPE := 1050;
  v_course_id  enrollments.course_id%TYPE;
BEGIN
  FOR i IN 1..2 LOOP
    -- Run 1 uses course 999 (does not exist), run 2 uses course 105
    v_course_id := CASE i WHEN 1 THEN 999 ELSE 105 END;

    DBMS_OUTPUT.PUT_LINE('Run ' || i || ': student ' || v_student_id ||
                         ', course ' || v_course_id);

    DELETE FROM enrollments
    WHERE  student_id = v_student_id
    AND    course_id  = v_course_id;

    -- Read the attribute straight after the DELETE
    IF SQL%NOTFOUND THEN
      DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                           ' in course ' || v_course_id);
    ELSE
      DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    -- COMMIT would have made the delete permanent; ROLLBACK keeps the lab data intact.
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('');
  END LOOP;
END;
/

-- ###########################################################
-- SECTION C: EXPLICIT CURSORS AND CURSOR ATTRIBUTES
-- ###########################################################

-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- The cursor lists the 2024-09-01 cohort, best GPA first.
-- The count and the GPA total are built inside the loop (no AVG function).
DECLARE
  CURSOR c_cohort IS
    SELECT student_id,
           first_name || ' ' || last_name AS full_name,
           email,
           gpa
    FROM   students
    WHERE  enrollment_date = DATE '2024-09-01'
    ORDER  BY gpa DESC, student_id;

  v_rec    c_cohort%ROWTYPE;      -- one record with all four cursor columns
  v_count  NUMBER := 0;
  v_sum    NUMBER := 0;
BEGIN
  DBMS_OUTPUT.PUT_LINE('2024-09-01 cohort (highest GPA first)');
  DBMS_OUTPUT.PUT_LINE('=====================================');

  OPEN c_cohort;
  LOOP
    FETCH c_cohort INTO v_rec;
    EXIT WHEN c_cohort%NOTFOUND;            -- stop when no more rows

    v_count := v_count + 1;
    v_sum   := v_sum + v_rec.gpa;

    DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_rec.full_name ||
                         ' (' || v_rec.student_id || ') | ' || v_rec.email ||
                         ' | GPA ' || TO_CHAR(v_rec.gpa, 'FM0.0'));
  END LOOP;
  CLOSE c_cohort;

  DBMS_OUTPUT.PUT_LINE('=====================================');
  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Average GPA: ' || TO_CHAR(v_sum / v_count, 'FM0.00'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('No students found in this cohort');
  END IF;
EXCEPTION
  WHEN OTHERS THEN
    -- Close the cursor if the error happened while it was open
    IF c_cohort%ISOPEN THEN
      CLOSE c_cohort;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- ===========================================
-- TASK C2: Cursor Attributes (%ISOPEN, %ROWCOUNT, %NOTFOUND)
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- %ROWCOUNT is used to number every line AND to stop the loop (no separate counter).
-- After the loop %ROWCOUNT is 5: it counts the rows FETCHED SO FAR, not the rows in the
-- EMPLOYEES table (40). We stop fetching after the 5th row, so the other rows are never read.
DECLARE
  CURSOR c_top IS
    SELECT employee_id,
           first_name || ' ' || last_name AS full_name,
           salary
    FROM   employees
    ORDER  BY salary DESC, employee_id;

  v_rec c_top%ROWTYPE;

  -- Small helper that prints the cursor state
  PROCEDURE show_state(p_when IN VARCHAR2) IS
  BEGIN
    IF c_top%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('Cursor state ' || p_when || ': OPEN');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Cursor state ' || p_when || ': CLOSED');
    END IF;
  END show_state;
BEGIN
  show_state('before OPEN');          -- state 1: CLOSED

  OPEN c_top;
  show_state('after OPEN');           -- state 2: OPEN

  DBMS_OUTPUT.PUT_LINE('Top 5 earners');
  DBMS_OUTPUT.PUT_LINE('=============');
  LOOP
    FETCH c_top INTO v_rec;
    EXIT WHEN c_top%NOTFOUND;         -- safety exit if the table has fewer rows

    DBMS_OUTPUT.PUT_LINE(c_top%ROWCOUNT || '. ' || v_rec.full_name ||
                         ' (ID ' || v_rec.employee_id || ') - $' || v_rec.salary);

    EXIT WHEN c_top%ROWCOUNT >= 5;    -- stop after the 5th row, using %ROWCOUNT
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after loop: ' || c_top%ROWCOUNT);

  CLOSE c_top;
  show_state('after CLOSE');          -- state 3: CLOSED
EXCEPTION
  WHEN OTHERS THEN
    IF c_top%ISOPEN THEN
      CLOSE c_top;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- ###########################################################
-- SECTION D: CURSOR FOR LOOPS AND CURSORS WITH PARAMETERS
-- ###########################################################

-- ===========================================
-- TASK D1: Course Roster (cursor with parameter + cursor FOR loop)
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- One parameterised cursor is reused for courses 101, 103 and 110 through a local
-- procedure. Count, graded count and score total are built inside the cursor FOR loop.
DECLARE
  CURSOR c_roster (p_course_id enrollments.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score,
           e.grade
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score DESC NULLS LAST, s.last_name;   -- ungraded (NULL) rows last

  PROCEDURE print_roster(p_course_id IN courses.course_id%TYPE) IS
    v_course_name courses.course_name%TYPE;
    v_total       NUMBER := 0;
    v_graded      NUMBER := 0;
    v_sum         NUMBER := 0;
  BEGIN
    SELECT course_name INTO v_course_name
    FROM   courses
    WHERE  course_id = p_course_id;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Course ' || p_course_id || ': ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('-----------------------------------------');

    FOR r IN c_roster(p_course_id) LOOP
      v_total := v_total + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
      END IF;

      DBMS_OUTPUT.PUT_LINE(RPAD(r.full_name, 25) ||
                           RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12) ||
                           NVL(r.grade, '-'));
    END LOOP;

    IF v_total = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No students enrolled');
    ELSE
      DBMS_OUTPUT.PUT_LINE('-----------------------------------------');
      DBMS_OUTPUT.PUT_LINE('Students: ' || v_total || ' | Graded: ' || v_graded ||
                           ' | Average of graded scores: ' ||
                           CASE WHEN v_graded > 0
                                THEN TO_CHAR(v_sum / v_graded, 'FM990.0')
                                ELSE 'n/a'
                           END);
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('Course ' || p_course_id || ' does not exist');
  END print_roster;
BEGIN
  print_roster(101);
  print_roster(103);
  print_roster(110);
END;
/

-- ===========================================
-- TASK D2: Staff Above Their Department Average
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- Outer cursor FOR loop over DEPARTMENTS; the department average is passed as
-- p_min_salary to a second cursor with two parameters.
DECLARE
  CURSOR c_above (p_department  employees.department%TYPE,
                  p_min_salary  employees.salary%TYPE) IS
    SELECT first_name || ' ' || last_name AS full_name,
           salary
    FROM   employees
    WHERE  department = p_department
    AND    salary > p_min_salary
    ORDER  BY salary DESC;

  v_staff   NUMBER;
  v_avg     NUMBER;
  v_listed  NUMBER;
  v_total   NUMBER := 0;     -- employees listed across all departments
BEGIN
  FOR dept IN (SELECT department_id, department_name
               FROM   departments
               ORDER  BY department_id) LOOP

    -- Aggregate without GROUP BY always returns exactly one row (safe for INTO)
    SELECT COUNT(*), AVG(salary)
    INTO   v_staff, v_avg
    FROM   employees
    WHERE  department = dept.department_name;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Department: ' || dept.department_name);
    DBMS_OUTPUT.PUT_LINE('-----------------------------------------');

    IF v_staff = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No staff in this department');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Average salary: $' || ROUND(v_avg, 2));
      v_listed := 0;

      FOR emp IN c_above(dept.department_name, v_avg) LOOP
        v_listed := v_listed + 1;
        v_total  := v_total + 1;
        DBMS_OUTPUT.PUT_LINE(RPAD(emp.full_name, 25) || '$' || RPAD(emp.salary, 10) ||
                             '+$' || ROUND(emp.salary - v_avg, 2) || ' above average');
      END LOOP;

      IF v_listed = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No employee earns above the average');
      END IF;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('');
  DBMS_OUTPUT.PUT_LINE('=========================================');
  DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/

-- ###########################################################
-- SECTION E: CURSOR VARIABLES
-- (one block; a single run shows HONOURS, PROBATION, NEW_INTAKE and an unknown type)
-- ###########################################################

-- ===========================================
-- TASK E1: One Cursor, Three Reports
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- ONE SYS_REFCURSOR is opened for a different query depending on v_report, chosen by a
-- CASE statement. All three queries return the same four columns, so ONE common fetch
-- loop serves every report.
-- No user prompt: the outer FOR loop sets v_report to HONOURS, PROBATION, NEW_INTAKE and
-- finally TEST (an unknown type), so one run of the block shows all four cases.
DECLARE
  v_cur     SYS_REFCURSOR;
  v_report  VARCHAR2(20);
  v_id      students.student_id%TYPE;
  v_name    VARCHAR2(100);
  v_gpa     students.gpa%TYPE;
  v_enrol   students.enrollment_date%TYPE;
BEGIN
  FOR i IN 1..4 LOOP
    -- Pick the report type for this pass (the fourth is deliberately unknown)
    v_report := CASE i
                  WHEN 1 THEN 'HONOURS'
                  WHEN 2 THEN 'PROBATION'
                  WHEN 3 THEN 'NEW_INTAKE'
                  ELSE 'TEST'
                END;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);
    DBMS_OUTPUT.PUT_LINE('-----------------------------------------------');

    -- CASE decides which query the cursor variable is opened for
    CASE v_report
      WHEN 'HONOURS' THEN
        OPEN v_cur FOR
          SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
          FROM   students
          WHERE  gpa >= 3.7
          ORDER  BY gpa DESC, student_id;

      WHEN 'PROBATION' THEN
        OPEN v_cur FOR
          SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
          FROM   students
          WHERE  gpa < 3.0
          ORDER  BY gpa ASC, student_id;

      WHEN 'NEW_INTAKE' THEN
        OPEN v_cur FOR
          SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
          FROM   students
          WHERE  enrollment_date >= DATE '2024-09-01'
          ORDER  BY enrollment_date DESC, student_id;

      ELSE
        -- Unknown type: the cursor variable is never opened
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
    END CASE;

    -- Common loop: only runs when one of the three queries was opened
    IF v_cur%ISOPEN THEN
      LOOP
        FETCH v_cur INTO v_id, v_name, v_gpa, v_enrol;
        EXIT WHEN v_cur%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || RPAD(v_name, 25) ||
                             ' | GPA ' || TO_CHAR(v_gpa, 'FM0.00') ||
                             ' | Enrolled ' || TO_CHAR(v_enrol, 'DD-MON-YYYY'));
      END LOOP;
      -- The loop ends on %NOTFOUND, so %ROWCOUNT here = rows the query really returned
      DBMS_OUTPUT.PUT_LINE('-----------------------------------------------');
      DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cur%ROWCOUNT);
      CLOSE v_cur;
    END IF;
  END LOOP;
EXCEPTION
  WHEN OTHERS THEN
    -- Close the cursor variable if an error happened while it was open
    IF v_cur%ISOPEN THEN
      CLOSE v_cur;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/


-- ###########################################################
-- SECTION F: FOR UPDATE AND WHERE CURRENT OF
-- ###########################################################

-- ===========================================
-- TASK F1: Score Curve for Introduction to Programming (course 101)
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- FOR UPDATE locks the selected rows so no other session can change or delete them
-- between our SELECT and our UPDATE (it prevents lost updates). The locks are released
-- when the transaction ends (COMMIT or ROLLBACK); here that is the final ROLLBACK.
-- That is why we never COMMIT inside the loop: it would release the locks and
-- invalidate the cursor (ORA-01002).
DECLARE
  CURSOR c_curve IS
    SELECT enrollment_id, student_id, score, grade
    FROM   enrollments
    WHERE  course_id = 101
    AND    score IS NOT NULL
    AND    score < 80
    ORDER  BY score
    FOR UPDATE OF score, grade;

  v_new_score  enrollments.score%TYPE;
  v_new_grade  enrollments.grade%TYPE;
  v_count      NUMBER := 0;

  -- Letter grade scale from Assignment 2
  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score >= 90 THEN 'A'
             WHEN p_score >= 80 THEN 'B'
             WHEN p_score >= 70 THEN 'C'
             WHEN p_score >= 60 THEN 'D'
             ELSE 'F'
           END;
  END letter_grade;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Curve for course 101 (+3 points, maximum 100)');
  DBMS_OUTPUT.PUT_LINE('---------------------------------------------');

  FOR rec IN c_curve LOOP
    v_new_score := LEAST(rec.score + 3, 100);       -- never above 100
    v_new_grade := letter_grade(v_new_score);       -- recalculate the letter

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_new_grade
    WHERE  CURRENT OF c_curve;                      -- the row the cursor is on

    v_count := v_count + 1;
    DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id || ': ' ||
                         rec.score || ' (' || rec.grade || ') -> ' ||
                         v_new_score || ' (' || v_new_grade || ')');
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('---------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);

  -- COMMIT would have made the curve permanent; ROLLBACK restores the lab data.
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Changes rolled back');
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/

-- ###########################################################
-- SECTION G: COMBINED CHALLENGE
-- ###########################################################

-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: [Your Name] | ID: [Your ID]
-- ===========================================
-- Outer explicit cursor (OPEN-FETCH-CLOSE) over the CS courses; inner parameterised
-- cursor processed with cursor FOR loops. No separate aggregate query: counts, min,
-- max and the average are all built inside the loops.
-- The inner cursor is looped twice per course: pass 1 builds the statistics (the average
-- is only known once pass 1 ends), pass 2 uses that average to list below-average students.
DECLARE
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor, max_students
    FROM   courses
    WHERE  department = 'Computer Science'
    ORDER  BY course_code;

  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT s.first_name || ' ' || s.last_name AS full_name,
           e.score
    FROM   enrollments e
    JOIN   students s ON s.student_id = e.student_id
    WHERE  e.course_id = p_course_id
    ORDER  BY e.score, s.last_name;

  v_course      c_courses%ROWTYPE;

  -- per-course figures (reset for every course)
  v_enrolled    NUMBER;
  v_graded      NUMBER;
  v_sum         NUMBER;
  v_min         NUMBER;
  v_max         NUMBER;
  v_avg         NUMBER;
  v_below       NUMBER;
  v_label       VARCHAR2(20);

  -- summary figures
  v_courses     NUMBER := 0;
  v_total_below NUMBER := 0;
  v_best_code   courses.course_code%TYPE;
  v_best_avg    NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('COMPUTER SCIENCE COURSE PERFORMANCE REPORT');
  DBMS_OUTPUT.PUT_LINE('==========================================');

  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;

    v_courses  := v_courses + 1;
    v_enrolled := 0;
    v_graded   := 0;
    v_sum      := 0;
    v_min      := NULL;
    v_max      := NULL;
    v_avg      := NULL;
    v_below    := 0;

    -- Pass 1: count students and build min, max and total of the graded scores
    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
        IF v_max IS NULL OR r.score > v_max THEN v_max := r.score; END IF;
      END IF;
    END LOOP;

    IF v_graded > 0 THEN
      v_avg := v_sum / v_graded;
    END IF;

    -- CASE label (NULL average / nothing graded -> 'No results yet')
    v_label := CASE
                 WHEN v_graded = 0 THEN 'No results yet'
                 WHEN v_avg >= 85  THEN 'Strong'
                 WHEN v_avg >= 75  THEN 'Satisfactory'
                 ELSE 'Needs Attention'
               END;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('  Enrolled:   ' || v_enrolled || ' of ' || v_course.max_students);
    DBMS_OUTPUT.PUT_LINE('  Graded:     ' || v_graded);

    IF v_graded > 0 THEN
      DBMS_OUTPUT.PUT_LINE('  Min / Max / Avg: ' || v_min || ' / ' || v_max || ' / ' ||
                           ROUND(v_avg, 2));
    ELSE
      DBMS_OUTPUT.PUT_LINE('  Min / Max / Avg: n/a');
    END IF;
    DBMS_OUTPUT.PUT_LINE('  Result:     ' || v_label);

    -- Track the course with the highest average
    IF v_graded > 0 AND (v_best_avg IS NULL OR v_avg > v_best_avg) THEN
      v_best_avg  := v_avg;
      v_best_code := v_course.course_code;
    END IF;

    -- Pass 2: students scoring below the course average
    DBMS_OUTPUT.PUT_LINE('  Below average:');
    IF v_graded > 0 THEN
      FOR r IN c_enr(v_course.course_id) LOOP
        IF r.score IS NOT NULL AND r.score < v_avg THEN
          v_below := v_below + 1;
          DBMS_OUTPUT.PUT_LINE('    - ' || r.full_name || ' (' || r.score || ')');
        END IF;
      END LOOP;
    END IF;
    IF v_below = 0 THEN
      DBMS_OUTPUT.PUT_LINE('    None');
    END IF;

    v_total_below := v_total_below + v_below;
  END LOOP;
  CLOSE c_courses;

  DBMS_OUTPUT.PUT_LINE('');
  DBMS_OUTPUT.PUT_LINE('==========================================');
  DBMS_OUTPUT.PUT_LINE('SUMMARY');
  DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
  IF v_best_avg IS NOT NULL THEN
    DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' (' || ROUND(v_best_avg, 2) || ')');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Highest average: n/a (no graded scores)');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Below-average students found: ' || v_total_below);
EXCEPTION
  WHEN OTHERS THEN
    IF c_courses%ISOPEN THEN
      CLOSE c_courses;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END;
/
