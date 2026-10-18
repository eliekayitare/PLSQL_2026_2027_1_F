SET SERVEROUTPUT ON

-- ===========================================
-- TASK A1(a): Report of students and their ranks
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
-- This query displays students with atleast one class and are displayed according to their ranks.

SELECT 
    (s.first_name||' '||
    s.last_name) As full_Name,
    COUNT(e.course_id) AS graded_course_count,
    ROUND(AVG(e.score), 1) AS average_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) AS student_rank
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL 
GROUP BY s.student_id, s.first_name, s.last_name
having ROUND(AVG(e.score), 1)>=85
order by student_rank;

-- ===========================================
-- TASK A1(b):PL/SQL
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
-- one line per course showing the course code, credits, number of enrolled students and a fill rate.

SET SERVEROUTPUT ON;

DECLARE
    v_course_id       courses.course_id%TYPE;
    v_course_code     courses.course_code%TYPE;
    v_credits         courses.credits%TYPE;
    v_max_students    courses.max_students%TYPE;
    v_enrolled_count  NUMBER;
    v_fill_rate       NUMBER(5,1);
    v_demand_label    VARCHAR2(20);
    v_lowcount       NUMBER := 0;
    v_modcount       NUMBER := 0;
    v_highcount      NUMBER := 0;
BEGIN
    FOR i IN 101..115 LOOP
        BEGIN
            SELECT course_code, credits, max_students
            INTO v_course_code, v_credits, v_max_students
            FROM courses
            WHERE course_id = i;
            SELECT COUNT(*)
            INTO v_enrolled_count
            FROM enrollments
            WHERE course_id = i;
            IF NVL(v_max_students, 0) > 0 THEN
                v_fill_rate := ROUND((v_enrolled_count / v_max_students) * 100, 1);
            ELSE
                v_fill_rate := 0.0;
            END IF;
            CASE 
                WHEN v_fill_rate < 20.0 THEN 
                    v_demand_label := 'Low Demand';
                WHEN v_fill_rate >= 20.0 AND v_fill_rate < 50.0 THEN 
                    v_demand_label := 'Moderate Demand';
                ELSE 
                    v_demand_label := 'High Demand';
            END CASE;
            IF v_demand_label = 'Low Demand' THEN
                v_lowcount := v_lowcount + 1;
            ELSIF v_demand_label = 'Moderate Demand' THEN
                v_modcount := v_modcount + 1;
            ELSE
                v_highcount := v_highcount + 1;
            END IF;
            DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' | Credits: ' || v_credits || ' | Enrolled: ' || v_enrolled_count || ' | Fill Rate: ' || v_fill_rate || '%' || ' | Status: ' || v_demand_label);
                                 
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL; 
        END;
    END LOOP;
END;
/

-- ===========================================
-- TASK B1(a): SQL%FOUND and SQL%ROWCOUNT
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
-- UPDATE, use SQL%FOUND and SQL%ROWCOUNT to print either 'X enrollment(s) marked as Completed' or 'No enrollments updated'.
-- End with ROLLBACK and print 'Changes rolled back'.

begin 
UPDATE enrollments
SET status = 'Completed'
WHERE course_id in (select course_id from courses where department='Mathematics');
if sql%found then
dbms_output.put_line(SQL%ROWCOUNT ||' enrollment(s) marked as Completed');
else
dbms_output.put_line('No enrollments updated');
end if;
ROLLBACK;
dbms_output.put_line('Changes rolled back');
end;
/

-- ===========================================
-- TASK B(2): SQL%NOTFOUND
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
-- v_student_id and v_course_id, and write a DELETE that removes the enrollment matching both.
--Use SQL%NOTFOUND to print 'No enrollment found for student X in course Y' when nothing was deleted, and 'Enrollment removed' otherwise.
--End each run with ROLLBACK.
declare
v_student_id number:=1050;
v_course_id number:=105;
begin
--select student_id, course_id into  v_student_id, v_course_id from enrollments;
DELETE FROM enrollments WHERE  student_id = v_student_id AND course_id = v_course_id;
if SQL%NOTFOUND then 
dbms_output.put_line('No enrollment found for '||v_student_id||' in '|| v_course_id);
else 
dbms_output.put_line('Enrollment removed');
end if;
rollback;
end;
/
-- ===========================================
-- TASK C(1): OPEN, FETCH, CLOSE with %ROWTYPE
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
-- explicit cursor that returns the student_id, full name, email and GPA of every student in the 2024-09-01 cohort (STUDENTS.enrollment_date = DATE '2024-09-01'), ordered by GPA from highest to lowest.
--Declare one record variable with cursor_name%ROWTYPE. Using OPEN, a basic LOOP with FETCH and EXIT WHEN %NOTFOUND, and CLOSE, print a numbered list like the one below,
--then the total number of students and the cohort's average GPA (calculated inside the loop, not with AVG)

declare 
CURSOR std_cursor is
select * from students where enrollment_date = TO_DATE('2024-09-01', 'YYYY-MM-DD')  order by gpa DESC;
v_cursor std_cursor%rowtype;
v_i number:=1;
v_avg number;
v_sum number:=0;
begin
open std_cursor;
loop
fetch std_cursor into v_cursor;
dbms_output.put_line(v_i||'. ['||v_cursor.first_name||' '||v_cursor.last_name||'] (['||v_cursor.student_id||']) | '||v_cursor.email||' | GPA ['||v_cursor.gpa||']');
exit when std_cursor%notfound;
v_sum:=v_sum + v_cursor.gpa;
v_i:=v_i+1;
end loop;
close std_cursor;
v_avg:= v_sum/(v_i-1);
dbms_output.put_line('The total number of students is:'||v_i||' Average GPA '||v_avg);
end;
/
-- ===========================================
-- TASK C(2): Cursor Attributes.
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
--Declare an explicit cursor over EMPLOYEES ordered by salary, highest first. Before opening it, use %ISOPEN to print the cursor state
--Fetch rows until you have printed the top 5 earners, using %ROWCOUNT (not a separate counter variable) both to number each line and to stop the loop.
--After the loop, print the value of %ROWCOUNT, close the cursor and print the state a third time.

SET SERVEROUTPUT ON;

DECLARE
   CURSOR emp_cursor IS
      SELECT first_name, last_name, salary
      FROM employees
      ORDER BY salary DESC;
      
   v_emp emp_cursor%ROWTYPE;
BEGIN
   IF emp_cursor%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('Cursor State: Cursor is OPEN.');
   ELSE
      DBMS_OUTPUT.PUT_LINE('Cursor State: Cursor is CLOSED.');
   END IF;
   OPEN emp_cursor;
   
   IF emp_cursor%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('After Opening: Cursor is OPEN.');
   ELSE
      DBMS_OUTPUT.PUT_LINE('After Opening: Cursor is CLOSED.');
   END IF;

   DBMS_OUTPUT.PUT_LINE('--- Top 5 Earners ---');
   LOOP
      FETCH emp_cursor INTO v_emp;
      EXIT WHEN emp_cursor%NOTFOUND OR emp_cursor%ROWCOUNT > 5;
      DBMS_OUTPUT.PUT_LINE('Rank ' || emp_cursor%ROWCOUNT || ': ' || 
                           v_emp.first_name || ' ' || v_emp.last_name || 
                           ' - Salary: ' || v_emp.salary);
   END LOOP;
   DBMS_OUTPUT.PUT_LINE('---------------------');
   DBMS_OUTPUT.PUT_LINE('Final %ROWCOUNT value after loop: ' || emp_cursor%ROWCOUNT);
   CLOSE emp_cursor;
   IF emp_cursor%ISOPEN THEN
      DBMS_OUTPUT.PUT_LINE('After Closing: Cursor is OPEN.');
   ELSE
      DBMS_OUTPUT.PUT_LINE('After Closing: Cursor is CLOSED.');
   END IF;

END;
/
-- ===========================================
-- TASK D(1): Course Roster.
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
-- Declare a cursor with one parameter, p_course_id, that returns the full name, score and grade of every student enrolled in that course, 
--ordered by score (highest first, ungraded last). Use a cursor FOR loop to print a roster for each of the courses 101, 103 and 110.
-- For each course print a heading with the course name, one line per student (show 'Not graded' for a NULL score), 
--then the number of students, the number graded and the average of the graded scores. If a course has no students, print 'No students enrolled'.
Set serveroutput on
DECLARE
    CURSOR c_roster (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS full_name,
               e.score,
               e.grade
        FROM students s
        JOIN enrollments e ON s.student_id = e.student_id
        WHERE e.course_id = p_course_id
        ORDER BY e.score DESC NULLS LAST;
    v_course_name     VARCHAR2(100);
    v_total_students  NUMBER := 0;
    v_graded_students NUMBER := 0;
    v_total_score     NUMBER := 0;
    v_avg_score       NUMBER := 0;
    TYPE course_list IS TABLE OF NUMBER;
    v_courses course_list := course_list(101, 103, 110);
BEGIN
    FOR i IN 1..v_courses.COUNT LOOP
        BEGIN
            SELECT course_name 
            INTO v_course_name 
            FROM courses 
            WHERE course_id = v_courses(i);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_course_name := 'Course ' || v_courses(i);
        END;
        DBMS_OUTPUT.PUT_LINE('==================================================');
        DBMS_OUTPUT.PUT_LINE('Roster for: ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('==================================================');
        v_total_students  := 0;
        v_graded_students := 0;
        v_total_score     := 0;
        FOR r_student IN c_roster(v_courses(i)) LOOP
            v_total_students := v_total_students + 1;
            IF r_student.score IS NOT NULL THEN
                v_graded_students := v_graded_students + 1;
                v_total_score     := v_total_score + r_student.score;
                DBMS_OUTPUT.PUT_LINE(r_student.full_name || ' - Score: ' || r_student.score || ' [Grade: ' || r_student.grade || ']');
            ELSE
                DBMS_OUTPUT.PUT_LINE(r_student.full_name || ' - Score: Not graded');
            END IF;
        END LOOP;
        IF v_total_students = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No students enrolled');
        ELSE
            IF v_graded_students > 0 THEN
                v_avg_score := v_total_score / v_graded_students;
            ELSE
                v_avg_score := 0;
            END IF;

            DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
            DBMS_OUTPUT.PUT_LINE('Total Students Enrolled: ' || v_total_students);
            DBMS_OUTPUT.PUT_LINE('Total Students Graded:   ' || v_graded_students);
            DBMS_OUTPUT.PUT_LINE('Average Graded Score:    ' || ROUND(v_avg_score, 2));
            DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
        END IF;
    END LOOP;
END;
/
-- ===========================================
-- TASK D(2): Staff Above Their Department Average.
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
--Use an outer cursor FOR loop over DEPARTMENTS. For each department, calculate its average salary, 
--then open a second cursor with two parameters, p_department and p_min_salary, 
--that returns the employees of that department earning more than p_min_salary.
--Pass the department's average as p_min_salary and print those employees with their salary and how far above the average they are. 
--Departments with no staff must print 'No staff in this department'. 
--At the end, print the total number of employees listed across all departments.


DECLARE
    CURSOR c_departments IS
        SELECT department_name
        FROM departments
        ORDER BY department_name;
    CURSOR c_high_earners(p_dept_name VARCHAR2, p_min_salary NUMBER) IS
        SELECT employee_id, first_name || ' ' || last_name AS full_name, salary
        FROM employees
        WHERE department = p_dept_name 
          AND salary > p_min_salary
        ORDER BY salary DESC;
    v_avg_salary        NUMBER;
    v_above_avg_count   NUMBER := 0;
    v_total_listed      NUMBER := 0;
BEGIN
    FOR r_dept IN c_departments LOOP
        SELECT NVL(AVG(salary), 0)
        INTO v_avg_salary
        FROM employees
        WHERE department = r_dept.department_name;
        DBMS_OUTPUT.PUT_LINE('==================================================');
        DBMS_OUTPUT.PUT_LINE('Department: ' || r_dept.department_name);
        DBMS_OUTPUT.PUT_LINE('Department Average Salary: $' || ROUND(v_avg_salary, 2));
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
        v_above_avg_count := 0;
        FOR r_emp IN c_high_earners(r_dept.department_name, v_avg_salary) LOOP
            v_above_avg_count := v_above_avg_count + 1;
            v_total_listed    := v_total_listed + 1;
            DBMS_OUTPUT.PUT_LINE(
                v_above_avg_count || '. ' || r_emp.full_name || 
                ' | Salary: $' || r_emp.salary || 
                ' | Above Avg by: +$' || ROUND(r_emp.salary - v_avg_salary, 2)
            );
        END LOOP;
        IF v_above_avg_count = 0 THEN
            DECLARE
                v_emp_check NUMBER;
            BEGIN
                SELECT COUNT(*) 
                INTO v_emp_check 
                FROM employees 
                WHERE department = r_dept.department_name;
                
                IF v_emp_check = 0 THEN
                    DBMS_OUTPUT.PUT_LINE('No staff in this department');
                ELSE
                    DBMS_OUTPUT.PUT_LINE('No employees earn above this department''s average.');
                END IF;
            END;
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('Total high-earning employees listed overall: ' || v_total_listed);
    DBMS_OUTPUT.PUT_LINE('==================================================');
END;
/

-- ===========================================
-- TASK E(1): One Cursor, Three Reports.
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
--Declare a variable of type SYS_REFCURSOR and a variable v_report that holds one of 'HONOURS', 'PROBATION' or 'NEW_INTAKE'.
--IF/ELSIF (or CASE) to OPEN the cursor variable FOR a different query in each case, each returning the same columns (student_id, full name, GPA, enrollment_date)
--HONOURS': students with a GPA of 3.7 or above, highest GPA first;
--'PROBATION': students with a GPA below 3.0, lowest GPA first;
-- 'NEW_INTAKE': students whose enrollment_date is on or after 1 September 2024, most recent first;
-- any other value: print 'Unknown report type' without opening the cursor.

set SERVEROUTPUT on

DECLARE
    v_report_cursor SYS_REFCURSOR;
    v_report        VARCHAR2(20) := 'INVALID'; 
    v_student_id    students.student_id%TYPE;
    v_full_name     VARCHAR2(150);
    v_gpa           students.gpa%TYPE;
    v_enroll_date   students.enrollment_date%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('REPORT EXECUTION RUN: ' || v_report);
    DBMS_OUTPUT.PUT_LINE('==================================================');
    CASE v_report
        WHEN 'HONOURS' THEN
            OPEN v_report_cursor FOR
                SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                FROM students
                WHERE gpa >= 3.7
                ORDER BY gpa DESC;

        WHEN 'PROBATION' THEN
            OPEN v_report_cursor FOR
                SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                FROM students
                WHERE gpa < 3.0
                ORDER BY gpa ASC;

        WHEN 'NEW_INTAKE' THEN
            OPEN v_report_cursor FOR
                SELECT student_id, first_name || ' ' || last_name, gpa, enrollment_date
                FROM students
                WHERE enrollment_date >= TO_DATE('2024-09-01', 'YYYY-MM-DD')
                ORDER BY enrollment_date DESC;

        ELSE
            DBMS_OUTPUT.PUT_LINE('Unknown report type');
    END CASE;
    IF v_report_cursor%ISOPEN THEN
        LOOP
            FETCH v_report_cursor INTO v_student_id, v_full_name, v_gpa, v_enroll_date;
            EXIT WHEN v_report_cursor%NOTFOUND;
            DBMS_OUTPUT.PUT_LINE(
                'ID: ' || v_student_id || 
                ' | ' || RPAD(v_full_name, 25) || 
                ' | GPA: ' || TO_CHAR(v_gpa, '9.99') || 
                ' | Enrolled: ' || TO_CHAR(v_enroll_date, 'YYYY-MM-DD')
            );
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Total Rows Documented: ' || v_report_cursor%ROWCOUNT);
        CLOSE v_report_cursor;
    END IF;
END;
/

-- ===================================================
-- TASK F1: Score Curve with In-Place Row Locking
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===================================================
 -- EXPLANATION OF INTENT & APPROACH:
  -- Declares explicit cursor c_curve with FOR UPDATE OF score, grade clause to lock targeted rows.
  -- Applies a 3-point score curve capped at 100.
  -- Recalculates letter grades dynamically and updates using WHERE CURRENT OF c_curve.
  -- Rolls back changes at the end using ROLLBACK.


Set SERVEROUTPUT on 
DECLARE
    CURSOR c_curve IS
        SELECT student_id, score, grade
        FROM enrollments
        WHERE course_id = 101 AND score IS NOT NULL AND score < 80
        FOR UPDATE OF score, grade;

    v_new_score NUMBER;
    v_new_grade VARCHAR2(2);
    v_count     NUMBER := 0;
BEGIN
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

        DBMS_OUTPUT.PUT_LINE('Student ' || rec.student_id || ': ' || 
                             TO_CHAR(rec.score, '90.0') || ' (' || rec.grade || ') -> ' || 
                             TO_CHAR(v_new_score, '90.0') || ' (' || v_new_grade || ')');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total enrollments curved: ' || v_count);

    ROLLBACK;
END;
/

-- ===================================================
-- TASK G1: Computer Science Performance Report
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===================================================
--   - Single anonymous block processing Computer Science courses:
--     1. Outer explicit cursor (OPEN, FETCH, CLOSE) over courses.
--     2. Inner parameterized cursor (p_course_id) with cursor FOR loop over enrollments.
--     3. CASE logic for labeling performance ('Strong', 'Satisfactory', 'Needs Attention', 'No results yet').
--     4. Computes all statistics procedurally inside the loops without separate aggregate queries.

Set SERVEROUTPUT on
DECLARE
    CURSOR c_cs_courses IS
        SELECT course_id, course_code, course_name, instructor, max_students
        FROM courses
        WHERE department = 'Computer Science'
        ORDER BY course_code;
    CURSOR c_students (p_course_id NUMBER) IS
        SELECT s.first_name || ' ' || s.last_name AS student_name, e.score
        FROM enrollments e
        JOIN students s ON e.student_id = s.student_id
        WHERE e.course_id = p_course_id;

    v_course c_cs_courses%ROWTYPE;
    v_total_courses    NUMBER := 0;
    v_total_below_avg  NUMBER := 0;
    v_highest_avg      NUMBER := -1;
    v_highest_avg_code courses.course_code%TYPE;
    v_enrolled_cnt NUMBER;
    v_graded_cnt   NUMBER;
    v_min_score    NUMBER;
    v_max_score    NUMBER;
    v_sum_score    NUMBER;
    v_avg_score    NUMBER;
    v_label        VARCHAR2(20);
BEGIN
    OPEN c_cs_courses;
    LOOP
        FETCH c_cs_courses INTO v_course;
        EXIT WHEN c_cs_courses%NOTFOUND;

        v_total_courses := v_total_courses + 1;
        v_enrolled_cnt := 0;
        v_graded_cnt   := 0;
        v_min_score    := 999;
        v_max_score    := -1;
        v_sum_score    := 0;
        FOR st IN c_students(v_course.course_id) LOOP
            v_enrolled_cnt := v_enrolled_cnt + 1;
            IF st.score IS NOT NULL THEN
                v_graded_cnt := v_graded_cnt + 1;
                v_sum_score  := v_sum_score + st.score;

                IF st.score < v_min_score THEN v_min_score := st.score; END IF;
                IF st.score > v_max_score THEN v_max_score := st.score; END IF;
            END IF;
        END LOOP;
        IF v_graded_cnt > 0 THEN
            v_avg_score := v_sum_score / v_graded_cnt;

            v_label := CASE 
                WHEN v_avg_score >= 85 THEN 'Strong'
                WHEN v_avg_score >= 75 THEN 'Satisfactory'
                ELSE 'Needs Attention'
            END;

            IF v_avg_score > v_highest_avg THEN
                v_highest_avg := v_avg_score;
                v_highest_avg_code := v_course.course_code;
            END IF;
        ELSE
            v_avg_score := NULL;
            v_label     := 'No results yet';
        END IF;
        DBMS_OUTPUT.PUT_LINE('==================================================');
        DBMS_OUTPUT.PUT_LINE('COURSE: ' || v_course.course_code || ' - ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled_cnt || ' / ' || v_course.max_students || ' | Graded: ' || v_graded_cnt);

        IF v_graded_cnt > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Min Score: ' || TO_CHAR(v_min_score, '90.0') || 
                                 ' | Max Score: ' || TO_CHAR(v_max_score, '90.0') || 
                                 ' | Avg Score: ' || TO_CHAR(v_avg_score, '90.00'));
            DBMS_OUTPUT.PUT_LINE('Performance Tier: ' || v_label);
            DBMS_OUTPUT.PUT_LINE('Students Below Course Average:');
            FOR st IN c_students(v_course.course_id) LOOP
                IF st.score IS NOT NULL AND st.score < v_avg_score THEN
                    v_total_below_avg := v_total_below_avg + 1;
                    DBMS_OUTPUT.PUT_LINE('  -> ' || RPAD(st.student_name, 22) || ' | Score: ' || TO_CHAR(st.score, '90.0'));
                END IF;
            END LOOP;
        ELSE
            DBMS_OUTPUT.PUT_LINE('Performance Tier: ' || v_label);
        END IF;
        DBMS_OUTPUT.PUT_LINE('');
    END LOOP;
    CLOSE c_cs_courses;
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('FINAL PERFORMANCE REPORT SUMMARY');
    DBMS_OUTPUT.PUT_LINE('==================================================');
    DBMS_OUTPUT.PUT_LINE('Total Courses Processed: ' || v_total_courses);
    DBMS_OUTPUT.PUT_LINE('Course with Highest Average: ' || NVL(v_highest_avg_code, 'N/A') || 
                         ' (' || TO_CHAR(v_highest_avg, '90.00') || ')');
    DBMS_OUTPUT.PUT_LINE('Total Below-Average Students Found: ' || v_total_below_avg);
END;
/
