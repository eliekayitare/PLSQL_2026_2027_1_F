SET SERVEROUTPUT ON;

-- ===========================================
-- TASK A1: SQL Query for Graded Student Results
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
SELECT s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id) AS graded_courses,
       ROUND(AVG(e.score), 1) AS average_score,
       MAX(e.score) AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank;


-- ===========================================
-- TASK A2: Course Fill Rate Using a Numeric FOR Loop
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    v_course_code courses.course_code%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_fill_rate NUMBER;
    v_demand VARCHAR2(30);
    v_low_count NUMBER := 0;
    v_moderate_count NUMBER := 0;
    v_high_count NUMBER := 0;
BEGIN
    FOR v_course_id IN 101..115 LOOP
        SELECT c.course_code, c.credits, c.max_students,
               (SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id)
        INTO v_course_code, v_credits, v_max_students, v_enrolled
        FROM courses c
        WHERE c.course_id = v_course_id;

        v_fill_rate := CASE WHEN v_max_students > 0
                            THEN ROUND(v_enrolled / v_max_students * 100, 1)
                            ELSE 0 END;
        v_demand := CASE
                        WHEN v_fill_rate < 20 THEN 'Low Demand'
                        WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                        ELSE 'High Demand'
                    END;

        IF v_demand = 'Low Demand' THEN
            v_low_count := v_low_count + 1;
        ELSIF v_demand = 'Moderate Demand' THEN
            v_moderate_count := v_moderate_count + 1;
        ELSE
            v_high_count := v_high_count + 1;
        END IF;

        DBMS_OUTPUT.PUT_LINE(v_course_code || ' | Credits: ' || v_credits ||
            ' | Enrolled: ' || v_enrolled || ' | Fill rate: ' || v_fill_rate ||
            '% | ' || v_demand);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate_count);
    DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high_count);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('A course ID from 101 to 115 was not found.');
END;
/






-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- COMMIT would permanently save the update; ROLLBACK restores the original data.
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
BEGIN
    UPDATE enrollments
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id
          FROM courses
          WHERE department = 'Mathematics'
      );

    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;

    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    CURSOR c_cohort IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
        FROM students
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;
    v_student c_cohort%ROWTYPE;
    v_count NUMBER := 0;
    v_gpa_total NUMBER := 0;
BEGIN
    OPEN c_cohort;
    LOOP
        FETCH c_cohort INTO v_student;
        EXIT WHEN c_cohort%NOTFOUND;

        v_count := v_count + 1;
        v_gpa_total := v_gpa_total + NVL(v_student.gpa, 0);
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student.full_name || ' (' ||
            v_student.student_id || ') | ' || v_student.email || ' | GPA ' ||
            TO_CHAR(v_student.gpa, 'FM0.0'));
    END LOOP;
    CLOSE c_cohort;

    DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Cohort average GPA: ' || ROUND(v_gpa_total / v_count, 1));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cohort average GPA: 0');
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
-- TASK C2: Cursor Attributes and Top Five Earners
-- %ROWCOUNT is five here because the loop deliberately stops after fetching five rows, not because the table has only five employees.
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    CURSOR c_employees IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        ORDER BY salary DESC;
    v_employee c_employees%ROWTYPE;
BEGIN
    IF c_employees%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor is open before OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor is closed before OPEN');
    END IF;

    OPEN c_employees;
    IF c_employees%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor is open after OPEN');
    END IF;

    LOOP
        EXIT WHEN c_employees%ROWCOUNT = 5;
        FETCH c_employees INTO v_employee;
        EXIT WHEN c_employees%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(c_employees%ROWCOUNT || '. ' || v_employee.first_name ||
            ' ' || v_employee.last_name || ' | Salary: ' || v_employee.salary);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Rows fetched: ' || c_employees%ROWCOUNT);
    CLOSE c_employees;
    DBMS_OUTPUT.PUT_LINE('Cursor is open after CLOSE: ' ||
        CASE WHEN c_employees%ISOPEN THEN 'TRUE' ELSE 'FALSE' END);
EXCEPTION
    WHEN OTHERS THEN
        IF c_employees%ISOPEN THEN
            CLOSE c_employees;
        END IF;
        RAISE;
END;
/


-- ===========================================
-- TASK D1: Course Roster with a Parameterized Cursor FOR Loop
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    CURSOR c_roster(p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
        FROM enrollments e
        JOIN students s ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id
        ORDER BY CASE WHEN e.score IS NULL THEN 1 ELSE 0 END, e.score DESC;
    v_course_name courses.course_name%TYPE;
    v_students NUMBER;
    v_graded NUMBER;
    v_score_total NUMBER;
BEGIN
    FOR v_course_id IN (SELECT column_value AS course_id
                        FROM TABLE(sys.odcinumberlist(101, 103, 110))) LOOP
        BEGIN
            SELECT course_name INTO v_course_name
            FROM courses WHERE course_id = v_course_id.course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Course ' || v_course_id.course_id || ' not found');
                CONTINUE;
        END;

        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name || ' (' || v_course_id.course_id || ')');
        v_students := 0;
        v_graded := 0;
        v_score_total := 0;

        FOR r IN c_roster(v_course_id.course_id) LOOP
            v_students := v_students + 1;
            IF r.score IS NULL THEN
                DBMS_OUTPUT.PUT_LINE(r.full_name || ' | Not graded | Grade: ' || NVL(r.grade, 'N/A'));
            ELSE
                v_graded := v_graded + 1;
                v_score_total := v_score_total + r.score;
                DBMS_OUTPUT.PUT_LINE(r.full_name || ' | Score: ' || r.score ||
                                     ' | Grade: ' || NVL(r.grade, 'N/A'));
            END IF;
        END LOOP;

        IF v_students = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Number of students: ' || v_students);
            DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);
            IF v_graded > 0 THEN
                DBMS_OUTPUT.PUT_LINE('Average graded score: ' || ROUND(v_score_total / v_graded, 1));
            ELSE
                DBMS_OUTPUT.PUT_LINE('Average graded score: N/A');
            END IF;
        END IF;
    END LOOP;
END;
/



-- ===========================================
-- TASK D2: Employees Above Their Department Average
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    CURSOR c_departments IS
        SELECT department_id, department_name
        FROM departments
        ORDER BY department_id;
    CURSOR c_above_average(p_department departments.department_name%TYPE,
                           p_min_salary employees.salary%TYPE) IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE department = p_department
          AND salary > p_min_salary
        ORDER BY salary DESC;
    v_average_salary employees.salary%TYPE;
    v_staff_count NUMBER;
    v_total_listed NUMBER := 0;
BEGIN
    FOR d IN c_departments LOOP
        SELECT AVG(salary), COUNT(*)
        INTO v_average_salary, v_staff_count
        FROM employees
        WHERE department = d.department_name;

        DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name);
        IF v_staff_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE
            FOR e IN c_above_average(d.department_name, v_average_salary) LOOP
                DBMS_OUTPUT.PUT_LINE(e.first_name || ' ' || e.last_name ||
                    ' | Salary: ' || e.salary || ' | Above average by: ' ||
                    ROUND(e.salary - v_average_salary, 2));
                v_total_listed := v_total_listed + 1;
            END LOOP;
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total_listed);
END;
/




-- ===========================================
-- TASK E1: SYS_REFCURSOR for Four Report Cases
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20);
    v_student_id students.student_id%TYPE;
    v_full_name VARCHAR2(200);
    v_gpa students.gpa%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_rows NUMBER;
BEGIN
    FOR i IN 1..4 LOOP
        CASE i
            WHEN 1 THEN v_report := 'HONOURS';
            WHEN 2 THEN v_report := 'PROBATION';
            WHEN 3 THEN v_report := 'NEW_INTAKE';
            ELSE v_report := 'UNKNOWN';
        END CASE;

        DBMS_OUTPUT.PUT_LINE('Report: ' || v_report);
        IF v_report = 'HONOURS' THEN
            OPEN v_cursor FOR
                SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
        ELSIF v_report = 'PROBATION' THEN
            OPEN v_cursor FOR
                SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
        ELSIF v_report = 'NEW_INTAKE' THEN
            OPEN v_cursor FOR
                SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                FROM students WHERE enrollment_date >= DATE '2024-09-01'
                ORDER BY enrollment_date DESC;
        ELSE
            DBMS_OUTPUT.PUT_LINE('Unknown report type');
        END IF;

        IF v_report IN ('HONOURS', 'PROBATION', 'NEW_INTAKE') THEN
            v_rows := 0;
            LOOP
                FETCH v_cursor INTO v_student_id, v_full_name, v_gpa, v_enrollment_date;
                EXIT WHEN v_cursor%NOTFOUND;
                v_rows := v_rows + 1;
                DBMS_OUTPUT.PUT_LINE(v_student_id || ' | ' || v_full_name ||
                    ' | GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A') ||
                    ' | Enrolled: ' || TO_CHAR(v_enrollment_date, 'YYYY-MM-DD'));
            END LOOP;
            DBMS_OUTPUT.PUT_LINE('Rows: ' || v_cursor%ROWCOUNT);
            CLOSE v_cursor;
        END IF;
    END LOOP;
EXCEPTION
    WHEN OTHERS THEN
        IF v_cursor%ISOPEN THEN
            CLOSE v_cursor;
        END IF;
        RAISE;
END;
/


-- ===========================================
-- TASK F1: FOR UPDATE and WHERE CURRENT OF
-- FOR UPDATE locks the selected rows against conflicting updates; COMMIT or ROLLBACK releases the row locks.
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    CURSOR c_curve IS
        SELECT enrollment_id, student_id, score, grade
        FROM enrollments
        WHERE course_id = 101
          AND score IS NOT NULL
          AND score < 80
        FOR UPDATE OF score, grade;
    v_new_score enrollments.score%TYPE;
    v_new_grade enrollments.grade%TYPE;
    v_count NUMBER := 0;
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
        SET score = v_new_score, grade = v_new_grade
        WHERE CURRENT OF c_curve;

        DBMS_OUTPUT.PUT_LINE('Student ' || r.student_id || ': ' || r.score ||
            ' (' || r.grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
        v_count := v_count + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_count);
    ROLLBACK;
END;
/



-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, max_students
        FROM courses
        WHERE department = 'Computer Science'
        ORDER BY course_code;
    CURSOR c_enrollments(p_course_id courses.course_id%TYPE) IS
        SELECT e.student_id, s.first_name || ' ' || s.last_name AS full_name, e.score
        FROM enrollments e
        JOIN students s ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id;
    v_course c_courses%ROWTYPE;
    v_enrolled NUMBER;
    v_graded NUMBER;
    v_score_total NUMBER;
    v_min_score enrollments.score%TYPE;
    v_max_score enrollments.score%TYPE;
    v_average_score NUMBER;
    v_label VARCHAR2(30);
    v_courses_processed NUMBER := 0;
    v_best_course_code courses.course_code%TYPE;
    v_best_average NUMBER := -1;
    v_below_average_total NUMBER := 0;
    v_below_this_course NUMBER;
BEGIN
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_courses_processed := v_courses_processed + 1;
        v_enrolled := 0;
        v_graded := 0;
        v_score_total := 0;
        v_min_score := NULL;
        v_max_score := NULL;
        v_below_this_course := 0;

        FOR e IN c_enrollments(v_course.course_id) LOOP
            v_enrolled := v_enrolled + 1;
            IF e.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_score_total := v_score_total + e.score;
                IF v_min_score IS NULL OR e.score < v_min_score THEN
                    v_min_score := e.score;
                END IF;
                IF v_max_score IS NULL OR e.score > v_max_score THEN
                    v_max_score := e.score;
                END IF;
            END IF;
        END LOOP;

        IF v_graded > 0 THEN
            v_average_score := v_score_total / v_graded;
            v_label := CASE
                           WHEN v_average_score >= 85 THEN 'Strong'
                           WHEN v_average_score >= 75 THEN 'Satisfactory'
                           ELSE 'Needs Attention'
                       END;
            IF v_average_score > v_best_average THEN
                v_best_average := v_average_score;
                v_best_course_code := v_course.course_code;
            END IF;
        ELSE
            v_average_score := NULL;
            v_label := 'No results yet';
        END IF;

        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
        DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);
        DBMS_OUTPUT.PUT_LINE('Minimum: ' || NVL(TO_CHAR(v_min_score), 'N/A') ||
            ' | Maximum: ' || NVL(TO_CHAR(v_max_score), 'N/A') ||
            ' | Average: ' || NVL(TO_CHAR(ROUND(v_average_score, 1)), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Performance: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('Students scoring below the course average:');

        IF v_graded > 0 THEN
            FOR e IN c_enrollments(v_course.course_id) LOOP
                IF e.score IS NOT NULL AND e.score < v_average_score THEN
                    DBMS_OUTPUT.PUT_LINE('  ' || e.full_name || ' | ' || e.score);
                    v_below_this_course := v_below_this_course + 1;
                    v_below_average_total := v_below_average_total + 1;
                END IF;
            END LOOP;
        END IF;
        IF v_below_this_course = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  None');
        END IF;
    END LOOP;
    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('Summary');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses_processed);
    IF v_best_average >= 0 THEN
        DBMS_OUTPUT.PUT_LINE('Course with highest average: ' || v_best_course_code ||
            ' | Average: ' || ROUND(v_best_average, 1));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Course with highest average: No graded results');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Total below-average students found: ' || v_below_average_total);
EXCEPTION
    WHEN OTHERS THEN
        IF c_courses%ISOPEN THEN
            CLOSE c_courses;
        END IF;
        RAISE;
END;
/
