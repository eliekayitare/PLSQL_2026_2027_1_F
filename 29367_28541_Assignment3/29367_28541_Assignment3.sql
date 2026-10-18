
-- ===========================================
-- TASK A1: SQL
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ===========================================

SELECT
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.score) AS graded_courses,
    ROUND(AVG(e.score), 1) AS average_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS average_rank
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name
HAVING AVG(e.score) >= 85
ORDER BY average_rank;

-- ===========================================
-- TASK A2: PL/SQL 
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_course_code    courses.course_code%TYPE;
    v_credits        courses.credits%TYPE;
    v_max_students   courses.max_students%TYPE;
    v_enrolled       NUMBER;
    v_fill_rate      NUMBER;
    v_demand         VARCHAR2(30);

    v_low_count      NUMBER := 0;
    v_moderate_count NUMBER := 0;
    v_high_count     NUMBER := 0;
BEGIN

    FOR v_course_id IN 101..115 LOOP

        SELECT course_code,
               credits,
               max_students
        INTO v_course_code,
             v_credits,
             v_max_students
        FROM courses
        WHERE course_id = v_course_id;

        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = v_course_id;

        v_fill_rate := ROUND((v_enrolled / v_max_students) * 100, 1);

        CASE
            WHEN v_fill_rate < 20 THEN
                v_demand := 'Low Demand';

            WHEN v_fill_rate < 50 THEN
                v_demand := 'Moderate Demand';

            ELSE
                v_demand := 'High Demand';
        END CASE;

        IF v_demand = 'Low Demand' THEN
            v_low_count := v_low_count + 1;

        ELSIF v_demand = 'Moderate Demand' THEN
            v_moderate_count := v_moderate_count + 1;

        ELSE
            v_high_count := v_high_count + 1;
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course_code ||
            ' | Credits: ' || v_credits ||
            ' | Enrolled: ' || v_enrolled ||
            ' | Fill Rate: ' || v_fill_rate || '%' ||
            ' | ' || v_demand
        );

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('-----------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate_count);
    DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high_count);

END;
/

--SECTION B

-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_rows_updated NUMBER;
BEGIN
    
    UPDATE ENROLLMENTS
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id
          FROM COURSES
          WHERE department = 'Mathematics'
      );

    v_rows_updated := SQL%ROWCOUNT;

   
    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(
            v_rows_updated || ' enrollment(s) marked as Completed'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;

    -- Roll back the changes to preserve the original database.
    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- ===========================================
-- TASK B2: SQL%NOTFOUND
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_student_id ENROLLMENTS.student_id%TYPE := 1050;
    v_course_id  ENROLLMENTS.course_id%TYPE := 999;
BEGIN
    
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE(
            'No enrollment found for student ' ||
            v_student_id || ' in course ' || v_course_id
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

   
    ROLLBACK;
END;
/

--SECOND TESTING--

DECLARE
    v_student_id ENROLLMENTS.student_id%TYPE := 1050;
    v_course_id  ENROLLMENTS.course_id%TYPE := 105;
BEGIN
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE(
            'No enrollment found for student ' ||
            v_student_id || ' in course ' || v_course_id
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;
END;
/


-- ==================================================
-- QUESTION C1: OPEN, FETCH, CLOSE WITH %ROWTYPE
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ==================================================

SET SERVEROUTPUT ON;

DECLARE
    CURSOR student_cursor IS
        SELECT student_id,
               first_name || ' ' || last_name AS full_name,
               email,
               gpa
        FROM STUDENTS
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;

    v_student student_cursor%ROWTYPE;
    v_count NUMBER := 0;
    v_total_gpa NUMBER := 0;
    v_average_gpa NUMBER;
BEGIN
    OPEN student_cursor;

    LOOP
        FETCH student_cursor INTO v_student;
        EXIT WHEN student_cursor%NOTFOUND;

        v_count := v_count + 1;
        v_total_gpa := v_total_gpa + v_student.gpa;

        DBMS_OUTPUT.PUT_LINE(
            v_count || '. ' ||
            v_student.full_name || ' (' ||
            v_student.student_id || ') | ' ||
            v_student.email || ' | GPA ' ||
            TO_CHAR(v_student.gpa, 'FM990.0')
        );
    END LOOP;

    CLOSE student_cursor;

    IF v_count > 0 THEN
        v_average_gpa := v_total_gpa / v_count;

        DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);
        DBMS_OUTPUT.PUT_LINE(
            'Average GPA: ' || TO_CHAR(v_average_gpa, 'FM990.00')
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('No students found in this cohort.');
        DBMS_OUTPUT.PUT_LINE('Total students: 0');
    END IF;

EXCEPTION
    WHEN OTHERS THEN
        IF student_cursor%ISOPEN THEN
            CLOSE student_cursor;
        END IF;
        RAISE;
END;
/

-- ==================================================
-- QUESTION C2: CURSOR ATTRIBUTES
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ==================================================

SET SERVEROUTPUT ON;

DECLARE
    CURSOR employee_cursor IS
        SELECT employee_id,
               first_name,
               last_name,
               salary
        FROM EMPLOYEES
        ORDER BY salary DESC;

    v_employee employee_cursor%ROWTYPE;
BEGIN
    IF employee_cursor%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state before opening: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state before opening: CLOSED');
    END IF;

    OPEN employee_cursor;

    IF employee_cursor%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after opening: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state after opening: CLOSED');
    END IF;

    LOOP
        FETCH employee_cursor INTO v_employee;
        EXIT WHEN employee_cursor%NOTFOUND
              OR employee_cursor%ROWCOUNT >= 5;

        DBMS_OUTPUT.PUT_LINE(
            employee_cursor%ROWCOUNT || '. ' ||
            v_employee.first_name || ' ' ||
            v_employee.last_name ||
            ' | Salary: ' || v_employee.salary
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Rows fetched: ' || employee_cursor%ROWCOUNT
    );

    CLOSE employee_cursor;

    IF employee_cursor%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after closing: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state after closing: CLOSED');
    END IF;
END;
/

-- ==================================================
-- QUESTION D1: COURSE ROSTER
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ==================================================

SET SERVEROUTPUT ON;

DECLARE
    CURSOR student_cursor(p_course_id COURSES.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name,
               e.score,
               e.grade
        FROM ENROLLMENTS e
        JOIN STUDENTS s
            ON e.student_id = s.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;

    v_course_name COURSES.course_name%TYPE;
    v_total_students NUMBER;
    v_graded_students NUMBER;
    v_total_score NUMBER;
    v_average_score NUMBER;
BEGIN
    FOR c IN (
        SELECT course_id, course_name
        FROM COURSES
        WHERE course_id IN (101, 103, 110)
        ORDER BY course_id
    )
    LOOP
        v_course_name := c.course_name;
        v_total_students := 0;
        v_graded_students := 0;
        v_total_score := 0;

        DBMS_OUTPUT.PUT_LINE('================================');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Course ID: ' || c.course_id);
        DBMS_OUTPUT.PUT_LINE('================================');

        FOR v_student IN student_cursor(c.course_id)
        LOOP
            v_total_students := v_total_students + 1;

            IF v_student.score IS NULL THEN
                DBMS_OUTPUT.PUT_LINE(
                    v_student.full_name || ' | Not graded'
                );
            ELSE
                v_graded_students := v_graded_students + 1;
                v_total_score := v_total_score + v_student.score;

                DBMS_OUTPUT.PUT_LINE(
                    v_student.full_name ||
                    ' | Score: ' || v_student.score ||
                    ' | Grade: ' || NVL(v_student.grade, 'N/A')
                );
            END IF;
        END LOOP;

        IF v_total_students = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'Number of students: ' || v_total_students
            );

            DBMS_OUTPUT.PUT_LINE(
                'Number graded: ' || v_graded_students
            );

            IF v_graded_students > 0 THEN
                v_average_score := v_total_score / v_graded_students;

                DBMS_OUTPUT.PUT_LINE(
                    'Average score: ' ||
                    TO_CHAR(v_average_score, 'FM990.00')
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE('Average score: No graded scores');
            END IF;
        END IF;

        DBMS_OUTPUT.PUT_LINE(' ');
    END LOOP;
END;
/



-- ==================================================
-- QUESTION D2: STAFF ABOVE THEIR DEPARTMENT AVERAGE
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ==================================================

SET SERVEROUTPUT ON;

DECLARE
    CURSOR employee_cursor(
        p_department EMPLOYEES.department%TYPE,
        p_min_salary EMPLOYEES.salary%TYPE
    ) IS
        SELECT employee_id,
               first_name,
               last_name,
               salary
        FROM EMPLOYEES
        WHERE department = p_department
          AND salary > p_min_salary
        ORDER BY salary DESC;

    v_average_salary EMPLOYEES.salary%TYPE;
    v_staff_count NUMBER;
    v_total_listed NUMBER := 0;
BEGIN
    FOR d IN (
        SELECT department_name
        FROM DEPARTMENTS
        ORDER BY department_name
    )
    LOOP
        SELECT AVG(salary), COUNT(*)
        INTO v_average_salary, v_staff_count
        FROM EMPLOYEES
        WHERE department = d.department_name;

        DBMS_OUTPUT.PUT_LINE('====================================');
        DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name);

        IF v_staff_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'Department average salary: ' ||
                TO_CHAR(v_average_salary, 'FM9999990.00')
            );

            DECLARE
                v_found_employee BOOLEAN := FALSE;
            BEGIN
                FOR e IN employee_cursor(
                    d.department_name,
                    v_average_salary
                )
                LOOP
                    v_found_employee := TRUE;
                    v_total_listed := v_total_listed + 1;

                    DBMS_OUTPUT.PUT_LINE(
                        e.first_name || ' ' || e.last_name ||
                        ' | Salary: ' ||
                        TO_CHAR(e.salary, 'FM9999990.00') ||
                        ' | Above average by: ' ||
                        TO_CHAR(
                            e.salary - v_average_salary,
                            'FM9999990.00'
                        )
                    );
                END LOOP;

                IF NOT v_found_employee THEN
                    DBMS_OUTPUT.PUT_LINE(
                        'No employees earn above the department average'
                    );
                END IF;
            END;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('====================================');
    DBMS_OUTPUT.PUT_LINE(
        'Total employees listed: ' || v_total_listed
    );
END;
/



-- ==================================================
-- QUESTION E1: ONE CURSOR, THREE REPORTS
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ==================================================

SET SERVEROUTPUT ON;

DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20) := 'HONOURS';

    v_student_id STUDENTS.student_id%TYPE;
    v_full_name VARCHAR2(200);
    v_gpa STUDENTS.gpa%TYPE;
    v_enrollment_date STUDENTS.enrollment_date%TYPE;

    v_count NUMBER := 0;
BEGIN
    IF v_report = 'HONOURS' THEN
        OPEN v_cursor FOR
            SELECT student_id,
                   first_name || ' ' || last_name AS full_name,
                   gpa,
                   enrollment_date
            FROM STUDENTS
            WHERE gpa >= 3.7
            ORDER BY gpa DESC;

    ELSIF v_report = 'PROBATION' THEN
        OPEN v_cursor FOR
            SELECT student_id,
                   first_name || ' ' || last_name AS full_name,
                   gpa,
                   enrollment_date
            FROM STUDENTS
            WHERE gpa < 3.0
            ORDER BY gpa ASC;

    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN v_cursor FOR
            SELECT student_id,
                   first_name || ' ' || last_name AS full_name,
                   gpa,
                   enrollment_date
            FROM STUDENTS
            WHERE enrollment_date >= DATE '2024-09-01'
            ORDER BY enrollment_date DESC;

    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
    END IF;

    IF v_report IN ('HONOURS', 'PROBATION', 'NEW_INTAKE') THEN
        LOOP
            FETCH v_cursor
            INTO v_student_id, v_full_name, v_gpa, v_enrollment_date;

            EXIT WHEN v_cursor%NOTFOUND;

            v_count := v_count + 1;

            DBMS_OUTPUT.PUT_LINE(
                v_student_id || ' | ' ||
                v_full_name || ' | GPA: ' ||
                TO_CHAR(v_gpa, 'FM990.00') ||
                ' | Enrollment date: ' ||
                TO_CHAR(v_enrollment_date, 'YYYY-MM-DD')
            );
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('Total students: ' || v_cursor%ROWCOUNT);

        CLOSE v_cursor;
    END IF;
END;
/



-- ==================================================
-- QUESTION F1: SCORE CURVE
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ==================================================

SET SERVEROUTPUT ON;

DECLARE
    CURSOR score_cursor IS
        SELECT student_id, course_id, score, grade
        FROM ENROLLMENTS
        WHERE course_id = 101
          AND score IS NOT NULL
          AND score < 80
        FOR UPDATE OF score, grade;

    v_new_score ENROLLMENTS.score%TYPE;
    v_new_grade ENROLLMENTS.grade%TYPE;
    v_count NUMBER := 0;
BEGIN
    FOR r IN score_cursor
    LOOP
        v_new_score := LEAST(r.score + 3, 100);

        v_new_grade :=
            CASE
                WHEN v_new_score >= 90 THEN 'A'
                WHEN v_new_score >= 80 THEN 'B'
                WHEN v_new_score >= 70 THEN 'C'
                WHEN v_new_score >= 60 THEN 'D'
                ELSE 'F'
            END;

        UPDATE ENROLLMENTS
        SET score = v_new_score,
            grade = v_new_grade
        WHERE CURRENT OF score_cursor;

        v_count := v_count + 1;

        DBMS_OUTPUT.PUT_LINE(
            'Student ' || r.student_id || ': ' ||
            r.score || ' (' || NVL(r.grade, 'N/A') || ') -> ' ||
            v_new_score || ' (' || v_new_grade || ')'
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total enrollments curved: ' || v_count
    );

    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/



-- ==================================================
-- QUESTION G1: COMPUTER SCIENCE COURSE PERFORMANCE REPORT
-- Students: Kenny NIYONSHUTI (ID: 29367)
--           Isingizwe Hugue Christopher (ID: 28541)
-- ==================================================

SET SERVEROUTPUT ON;

DECLARE
    CURSOR course_cursor IS
        SELECT course_id,
               course_code,
               course_name,
               instructor,
               max_students
        FROM COURSES
        WHERE department = 'Computer Science'
        ORDER BY course_code;

    CURSOR enrollment_cursor(p_course_id COURSES.course_id%TYPE) IS
        SELECT e.score,
               s.first_name || ' ' || s.last_name AS full_name
        FROM ENROLLMENTS e
        JOIN STUDENTS s
            ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id;

    v_course course_cursor%ROWTYPE;
    v_enrolled NUMBER;
    v_graded NUMBER;
    v_total_score NUMBER;
    v_min_score ENROLLMENTS.score%TYPE;
    v_max_score ENROLLMENTS.score%TYPE;
    v_average_score NUMBER;
    v_course_label VARCHAR2(30);
    v_below_average NUMBER;
    v_total_courses NUMBER := 0;
    v_total_below_average NUMBER := 0;
    v_highest_average NUMBER := -1;
    v_highest_course VARCHAR2(200) := 'None';
BEGIN
    OPEN course_cursor;

    LOOP
        FETCH course_cursor INTO v_course;
        EXIT WHEN course_cursor%NOTFOUND;

        v_total_courses := v_total_courses + 1;
        v_enrolled := 0;
        v_graded := 0;
        v_total_score := 0;
        v_min_score := NULL;
        v_max_score := NULL;
        v_below_average := 0;

        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course.course_code || ' - ' ||
            v_course.course_name
        );
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);

        FOR e IN enrollment_cursor(v_course.course_id)
        LOOP
            v_enrolled := v_enrolled + 1;

            IF e.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_total_score := v_total_score + e.score;

                IF v_min_score IS NULL OR e.score < v_min_score THEN
                    v_min_score := e.score;
                END IF;

                IF v_max_score IS NULL OR e.score > v_max_score THEN
                    v_max_score := e.score;
                END IF;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(
            'Enrolled: ' || v_enrolled || ' / ' ||
            v_course.max_students
        );
        DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);

        IF v_graded = 0 THEN
            v_course_label := 'No results yet';

            DBMS_OUTPUT.PUT_LINE('Minimum score: N/A');
            DBMS_OUTPUT.PUT_LINE('Maximum score: N/A');
            DBMS_OUTPUT.PUT_LINE('Average score: N/A');
            DBMS_OUTPUT.PUT_LINE('Performance: ' || v_course_label);
        ELSE
            v_average_score := v_total_score / v_graded;

            CASE
                WHEN v_average_score >= 85 THEN
                    v_course_label := 'Strong';
                WHEN v_average_score >= 75 THEN
                    v_course_label := 'Satisfactory';
                ELSE
                    v_course_label := 'Needs Attention';
            END CASE;

            DBMS_OUTPUT.PUT_LINE('Minimum score: ' || v_min_score);
            DBMS_OUTPUT.PUT_LINE('Maximum score: ' || v_max_score);
            DBMS_OUTPUT.PUT_LINE(
                'Average score: ' ||
                TO_CHAR(v_average_score, 'FM990.00')
            );
            DBMS_OUTPUT.PUT_LINE('Performance: ' || v_course_label);

            IF v_average_score > v_highest_average THEN
                v_highest_average := v_average_score;
                v_highest_course :=
                    v_course.course_code || ' - ' ||
                    v_course.course_name;
            END IF;

            FOR e IN enrollment_cursor(v_course.course_id)
            LOOP
                IF e.score IS NOT NULL
                   AND e.score < v_average_score THEN
                    DBMS_OUTPUT.PUT_LINE(
                        'Below-average student: ' || e.full_name ||
                        ' | Score: ' || e.score
                    );

                    v_below_average := v_below_average + 1;
                    v_total_below_average := v_total_below_average + 1;
                END IF;
            END LOOP;

            IF v_below_average = 0 THEN
                DBMS_OUTPUT.PUT_LINE(
                    'Below-average students: None'
                );
            END IF;
        END IF;
    END LOOP;

    CLOSE course_cursor;

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('========== FINAL SUMMARY ==========');
    DBMS_OUTPUT.PUT_LINE(
        'Courses processed: ' || v_total_courses
    );
    
    IF v_highest_average >= 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Course with highest average: ' || v_highest_course ||
            ' | Average: ' ||
            TO_CHAR(v_highest_average, 'FM990.00')
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Course with highest average: None (no graded results)'
        );
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Total below-average students found: ' ||
        v_total_below_average
    );

EXCEPTION
    WHEN OTHERS THEN
        IF course_cursor%ISOPEN THEN
            CLOSE course_cursor;
        END IF;
        RAISE;
END;
/













