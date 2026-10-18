-- ===========================================
-- TASK A1: Plain SQL - graded students with average >= 85, ranked
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
SELECT s.first_name || ' ' || s.last_name        AS full_name,       -- full name
       COUNT(e.score)                            AS graded_courses,  -- COUNT(col) ignores NULLs
       ROUND(AVG(e.score), 1)                    AS avg_score,       -- 1 decimal place
       MAX(e.score)                              AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC)  AS score_rank       -- ties share a rank
  FROM students s
  JOIN enrollments e ON e.student_id = s.student_id
 WHERE e.score IS NOT NULL                       -- row filter: graded only (before grouping)
 GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85                        -- group filter: after aggregation
 ORDER BY score_rank;
 -- TASK A2: Course demand and fill rate
 -- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
 DECLARE
 v_code     courses.course_code%TYPE;
    v_credits  courses.credits%TYPE;
    v_maxstu   courses.max_students%TYPE;
    v_enrolled PLS_INTEGER;
    v_fill     NUMBER;
    v_label    VARCHAR2(20);
    v_low      NUMBER;   -- counters, one per label
    v_mod      NUMBER;
    v_high     NUMBER;
BEGIN
    FOR i IN 101 .. 115 LOOP                       -- i = 101,102,...,115
        BEGIN                                      -- inner block: a missing course must not stop the loop
            SELECT course_code, credits, max_students
              INTO v_code, v_credits, v_maxstu
              FROM courses WHERE course_id = i;    -- query 1 for this course

            SELECT COUNT(*) INTO v_enrolled
              FROM enrollments WHERE course_id = i; -- query 2 for this course

            IF v_maxstu IS NULL OR v_maxstu = 0 THEN   -- avoid division by zero
                v_fill := 0;
            ELSE
                v_fill := v_enrolled / v_maxstu * 100;
            END IF;

            v_label := CASE                            -- label uses the unrounded value
                           WHEN v_fill < 20 THEN 'Low Demand'
                           WHEN v_fill < 50 THEN 'Moderate Demand'
                           ELSE 'High Demand'
                       END;

            IF v_label = 'Low Demand' THEN v_low := v_low + 1;
            ELSIF v_label = 'Moderate Demand' THEN v_mod := v_mod + 1;
            ELSE v_high := v_high + 1;
            END IF;

            DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
                ' | Enrolled: ' || v_enrolled ||
                ' | Fill rate: ' || ROUND(v_fill, 1) || '% | ' || v_label);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Course ID ' || i || ' not found - skipped');
        END;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_mod);
    DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high);
END;
/
-- TASK B1: Mark graded Mathematics enrollments as Completed
 -- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
BEGIN
UPDATE enrollments
SET status = 'Completed'
WHERE score IS NOT NULL
AND course_id IN (
SELECT course_id FROM courses
WHERE UPPER(department) = 'MATHEMATICS'
); -- Update matching graded enrollments in one statement
IF SQL%FOUND THEN -- TRUE when at least one row was affected
DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT ||
' enrollment(s) marked as Completed');
ELSE
DBMS_OUTPUT.PUT_LINE('No enrollments updated');
END IF;
ROLLBACK; -- Restore the original data for the lab
DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/
-- ===========================================
-- TASK B2 (run 1): SQL%NOTFOUND - student 1050, course 999
 -- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE  := 999;
BEGIN
    DELETE FROM enrollments
     WHERE student_id = v_student_id AND course_id = v_course_id;
    IF SQL%NOTFOUND THEN   -- TRUE when the DELETE removed zero rows (no error is raised)
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                             ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    -- SQL%ISOPEN is always FALSE: SQL is an implicit cursor that Oracle opens,
    -- executes and closes automatically, so it is already closed when we check.
    -- COMMIT would have made the delete permanent; ROLLBACK restores the row.
    ROLLBACK;
END;
/
-- ===========================================
-- TASK B2 (run 2): student 1050, course 105
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE  := 105;
BEGIN
    DELETE FROM enrollments
     WHERE student_id = v_student_id AND course_id = v_course_id;
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id ||
                             ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    -- SQL%ISOPEN is always FALSE (implicit cursor is closed automatically).
    -- COMMIT would have made the delete permanent; ROLLBACK undoes it.
    ROLLBACK;
END;
/
-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
DECLARE
    CURSOR c_cohort IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
          FROM students
         WHERE enrollement_date = DATE '2024-09-01'
         ORDER BY gpa DESC;
    r_stu   c_cohort%ROWTYPE;          -- record shaped like the cursor's columns
    v_total NUMBER;
    v_sum   NUMBER := 0;               -- running GPA total (we may not use AVG)
BEGIN
    OPEN c_cohort;
    LOOP
        FETCH c_cohort INTO r_stu;
        EXIT WHEN c_cohort%NOTFOUND;   -- required exit condition
        v_total := v_total + 1;
        v_sum   := v_sum + NVL(r_stu.gpa, 0);
        DBMS_OUTPUT.PUT_LINE(v_total || '. ' || r_stu.full_name || ' (' ||
            r_stu.student_id || ') | ' || r_stu.email ||
            ' | GPA ' || TO_CHAR(r_stu.gpa, 'FM0.0'));
    END LOOP;
    CLOSE c_cohort;
    DBMS_OUTPUT.PUT_LINE('Total students: ' || v_total);
    IF v_total > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average GPA: ' || TO_CHAR(v_sum / v_total, 'FM0.00'));
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        IF c_cohort%ISOPEN THEN CLOSE c_cohort; END IF;   -- always close on error
        RAISE;
END;
/
-- ===========================================
-- TASK C2: Cursor attributes %ISOPEN and %ROWCOUNT
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
DECLARE
    CURSOR c_emp IS
        SELECT employee_id, first_name || ' ' || last_name AS full_name, salary
          FROM employees
         ORDER BY salary DESC;
    r_emp c_emp%ROWTYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('State before OPEN: ' ||
        CASE WHEN c_emp%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
    OPEN c_emp;
    DBMS_OUTPUT.PUT_LINE('State after OPEN: ' ||
        CASE WHEN c_emp%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
    LOOP
        FETCH c_emp INTO r_emp;
        EXIT WHEN c_emp%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || r_emp.full_name ||
                             ' - ' || r_emp.salary);     -- %ROWCOUNT numbers the lines
        EXIT WHEN c_emp%ROWCOUNT = 5;                    -- %ROWCOUNT stops the loop
    END LOOP;
    -- %ROWCOUNT is the number of rows FETCHED so far (5), not the table size:
    -- we stopped fetching after the top 5, so the remaining employees were never read.
    DBMS_OUTPUT.PUT_LINE('ROWCOUNT after loop: ' || c_emp%ROWCOUNT);
    CLOSE c_emp;
    DBMS_OUTPUT.PUT_LINE('State after CLOSE: ' ||
        CASE WHEN c_emp%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
EXCEPTION
    WHEN OTHERS THEN
        IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
        RAISE;
END;
/
-- ===========================================
-- TASK D1: Parameterised cursor + cursor FOR loop (course roster)
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
set serveroutput on;
DECLARE
CURSOR c_roster(p_course_id courses.course_id%TYPE) IS
SELECT s.first_name || ' ' || s.last_name AS full_name,
e.score, e.grade
FROM enrollments e JOIN students s ON s.student_id = e.student_id
WHERE e.course_id = p_course_id
ORDER BY e.score DESC NULLS LAST; -- Put ungraded rows last
v_course_name courses.course_name%TYPE;
v_count NUMBER; v_graded NUMBER; v_total_score NUMBER;
BEGIN
FOR i IN 1..3 LOOP
DECLARE
v_course_id courses.course_id%TYPE;
BEGIN
v_course_id := CASE i WHEN 1 THEN 101 WHEN 2 THEN 103 ELSE 110 END;
SELECT course_name INTO v_course_name
FROM courses WHERE course_id = v_course_id;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name || ' (' || v_course_id || ')');
v_count := 0; v_graded := 0; v_total_score := 0;
FOR r IN c_roster(v_course_id) LOOP -- Oracle manages this cursor
v_count := v_count + 1;
IF r.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_total_score := v_total_score + r.score;
END IF;
DBMS_OUTPUT.PUT_LINE(r.full_name || ' | Score: ' ||
CASE WHEN r.score IS NULL THEN 'Not graded' ELSE TO_CHAR(r.score) END ||
' | Grade: ' || NVL(r.grade, 'Not graded'));
END LOOP;
IF v_count = 0 THEN
DBMS_OUTPUT.PUT_LINE('No students enrolled');
ELSE
DBMS_OUTPUT.PUT_LINE('Number of students: ' || v_count);
DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);
IF v_graded > 0 THEN
DBMS_OUTPUT.PUT_LINE('Average graded score: ' ||
ROUND(v_total_score/v_graded, 2));
ELSE
DBMS_OUTPUT.PUT_LINE('No graded scores');
END IF;
END IF;
END;
END LOOP;
END;
/
-- ===========================================
-- TASK D2: Staff above their department average (nested cursors)
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
set serveroutput on;
DECLARE
    CURSOR c_above (p_department employees.department_name%TYPE,
                    p_min_salary employees.salary%TYPE) IS
        SELECT first_name || ' ' || last_name AS full_name, salary
          FROM employees
         WHERE department = p_department AND salary > p_min_salary
         ORDER BY salary DESC;
    v_avg    NUMBER;
    v_listed NUMBER := 0;
BEGIN
    FOR d IN (SELECT department_id, department_name FROM departments
               ORDER BY department_id) LOOP                 -- outer cursor FOR loop
        SELECT AVG(salary) INTO v_avg                       -- one aggregate row, safe for INTO
          FROM employees WHERE e.department = d.department_name;
        DBMS_OUTPUT.PUT_LINE('=== ' || d.department_name || ' ===');
        IF v_avg IS NULL THEN                               -- AVG of no rows is NULL
            DBMS_OUTPUT.PUT_LINE('  No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Average salary: ' || ROUND(v_avg, 2));
            FOR e IN c_above(d.department_id, v_avg) LOOP   -- inner cursor, 2 parameters
                v_listed := v_listed + 1;
                DBMS_OUTPUT.PUT_LINE('  ' || e.full_name || ' | ' || e.salary ||
                    ' | +' || ROUND(e.salary - v_avg, 2) || ' above average');
            END LOOP;
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_listed);
END;
/
-- ===========================================
-- TASK E1: Change v_report to test all four cases
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
DECLARE
v_report VARCHAR2(20) := 'HONOURS'; -- Try PROBATION, NEW_INTAKE, OTHER
v_cursor SYS_REFCURSOR;
v_student_id students.student_id%TYPE;
v_full_name VARCHAR2(200);
v_gpa students.gpa%TYPE;
v_enrollment_date students.enrollement_date%TYPE;
BEGIN
IF v_report = 'HONOURS' THEN
OPEN v_cursor FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollement_date
FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
ELSIF v_report = 'PROBATION' THEN
OPEN v_cursor FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollement_date
FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN v_cursor FOR
SELECT student_id, first_name || ' ' || last_name, gpa, enrollement_date
FROM students WHERE enrollement_date >= DATE '2024-09-01'
ORDER BY enrollement_date DESC;
ELSE
DBMS_OUTPUT.PUT_LINE('Unknown report type');
END IF;
IF v_report IN ('HONOURS', 'PROBATION', 'NEW_INTAKE') THEN
LOOP
FETCH v_cursor INTO v_student_id, v_full_name, v_gpa, v_enrollment_date;
EXIT WHEN v_cursor%NOTFOUND;
DBMS_OUTPUT.PUT_LINE(v_student_id || ' | ' || v_full_name ||
' | GPA: ' || v_gpa || ' | Enrolled: ' ||
TO_CHAR(v_enrollment_date, 'YYYY-MM-DD'));
END LOOP;
DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
CLOSE v_cursor;
END IF;
EXCEPTION
WHEN OTHERS THEN
IF v_cursor%ISOPEN THEN CLOSE v_cursor; END IF;
RAISE;
END;
/
-- ===========================================
-- TASK F1: FOR UPDATE OF ... and WHERE CURRENT OF (score curve)
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
DECLARE
    CURSOR c_curve IS
        SELECT enrollment_id, student_id, score, grade
          FROM enrollments
         WHERE course_id = 101 AND score IS NOT NULL AND score < 80
           FOR UPDATE OF score, grade;            -- locks the rows we will change
    v_new   enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
    v_count PLS_INTEGER := 0;
BEGIN
    FOR r IN c_curve LOOP
        v_new := LEAST(r.score + 3, 100);          -- +3 points, capped at 100
        v_grade := CASE                            -- Assignment 2 scale
                       WHEN v_new >= 90 THEN 'A'
                       WHEN v_new >= 80 THEN 'B'
                       WHEN v_new >= 70 THEN 'C'
                       WHEN v_new >= 60 THEN 'D'
                       ELSE 'F' END;
        UPDATE enrollments SET score = v_new, grade = v_grade
         WHERE CURRENT OF c_curve;                 -- updates exactly the fetched row
        v_count := v_count + 1;
        DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' || r.score || ' (' ||
            r.grade || ') -> ' || v_new || ' (' || v_grade || ')');
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);
    -- FOR UPDATE protects against other sessions changing/deleting these rows between our
    -- SELECT and UPDATE (lost updates). The locks are released at COMMIT or ROLLBACK.
    -- COMMIT would have saved the curve permanently; ROLLBACK keeps lab data unchanged.
    ROLLBACK;
END;
/
-- ===========================================
-- TASK G1: Computer Science course performance report
-- Student: [Icyiza Uwase Jessica] | ID: [29759]
-- Student: [Niyoyita Larissa Daniella] | ID: [29556]
-- ===========================================
DECLARE
    -- Outer explicit cursor over CS courses
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, max_students
          FROM courses
         WHERE department = 'Computer Science'
         ORDER BY course_code;
    r_course c_courses%ROWTYPE;

    -- Inner cursor with a parameter
    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
         WHERE e.course_id = p_course_id
         ORDER BY s.last_name, s.first_name;

    -- Collections remember graded students so we can list below-average ones
    -- after the average is known (needs a second pass over our own data, not the DB)
    TYPE t_names  IS TABLE OF VARCHAR2(200) INDEX BY PLS_INTEGER;
    TYPE t_scores IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    a_names  t_names;
    a_scores t_scores;

    v_enrolled PLS_INTEGER;
    v_graded   PLS_INTEGER;
    v_min      NUMBER;
    v_maxscore NUMBER;
    v_sum      NUMBER;
    v_avg      NUMBER;
    v_label    VARCHAR2(20);
    v_below    PLS_INTEGER;

    v_courses_done  PLS_INTEGER := 0;
    v_total_below   PLS_INTEGER := 0;
    v_best_avg      NUMBER := NULL;
    v_best_course   courses.course_code%TYPE;
BEGIN
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO r_course;
        EXIT WHEN c_courses%NOTFOUND;

        -- reset per-course figures
        v_enrolled := 0; v_graded := 0; v_sum := 0; v_below := 0;
        v_min := NULL; v_maxscore := NULL; v_avg := NULL;
        a_names.DELETE; a_scores.DELETE;

        FOR r IN c_enr(r_course.course_id) LOOP        -- inner cursor FOR loop
            v_enrolled := v_enrolled + 1;
            IF r.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum := v_sum + r.score;
                a_names(v_graded)  := r.full_name;
                a_scores(v_graded) := r.score;
                IF v_min IS NULL OR r.score < v_min THEN v_min := r.score; END IF;
                IF v_maxscore IS NULL OR r.score > v_maxscore THEN v_maxscore := r.score; END IF;
            END IF;
        END LOOP;

        IF v_graded > 0 THEN v_avg := v_sum / v_graded; END IF;

        v_label := CASE
                       WHEN v_graded = 0 THEN 'No results yet'
                       WHEN v_avg >= 85  THEN 'Strong'
                       WHEN v_avg >= 75  THEN 'Satisfactory'
                       ELSE 'Needs Attention' END;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(r_course.course_code || ' - ' || r_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || r_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || r_course.max_students);
        DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded);
        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Min: ' || v_min || ' | Max: ' || v_maxscore ||
                                 ' | Avg: ' || ROUND(v_avg, 1));
        END IF;
        DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);

        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Below course average:');
            FOR i IN 1 .. v_graded LOOP
                IF a_scores(i) < v_avg THEN
                    v_below := v_below + 1;
                    DBMS_OUTPUT.PUT_LINE('  ' || a_names(i) || ' (' || a_scores(i) || ')');
                END IF;
            END LOOP;
            IF v_below = 0 THEN DBMS_OUTPUT.PUT_LINE('  None'); END IF;
            v_total_below := v_total_below + v_below;
            IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
                v_best_avg := v_avg;
                v_best_course := r_course.course_code;
            END IF;
        END IF;

        v_courses_done := v_courses_done + 1;
    END LOOP;
    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses_done);
    IF v_best_course IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_course || ' (' || ROUND(v_best_avg, 1) || ')');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Highest average: none (no graded courses)');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
EXCEPTION
    WHEN OTHERS THEN
        IF c_courses%ISOPEN THEN CLOSE c_courses; END IF;
        RAISE;
END;
/




