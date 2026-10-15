-- Tak A1: SQL that joins enrollments to students and using group by,having and rank().
-- Students: MBABAZI KEZA Fidelis ID:20251SEN178
--           Melissa Fred         ID:20251SEN184
SELECT
    s.first_name || ' ' || s.last_name   AS full_name,
    COUNT(e.score)                       AS graded_courses,
    ROUND(AVG(e.score), 1)               AS average_score,
    MAX(e.score)                         AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM students s
JOIN enrollments e
      ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank;


--A2:
SET SERVEROUTPUT ON
DECLARE
    v_code      courses.course_code%TYPE;
    v_credits   courses.credits%TYPE;
    v_max       courses.max_students%TYPE;
    v_enrolled  NUMBER;
    v_fill      NUMBER;
    v_label     VARCHAR2(20);
    v_low       NUMBER := 0;
    v_moderate  NUMBER := 0;
    v_high      NUMBER := 0;
BEGIN
    FOR i IN 101..115 LOOP
        BEGIN
            SELECT course_code, credits, max_students
              INTO v_code, v_credits, v_max
              FROM courses
             WHERE course_id = i;

            SELECT COUNT(*) INTO v_enrolled
              FROM enrollments
             WHERE course_id = i;

            v_fill := CASE WHEN NVL(v_max, 0) = 0 THEN 0
                           ELSE ROUND(v_enrolled / v_max * 100, 1) END;

            v_label := CASE
                          WHEN v_fill < 20 THEN 'Low Demand'
                          WHEN v_fill < 50 THEN 'Moderate Demand'
                          ELSE 'High Demand'
                       END;

            IF v_label = 'Low Demand' THEN
                v_low := v_low + 1;
            ELSIF v_label = 'Moderate Demand' THEN
                v_moderate := v_moderate + 1;
            ELSE
                v_high := v_high + 1;
            END IF;

            DBMS_OUTPUT.PUT_LINE(v_code || ' | Credits: ' || v_credits ||
                ' | Enrolled: ' || v_enrolled ||
                ' | Fill rate: ' || TO_CHAR(v_fill, 'FM990.0') || '% | ' || v_label);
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

--B1:
BEGIN
    UPDATE enrollments
       SET status = 'Completed'
     WHERE score IS NOT NULL
       AND course_id IN (SELECT course_id
                           FROM courses
                          WHERE department = 'Mathematics');

    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;

    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/   

--B2:
DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE  := 999;   -- run 2: 105
BEGIN
    DELETE FROM enrollments
     WHERE student_id = v_student_id
       AND course_id  = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' ||
                             v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;

    -- SQL%ISOPEN is always FALSE because Oracle opens the implicit cursor,
    -- runs the statement and closes the cursor automatically as soon as the
    -- statement finishes. By the time any code can test it, it is already closed.
END;
/

--C1:
DECLARE
    CURSOR c_cohort IS
        SELECT student_id,
               first_name || ' ' || last_name AS full_name,
               email,
               gpa
          FROM students
         WHERE enrollment_date = DATE '2024-09-01'
         ORDER BY gpa DESC;

    v_rec    c_cohort%ROWTYPE;
    v_count  NUMBER := 0;
    v_sum    NUMBER := 0;
BEGIN
    OPEN c_cohort;
    LOOP
        FETCH c_cohort INTO v_rec;
        EXIT WHEN c_cohort%NOTFOUND;

        v_count := v_count + 1;
        v_sum   := v_sum + v_rec.gpa;

        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_rec.full_name ||
            ' (' || v_rec.student_id || ') | ' || v_rec.email ||
            ' | GPA ' || TO_CHAR(v_rec.gpa, 'FM0.0'));
    END LOOP;
    CLOSE c_cohort;

    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No students in this cohort');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
        DBMS_OUTPUT.PUT_LINE('Cohort average GPA: ' ||
                             TO_CHAR(v_sum / v_count, 'FM0.00'));
    END IF;
END;
/

--C2
DECLARE
    CURSOR c_emp IS
        SELECT employee_id,
               first_name || ' ' || last_name AS full_name,
               salary
          FROM employees
         ORDER BY salary DESC NULLS LAST;

    v_rec c_emp%ROWTYPE;

    PROCEDURE show_state(p_label VARCHAR2) IS
    BEGIN
        IF c_emp%ISOPEN THEN
            DBMS_OUTPUT.PUT_LINE(p_label || ': cursor is OPEN');
        ELSE
            DBMS_OUTPUT.PUT_LINE(p_label || ': cursor is CLOSED');
        END IF;
    END;
BEGIN
    show_state('Before OPEN');
    OPEN c_emp;
    show_state('After OPEN');

    LOOP
        FETCH c_emp INTO v_rec;
        EXIT WHEN c_emp%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_rec.full_name ||
                             ' - ' || v_rec.salary);
        EXIT WHEN c_emp%ROWCOUNT = 5;
    END LOOP;

    -- %ROWCOUNT is the number of rows fetched so far, not the size of the
    -- table. The loop stops after the 5th fetch, so it is 5 even though
    -- the cursor could return many more employees.
    DBMS_OUTPUT.PUT_LINE('%ROWCOUNT after loop: ' || c_emp%ROWCOUNT);

    CLOSE c_emp;
    show_state('After CLOSE');
END;
/

--D1:
DECLARE
    CURSOR c_roster (p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name,
               e.score,
               e.grade
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
         WHERE e.course_id = p_course_id
         ORDER BY e.score DESC NULLS LAST, s.last_name;

    v_total   NUMBER;
    v_graded  NUMBER;
    v_sum     NUMBER;
BEGIN
    FOR c IN (SELECT course_id, course_name
                FROM courses
               WHERE course_id IN (101, 103, 110)
               ORDER BY course_id) LOOP

        DBMS_OUTPUT.PUT_LINE('=== ' || c.course_name || ' (' || c.course_id || ') ===');
        v_total := 0;  v_graded := 0;  v_sum := 0;

        FOR r IN c_roster(c.course_id) LOOP
            v_total := v_total + 1;
            IF r.score IS NULL THEN
                DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | Not graded');
            ELSE
                v_graded := v_graded + 1;
                v_sum    := v_sum + r.score;
                DBMS_OUTPUT.PUT_LINE('  ' || r.full_name || ' | ' ||
                    TO_CHAR(r.score, 'FM990.0') || ' | ' || NVL(r.grade, '-'));
            END IF;
        END LOOP;

        IF v_total = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Students: ' || v_total || ' | Graded: ' || v_graded ||
                ' | Average: ' ||
                CASE WHEN v_graded = 0 THEN 'n/a'
                     ELSE TO_CHAR(v_sum / v_graded, 'FM990.0') END);
        END IF;
    END LOOP;
END;
/

--D2:
DECLARE
    CURSOR c_above (p_department employees.department%TYPE,
                    p_min_salary NUMBER) IS
        SELECT first_name || ' ' || last_name AS full_name, salary
          FROM employees
         WHERE department = p_department
           AND salary > p_min_salary
         ORDER BY salary DESC;

    v_avg     NUMBER;
    v_listed  NUMBER;
    v_total   NUMBER := 0;
BEGIN
    FOR d IN (SELECT department_name FROM departments ORDER BY department_name) LOOP
        DBMS_OUTPUT.PUT_LINE('--- ' || d.department_name || ' ---');

        SELECT AVG(salary) INTO v_avg
          FROM employees
         WHERE department = d.department_name;

        IF v_avg IS NULL THEN
            DBMS_OUTPUT.PUT_LINE('  No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Average salary: ' || TO_CHAR(v_avg, 'FM999,999,990.00'));
            v_listed := 0;

            FOR e IN c_above(d.department_name, v_avg) LOOP
                v_listed := v_listed + 1;
                v_total  := v_total + 1;
                DBMS_OUTPUT.PUT_LINE('  ' || e.full_name || ' | ' ||
                    TO_CHAR(e.salary, 'FM999,999,990.00') || ' | +' ||
                    TO_CHAR(e.salary - v_avg, 'FM999,999,990.00') || ' above average');
            END LOOP;

            IF v_listed = 0 THEN
                DBMS_OUTPUT.PUT_LINE('  No employees above the average');
            END IF;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/

--E1:
SET SERVEROUTPUT ON
DECLARE
    v_cursor   SYS_REFCURSOR;
    v_report   VARCHAR2(20) := 'HONOURS';   -- change per run: HONOURS, PROBATION, NEW_INTAKE, XYZ
    v_opened   BOOLEAN := FALSE;

    v_id       students.student_id%TYPE;
    v_name     VARCHAR2(200);
    v_gpa      students.gpa%TYPE;
    v_enrolled students.enrollment_date%TYPE;
BEGIN
    IF UPPER(TRIM(v_report)) = 'HONOURS' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name AS full_name,
                   gpa, enrollment_date
              FROM students
             WHERE gpa >= 3.7
             ORDER BY gpa DESC, student_id;
        v_opened := TRUE;
    ELSIF UPPER(TRIM(v_report)) = 'PROBATION' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name AS full_name,
                   gpa, enrollment_date
              FROM students
             WHERE gpa < 3.0
             ORDER BY gpa ASC, student_id;
        v_opened := TRUE;
    ELSIF UPPER(TRIM(v_report)) = 'NEW_INTAKE' THEN
        OPEN v_cursor FOR
            SELECT student_id, first_name || ' ' || last_name AS full_name,
                   gpa, enrollment_date
              FROM students
             WHERE enrollment_date >= DATE '2024-09-01'
             ORDER BY enrollment_date DESC, student_id;
        v_opened := TRUE;
    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
    END IF;

    IF v_opened THEN
        DBMS_OUTPUT.PUT_LINE('Report: ' || UPPER(TRIM(v_report)));
        LOOP
            FETCH v_cursor INTO v_id, v_name, v_gpa, v_enrolled;
            EXIT WHEN v_cursor%NOTFOUND;
            DBMS_OUTPUT.PUT_LINE(v_id || ' | ' || v_name || ' | GPA ' ||
                TO_CHAR(v_gpa, 'FM0.00') || ' | ' ||
                TO_CHAR(v_enrolled, 'YYYY-MM-DD'));
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('Rows returned: ' || v_cursor%ROWCOUNT);
        CLOSE v_cursor;
    END IF;
END;
/

--F1:
DECLARE
    CURSOR c_course IS
        SELECT course_id, course_code, course_name, instructor, max_students
          FROM courses
         WHERE department = 'Computer Science'
         ORDER BY course_code;

    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
         WHERE e.course_id = p_course_id
         ORDER BY s.last_name, s.first_name;

    v_course      c_course%ROWTYPE;
    v_enrolled    NUMBER;
    v_graded      NUMBER;
    v_sum         NUMBER;
    v_min         NUMBER;
    v_max         NUMBER;
    v_avg         NUMBER;
    v_label       VARCHAR2(20);
    v_below       NUMBER;
    v_names       VARCHAR2(4000);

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
        v_enrolled := 0;  v_graded := 0;  v_sum := 0;
        v_min := NULL;    v_max := NULL;  v_avg := NULL;
        v_below := 0;     v_names := NULL;

        -- Pass 1: totals, minimum, maximum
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

        v_label := CASE
                      WHEN v_graded = 0 THEN 'No results yet'
                      WHEN v_avg >= 85  THEN 'Strong'
                      WHEN v_avg >= 75  THEN 'Satisfactory'
                      ELSE 'Needs Attention'
                   END;

        -- Pass 2: students scoring below the course average
        IF v_graded > 0 THEN
            FOR r IN c_enr(v_course.course_id) LOOP
                IF r.score IS NOT NULL AND r.score < v_avg THEN
                    v_below := v_below + 1;
                    v_names := v_names || CASE WHEN v_names IS NULL THEN '' ELSE ', ' END
                                       || r.full_name;
                END IF;
            END LOOP;
            v_total_below := v_total_below + v_below;

            IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
                v_best_avg  := v_avg;
                v_best_code := v_course.course_code;
            END IF;
        END IF;

        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('  Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
        DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded);
        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('  Min: ' || TO_CHAR(v_min, 'FM990.0') ||
                                 ' | Max: ' || TO_CHAR(v_max, 'FM990.0') ||
                                 ' | Avg: ' || TO_CHAR(v_avg, 'FM990.00'));
        END IF;
        DBMS_OUTPUT.PUT_LINE('  Label: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('  Below average (' || v_below || '): ' ||
                             NVL(v_names, 'None'));
        DBMS_OUTPUT.PUT_LINE('');
    END LOOP;
    CLOSE c_course;

    DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
    DBMS_OUTPUT.PUT_LINE('Highest average: ' ||
        NVL(v_best_code || ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')', 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
END;
/

--G1:
DECLARE
    CURSOR c_course IS
        SELECT course_id, course_code, course_name, instructor, max_students
          FROM courses
         WHERE department = 'Computer Science'
         ORDER BY course_code;

    CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
         WHERE e.course_id = p_course_id
         ORDER BY s.last_name, s.first_name;

    v_course      c_course%ROWTYPE;
    v_enrolled    NUMBER;
    v_graded      NUMBER;
    v_sum         NUMBER;
    v_min         NUMBER;
    v_max         NUMBER;
    v_avg         NUMBER;
    v_label       VARCHAR2(20);
    v_below       NUMBER;
    v_names       VARCHAR2(4000);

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
        v_enrolled := 0;  v_graded := 0;  v_sum := 0;
        v_min := NULL;    v_max := NULL;  v_avg := NULL;
        v_below := 0;     v_names := NULL;

        -- Pass 1: totals, minimum, maximum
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

        v_label := CASE
                      WHEN v_graded = 0 THEN 'No results yet'
                      WHEN v_avg >= 85  THEN 'Strong'
                      WHEN v_avg >= 75  THEN 'Satisfactory'
                      ELSE 'Needs Attention'
                   END;

        -- Pass 2: students scoring below the course average
        IF v_graded > 0 THEN
            FOR r IN c_enr(v_course.course_id) LOOP
                IF r.score IS NOT NULL AND r.score < v_avg THEN
                    v_below := v_below + 1;
                    v_names := v_names || CASE WHEN v_names IS NULL THEN '' ELSE ', ' END
                                       || r.full_name;
                END IF;
            END LOOP;
            v_total_below := v_total_below + v_below;

            IF v_best_avg IS NULL OR v_avg > v_best_avg THEN
                v_best_avg  := v_avg;
                v_best_code := v_course.course_code;
            END IF;
        END IF;

        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('  Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('  Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
        DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_graded);
        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('  Min: ' || TO_CHAR(v_min, 'FM990.0') ||
                                 ' | Max: ' || TO_CHAR(v_max, 'FM990.0') ||
                                 ' | Avg: ' || TO_CHAR(v_avg, 'FM990.00'));
        END IF;
        DBMS_OUTPUT.PUT_LINE('  Label: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('  Below average (' || v_below || '): ' ||
                             NVL(v_names, 'None'));
        DBMS_OUTPUT.PUT_LINE('');
    END LOOP;
    CLOSE c_course;

    DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
    DBMS_OUTPUT.PUT_LINE('Highest average: ' ||
        NVL(v_best_code || ' (' || TO_CHAR(v_best_avg, 'FM990.00') || ')', 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);
END;
/




