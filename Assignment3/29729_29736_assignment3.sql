SET SERVEROUTPUT ON;

-- =========================================================================
-- SECTION A: Recap of Previous Chapters
-- =========================================================================

-- ==========================================
-- TASK A1: SQL Query with Ranking
-- Student: Elissa & Marvin ID: 29729 & 29736
-- ==========================================
-- Plain SQL query listing every student with at least one graded enrollment
-- Filters for average score >= 85, ranks them using RANK(), and orders by rank.
SELECT s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.score) AS graded_courses,
       ROUND(AVG(e.score), 1) AS avg_score,
       MAX(e.score) AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS rnk
FROM students s 
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rnk;




-- ==========================================
-- TASK A2: PL/SQL Fundamentals.
-- Student: Elissa & Marvin   ID: 29729 & 29736
-- ==========================================
-- Explanation: Uses a numeric FOR loop from 101 to 115, SELECT INTO with %TYPE 
-- variables, a CASE statement to categorize demand, and IF statements to count each label.
DECLARE
    v_course_code courses.course_code%TYPE;
    v_credits     courses.credits%TYPE;
    v_enrolled    NUMBER;
    v_max         courses.max_students%TYPE;
    v_fill_rate   NUMBER;
    v_demand      VARCHAR2(20);
    
    v_low_count   NUMBER := 0;
    v_mod_count   NUMBER := 0;
    v_high_count  NUMBER := 0;
BEGIN
    FOR i IN 101..115 LOOP
        -- Retrieve course details for the current course ID
        SELECT course_code, credits, max_students
        INTO v_course_code, v_credits, v_max
        FROM courses
        WHERE course_id = i;
        
        -- Count how many students are enrolled in this course
        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = i;
        
        -- Calculate fill rate percentage
        IF v_max > 0 THEN
            v_fill_rate := ROUND((v_enrolled / v_max) * 100, 1);
        ELSE
            v_fill_rate := 0;
        END IF;
        
        -- Categorize course demand using a CASE statement
        v_demand := CASE
            WHEN v_fill_rate < 20 THEN 'Low Demand'
            WHEN v_fill_rate < 50 THEN 'Moderate Demand'
            ELSE 'High Demand'
        END;
        
        -- Use IF statements to increment category counters
        IF v_demand = 'Low Demand' THEN
            v_low_count := v_low_count + 1;
        ELSIF v_demand = 'Moderate Demand' THEN
            v_mod_count := v_mod_count + 1;
        ELSE
            v_high_count := v_high_count + 1;
        END IF;
        
        -- Print line per course output
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' | Credits: ' || v_credits || 
                             ' | Enrolled: ' || v_enrolled || '/' || v_max || 
                             ' | Fill Rate: ' || v_fill_rate || '% (' || v_demand || ')');
    END LOOP;
    
    -- Print summary counts after loop execution
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low Demand Count: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand Count: ' || v_mod_count);
    DBMS_OUTPUT.PUT_LINE('High Demand Count: ' || v_high_count);
END;
/



-- =========================================================================
-- SECTION B: Implicit Cursors
-- =========================================================================

-- ==========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Updates math course graded enrollments in a single statement, 
-- evaluates implicit cursor attributes, and ends with ROLLBACK (COMMIT would have 
-- permanently saved the status updates to the database).
DECLARE
BEGIN
    UPDATE enrollments
    SET status = 'Completed'
    WHERE course_id IN (SELECT course_id FROM courses WHERE department = 'Mathematics')
      AND score IS NOT NULL;
      
    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;
    
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back.');
END;
/


-- ==========================================
-- TASK B2: SQL%NOTFOUND
-- Student: Elissa & Marvin  ID: 29729 & 29736      
-- ==========================================
-- Explanation: Deletes an enrollment matching specified student and course IDs, 
-- checking SQL%NOTFOUND. Ends with ROLLBACK. 
-- SQL%ISOPEN always returns FALSE for implicit cursors because Oracle manages 
-- their open and close cycle automatically..
DECLARE
    v_student_id NUMBER := 1050; 
    v_course_id  NUMBER := 999; -- Non-existent course ID to demonstrate SQL%NOTFOUND
    --v_course_id  NUMBER := 105; Also try using courser_id 105 to see a successful deletion.
BEGIN
    DELETE FROM enrollments
    WHERE student_id = v_student_id AND course_id = v_course_id;
    
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    
    ROLLBACK;
END;
/




-- =========================================================================
-- SECTION C: Explicit Cursors and Cursor Attributes
-- =========================================================================

-- ==========================================
-- TASK C1: OPEN, FETCH, CLOSE with %ROWTYPE
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Declare an explicit cursor with %ROWTYPE record storage for the 
-- 2024-09-01 cohort, looping through records to display a numbered list and compute average GPA.
DECLARE
    CURSOR c_cohort IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
        FROM students
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;
        
    c_student   c_cohort%ROWTYPE;
    v_count     NUMBER := 0;
    v_total_gpa NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('2024-09-01 Cohort Students:');
    OPEN c_cohort;
    LOOP
        FETCH c_cohort INTO c_student;
        EXIT WHEN c_cohort%NOTFOUND;
        
        v_count := v_count + 1;
        v_total_gpa := v_total_gpa + c_student.gpa;
        
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || c_student.full_name || ' (' || c_student.student_id || ') | ' || 
                             c_student.email || ' | GPA ' || c_student.gpa);
    END LOOP;
    CLOSE c_cohort;
    
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Cohort Average GPA: ' || ROUND(v_total_gpa / v_count, 2));

END;
/


-- ==========================================
-- TASK C2: Cursor Attributes
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Evaluates explicit cursor %ISOPEN states at different stages 
-- and uses %ROWCOUNT to control fetching the top 5 earners 
-- %ROWCOUNT after the loop reflects total rows fetched/processed, not the total table count.
DECLARE
    CURSOR c_emp IS
        SELECT first_name || ' ' || last_name AS name, salary
        FROM employees
        ORDER BY salary DESC;
        
    v_emp c_emp%ROWTYPE;
BEGIN
    -- Check state before opening
    IF c_emp%ISOPEN THEN DBMS_OUTPUT.PUT_LINE('OPEN');
     ELSE DBMS_OUTPUT.PUT_LINE('CLOSED'); 
     END IF;
    
    OPEN c_emp;
    
    -- Check state after opening
    IF c_emp%ISOPEN THEN DBMS_OUTPUT.PUT_LINE('OPEN');
     ELSE DBMS_OUTPUT.PUT_LINE('CLOSED'); 
     END IF;
    
    LOOP
        FETCH c_emp INTO v_emp;
        EXIT WHEN c_emp%NOTFOUND OR c_emp%ROWCOUNT > 5;
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.name || ' ' || v_emp.salary);
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('Rowcount after loop: ' || c_emp%ROWCOUNT);
    CLOSE c_emp;
    
    -- Check state after closing
    IF NOT c_emp%ISOPEN THEN DBMS_OUTPUT.PUT_LINE('CLOSED (After Close)');
     END IF;
END;
/




-- =========================================================================
-- SECTION D: Cursor FOR Loops and Cursors with Parameters
-- =========================================================================

-- ==========================================
-- TASK D1: Course Roster
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Uses a parameterized cursor with a cursor FOR loop to print course rosters 
-- for courses 101, 103, and 110 with summary stats and null score handling
DECLARE
    -- 1. Parameterized cursor for the course roster
    CURSOR c_roster (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name, e.score, e.grade
        FROM enrollments e
        JOIN students s ON e.student_id = s.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;

    v_total     NUMBER;
    v_graded    NUMBER;
    v_sum_score NUMBER;
BEGIN
    -- 2. Loop through the three required courses: 101, 103, and 110
    FOR c IN (SELECT course_id, course_name FROM courses WHERE course_id IN (101, 103, 110)) LOOP
        
        DBMS_OUTPUT.PUT_LINE('Course: ' || c.course_name);
        
        -- Reset counters for each new course
        v_total := 0;
        v_graded := 0;
        v_sum_score := 0;
        
        -- 3. Cursor FOR loop passing the course ID into the parameter
        FOR r IN c_roster(c.course_id) LOOP
            v_total := v_total + 1;
            
            -- Count graded students and add up their scores
            IF r.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum_score := v_sum_score + r.score;
            END IF;
            
            -- Print student details (shows 'Not graded' if score is null)
            DBMS_OUTPUT.PUT_LINE('- ' || r.full_name || ': ' || 
                                 NVL(TO_CHAR(r.score), 'Not graded') || 
                                 CASE WHEN r.grade IS NOT NULL THEN ' (' || r.grade || ')' ELSE '' END);
        END LOOP;
        
        -- 4. If v_total is still 0, print 'No students enrolled'
        IF v_total = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Total Enrolled: ' || v_total || 
                                 ' | Graded: ' || v_graded || 
                                 ' | Avg Score: ' || ROUND(v_sum_score / NULLIF(v_graded, 0), 1));
        END IF;
        
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    END LOOP;
END;
/


-- ==========================================
-- TASK D2: Staff Above Their Department Average
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Uses an outer cursor for departments to calculate average salary, passing 
-- that value into a second parameterized inner cursor to list staff members whose salary is above average.
DECLARE
    CURSOR c_dept IS
        SELECT department_id, department_name FROM departments;
        
    CURSOR c_emp_above (p_dept VARCHAR2, p_min_sal NUMBER) IS
        SELECT first_name || ' ' || last_name AS name, salary
        FROM employees
        WHERE department = p_dept AND salary > p_min_sal
        ORDER BY salary DESC;
        
    v_dept_avg     NUMBER;
    v_total_listed NUMBER := 0;
    v_emp_count    NUMBER;
    v_found BOOLEAN := FALSE;
BEGIN
    FOR d IN c_dept LOOP
        SELECT COUNT(*), NVL(AVG(salary), 0)
        INTO v_emp_count, v_dept_avg
        FROM employees
        WHERE department = d.department_name;
        
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Department: ' || d.department_name || ' (Avg: ' || ROUND(v_dept_avg, 2) || ')');
        
        IF v_emp_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No staff in this department');
        ELSE 
                FOR emp IN c_emp_above(d.department_name, v_dept_avg) LOOP
                    v_found := TRUE;
                    v_total_listed := v_total_listed + 1;
                    DBMS_OUTPUT.PUT_LINE('  * ' || emp.name || '  ' || emp.salary || 
                                         ' (+' || ROUND(emp.salary - v_dept_avg, 2) || ' above average)');
                END LOOP;

                IF NOT v_found THEN
                    DBMS_OUTPUT.PUT_LINE('  No staff earning above department average');
                END IF;
        
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Total employees listed across all departments: ' || v_total_listed);
END;
/




-- =========================================================================
-- SECTION E: Cursor Variables
-- =========================================================================

-- ==========================================
-- TASK E1: One Cursor, Three Reports
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Declares a SYS_REFCURSOR variable, opening it dynamically based on the 
-- report type string variable (`'HONOURS'`, `'PROBATION'`, `'NEW_INTAKE'`, or invalid)
DECLARE
    v_category      SYS_REFCURSOR;
    v_report VARCHAR2(20) := 'HONOURS'; -- This will be changed to test other report cases
    
    v_sid    students.student_id%TYPE;
    v_name   VARCHAR2(100);
    v_gpa    students.gpa%TYPE;
    v_edate  students.enrollment_date%TYPE;
BEGIN
    IF v_report = 'HONOURS' THEN
        OPEN v_category FOR SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                      FROM students WHERE gpa >= 3.7 ORDER BY gpa DESC;
        DBMS_OUTPUT.PUT_LINE('--- HONOURS REPORT ---');
    ELSIF v_report = 'PROBATION' THEN
        OPEN v_category FOR SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                      FROM students WHERE gpa < 3.0 ORDER BY gpa ASC;
        DBMS_OUTPUT.PUT_LINE('--- PROBATION REPORT ---');
    ELSIF v_report = 'NEW_INTAKE' THEN
        OPEN v_category FOR SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                      FROM students WHERE enrollment_date >= DATE '2024-09-01' ORDER BY enrollment_date DESC;
        DBMS_OUTPUT.PUT_LINE('--- NEW INTAKE REPORT ---');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Unknown report type');
        RETURN;
    END IF;
    
    LOOP
        FETCH v_category INTO v_sid, v_name, v_gpa, v_edate;
        EXIT WHEN v_category%NOTFOUND;
        
        DBMS_OUTPUT.PUT_LINE('ID: ' || v_sid || ' | Name: ' || v_name || ' | GPA: ' || v_gpa);
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('Total rows fetched: ' || v_category%ROWCOUNT);
    CLOSE v_category;
END;
/




-- =========================================================================
-- SECTION F: FOR UPDATE and WHERE CURRENT OF
-- =========================================================================

-- ==========================================
-- TASK F1: Score Curve for Introduction to Programming
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Locks rows using FOR UPDATE, applies grade curves with WHERE CURRENT OF, 
-- and ends with ROLLBACK 
-- FOR UPDATE protects against modification being done at the same time, releasing row locks upon COMMIT or ROLLBACK.
DECLARE
    CURSOR c_curve IS
        SELECT e.enrollment_id, e.student_id, e.score, e.grade
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE c.course_id = 101 AND e.score < 80 AND e.score IS NOT NULL
        FOR UPDATE OF score, grade;
        
    v_new_score NUMBER;
    v_new_grade VARCHAR2(2);
    v_count     NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Curving Course 101 Scores:');
    FOR rec IN c_curve LOOP
        v_count := v_count + 1;
        v_new_score := LEAST(rec.score + 3, 100);
        
        v_new_grade := CASE
            WHEN v_new_score >= 90 THEN 'A'
            WHEN v_new_score >= 80 THEN 'B'
            WHEN v_new_score >= 70 THEN 'C'
            WHEN v_new_score >= 60 THEN 'D'
            ELSE 'F'
        END;
        
        UPDATE enrollments
        SET score = v_new_score,
            grade = v_new_grade
        WHERE CURRENT OF c_curve;
        
        DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id || ': ' || rec.score || ' (' || rec.grade || ') -> ' || 
                             v_new_score || ' (' || v_new_grade || ')');
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('Total enrollments curved: ' || v_count);
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back.');
END;
/





-- =========================================================================
-- SECTION G: Combined Challenge
-- =========================================================================

-- ==========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Uses an explicit outer cursor for Computer Science courses and an inner 
-- parameterized cursor for enrollments to calculate performance within the loops
DECLARE
    -- 1. Explicit outer cursor for Computer Science courses ordered by course code
    CURSOR c_cs_courses IS
        SELECT course_id, course_code, course_name, instructor, max_students
        FROM courses
        WHERE department = 'Computer Science'
        ORDER BY course_code;
        
    -- Record variable for the explicit cursor using %ROWTYPE
    r_course c_cs_courses%ROWTYPE;

    -- 2. Inner cursor with a parameter for course enrollments
    CURSOR c_enrollments (p_course_id NUMBER) IS
        SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name, e.score
        FROM enrollments e
        JOIN students s ON e.student_id = s.student_id
        WHERE e.course_id = p_course_id;

    -- Summary and calculation variables
    v_courses_processed NUMBER := 0;
    v_highest_avg       NUMBER := -1;
    v_best_course       VARCHAR2(100) := 'None';
    v_total_below_avg   NUMBER := 0;
    
    -- Course specific metrics
    v_enrolled_count    NUMBER;
    v_graded_count      NUMBER;
    v_min_score         NUMBER;
    v_max_score         NUMBER;
    v_sum_score         NUMBER;
    v_avg_score         NUMBER;
    v_label             VARCHAR2(30);
BEGIN
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('    COMPUTER SCIENCE COURSE PERFORMANCE REPORT    ');
    DBMS_OUTPUT.PUT_LINE('==================================================');
    
    -- 3. OPEN the outer cursor
    OPEN c_cs_courses;
    
    -- 4. FETCH loop
    LOOP
        FETCH c_cs_courses INTO r_course;
        EXIT WHEN c_cs_courses%NOTFOUND;
        
        v_courses_processed := v_courses_processed + 1;
        
        -- Get enrollment statistics for the current course
        SELECT COUNT(*), COUNT(score), MIN(score), MAX(score), NVL(SUM(score), 0)
        INTO v_enrolled_count, v_graded_count, v_min_score, v_max_score, v_sum_score
        FROM enrollments
        WHERE course_id = r_course.course_id;
        
        -- Calculate average score and determine label
        IF v_graded_count > 0 THEN
            v_avg_score := ROUND(v_sum_score / v_graded_count, 2);
            
            -- CASE statement for course labels
            v_label := CASE
                WHEN v_avg_score >= 85 THEN 'Strong'
                WHEN v_avg_score >= 75 THEN 'Satisfactory'
                ELSE 'Needs Attention'
            END;
            
            -- Track highest average course
            IF v_avg_score > v_highest_avg THEN
                v_highest_avg := v_avg_score;
                v_best_course := r_course.course_code || ' - ' || r_course.course_name;
            END IF;
        ELSE
            v_min_score := 0;
            v_max_score := 0;
            v_avg_score := 0;
            v_label := 'No results yet';
        END IF;
        
        -- Print course header details
        DBMS_OUTPUT.PUT_LINE('Course: ' || r_course.course_code || ' | ' || r_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || r_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled_count || '/' || r_course.max_students || ' | Graded: ' || v_graded_count);
        DBMS_OUTPUT.PUT_LINE('Scores -> Min: ' || v_min_score || ' | Max: ' || v_max_score || ' | Avg: ' || v_avg_score);
        DBMS_OUTPUT.PUT_LINE('Performance Label: ' || v_label);
        
        -- 5. Inner parameterized cursor processed with a cursor FOR loop
        IF v_graded_count > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Students scoring below course average ');
            
            FOR stu IN c_enrollments(r_course.course_id) LOOP
                IF stu.score IS NOT NULL AND stu.score < v_avg_score THEN
                    v_total_below_avg := v_total_below_avg + 1;
                    DBMS_OUTPUT.PUT_LINE('   - ' || stu.student_name || ' (' || stu.score || ')');
                END IF;
            END LOOP;
        ELSE
            DBMS_OUTPUT.PUT_LINE('   - No students graded yet');
        END IF;
        
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    END LOOP;
    
    -- 6. Explicit CLOSE cursor
    CLOSE c_cs_courses;
    
    -- Print overall report summary
    DBMS_OUTPUT.PUT_LINE('================ SUMMARY =================');
    DBMS_OUTPUT.PUT_LINE('Total Courses Processed: ' || v_courses_processed);
    DBMS_OUTPUT.PUT_LINE('Course with Highest Avg Score: ' || v_best_course || ' (' || v_highest_avg || ')');
    DBMS_OUTPUT.PUT_LINE('Total Below-Average Students Found: ' || v_total_below_avg);
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/