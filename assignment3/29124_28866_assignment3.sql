-- SECTION A: RECAP OF PREVIOUS CHAPTERS
--==============================================================================
-- A1. Aggregation, Analytical Functions (RANK), and Grouping
-- student: Nadia Niyompano |ID: 29124
-- Student : Uwera Justine | ID: 28866
--================================================================================
-- Purpose: Retrieving top-performing students having an average score >= 85, 
-- aggregating their total courses, average score, highest score, and overall rank.
-------------------------------------------------------------------------------

SELECT 
    s.first_name || ' ' || s.last_name AS full_name,COUNT(e.course_id) AS number_of_courses,
    ROUND(AVG(e.score), 1) AS average_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank 
FROM students s 
JOIN 
    enrollments e ON e.student_id = s.student_id WHERE e.score IS NOT NULL 
GROUP BY 
    s.student_id, 
    s.first_name, 
    s.last_name
HAVING AVG(e.score) >= 85  ORDER BY  score_rank, full_name;
-------------------------------------------------------------------------------
-- Enable DBMS Output to display PL/SQL block output in console
SET SERVEROUTPUT ON;

--==============================================================================
-- A2. PL/SQL Fundamentals (Looping, Conditional Logic, and Counters)
-- student: Nadia Niyompano |ID: 29124
-- Student : Uwera Justine | ID: 28866
--==============================================================================
-- Purpose: Iterates through course IDs (101 to 115), calculates fill rates 
-- based on maximum capacity, assigns demand labels, and counts category frequencies.
-------------------------------------------------------------------------------

DECLARE
    v_course_code courses.course_code%TYPE;
    v_credit      courses.credits%TYPE;
    v_max_std     courses.max_students%TYPE;
    v_enroll_num  NUMBER;
    v_fill_rate   NUMBER;
    v_low         NUMBER := 0;
    v_moderate    NUMBER := 0;
    v_high        NUMBER := 0;
    
    v_label       VARCHAR2(30);
BEGIN
    FOR i IN 101..115 LOOP
        SELECT course_code, credits, max_students 
        INTO v_course_code, v_credit, v_max_std 
        FROM courses 
        WHERE course_id = i; 
        
        SELECT COUNT(*) 
        INTO v_enroll_num 
        FROM enrollments 
        WHERE course_id = i;
        
        IF v_max_std > 0 THEN
            v_fill_rate := ROUND((v_enroll_num / v_max_std * 100), 1);
        ELSE
            v_fill_rate := 0;
        END IF;

        v_label := CASE
            WHEN v_fill_rate < 20 THEN 'Low Demand'
            WHEN v_fill_rate <= 50 THEN 'Moderate Demand'
            ELSE 'High Demand'
        END;
        IF v_label = 'Low Demand' THEN
            v_low := v_low + 1;
        ELSIF v_label = 'Moderate Demand' THEN
            v_moderate := v_moderate + 1;
        ELSE 
            v_high := v_high + 1; 
        END IF; 
        DBMS_OUTPUT.PUT_LINE('List of enrollment in course: ' || v_course_code);
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(v_course_code || ' | Credits: ' || v_credit || 
                             ' | Enrolled numbers: ' || v_enroll_num || 
                             ' | Fill Rate: ' || TO_CHAR(v_fill_rate, '990.0') || '% | ' || v_label);   
        DBMS_OUTPUT.PUT_LINE('========================================================');
        
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('----------------------------------Label count-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low demand label count: ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Moderate demand label count: ' || v_moderate);
    DBMS_OUTPUT.PUT_LINE('High demand label count: ' || v_high);

EXCEPTION
    -- Catch exception if a course ID within 101..115 does not exist in the table
    WHEN NO_DATA_FOUND THEN 
        DBMS_OUTPUT.PUT_LINE('Error: Course ID not found in loop iteration.');
END;
/

-- SECTION B: IMPLICIT CURSORS
--==============================================================================
-- B1. SQL%FOUND and SQL%ROWCOUNT
-- student: Nadia Niyompano |ID: 29124
-- Student : Uwera Justine | ID: 28866
--==============================================================================
-- Purpose: Demonstrates tracking the success and row count of an UPDATE query 
-- using the implicit cursor attributes SQL%FOUND and SQL%ROWCOUNT.
-------------------------------------------------------------------------------
BEGIN
    -- Updating  enrollment status for non-null scored Mathematics courses
    UPDATE enrollments 
    SET status = 'completed' 
    WHERE score IS NOT NULL 
      AND course_id IN (SELECT course_id FROM courses WHERE department = 'Mathematics');
    IF SQL%FOUND THEN 
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated.');
    END IF;
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back successfully.');
END;
/
--=============================================================================
-- B2. SQL%NOTFOUND and SQL%ROWCOUNT
-- student: Nadia Niyompano |ID: 29124
-- Student : Uwera Justine | ID: 28866
--==============================================================================
-- Purpose: Demonstrates targeting a DELETE statement and using SQL%NOTFOUND 
-- to verify whether target records were present prior to deletion.
-------------------------------------------------------------------------------
DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE  := 999; 
BEGIN
    DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;
END;
/
DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE  := 105;
BEGIN
    DELETE FROM enrollments
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;
END;
/
/*
  Explanation on  why SQL%ISOPEN always returns FALSE:
  Implicit cursors are automatically managed by PL/SQL. Oracle opens, executes, 
  and immediately closes implicit cursors . Therefore, SQL%ISOPEN always return  FALSE when checked in code.
*/
--=============================================================================
-- C1. OPEN, FETCH, CLOSE with %ROWTYPE
-- student: Nadia Niyompano | ID: 29124
-- Student: Uwera Justine | ID: 28866
--==============================================================================
-- Purpose: the explicit cursor (OPEN, FETCH, CLOSE) 
-- combined with a %ROWTYPE record to query, display, and calculate the average GPA of a student cohort.
-------------------------------------------------------------------------------
DECLARE 
CURSOR c_cohort IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa FROM students
        WHERE enrollment_date = DATE '2024-09-01'    ORDER BY gpa DESC;
v_rec  c_cohort%ROWTYPE;
v_count  NUMBER := 0;
v_total_gpa NUMBER := 0;
v_avg_gpa NUMBER := 0;      

BEGIN
    open c_cohort;
    LOOP 
        FETCH c_cohort INTO v_rec;
        EXIT WHEN c_cohort%NOTFOUND;
        v_count := v_count +1;
        v_total_gpa := v_total_gpa + v_rec.gpa;
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_rec.full_name 
        || ' (' || v_rec.student_id || ') | ' || v_rec.email 
        || ' | GPA ' || TO_CHAR(v_rec.gpa, 'FM9.0'));
    END LOOP;
    close c_cohort;
    IF v_count > 0 THEN
        v_avg_gpa := v_total_gpa / v_count;
    END IF; 
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Cohort Average GPA: ' || ROUND(v_avg_gpa, 2));
END;
/

--=============================================================================
-- C2. Cursor Attributes
-- student: Nadia Niyompano | ID: 29124
-- Student: Uwera Justine | ID: 28866
--==============================================================================
-- Purpose:explicit cursor attributes (%ISOPEN, %ROWCOUNT, and %NOTFOUND) 
-- to monitor cursor states and control a limited fetch loop on employee salaries.
-------------------------------------------------------------------------------
DECLARE
CURSOR c_employee IS
    SELECT employee_id,first_name,last_name,salary,job_title FROM employees  ORDER BY salary DESC;
v_emp   c_employee%ROWTYPE;   
BEGIN
-- State before opening
    IF c_employee%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state before OPEN: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state before OPEN: CLOSED');
    END IF;
    OPEN c_employee;
--  State after opening
    IF c_employee%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after OPEN: OPEN');
        ELSE 
        DBMS_OUTPUT.PUT_LINE('Cursor state after OPEN: CLOSED');
    END IF;
    LOOP
        FETCH c_employee INTO v_emp.employee_id, v_emp.first_name, v_emp.last_name,v_emp.salary,v_emp.job_title;
        EXIT WHEN c_employee%NOTFOUND OR c_employee%ROWCOUNT > 5;
        IF c_employee%ROWCOUNT <= 5 THEN
            DBMS_OUTPUT.PUT_LINE(c_employee%ROWCOUNT || ':' ||v_emp.first_name || ' '|| v_emp.last_name || '  $' || v_emp.salary || '  ' || v_emp.job_title );
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Final %ROWCOUNT value after looping : ' || c_employee%ROWCOUNT);

    CLOSE c_employee;

    --  State after closing
    IF c_employee%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after CLOSING: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state after CLOSING: CLOSED');
    END IF;
END;
/
/*
why %ROWCOUNT after the loop is not the number of employees in the table:
It is because %ROWCOUNT brings the total number of row fetched in cursor not the total numberof rows in original table
*/

--=============================================================================
-- D1. Course Roster
-- student: Nadia Niyompano | ID: 29124
-- Student: Uwera Justine | ID: 28866
--==============================================================================
-- Purpose:parameterized explicit cursors and cursor FOR loops 
-- to iterate through multiple courses and generate student enrollment rosters with performance summaries.
-------------------------------------------------------------------------------
DECLARE 
    CURSOR c_course(p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS student_name, e.score, e.grade
        FROM enrollments e  
        JOIN students s ON e.student_id = s.student_id 
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;
        
    v_course_name          courses.course_name%TYPE;
    v_course_id            NUMBER;
    v_total_enrolled       NUMBER := 0;
    v_total_graded         NUMBER := 0;
    v_score_sum            NUMBER := 0;
    v_course_student_count NUMBER;
BEGIN
    FOR i IN 1..3 LOOP
        v_course_id := CASE i
            WHEN 1 THEN 101
            WHEN 2 THEN 103
            WHEN 3 THEN 110
        END;
        -- Fetching the course name
        SELECT course_name INTO v_course_name 
        FROM courses 
        WHERE course_id = v_course_id;
        DBMS_OUTPUT.PUT_LINE('---------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('---------------------------------------------------');

        v_course_student_count := 0;
        -- Looping through the cursor records for the current course
        FOR rec IN c_course(v_course_id) LOOP
            v_course_student_count := v_course_student_count + 1;
            v_total_enrolled := v_total_enrolled + 1;

            IF rec.score IS NOT NULL THEN
                v_total_graded := v_total_graded + 1;
                v_score_sum  := v_score_sum + rec.score;
                DBMS_OUTPUT.PUT_LINE(rec.student_name || ' | Score: ' || rec.score || ' | Grade: ' || rec.grade);
            ELSE
                DBMS_OUTPUT.PUT_LINE(rec.student_name || ' | Score: Not graded');
            END IF;
        END LOOP;

        IF v_course_student_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled in this course.');
        END IF;

    END LOOP;
    DBMS_OUTPUT.PUT_LINE('---------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('SUMMARY ');
    DBMS_OUTPUT.PUT_LINE('Total Enrolled: ' || v_total_enrolled);
    DBMS_OUTPUT.PUT_LINE('Total Graded: ' || v_total_graded);  
    IF v_total_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Score: ' || ROUND(v_score_sum / v_total_graded, 1));
    END IF;
     DBMS_OUTPUT.PUT_LINE('---------------------------------------------------');
END;
/

--=============================================================================
-- D2. Staff Above Their Department Average
-- student: Nadia Niyompano | ID: 29124
-- Student: Uwera Justine | ID: 28866
--==============================================================================
-- Purpose:Nested cursor FOR loops where an outer cursor loops through departments 
-- and an inner parameterized cursor filters and lists employees earning above their department's average salary.
-------------------------------------------------------------------------------
DECLARE
    CURSOR c_dept IS
        SELECT department_id, department_name 
        FROM departments 
        ORDER BY department_id;        
    CURSOR c_emp (p_dept_name VARCHAR2, p_min_salary NUMBER) IS
        SELECT employee_id, first_name, last_name, salary 
        FROM employees 
        WHERE department= p_dept_name
        AND salary > p_min_salary 
        ORDER BY salary DESC;
        
    v_emp_count    NUMBER;
    v_avg_salary   NUMBER;
    v_listed       NUMBER;        
    v_total        NUMBER := 0;    
BEGIN
    FOR d IN c_dept LOOP
        DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name || ' (ID ' || d.department_id || ')');
         SELECT COUNT(*), AVG(salary) 
        INTO v_emp_count, v_avg_salary 
        FROM employees 
        WHERE department = d.department_name;
        
        IF v_emp_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Average salary: ' || TO_CHAR(v_avg_salary, '999,990.00'));
            v_listed := 0;
            
            -- Pass department_name to the employee cursor
            FOR e IN c_emp(d.department_name, v_avg_salary) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || e.first_name || ' ' || e.last_name || ' | Salary: ' || TO_CHAR(e.salary, '999,990.00')
                    || ' | Above average by: ' || TO_CHAR(e.salary - v_avg_salary, '999,990.00'));
                v_listed := v_listed + 1;
                v_total  := v_total + 1;
            END LOOP;
            
            IF v_listed = 0 THEN
                DBMS_OUTPUT.PUT_LINE('  No employees above the average');
            END IF;
        END IF;

        DBMS_OUTPUT.PUT_LINE('');
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total);
END;
/
--SECTION E
--=============================================================================
-- E1. One Cursor, Three Reports
-- student: Nadia Niyompano | ID: 29124
-- Student: Uwera Justine | ID: 28866
--==============================================================================
-- Purpose:The use of a REF CURSOR (SYS_REFCURSOR) to dynamically 
-- assign and execute different student queries at runtime based on a selected report type.
-------------------------------------------------------------------------------
DECLARE
    cv_report SYS_REFCURSOR;
    v_report  VARCHAR2(20) := 'invalid'; -- Test with: 'HONOURS', 'PROBATION', 'NEW_INTAKE', 'INVALID' 
    v_student_id        students.student_id%TYPE;
    v_full_name         VARCHAR2(100);
    v_gpa               students.gpa%TYPE;
    v_enrollment_date   students.enrollment_date%TYPE;
    v_count             NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- REPORT TYPE: ' || v_report || ' ---');
    IF v_report = 'HONOURS' THEN
        OPEN cv_report FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students WHERE gpa >= 3.7   ORDER BY gpa DESC;
            
    ELSIF v_report = 'PROBATION' THEN
        OPEN cv_report FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students
            WHERE gpa < 3.0
            ORDER BY gpa ASC;
            
    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN cv_report FOR
            SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
            FROM students
            WHERE enrollment_date >= DATE '2024-09-01'
            ORDER BY enrollment_date DESC;
            
    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
        RETURN;
    END IF;

    -- Fetch and process
    LOOP
        FETCH cv_report INTO v_student_id, v_full_name, v_gpa, v_enrollment_date;
        EXIT WHEN cv_report%NOTFOUND;
        
        DBMS_OUTPUT.PUT_LINE('ID: ' || v_student_id || ' | Name: ' || v_full_name || 
                             ' | GPA: ' || TO_CHAR(v_gpa, 'FM9.00') || 
                             ' | Date: ' || TO_CHAR(v_enrollment_date, 'YYYY-MM-DD'));
    END LOOP;

    -- Print count using cursor attribute
    v_count := cv_report%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('Total Rows Processed: ' || v_count);

    CLOSE cv_report;
END;
/
--SECTION F
--=============================================================================
-- F1.Score Curve for Introduction to Programming
-- student: Nadia Niyompano | ID: 29124
-- Student: Uwera Justine | ID: 28866
--==============================================================================
SET SERVEROUTPUT ON;
DECLARE
    CURSOR c_enrollments IS
        SELECT student_id, score, grade
        FROM enrollments
        WHERE course_id = 101
          AND score < 80
        FOR UPDATE OF score, grade;
    v_new_score NUMBER;
    v_new_grade VARCHAR2(2);
    v_count NUMBER := 0;
BEGIN
     FOR rec IN c_enrollments LOOP
        v_new_score := LEAST(rec.score + 3, 100);
        IF v_new_score >= 90 THEN
            v_new_grade := 'A';
        ELSIF v_new_score >= 80 THEN
            v_new_grade := 'B';
        ELSIF v_new_score >= 70 THEN
            v_new_grade := 'C';
        ELSIF v_new_score >= 60 THEN
            v_new_grade := 'D';
        ELSE
            v_new_grade := 'F';
        END IF;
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

    /*
      FOR UPDATE locks the selected rows so other transactions cannot modify them while this transaction holds the locks.
      The locks are released when the transaction commits or rolls back, or when the session ends.
    */
    ROLLBACK;

END;
/
--SECTION G
--=============================================================================
-- G1. Computer Science Course Performance Report
-- student: Nadia Niyompano | ID: 29124
-- Student: Uwera Justine | ID: 28866
--==========================================================================
-- PURPOSE: generate an analytical performance report for all Computer 
--Science department courses. For each course, it calculates enrollment statistics, 
-- score metrics (minimum, maximum, and average scores), and assigns a performance 
-- category ('Strong', 'Satisfactory', 'Needs Attention', or 'No results yet'). 
-- then lists students who scored below the course average and finishes with 
-- a summary report identifying the total courses processed, total below-average 
-- students, and the course with the highest average score.
SET SERVEROUTPUT ON;
DECLARE
    v_course_id      COURSES.COURSE_ID%TYPE;
    v_course_code    COURSES.COURSE_CODE%TYPE;
    v_course_name    COURSES.COURSE_NAME%TYPE;
    v_instructor     COURSES.INSTRUCTOR%TYPE;
    v_max_students   COURSES.MAX_STUDENTS%TYPE;
    v_enrolled       NUMBER;
    v_graded         NUMBER;
    v_below          NUMBER;
    v_min_score      NUMBER;
    v_max_score      NUMBER;
    v_sum_scores     NUMBER;
    v_average        NUMBER;
    v_label          VARCHAR2(30);
    v_courses        NUMBER := 0;
    v_total_below    NUMBER := 0;
    v_highest_avg    NUMBER;
    v_best_course    VARCHAR2(300);

    -- Computer Science courses
    CURSOR c_courses IS
        SELECT COURSE_ID, COURSE_CODE, COURSE_NAME, INSTRUCTOR, MAX_STUDENTS FROM COURSES
        WHERE UPPER(DEPARTMENT) = 'COMPUTER SCIENCE' ORDER BY COURSE_CODE;

    -- Inner cursor: enrollments for one course
    CURSOR c_enrollments(p_course_id COURSES.COURSE_ID%TYPE) IS
        SELECT s.FIRST_NAME, s.LAST_NAME, e.SCORE
        FROM ENROLLMENTS e JOIN STUDENTS s ON s.STUDENT_ID = e.STUDENT_ID
        WHERE e.COURSE_ID = p_course_id;

BEGIN
    -- Open the outer cursor
    OPEN c_courses;

    LOOP
        -- Fetch one course
        FETCH c_courses INTO v_course_id, v_course_code, v_course_name, v_instructor, v_max_students;
            
        EXIT WHEN c_courses%NOTFOUND;
        
        v_enrolled := 0;
        v_graded := 0;
        v_below := 0;
        v_min_score := NULL;
        v_max_score := NULL;
        v_sum_scores := 0;
        v_average := NULL;
        v_courses := v_courses + 1;
        
        FOR rec IN c_enrollments(v_course_id) LOOP
            v_enrolled := v_enrolled + 1;
            
            IF rec.SCORE IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum_scores := v_sum_scores + rec.SCORE;

                IF v_min_score IS NULL
                   OR rec.SCORE < v_min_score THEN
                    v_min_score := rec.SCORE;
                END IF;

                IF v_max_score IS NULL
                   OR rec.SCORE > v_max_score THEN
                    v_max_score := rec.SCORE;
                END IF;
            END IF;

        END LOOP;
        
        IF v_graded > 0 THEN
            v_average := v_sum_scores / v_graded;
        END IF;
        
        v_label :=
            CASE
                WHEN v_graded = 0 THEN 'No results yet'
                WHEN v_average >= 85 THEN 'Strong'
                WHEN v_average >= 75 THEN 'Satisfactory'
                ELSE 'Needs Attention'
            END;
            
        DBMS_OUTPUT.PUT_LINE('--------------------------------');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' - ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_max_students);
        DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);
        DBMS_OUTPUT.PUT_LINE('Minimum score: ' || NVL(TO_CHAR(v_min_score), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Maximum score: ' || NVL(TO_CHAR(v_max_score), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Average score: ' || NVL(TO_CHAR(ROUND(v_average, 2)), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Performance: ' || v_label);
        DBMS_OUTPUT.PUT_LINE('Students below course average:');

        IF v_graded > 0 THEN
            FOR rec IN c_enrollments(v_course_id) LOOP

                IF rec.SCORE IS NOT NULL
                   AND rec.SCORE < v_average THEN

                    DBMS_OUTPUT.PUT_LINE(
                        '- ' || rec.FIRST_NAME || ' ' ||
                        rec.LAST_NAME || ' (' || rec.SCORE || ')'
                    );

                    v_below := v_below + 1;
                    v_total_below := v_total_below + 1;

                END IF;

            END LOOP;
        END IF;

        IF v_below = 0 THEN
            DBMS_OUTPUT.PUT_LINE('None');
        END IF;

        IF v_graded > 0 THEN
            IF v_highest_avg IS NULL
               OR v_average > v_highest_avg THEN
                v_highest_avg := v_average;
                v_best_course :=
                    v_course_code || ' - ' || v_course_name;
            END IF;
        END IF;

    END LOOP;

    -- Close the outer cursor
    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('================================');
    DBMS_OUTPUT.PUT_LINE('FINAL SUMMARY');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses);
    
    IF v_best_course IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Course with highest average: ' || v_best_course || ' (' || ROUND(v_highest_avg, 2) || ')');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Course with highest average: No graded courses');
    END IF;
    
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);

END;
/

