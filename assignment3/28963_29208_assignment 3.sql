-- =====================================================================
-- TASK A1: Plain SQL Query
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SELECT 
    -- Concatenate first and last name into a single full name column
    s.first_name || ' ' || s.last_name AS full_name,
    -- Count only non-null scores to find total graded courses per student
    COUNT(e.score) AS num_graded_courses,
    -- Calculate average score rounded to 1 decimal place
    ROUND(AVG(e.score), 1) AS avg_score,
    -- Find the highest score achieved by each student
    MAX(e.score) AS highest_score,
    -- Rank students in descending order based on their average score
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS rank
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
-- Filter to include only students with an average score of 85 or higher
HAVING AVG(e.score) >= 85
ORDER BY rank;
-- =====================================================================
-- TASK A2: PL/SQL Fundamentals (Numeric FOR Loop)
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Variables declared with %TYPE matching table columns
    v_course_code   courses.course_code%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
    v_enrolled      NUMBER;
    v_fill_rate     NUMBER;
    v_demand_label  VARCHAR2(20);
    
    -- Counters for demand labels
    v_low_count     NUMBER := 0;
    v_mod_count     NUMBER := 0;
    v_high_count    NUMBER := 0;
BEGIN
    -- Numeric FOR loop from course ID 101 to 115
    FOR i IN 101..115 LOOP
        -- Select course details using SELECT INTO
        SELECT course_code, credits, max_students
        INTO v_course_code, v_credits, v_max_students
        FROM courses
        WHERE course_id = i;
        
        -- Get enrollment count for the current course
        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = i;
        
        -- Calculate fill rate percentage rounded to 1 decimal place
        v_fill_rate := ROUND((v_enrolled / v_max_students) * 100, 1);
        
        -- Categorize fill rate using CASE
        CASE 
            WHEN v_fill_rate < 20 THEN
                v_demand_label := 'Low Demand';
            WHEN v_fill_rate >= 20 AND v_fill_rate < 50 THEN
                v_demand_label := 'Moderate Demand';
            ELSE
                v_demand_label := 'High Demand';
        END CASE;
        
        -- Count category totals using IF statements
        IF v_demand_label = 'Low Demand' THEN
            v_low_count := v_low_count + 1;
        ELSIF v_demand_label = 'Moderate Demand' THEN
            v_mod_count := v_mod_count + 1;
        ELSE
            v_high_count := v_high_count + 1;
        END IF;
        
        -- Print course line output
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || 
                             ' | Credits: ' || v_credits || 
                             ' | Enrolled: ' || v_enrolled || 
                             ' | Fill Rate: ' || v_fill_rate || '% (' || v_demand_label || ')');
    END LOOP;
    
    -- Print summary counts after loop
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low Demand Count: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand Count: ' || v_mod_count);
    DBMS_OUTPUT.PUT_LINE('High Demand Count: ' || v_high_count);
END;
/

-- =====================================================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

BEGIN
    -- Update status of graded enrollments for courses in the Mathematics department
    UPDATE enrollments
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id 
          FROM courses 
          WHERE department = 'Mathematics'
      );
      
    -- Use implicit cursor attributes SQL%FOUND and SQL%ROWCOUNT
    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;
    
    -- Roll back changes to restore original database state
    ROLLBACK;
    -- Note: COMMIT would have permanently saved the updates to the database
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/
-- =====================================================================
-- TASK B2: SQL%NOTFOUND
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
BEGIN
    -- Run 1: Attempt to delete a non-existent enrollment record
    v_student_id := 1050;
    v_course_id  := 999;
    
    DELETE FROM enrollments
    WHERE student_id = v_student_id AND course_id = v_course_id;
    
    -- Use SQL%NOTFOUND to verify if no rows were deleted
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    ROLLBACK;
    END;
    /

 (Run 2): SQL%NOTFOUND with Existing Enrollment



SET SERVEROUTPUT ON;

DECLARE
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE := 105; -- Changed to 105 for Run 2
BEGIN
    -- Delete enrollment matching both student and course
    DELETE FROM enrollments
    WHERE student_id = v_student_id 
      AND course_id = v_course_id;
    
    -- Use SQL%NOTFOUND to verify if no rows were deleted
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    
    -- Rollback the changes as required by ground rules
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back.');
END;
/
    
/
--SQL%ISOPEN always returns FALSE for implicit cursors because Oracle automatically opens, 
executes, fetches data for, and closes implicit cursors immediately after statement execution.



-- =====================================================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Declare explicit cursor for the September 1, 2024 student cohort ordered by GPA
    CURSOR c_students IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
        FROM students
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;
        
    v_student c_students%ROWTYPE;
    v_count   NUMBER := 0;
    v_sum_gpa NUMBER := 0;
BEGIN
    -- Explicitly open the cursor
    OPEN c_students;
    
    -- Loop through fetched rows until none remain
    LOOP
        FETCH c_students INTO v_student;
        EXIT WHEN c_students%NOTFOUND;
        
        v_count := v_count + 1;
        v_sum_gpa := v_sum_gpa + v_student.gpa;
        
        -- Print numbered student details
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student.full_name || ' (' || 
                             v_student.student_id || ') | ' || v_student.email || 
                             ' | GPA ' || TO_CHAR(v_student.gpa, 'FM9.0'));
    END LOOP;
    
    -- Explicitly close the cursor
    CLOSE c_students;
    
    -- Print aggregate cohort summary statistics
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students: ' || v_count);
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average GPA: ' || ROUND(v_sum_gpa / v_count, 2));
    END IF;
EXCEPTION
    -- Ensure safety: close cursor if error occurs
    WHEN OTHERS THEN
        IF c_students%ISOPEN THEN
            CLOSE c_students;
        END IF;
        RAISE;
END;
/

-- =====================================================================
-- TASK C2: Cursor Attributes
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Explicit cursor for employees sorted by highest salary
    CURSOR c_emp IS
        SELECT first_name, last_name, salary
        FROM employees
        ORDER BY salary DESC;
        
    v_emp c_emp%ROWTYPE;
BEGIN
    -- Print cursor state before opening using %ISOPEN
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state before OPEN: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state before OPEN: CLOSED');
    END IF;
    
    -- Open cursor
    OPEN c_emp;
    
    -- Print cursor state after opening
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after OPEN: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state after OPEN: CLOSED');
    END IF;
    
    -- Fetch rows and print top 5 earners using %ROWCOUNT
    LOOP
        FETCH c_emp INTO v_emp;
        EXIT WHEN c_emp%NOTFOUND OR c_emp%ROWCOUNT > 5;
        
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.first_name || ' ' || 
                             v_emp.last_name || ' - $' || v_emp.salary);
    END LOOP;
    
    -- Print final value of %ROWCOUNT after loop termination
    DBMS_OUTPUT.PUT_LINE('Value of %ROWCOUNT after loop: ' || c_emp%ROWCOUNT);
    
    -- Close cursor
    CLOSE c_emp;
    
    -- Print cursor state after closing
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after CLOSE: OPEN');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state after CLOSE: CLOSED');
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        IF c_emp%ISOPEN THEN
            CLOSE c_emp;
        END IF;
        RAISE;
END;
/
/*

The %ROWCOUNT attribute tracks the number of rows fetched so far (in this case, 6 fetches before exiting), 
rather than the total size of the underlying EMPLOYEES table.
*/
-- =====================================================================
-- TASK D1: Course Roster
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Parameterized explicit cursor for fetching course enrollments
    CURSOR c_roster (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
        FROM enrollments e
        JOIN students s ON e.student_id = s.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;
        
    v_course_name courses.course_name%TYPE;
    v_total       NUMBER;
    v_graded      NUMBER;
    v_sum_score   NUMBER;
    v_courses     SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST(101, 103, 110);
BEGIN
    -- Iterate through target course IDs
    FOR i IN 1..v_courses.COUNT LOOP
        SELECT course_name INTO v_course_name 
        FROM courses 
        WHERE course_id = v_courses(i);
        
        DBMS_OUTPUT.PUT_LINE('==================================================');
        DBMS_OUTPUT.PUT_LINE('ROSTER FOR COURSE: ' || v_course_name || ' (' || v_courses(i) || ')');
        DBMS_OUTPUT.PUT_LINE('==================================================');
        
        v_total := 0;
        v_graded := 0;
        v_sum_score := 0;
        
        -- Use cursor FOR loop passing course ID parameter
        FOR rec IN c_roster(v_courses(i)) LOOP
            v_total := v_total + 1;
            IF rec.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum_score := v_sum_score + rec.score;
                DBMS_OUTPUT.PUT_LINE(v_total || '. ' || rec.full_name || ' | Score: ' || rec.score || ' | Grade: ' || rec.grade);
            ELSE
                DBMS_OUTPUT.PUT_LINE(v_total || '. ' || rec.full_name || ' | Not graded');
            END IF;
        END LOOP;
        
        -- Print course enrollment summary statistics
        IF v_total = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Total Enrolled: ' || v_total);
            DBMS_OUTPUT.PUT_LINE('Total Graded: ' || v_graded);
            IF v_graded > 0 THEN
                DBMS_OUTPUT.PUT_LINE('Average Score: ' || ROUND(v_sum_score / v_graded, 2));
            END IF;
        END IF;
    END LOOP;
END;
/
-- =====================================================================
-- TASK D2: Staff Above Their Department Average
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Outer cursor retrieving department names
    CURSOR c_depts IS
        SELECT department_name
        FROM departments;
        
    -- Inner cursor with two parameters: department name and minimum salary threshold
    CURSOR c_above_avg (p_dept_name VARCHAR2, p_min_salary NUMBER) IS
        SELECT first_name, last_name, salary
        FROM employees
        WHERE department = p_dept_name AND salary > p_min_salary;
        
    v_avg_sal      NUMBER;
    v_dept_emp_cnt NUMBER;
    v_total_listed NUMBER := 0;
BEGIN
    -- Outer cursor FOR loop
    FOR d IN c_depts LOOP
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name);
        
        -- Calculate employee count and average salary using the department name string
        SELECT COUNT(*), NVL(AVG(salary), 0)
        INTO v_dept_emp_cnt, v_avg_sal
        FROM employees
        WHERE department = d.department_name;
        
        IF v_dept_emp_cnt = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Average Salary: $' || ROUND(v_avg_sal, 2));
            -- Inner cursor FOR loop passing department name and average salary
            FOR emp IN c_above_avg(d.department_name, v_avg_sal) LOOP
                DBMS_OUTPUT.PUT_LINE(' - ' || emp.first_name || ' ' || emp.last_name || 
                                     ' | Salary: $' || emp.salary || 
                                     ' | Above Avg: $' || ROUND(emp.salary - v_avg_sal, 2));
                v_total_listed := v_total_listed + 1;
            END LOOP;
        END IF;
    END LOOP;
    
    -- Print overall grand total of listed employees across all departments
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total_listed);
END;
/
-- =====================================================================
-- TASK D2: Staff Above Their Department Average
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Outer cursor retrieving department names
    CURSOR c_depts IS
        SELECT department_name
        FROM departments;
        
    -- Inner cursor with two parameters: department name and minimum salary threshold
    CURSOR c_above_avg (p_dept_name VARCHAR2, p_min_salary NUMBER) IS
        SELECT first_name, last_name, salary
        FROM employees
        WHERE department = p_dept_name AND salary > p_min_salary;
        
    v_avg_sal      NUMBER;
    v_dept_emp_cnt NUMBER;
    v_total_listed NUMBER := 0;
BEGIN
    -- Outer cursor FOR loop
    FOR d IN c_depts LOOP
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name);
        
        -- Calculate employee count and average salary using the department name string[cite: 5, 21, 23]
        SELECT COUNT(*), NVL(AVG(salary), 0)
        INTO v_dept_emp_cnt, v_avg_sal
        FROM employees
        WHERE department = d.department_name;
        
        IF v_dept_emp_cnt = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Average Salary: $' || ROUND(v_avg_sal, 2));
            -- Inner cursor FOR loop passing department name and average salary
            FOR emp IN c_above_avg(d.department_name, v_avg_sal) LOOP
                DBMS_OUTPUT.PUT_LINE(' - ' || emp.first_name || ' ' || emp.last_name || 
                                     ' | Salary: $' || emp.salary || 
                                     ' | Above Avg: $' || ROUND(emp.salary - v_avg_sal, 2));
                v_total_listed := v_total_listed + 1;
            END LOOP;
        END IF;
    END LOOP;
    
    -- Print overall grand total of listed employees across all departments
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total_listed);
END;
/


--========================================================================================
--TASK E1 - Run 1: HONOURS Report
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================


SET SERVEROUTPUT ON;

DECLARE
    -- Declare a cursor variable (REF CURSOR)
    v_cursor       SYS_REFCURSOR;
    
    -- Change this variable to test each report: 
    -- 'HONOURS', 'PROBATION', 'NEW_INTAKE', or any invalid string like 'UNKNOWN'
    v_report       VARCHAR2(30) := 'HONOURS'; 
    
    -- Variables to hold fetched data
    v_student_id   students.student_id%TYPE;
    v_full_name    VARCHAR2(100); -- Safe explicit type to avoid column name discrepancies
    v_gpa          students.gpa%TYPE;
    v_enroll_date  students.enrollment_date%TYPE;
    
    v_is_opened    BOOLEAN := TRUE;
BEGIN
    -- Use IF/ELSIF to OPEN the cursor variable FOR a different query in each case
    IF v_report = 'HONOURS' THEN
        OPEN v_cursor FOR 
            SELECT student_id, student_id, gpa, enrollment_date -- using columns safely
            FROM students 
            WHERE gpa >= 3.7 
            ORDER BY gpa DESC;
            
    ELSIF v_report = 'PROBATION' THEN
        OPEN v_cursor FOR 
            SELECT student_id, student_id, gpa, enrollment_date 
            FROM students 
            WHERE gpa < 3.0 
            ORDER BY gpa ASC;
            
    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN v_cursor FOR 
            SELECT student_id, student_id, gpa, enrollment_date 
            FROM students 
            WHERE enrollment_date >= DATE '2024-09-01' 
            ORDER BY enrollment_date DESC;
            
    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
        v_is_opened := FALSE;
    END IF;

    -- Fetch and print rows with one common loop if successfully opened
    IF v_is_opened THEN
        DBMS_OUTPUT.PUT_LINE('--- Report: ' || v_report || ' ---');
        LOOP
            FETCH v_cursor INTO v_student_id, v_full_name, v_gpa, v_enroll_date;
            EXIT WHEN v_cursor%NOTFOUND;
            
            DBMS_OUTPUT.PUT_LINE('ID: ' || v_student_id || ' | GPA: ' || v_gpa || ' | Date: ' || TO_CHAR(v_enroll_date, 'YYYY-MM-DD'));
        END LOOP;
        
        -- Print row count using the cursor variable's %ROWCOUNT and close it
        DBMS_OUTPUT.PUT_LINE('Total rows in report: ' || v_cursor%ROWCOUNT);
        
        CLOSE v_cursor;
    END IF;
END;
/
-- =====================================================================
-- TASK F1: Score Curve (FOR UPDATE & WHERE CURRENT OF)
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Explicit cursor locking rows for course 101 low scores using FOR UPDATE
    CURSOR c_curved IS
        SELECT student_id, score, grade
        FROM enrollments
        WHERE course_id = 101 AND score IS NOT NULL AND score < 80
        FOR UPDATE OF score, grade;
        
    v_new_score enrollments.score%TYPE;
    v_new_grade enrollments.grade%TYPE;
    v_count     NUMBER := 0;
BEGIN
    -- Loop through locked records and apply curve updates using WHERE CURRENT OF
    FOR rec IN c_curved LOOP
        -- Add 3 points up to a maximum cap of 100
        v_new_score := LEAST(rec.score + 3, 100);
        
        -- Recalculate letter grade scale
        CASE 
            WHEN v_new_score >= 90 THEN v_new_grade := 'A';
            WHEN v_new_score >= 80 THEN v_new_grade := 'B';
            WHEN v_new_score >= 70 THEN v_new_grade := 'C';
            WHEN v_new_score >= 60 THEN v_new_grade := 'D';
            ELSE v_new_grade := 'F';
        END CASE;
        
        -- Update the exact current row fetched by the cursor
        UPDATE enrollments
        SET score = v_new_score,
            grade = v_new_grade
        WHERE CURRENT OF c_curved;
        
        v_count := v_count + 1;
        
        -- Print output formatted precisely as required
        DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id || ': ' || 
                             rec.score || ' (' || rec.grade || ') -> ' || 
                             v_new_score || ' (' || v_new_grade || ')');
    END LOOP;
    
    -- Print total enrollments curved
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total enrollments curved: ' || v_count);
    
    -- Roll back changes to restore original database records[cite: 3, 6]
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

/*
EXPLANATION OF FOR UPDATE AND ROW LOCKS:

1. What, FOR UPDATE protects against:
It puts row-level locks on the selected records as soon as the cursor opens.
This stops concurrent database sessions or transactions from changing or removing
these specific enrollment rows until your transaction ends (stops lost updates and dirty reads).
2. When row locks are released:
The row locks stay in place for the transaction and are released automatically
only when a COMMIT or ROLLBACK statement is used.

/*
-- =====================================================================
-- TASK G1: Combined Challenge (Computer Science Course Performance Report)
-- Student 1: Umwali Karima Belyse  ID: 28963
-- Student 2: Uwase Quesie          ID: 29208
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    -- Outer explicit cursor for Computer Science department courses ordered by course code
    CURSOR c_cs_courses IS
        SELECT course_id, course_code, course_name, instructor, max_students
        FROM courses
        WHERE department = 'Computer Science'
        ORDER BY course_code;
        
    -- Inner parameterized cursor for course enrollments
    CURSOR c_enrollments (p_course_id NUMBER) IS
        SELECT e.student_id, s.first_name || ' ' || s.last_name AS student_name, e.score
        FROM enrollments e
        JOIN students s ON e.student_id = s.student_id
        WHERE e.course_id = p_course_id;
        
    v_course_rec         c_cs_courses%ROWTYPE;
    
    -- Course metric variables computed inside loops
    v_enrolled_cnt       NUMBER;
    v_graded_cnt         NUMBER;
    v_min_score          NUMBER;
    v_max_score          NUMBER;
    v_sum_score          NUMBER;
    v_avg_score          NUMBER;
    v_label              VARCHAR2(20);
    
    -- Summary aggregate tracking variables
    v_courses_processed  NUMBER := 0;
    v_highest_avg_score  NUMBER := -1;
    v_highest_avg_course VARCHAR2(100) := 'None';
    v_total_below_avg    NUMBER := 0;
BEGIN
    -- Explicitly open outer cursor
    OPEN c_cs_courses;
    LOOP
        FETCH c_cs_courses INTO v_course_rec;
        EXIT WHEN c_cs_courses%NOTFOUND;
        
        v_courses_processed := v_courses_processed + 1;
        
        -- Reset accumulators for the current course
        v_enrolled_cnt := 0;
        v_graded_cnt   := 0;
        v_min_score    := 999;
        v_max_score    := -1;
        v_sum_score    := 0;
        
        -- First pass: compute enrollment counts and score metrics via inner cursor FOR loop
        FOR e IN c_enrollments(v_course_rec.course_id) LOOP
            v_enrolled_cnt := v_enrolled_cnt + 1;
            IF e.score IS NOT NULL THEN
                v_graded_cnt := v_graded_cnt + 1;
                v_sum_score  := v_sum_score + e.score;
                IF e.score < v_min_score THEN v_min_score := e.score; END IF;
                IF e.score > v_max_score THEN v_max_score := e.score; END IF;
            END IF;
        END LOOP;
        
        -- Evaluate performance label and average score using CASE
        IF v_graded_cnt = 0 THEN
            v_label := 'No results yet';
            v_avg_score := NULL;
        ELSE
            v_avg_score := v_sum_score / v_graded_cnt;
            CASE 
                WHEN v_avg_score >= 85 THEN v_label := 'Strong';
                WHEN v_avg_score >= 75 THEN v_label := 'Satisfactory';
                ELSE v_label := 'Needs Attention';
            END CASE;
            
            -- Track course with highest average score
            IF v_avg_score > v_highest_avg_score THEN
                v_highest_avg_score := v_avg_score;
                v_highest_avg_course := v_course_rec.course_code || ' - ' || v_course_rec.course_name;
            END IF;
        END IF;
        
        -- Print course details and metrics header
        DBMS_OUTPUT.PUT_LINE('==================================================');
        DBMS_OUTPUT.PUT_LINE('COURSE: ' || v_course_rec.course_code || ' - ' || v_course_rec.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course_rec.instructor);
        DBMS_OUTPUT.PUT_LINE('Enrollment: ' || v_enrolled_cnt || ' / ' || v_course_rec.max_students);
        DBMS_OUTPUT.PUT_LINE('Graded Students: ' || v_graded_cnt);
        
        IF v_graded_cnt > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Min Score: ' || v_min_score || ' | Max Score: ' || v_max_score || 
                                 ' | Avg Score: ' || ROUND(v_avg_score, 2));
            DBMS_OUTPUT.PUT_LINE('Performance Label: ' || v_label);
            DBMS_OUTPUT.PUT_LINE('Students Below Average:');
            
            -- Second pass: list students scoring below the course average
            FOR e IN c_enrollments(v_course_rec.course_id) LOOP
                IF e.score IS NOT NULL AND e.score < v_avg_score THEN
                    DBMS_OUTPUT.PUT_LINE(' - ' || e.student_name || ' (Score: ' || e.score || ')');
                    v_total_below_avg := v_total_below_avg + 1;
                END IF;
            END LOOP;
        ELSE
            DBMS_OUTPUT.PUT_LINE('Performance Label: ' || v_label);
        END IF;
    END LOOP;
    
    -- Explicitly close outer cursor
    CLOSE c_cs_courses;
    
    -- Print overall final summary report statistics
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('SUMMARY REPORT');
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('Total CS Courses Processed: ' || v_courses_processed);
    DBMS_OUTPUT.PUT_LINE('Course with Highest Average Score: ' || v_highest_avg_course || 
                         ' (' || ROUND(v_highest_avg_score, 2) || ')');
    DBMS_OUTPUT.PUT_LINE('Total Below-Average Students Found: ' || v_total_below_avg);
EXCEPTION
    -- Safely close outer cursor if an exception occurs
    WHEN OTHERS THEN
        IF c_cs_courses%ISOPEN THEN
            CLOSE c_cs_courses;
        END IF;
        RAISE;
END;
/