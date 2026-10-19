-- ===========================================
-- TASK A1: 
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SELECT
SELECT
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.score) AS graded_courses,
    ROUND(AVG(e.score), 1) AS average_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS student_rank
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name
HAVING AVG(e.score) >= 85
ORDER BY student_rank;
-- ===========================================
-- TASK A1: 
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_course_code  COURSES.COURSE_CODE%TYPE;
    v_credits      COURSES.CREDITS%TYPE;
    v_max_students COURSES.MAX_STUDENTS%TYPE;
    v_enrolled     NUMBER;
    v_fill_rate    NUMBER;
    v_demand       VARCHAR2(20);

    v_low_count      NUMBER := 0;
    v_moderate_count NUMBER := 0;
    v_high_count     NUMBER := 0;

BEGIN
    FOR i IN 101..115 LOOP

        SELECT course_code, credits, max_students
        INTO v_course_code, v_credits, v_max_students
        FROM courses
        WHERE course_id = i;

        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = i;

        IF v_max_students > 0 THEN
            v_fill_rate := ROUND(
                (v_enrolled / v_max_students) * 100, 1
            );
        ELSE
            v_fill_rate := 0;
        END IF;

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
            ' | Fill Rate: ' || TO_CHAR(v_fill_rate, 'FM990.0') || '%' ||
            ' | Demand: ' || v_demand
        );

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate_count);
    DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high_count);

END;
/
-- ===========================================
-- TASK A1: 
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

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
        DBMS_OUTPUT.PUT_LINE(
            SQL%ROWCOUNT || ' enrollment(s) marked as Completed'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;

    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/
-- ===========================================
-- TASK A1: 
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_student_id NUMBER := 1050;
    v_course_id  NUMBER := 999;
BEGIN
    DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE(
            'No enrollment found for student ' || v_student_id ||
            ' in course ' || v_course_id
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;
END;
/
-- ===========================================
-- TASK C1:Explicit Cursor with %ROWTYPE
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR student_cursor IS
        SELECT student_id,
               first_name || ' ' || last_name AS full_name,
               email,
               gpa
        FROM students
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;

    v_student student_cursor%ROWTYPE;
    v_count   NUMBER := 0;
    v_total_gpa NUMBER := 0;
    v_average_gpa NUMBER := 0;

BEGIN
    OPEN student_cursor;

    LOOP
        FETCH student_cursor INTO v_student;
        EXIT WHEN student_cursor%NOTFOUND;

        v_count := v_count + 1;
        v_total_gpa := v_total_gpa + NVL(v_student.gpa, 0);

        DBMS_OUTPUT.PUT_LINE(
            v_count || '. ' || v_student.full_name ||
            ' (' || v_student.student_id || ') | ' ||
            v_student.email || ' | GPA ' ||
            TO_CHAR(v_student.gpa, 'FM990.0')
        );
    END LOOP;

    CLOSE student_cursor;

    IF v_count > 0 THEN
        v_average_gpa := v_total_gpa / v_count;
    END IF;

    DBMS_OUTPUT.PUT_LINE('------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);

    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Average GPA: ' || TO_CHAR(v_average_gpa, 'FM990.0')
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Average GPA: N/A');
    END IF;
END;
/
-- ===========================================
-- TASK C2:Cursor Attributes
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR employee_cursor IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        ORDER BY salary DESC;

    v_employee employee_cursor%ROWTYPE;

BEGIN
    IF employee_cursor%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor is open');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor is closed');
    END IF;

    OPEN employee_cursor;

    DBMS_OUTPUT.PUT_LINE(
        'Cursor open after OPEN: ' ||
        CASE WHEN employee_cursor%ISOPEN THEN 'TRUE' ELSE 'FALSE' END
    );

    LOOP
        FETCH employee_cursor INTO v_employee;
        EXIT WHEN employee_cursor%NOTFOUND
                  OR employee_cursor%ROWCOUNT > 5;

        DBMS_OUTPUT.PUT_LINE(
            employee_cursor%ROWCOUNT || '. ' ||
            v_employee.first_name || ' ' ||
            v_employee.last_name || ' | Salary: ' ||
            v_employee.salary
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Rows fetched: ' || employee_cursor%ROWCOUNT
    );

    -- %ROWCOUNT counts rows fetched by this cursor, not all employees in the table.
    CLOSE employee_cursor;

    DBMS_OUTPUT.PUT_LINE(
        'Cursor closed after CLOSE: ' ||
        CASE WHEN employee_cursor%ISOPEN THEN 'TRUE' ELSE 'FALSE' END
    );
END;
/
-- ===========================================
-- TASK D1:Course Roster
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_roster (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name,
               e.score,
               e.grade
        FROM students s
        JOIN enrollments e ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;

    v_course_name courses.course_name%TYPE;
    v_total        NUMBER;
    v_graded       NUMBER;
    v_score_total  NUMBER;
    v_average      NUMBER;

BEGIN
    FOR course_rec IN (
        SELECT course_id, course_name
        FROM courses
        WHERE course_id IN (101, 103, 110)
        ORDER BY course_id
    ) LOOP

        v_course_name := course_rec.course_name;
        v_total := 0;
        v_graded := 0;
        v_score_total := 0;

        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('------------------------------');

        FOR student_rec IN c_roster(course_rec.course_id) LOOP
            v_total := v_total + 1;

            IF student_rec.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_score_total := v_score_total + student_rec.score;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                student_rec.full_name || ' | ' ||
                CASE
                    WHEN student_rec.score IS NULL THEN 'Not graded'
                    ELSE TO_CHAR(student_rec.score)
                END ||
                ' | Grade: ' || NVL(student_rec.grade, 'N/A')
            );
        END LOOP;

        IF v_total = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Total students: ' || v_total);
            DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);

            IF v_graded > 0 THEN
                v_average := v_score_total / v_graded;
                DBMS_OUTPUT.PUT_LINE(
                    'Average graded score: ' ||
                    TO_CHAR(ROUND(v_average, 1), 'FM990.0')
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE('Average graded score: N/A');
            END IF;
        END IF;

        DBMS_OUTPUT.PUT_LINE(' ');
    END LOOP;
END;
/

-- ===========================================
-- TASK D1:Course Roster
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_departments IS
        SELECT department_id, department_name
        FROM departments
        ORDER BY department_id;

    CURSOR c_employees (
        p_department NUMBER,
        p_min_salary NUMBER
    ) IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE department_id = p_department
          AND salary > p_min_salary
        ORDER BY salary DESC;

    v_avg_salary  NUMBER;
    v_staff_count NUMBER;
    v_listed      NUMBER := 0;

BEGIN
    FOR dept_rec IN c_departments LOOP

        SELECT COUNT(*), AVG(salary)
        INTO v_staff_count, v_avg_salary
        FROM employees
        WHERE department_id = dept_rec.department_id;

        DBMS_OUTPUT.PUT_LINE(
            'Department: ' || dept_rec.department_name
        );
        DBMS_OUTPUT.PUT_LINE('------------------------------');

        IF v_staff_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE
            FOR emp_rec IN c_employees(
                dept_rec.department_id,
                NVL(v_avg_salary, 0)
            ) LOOP
                v_listed := v_listed + 1;

                DBMS_OUTPUT.PUT_LINE(
                    emp_rec.first_name || ' ' ||
                    emp_rec.last_name ||
                    ' | Salary: ' || emp_rec.salary ||
                    ' | Above average by: ' ||
                    TO_CHAR(
                        emp_rec.salary - v_avg_salary,
                        'FM9999990.00'
                    )
                );
            END LOOP;
        END IF;

        DBMS_OUTPUT.PUT_LINE(' ');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total employees listed: ' || v_listed
    );
END;
/
-- ===========================================
-- TASK E1:One Cursor, Three Reports
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20) := 'HONOURS';

    v_student_id STUDENTS.STUDENT_ID%TYPE;
    v_full_name VARCHAR2(200);
    v_gpa STUDENTS.GPA%TYPE;
    v_enrollment_date STUDENTS.ENROLLMENT_DATE%TYPE;

    v_count NUMBER := 0;

BEGIN
    IF v_report = 'HONOURS' THEN
        OPEN v_cursor FOR
            SELECT student_id,
                   first_name || ' ' || last_name AS full_name,
                   gpa,
                   enrollment_date
            FROM students
            WHERE gpa >= 3.7
            ORDER BY gpa DESC;

    ELSIF v_report = 'PROBATION' THEN
        OPEN v_cursor FOR
            SELECT student_id,
                   first_name || ' ' || last_name AS full_name,
                   gpa,
                   enrollment_date
            FROM students
            WHERE gpa < 3.0
            ORDER BY gpa ASC;

    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN v_cursor FOR
            SELECT student_id,
                   first_name || ' ' || last_name AS full_name,
                   gpa,
                   enrollment_date
            FROM students
            WHERE enrollment_date >= DATE '2024-09-01'
            ORDER BY enrollment_date DESC;

    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
    END IF;

    IF v_report IN ('HONOURS', 'PROBATION', 'NEW_INTAKE') THEN
        LOOP
            FETCH v_cursor INTO
                v_student_id,
                v_full_name,
                v_gpa,
                v_enrollment_date;

            EXIT WHEN v_cursor%NOTFOUND;

            v_count := v_count + 1;

            DBMS_OUTPUT.PUT_LINE(
                v_student_id || ' | ' ||
                v_full_name || ' | GPA: ' ||
                NVL(TO_CHAR(v_gpa), 'N/A') ||
                ' | Enrolled: ' ||
                TO_CHAR(v_enrollment_date, 'YYYY-MM-DD')
            );
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(
            'Total rows: ' || v_cursor%ROWCOUNT
        );

        CLOSE v_cursor;
    END IF;
END;
/
-- ===========================================
-- TASK F1:Score Curve for Introduction to Programming
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_enrollments IS
        SELECT student_id, score, grade
        FROM enrollments
        WHERE course_id = 101
          AND score IS NOT NULL
          AND score < 80
        FOR UPDATE OF score, grade;

    v_new_score NUMBER;
    v_new_grade VARCHAR2(2);
    v_count     NUMBER := 0;

BEGIN
    FOR rec IN c_enrollments LOOP

        v_new_score := LEAST(rec.score + 3, 100);

        v_new_grade :=
            CASE
                WHEN v_new_score >= 90 THEN 'A'
                WHEN v_new_score >= 80 THEN 'B'
                WHEN v_new_score >= 70 THEN 'C'
                WHEN v_new_score >= 60 THEN 'D'
                ELSE 'F'
            END;

        UPDATE enrollments
        SET score = v_new_score,
            grade = v_new_grade
        WHERE CURRENT OF c_enrollments;

        DBMS_OUTPUT.PUT_LINE(
            'Student ' || rec.student_id || ': ' ||
            rec.score || ' (' || rec.grade || ') -> ' ||
            v_new_score || ' (' || v_new_grade || ')'
        );

        v_count := v_count + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total enrollments curved: ' || v_count
    );

    ROLLBACK;

    -- FOR UPDATE locks selected rows to prevent conflicting updates by other
    -- transactions while processing them. Locks are released by COMMIT,
    -- ROLLBACK, or when the session ends.
END;
/
-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: HABYARIMANA NSHUTI REMY  ID: 20252SEN075
        --NKINGI WELLDONE ID: 20251IMA021
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    -- Explicit outer cursor: Computer Science courses
    CURSOR c_courses IS
        SELECT c.course_id,
               c.course_code,
               c.course_name,
               c.instructor,
               c.max_students
        FROM courses c
        JOIN departments d
          ON c.department = d.department_name
        WHERE d.department_name = 'Computer Science'
        ORDER BY c.course_code;

    -- Parameterized inner cursor: enrollments for one course
    CURSOR c_enrollments (p_course_id NUMBER) IS
        SELECT s.student_id,
               s.first_name,
               s.last_name,
               e.score
        FROM enrollments e
        JOIN students s
          ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id;

    v_course c_courses%ROWTYPE;

    v_enrolled       NUMBER;
    v_graded         NUMBER;
    v_below_count    NUMBER;
    v_min_score      NUMBER;
    v_max_score      NUMBER;
    v_total_score    NUMBER;
    v_avg_score      NUMBER;
    v_label          VARCHAR2(30);

    v_course_count   NUMBER := 0;
    v_total_below    NUMBER := 0;
    v_best_avg       NUMBER := -1;
    v_best_course    VARCHAR2(100) := 'None';

BEGIN
    OPEN c_courses;

    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_course_count := v_course_count + 1;

        v_enrolled    := 0;
        v_graded      := 0;
        v_below_count := 0;
        v_min_score   := NULL;
        v_max_score   := NULL;
        v_total_score := 0;

        -- First pass: calculate enrollment and score statistics
        FOR e IN c_enrollments(v_course.course_id) LOOP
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

        DBMS_OUTPUT.PUT_LINE('====================================');
        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course.course_code ||
            ' - ' || v_course.course_name
        );
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE(
            'Enrolled: ' || v_enrolled ||
            ' / ' || v_course.max_students
        );
        DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);

        IF v_graded > 0 THEN
            v_avg_score := v_total_score / v_graded;

            CASE
                WHEN v_avg_score >= 85 THEN
                    v_label := 'Strong';
                WHEN v_avg_score >= 75 THEN
                    v_label := 'Satisfactory';
                ELSE
                    v_label := 'Needs Attention';
            END CASE;

            DBMS_OUTPUT.PUT_LINE('Minimum score: ' || v_min_score);
            DBMS_OUTPUT.PUT_LINE('Maximum score: ' || v_max_score);
            DBMS_OUTPUT.PUT_LINE(
                'Average score: ' || ROUND(v_avg_score, 2)
            );
            DBMS_OUTPUT.PUT_LINE('Performance: ' || v_label);

            IF v_avg_score > v_best_avg THEN
                v_best_avg := v_avg_score;
                v_best_course := v_course.course_code ||
                                 ' - ' || v_course.course_name;
            END IF;

            -- Second pass: list students below the course average
            DBMS_OUTPUT.PUT_LINE('Students below course average:');

            FOR e IN c_enrollments(v_course.course_id) LOOP
                IF e.score IS NOT NULL AND e.score < v_avg_score THEN
                    DBMS_OUTPUT.PUT_LINE(
                        '  ' || e.first_name || ' ' || e.last_name ||
                        ' (' || e.score || ')'
                    );

                    v_below_count := v_below_count + 1;
                    v_total_below := v_total_below + 1;
                END IF;
            END LOOP;

            IF v_below_count = 0 THEN
                DBMS_OUTPUT.PUT_LINE('  None');
            END IF;

        ELSE
            v_avg_score := NULL;
            v_label := 'No results yet';

            DBMS_OUTPUT.PUT_LINE('Minimum score: N/A');
            DBMS_OUTPUT.PUT_LINE('Maximum score: N/A');
            DBMS_OUTPUT.PUT_LINE('Average score: N/A');
            DBMS_OUTPUT.PUT_LINE('Performance: ' || v_label);
            DBMS_OUTPUT.PUT_LINE('Students below course average: None');
        END IF;
    END LOOP;

    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '========== SUMMARY ==========');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_course_count);
    DBMS_OUTPUT.PUT_LINE('Highest-average course: ' || v_best_course);

    IF v_best_avg >= 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Highest average score: ' || ROUND(v_best_avg, 2)
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Highest average score: N/A');
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Total below-average students found: ' || v_total_below
    );
END;
/


