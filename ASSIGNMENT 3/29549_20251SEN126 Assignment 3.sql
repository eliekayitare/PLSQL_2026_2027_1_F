-- TASK A1: Student Performance and Ranking
-- Student: SHEJA & ALICIA 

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
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY student_rank;
--TASK A2 SHEJA &  ALICIA
SET SERVEROUTPUT ON;
DECLARE
    v_course_code courses.course_code%TYPE;
    v_credits     courses.credits%TYPE;
    v_max         courses.max_students%TYPE;
    v_enrolled    NUMBER;
    v_fill_rate   NUMBER;
    v_demand      VARCHAR2(30);
    v_low         NUMBER := 0;
    v_moderate    NUMBER := 0;
    v_high        NUMBER := 0;
BEGIN
    FOR i IN 101..115 LOOP

        SELECT c.course_code,  c.credits,  c.max_students,
     (SELECT COUNT(*) FROM enrollments e
 WHERE e.course_id = c.course_id)
        INTO v_course_code, v_credits,  v_max,v_enrolled
        FROM courses c
        WHERE c.course_id = i;

        IF v_max > 0 THEN
            v_fill_rate := ROUND(v_enrolled / v_max * 100, 1);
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
            v_low := v_low + 1;
        ELSIF v_demand = 'Moderate Demand' THEN
            v_moderate := v_moderate + 1;
        ELSE
            v_high := v_high + 1;
        END IF;

        DBMS_OUTPUT.PUT_LINE( 'Course: ' || v_course_code || ' | Credits: ' || v_credits || ' | Enrolled: ' || v_enrolled || ' | Fill Rate: ' || v_fill_rate || '%' ||      ' | ' || v_demand  );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Low Demand courses: ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand courses: ' || v_moderate);
    DBMS_OUTPUT.PUT_LINE('High Demand courses: ' || v_high);
END;
/
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Student: SHEJA & ALICIA

BEGIN
    UPDATE enrollments
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id
          FROM courses
          WHERE UPPER(department) = 'MATHEMATICS'
      );
    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(  SQL%ROWCOUNT ||      ' enrollment(s) marked as Completed'  );
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/
-- TASK B2: SQL%NOTFOUND
-- Student: SHEJA & ALICIA
DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE := 105;
BEGIN
    DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' ||  v_student_id || ' in course ' || v_course_id );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    ROLLBACK;
END;
/
-- SQL%ISOPEN is always FALSE for an implicit cursor: Oracle automatically opens and closes it.
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student:SHEJA & ALICIA
DECLARE
    CURSOR c_cohort IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
        FROM students
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC NULLS LAST;

    v_student c_cohort%ROWTYPE;
    v_count   NUMBER := 0;
    v_total   NUMBER := 0;
    v_average NUMBER;
BEGIN
    OPEN c_cohort;
    LOOP
        FETCH c_cohort INTO v_student;
        EXIT WHEN c_cohort%NOTFOUND;
        v_count := v_count + 1;
        v_total := v_total + NVL(v_student.gpa, 0);
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' ||v_student.full_name || ' (' ||v_student.student_id || ') | ' ||  v_student.email || ' | GPA ' || TO_CHAR(v_student.gpa, 'FM990.0')  );
    END LOOP;
    CLOSE c_cohort;
    DBMS_OUTPUT.PUT_LINE('Total students: ' || v_count);

    IF v_count > 0 THEN
        v_average := ROUND(v_total / v_count, 2);
        DBMS_OUTPUT.PUT_LINE('Average GPA: ' || v_average );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Average GPA: No students found');
    END IF;

EXCEPTION
    WHEN OTHERS THEN
        IF c_cohort%ISOPEN THEN
            CLOSE c_cohort;
        END IF;
        RAISE;
END;
/
-- TASK C2: Explicit Cursor Attributes Student: SHEJA & ALICIA
DECLARE
    CURSOR c_emp IS
        SELECT employee_id, first_name, last_name,salary
        FROM employees
        ORDER BY salary DESC NULLS LAST;
    v_emp c_emp%ROWTYPE;
BEGIN
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor is open before OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor is closed before OPEN');
    END IF;
    OPEN c_emp;
    DBMS_OUTPUT.PUT_LINE( 'Cursor open after OPEN: ' ||  CASE WHEN c_emp%ISOPEN THEN 'TRUE' ELSE 'FALSE' END);
    LOOP
        FETCH c_emp INTO v_emp;
        EXIT WHEN c_emp%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(  c_emp%ROWCOUNT || '. ' || v_emp.first_name || ' ' || v_emp.last_name || ' | Salary: ' || v_emp.salary  );

        EXIT WHEN c_emp%ROWCOUNT = 5;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE( 'Rows fetched: ' || c_emp%ROWCOUNT );

    CLOSE c_emp;

    DBMS_OUTPUT.PUT_LINE( 'Cursor open after CLOSE: ' || CASE WHEN c_emp%ISOPEN THEN 'TRUE' ELSE 'FALSE' END );

EXCEPTION
    WHEN OTHERS THEN
        IF c_emp%ISOPEN THEN
            CLOSE c_emp;
        END IF;
        RAISE;
END;
/
--D1. Student:SHEJA & ALICIA
DECLARE
    CURSOR c_roster(p_course_id courses.course_id%TYPE) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
        FROM enrollments e
        JOIN students s
            ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;

    v_course_name courses.course_name%TYPE;
    v_students    NUMBER;
    v_graded      NUMBER;
    v_total_score NUMBER;
    v_average     NUMBER;
BEGIN
    FOR course_rec IN (
        SELECT course_id, course_name
        FROM courses
        WHERE course_id IN (101, 103, 110)
        ORDER BY course_id
    ) LOOP
        v_course_name := course_rec.course_name;
        v_students := 0;
        v_graded := 0;
        v_total_score := 0;

        DBMS_OUTPUT.PUT_LINE( '================================');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name ||' (ID: ' || course_rec.course_id || ')' );

        FOR r IN c_roster(course_rec.course_id) LOOP
            v_students := v_students + 1;

            IF r.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_total_score := v_total_score + r.score;
            END IF;

            DBMS_OUTPUT.PUT_LINE(  r.full_name ||  ' | Score: ' ||NVL(TO_CHAR(r.score), 'Not graded') ||    ' | Grade: ' || NVL(r.grade, 'Not graded') );
        END LOOP;

        IF v_students = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Number of students: ' || v_students);
            DBMS_OUTPUT.PUT_LINE(  'Number graded: ' || v_graded);

            IF v_graded > 0 THEN
                v_average := ROUND(v_total_score / v_graded, 2);
                DBMS_OUTPUT.PUT_LINE( 'Average graded score: ' || v_average );
            ELSE
                DBMS_OUTPUT.PUT_LINE( 'Average graded score: No graded scores' );
            END IF;
        END IF;
    END LOOP;
END;
/
-- TASK D2: Staff Above Department Average SHEJA & Alicia
DECLARE
    CURSOR c_departments IS
        SELECT department_id, department_name
        FROM departments
        ORDER BY department_id;

    CURSOR c_staff(
        p_department employees.department%TYPE,
        p_min_salary employees.salary%TYPE
    ) IS
        SELECT employee_id,first_name,last_name,salary
        FROM employees
        WHERE department = p_department
          AND salary > p_min_salary
        ORDER BY salary DESC;

    v_average employees.salary%TYPE;
    v_count   NUMBER;
    v_total   NUMBER := 0;
BEGIN
    FOR d IN c_departments LOOP
        SELECT COUNT(*), AVG(salary)
        INTO v_count, v_average
        FROM employees
        WHERE department = d.department_name;

        DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name );

        IF v_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE( 'Department average salary: ' || ROUND(v_average, 2) );

            FOR e IN c_staff(d.department_name, v_average) LOOP
                v_total := v_total + 1;

                DBMS_OUTPUT.PUT_LINE( e.first_name || ' ' || e.last_name || ' | Salary: ' || e.salary || ' | Above average by: ' || ROUND(e.salary - v_average, 2) );
            END LOOP;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE( 'Total employees listed: ' || v_total );
END;
/
--d2 SHEJA 29549 &ALICIA 20251SEN126
SET SERVEROUTPUT ON;
DECLARE
    CURSOR high_salary_cursor(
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

    v_average_salary NUMBER;
    v_staff_count NUMBER;
    v_department_employees NUMBER;
    v_total_listed NUMBER := 0;

BEGIN
    FOR d IN (
        SELECT department_name
        FROM DEPARTMENTS
        ORDER BY department_name
    ) LOOP

        SELECT AVG(salary), COUNT(*)
        INTO v_average_salary, v_staff_count
        FROM EMPLOYEES
        WHERE department = d.department_name;

        DBMS_OUTPUT.PUT_LINE(
            CHR(10) || 'Department: ' || d.department_name
        );

        IF v_staff_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'Average salary: ' ||
                ROUND(v_average_salary, 2)
            );

            v_department_employees := 0;

            FOR e IN high_salary_cursor(
                d.department_name,
                v_average_salary
            ) LOOP

                v_department_employees := v_department_employees + 1;
                v_total_listed := v_total_listed + 1;

                DBMS_OUTPUT.PUT_LINE(
                    'Employee: ' || e.first_name || ' ' || e.last_name ||
                    ' | ID: ' || e.employee_id ||
                    ' | Salary: ' ||
                    TO_CHAR(e.salary, 'FM999999990.00') ||
                    ' | Above average by: ' ||
                    TO_CHAR(
                        ROUND(e.salary - v_average_salary, 2),
                        'FM999999990.00'
                    )
                );
            END LOOP;

            IF v_department_employees = 0 THEN
                DBMS_OUTPUT.PUT_LINE(
                    'No employees earn above the department average'
                );
            END IF;
        END IF;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '===== SUMMARY =====');
    DBMS_OUTPUT.PUT_LINE(
        'Total employees listed: ' || v_total_listed
    );

END;
/
-- TASK E1: This PL/SQL block uses one SYS_REFCURSOR to generate HONOURS, PROBATION, or NEW_INTAKE reports, fetches and prints 
-- results through one common loop, displays the cursor row count, and handles unknown report types without opening it.
-- Student:SHEJA 29549  ALICIA 20251SEN126
DECLARE
    v_cursor SYS_REFCURSOR;
    v_report VARCHAR2(20) := 'HONOURS';
    v_student_id STUDENTS.student_id%TYPE;
    v_full_name VARCHAR2(200);
    v_gpa STUDENTS.gpa%TYPE;
    v_enrollment_date STUDENTS.enrollment_date%TYPE;
    v_row_count NUMBER := 0;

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

            DBMS_OUTPUT.PUT_LINE(
                v_student_id || ' | ' ||
                v_full_name || ' | GPA ' ||
                TO_CHAR(v_gpa, 'FM990.00') || ' | ' ||
                TO_CHAR(v_enrollment_date, 'YYYY-MM-DD')
            );
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('Total rows: ' || v_cursor%ROWCOUNT);

        CLOSE v_cursor;
    END IF;

END;
/
-- TASK F1: Score Curve for Course 101
SHEJA 29549 &ALICIA 20251SEN126
DECLARE
    CURSOR curve_cursor IS
        SELECT student_id, score, grade
        FROM ENROLLMENTS
        WHERE course_id = 101
          AND score IS NOT NULL
          AND score < 80
        FOR UPDATE OF score, grade;

    v_new_score ENROLLMENTS.score%TYPE;
    v_new_grade ENROLLMENTS.grade%TYPE;
    v_count NUMBER := 0;

BEGIN
    FOR rec IN curve_cursor LOOP

        v_new_score := LEAST(rec.score + 3, 100);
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
        WHERE CURRENT OF curve_cursor;

        v_count := v_count + 1;

        DBMS_OUTPUT.PUT_LINE(
            'Student ' || rec.student_id || ': ' ||
            TO_CHAR(rec.score, 'FM990.0') ||
            ' (' || rec.grade || ') -> ' ||
            TO_CHAR(v_new_score, 'FM990.0') ||
            ' (' || v_new_grade || ')'
        );

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total enrollments curved: ' || v_count
    );

    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE('Changes rolled back');

END;
/
-- TASK G1: Computer Science Course Performance
SHEJA 29549 ALICIA 20251SEN126
DECLARE
    -- Cursor for Computer Science courses
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, max_students
        FROM courses
        WHERE UPPER(department) = 'COMPUTER SCIENCE'
        ORDER BY course_code;

    -- Cursor for students enrolled in one course
    CURSOR c_students(p_course_id courses.course_id%TYPE) IS
        SELECT s.student_id,s.first_name || ' ' || s.last_name AS full_name,e.score
        FROM enrollments e
        JOIN students s
            ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id;
    v_course c_courses%ROWTYPE;
    v_enrolled NUMBER;
    v_graded NUMBER;
    v_total NUMBER;
    v_min NUMBER;
    v_max NUMBER;
    v_average NUMBER;
    v_label VARCHAR2(30);

    v_courses_processed NUMBER := 0;
    v_below_total NUMBER := 0;
    v_highest_average NUMBER := -1;
    v_best_course VARCHAR2(200) := 'None';

BEGIN
    OPEN c_courses;

    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_courses_processed := v_courses_processed + 1;

        v_enrolled := 0;
        v_graded := 0;
        v_total := 0;
        v_min := NULL;
        v_max := NULL;
        v_average := NULL;

        DBMS_OUTPUT.PUT_LINE(CHR(10) || '--------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course.course_code ||
            ' - ' || v_course.course_name
        );
        DBMS_OUTPUT.PUT_LINE(
            'Instructor: ' || v_course.instructor
        );

        -- First pass: calculate the course statistics
        FOR s IN c_students(v_course.course_id) LOOP
            v_enrolled := v_enrolled + 1;

            IF s.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_total := v_total + s.score;

                IF v_min IS NULL OR s.score < v_min THEN
                    v_min := s.score;
                END IF;

                IF v_max IS NULL OR s.score > v_max THEN
                    v_max := s.score;
                END IF;
            END IF;
        END LOOP;

        IF v_graded > 0 THEN
            v_average := v_total / v_graded;
        END IF;

        -- Classify the course
        CASE
            WHEN v_graded = 0 THEN
                v_label := 'No results yet';
            WHEN v_average >= 85 THEN
                v_label := 'Strong';
            WHEN v_average >= 75 THEN
                v_label := 'Satisfactory';
            ELSE
                v_label := 'Needs Attention';
        END CASE;

        DBMS_OUTPUT.PUT_LINE(
            'Enrolled: ' || v_enrolled ||
            ' / ' || v_course.max_students
        );
        DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);

        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Minimum score: ' || v_min);
            DBMS_OUTPUT.PUT_LINE('Maximum score: ' || v_max);
            DBMS_OUTPUT.PUT_LINE(
                'Average score: ' || ROUND(v_average, 2)
            );

            IF v_average > v_highest_average THEN
                v_highest_average := v_average;
                v_best_course := v_course.course_code ||
                                 ' - ' || v_course.course_name;
            END IF;
        ELSE
            DBMS_OUTPUT.PUT_LINE('Minimum score: N/A');
            DBMS_OUTPUT.PUT_LINE('Maximum score: N/A');
            DBMS_OUTPUT.PUT_LINE('Average score: N/A');
        END IF;

        DBMS_OUTPUT.PUT_LINE('Performance: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('Students below course average:');

        -- Second pass: display students below the average
        IF v_graded > 0 THEN
            FOR s IN c_students(v_course.course_id) LOOP
                IF s.score IS NOT NULL
                   AND s.score < v_average THEN

                    DBMS_OUTPUT.PUT_LINE(
                        s.full_name || ' - ' || s.score
                    );

                    v_below_total := v_below_total + 1;
                END IF;
            END LOOP;
        END IF;

    END LOOP;

    CLOSE c_courses;

    -- Final summary
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '===== FINAL SUMMARY =====');
    DBMS_OUTPUT.PUT_LINE(
        'Courses processed: ' || v_courses_processed
    );
    DBMS_OUTPUT.PUT_LINE(
        'Course with highest average: ' || v_best_course
    );
    DBMS_OUTPUT.PUT_LINE(
        'Total below-average students found: ' || v_below_total
    );

EXCEPTION
    WHEN OTHERS THEN
        IF c_courses%ISOPEN THEN
            CLOSE c_courses;
        END IF;
        
END;
/