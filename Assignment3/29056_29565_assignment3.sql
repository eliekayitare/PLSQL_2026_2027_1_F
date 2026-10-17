-- ===========================================
-- TASK A1: Graded Students Report (GROUP BY, HAVING, RANK)
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- Here we list every student with at least one graded enrollment.
-- We group by student to get each one's course count, average and
-- highest score, then keep only those averaging 85 or more.
-- RANK() orders them from best average to lowest.

select s.first_name||' '||s.last_name AS fullname, COUNT(e.score) AS graded_courses_num,
ROUND(AVG(e.score),1)AS avg_score, MAX(e.score) AS Highest_score, RANK () OVER (ORDER BY AVG(e.score) DESC) AS std_rank from students s 
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score is not null GROUP BY e.student_id,s.first_name,s.last_name HAVING AVG(e.score) >=85 ORDER BY std_rank;

-- ===========================================
-- TASK A2: PL/SQL Fundamentals (FOR loop, SELECT INTO, %TYPE)
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- We loop through course IDs 101 to 115 and fetch each course's details
-- into %TYPE variables. A second query counts the enrolled students,
-- then we work out the fill rate and use CASE to label the demand level.
-- An inner block catches missing courses so the loop keeps going.

set serveroutput on;
DECLARE
v_course_code courses.course_code%TYPE;
v_credits     courses.credits%TYPE;
v_max_students courses.max_students%TYPE;
v_enrolled_count NUMBER;
v_fill_rate NUMBER;
v_demand_label VARCHAR2(20);
BEGIN
FOR i IN 101..115 LOOP
BEGIN
select course_code,credits,max_students into 
v_course_code,v_credits,v_max_students
from courses
where course_id=i;
select COUNT(*) into
v_enrolled_count
from enrollments 
WHERE course_id=i; 
IF v_max_students > 0 THEN
v_fill_rate :=ROUND(v_enrolled_count/v_max_students *100,1);
ELSE v_fill_rate :=0;
END IF;
v_demand_label :=CASE
WHEN v_fill_rate < 20 THEN 'Low Demand'
WHEN v_fill_rate < 50 THEN 'Moderate Demand'
ELSE 'High Demand'
END;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code ||
                     ' | Credits: ' || v_credits ||
                     ' | Enrolled: ' || v_enrolled_count ||
                     ' | Fill rate: ' || v_fill_rate || '%' ||
                     ' | ' || v_demand_label);
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Course'|| i ||'NOT FOUND');
END;
END LOOP;
END;
/

--Section B:
-- ===========================================
-- TASK B1: Implicit Cursor with SQL%FOUND and SQL%ROWCOUNT
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- One UPDATE marks graded Mathematics enrollments as Completed, and a
-- subquery finds the course IDs so we never type them. Right after it,
-- SQL%FOUND and SQL%ROWCOUNT tell us how many rows changed.
-- ROLLBACK at the end keeps our data untouched.

set serveroutput on;
BEGIN
UPDATE enrollments
SET status='Completed'
WHERE score is not null AND
course_id IN (select course_id
from courses WHERE department = 'Mathematics');
IF SQL%FOUND THEN
dbms_output.put_line(SQL%ROWCOUNT ||' enrollments marked as completed');
ELSE
dbms_output.put_line('No enrollments updated');
END IF;
ROLLBACK;
dbms_output.put_line('Changes rolled back');
END;
/

-- ===========================================
-- TASK B2: Implicit Cursor with SQL%NOTFOUND
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- We delete the enrollment matching a student and course held in
-- variables, then use SQL%NOTFOUND to see whether anything was deleted.
-- The block was run twice (student 1050 with course 999, then course 105),
-- and each run ends with ROLLBACK.
set serveroutput on;
DECLARE 
v_student_id   enrollments.student_id%TYPE :=1050;
v_course_id    enrollments.course_id%TYPE :=999;
BEGIN
DELETE FROM enrollments
WHERE student_id = v_student_id
AND course_id = v_course_id;
IF SQL%NOTFOUND THEN
dbms_output.put_line('No enrollments found for student '||v_student_id||' in course '||v_course_id);
ELSE 
dbms_output.put_line('Enrollment removed');
END IF;
ROLLBACK;
-- SQL%ISOPEN is always FALSE for an implicit cursor because Oracle opens
   -- the cursor, runs the statement and closes the cursor automatically as
   -- soon as the statement finishes. By the time our code can check the
   -- attribute, the cursor is already closed. %ISOPEN is only meaningful for
   -- explicit cursors, which the programmer opens and closes manually.
END;
/

--Section C:
-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- We pull the students who joined on 2024-09-01, best GPA first,
-- and print them as a numbered list. While looping, we keep a
-- count and a running GPA sum, so the average comes out without AVG.


set serveroutput on; 
DECLARE
CURSOR c_students IS
select student_id,first_name||' '||last_name AS Full_name,
email,gpa
FROM students
WHERE 
students.enrollment_date = DATE '2024-09-01'
ORDER BY gpa DESC;
r_students c_students%ROWTYPE;
v_count NUMBER :=0;
v_total_gpa NUMBER :=0;
v_avg_gpa NUMBER;
BEGIN
OPEN c_students;
LOOP
FETCH c_students INTO r_students;
EXIT WHEN c_students%NOTFOUND;
v_count := v_count+1;
v_total_gpa := v_total_gpa+r_students.gpa;
dbms_output.put_line(v_count|| '.' || r_students.full_name ||
'('||r_students.student_id||') |' ||r_students.email|| '| GPA'|| TO_CHAR(r_students.gpa ,'FM990.0'));
END LOOP;
CLOSE c_students;
IF v_count > 0 THEN
v_avg_gpa := ROUND(v_total_gpa/v_count ,1);
ELSE
v_avg_gpa := 0;
END IF;
dbms_output.put_line('Total students:'||v_count);
dbms_output.put_line('Average gpa:'|| TO_CHAR(v_avg_gpa, 'FM990.0'));
END;
/

-- ===========================================
-- TASK C2: Explicit Cursor Attributes (%ISOPEN, %ROWCOUNT)
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- We read employees from highest salary down and print the top 5.
-- The cursor state is printed before OPEN, after OPEN and after CLOSE.
-- %ROWCOUNT numbers each line and stops the loop, so no counter is needed.
set serveroutput on;
DECLARE
CURSOR c_employees IS
SELECT employee_id,
first_name || ' ' || last_name AS full_name,
salary
FROM   employees
ORDER  BY salary DESC;
r_employee  c_employees%ROWTYPE;
BEGIN
DBMS_OUTPUT.PUT_LINE('State before OPEN: ' ||
CASE WHEN c_employees%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
OPEN c_employees;
DBMS_OUTPUT.PUT_LINE('State after OPEN: ' ||
CASE WHEN c_employees%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);
LOOP
FETCH c_employees INTO r_employee;
EXIT WHEN c_employees%NOTFOUND;   
DBMS_OUTPUT.PUT_LINE(c_employees%ROWCOUNT || '. ' || r_employee.full_name ||
' (' || r_employee.employee_id || ') | Salary ' ||r_employee.salary);
EXIT WHEN c_employees%ROWCOUNT = 5;
END LOOP;
DBMS_OUTPUT.PUT_LINE('Rows fetched (%ROWCOUNT): ' || c_employees%ROWCOUNT);
CLOSE c_employees;
DBMS_OUTPUT.PUT_LINE('State after CLOSE: ' ||
CASE WHEN c_employees%ISOPEN THEN 'OPEN' ELSE 'CLOSED' END);

-- %ROWCOUNT after the loop is not the number of employees in the table
    --  because it only counts the rows this cursor has fetched so far. We
      --stopped the loop after the 5th fetch, so it shows 5 no matter how many
      --employees exist. The cursor never read the remaining rows. 
END;
/
--Section D:
-- ===========================================
-- TASK D1: Course Roster (Cursor with Parameter + Cursor FOR Loop)
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- We loop through courses 101, 103 and 110 and print a roster for each.
-- One cursor with a course parameter is reused for every course, and the
-- scores are sorted highest first with ungraded students at the bottom.
-- Counters give the number of students, number graded and the average.

set serveroutput on;
DECLARE
CURSOR std_cur(p_course_id NUMBER) IS
select s.first_name||' '||s.last_name AS full_names,
e.grade,e.score from students s JOIN enrollments e
ON s.student_id = e.student_id 
WHERE e.course_id = p_course_id 
ORDER BY e.score DESC NULLS LAST;
v_total NUMBER:=0;
v_graded NUMBER:=0;
v_sum  NUMBER:=0;
BEGIN
FOR c IN 
(select course_id,course_name
from courses WHERE course_id IN(101,103,110)
ORDER BY course_id)
LOOP
v_total :=0;
v_graded :=0;
v_sum :=0;
dbms_output.put_line (c.course_name);
For rec IN std_cur(c.course_id) LOOP
v_total := v_total+1;
IF rec.score IS NULL THEN
dbms_output.put_line(rec.full_names ||'Not graded');
ELSE
dbms_output.put_line(rec.full_names || ':Score' || rec.score || ':grade' || rec.grade);
v_graded := v_graded + 1;
v_sum := v_sum + rec.score;
END IF;
END LOOP;
IF v_total = 0 THEN
dbms_output.put_line('No students enrolled');
ELSIF v_graded = 0 THEN
dbms_output.put_line('Number of students:' ||v_total);
dbms_output.put_line('Number graded:' ||v_graded);
dbms_output.put_line('Average Score N/A:');
ELSE
dbms_output.put_line('Number of students:' ||v_total);
dbms_output.put_line('Number graded:' ||v_graded);
dbms_output.put_line('Average Score:'|| ROUND(v_sum/v_graded,2));
END IF;
END LOOP;
END;
/

-- ===========================================
-- TASK D2: Staff Above Their Department Average
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- An outer loop goes through every department and works out its average salary.
-- That average is passed into a second cursor with two parameters, which
-- lists only the employees earning more than it.
-- Departments with no staff are reported, and a total is printed at the end.

set serveroutput on;

DECLARE

CURSOR emp_cur (p_department VARCHAR2, p_min_salary NUMBER) IS
SELECT first_name || ' ' || last_name AS full_name,salary
FROM employees
WHERE department = p_department
AND salary > p_min_salary
ORDER BY salary DESC;

v_count NUMBER := 0;   
v_avg NUMBER;        
v_dept_listed NUMBER := 0;   
v_total NUMBER := 0; 
BEGIN
FOR d IN (SELECT  department_name
FROM   departments
ORDER BY department_name) LOOP
    v_dept_listed := 0;   
DBMS_OUTPUT.PUT_LINE( d.department_name );
SELECT COUNT(*), AVG(salary)
INTO v_count, v_avg
FROM employees
WHERE department = d.department_name;
IF v_count = 0 THEN
DBMS_OUTPUT.PUT_LINE('No staff in this department');
ELSE
DBMS_OUTPUT.PUT_LINE('Average salary: ' || ROUND(v_avg, 2));
FOR emp IN emp_cur(d.department_name, v_avg) LOOP
v_dept_listed := v_dept_listed + 1;
v_total := v_total + 1;
DBMS_OUTPUT.PUT_LINE(emp.full_name ||
' - Salary: ' || emp.salary ||
' - Above average by: ' || ROUND(emp.salary - v_avg, 2));
END LOOP;
IF v_dept_listed = 0 THEN
DBMS_OUTPUT.PUT_LINE('No employees earn above the average');
END IF;
END IF;
DBMS_OUTPUT.PUT_LINE('');
END LOOP;
DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total);
END;
/

-- ===========================================
-- TASK E1: Cursor Variable (SYS_REFCURSOR), One Cursor, Three Reports
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- One cursor variable, three reports. Depending on v_report, we open
-- it for honours, probation or new intake students. Any other value
-- prints "Unknown report type" and opens nothing. One shared loop
-- prints the rows, then we show the row count and close the cursor.

set serveroutput on;
DECLARE
c_report          SYS_REFCURSOR;
v_report          VARCHAR2(20) := 'HONOURS';
v_student_id      students.student_id%TYPE;
v_full_name       VARCHAR2(100);
v_gpa             students.gpa%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
BEGIN
IF v_report = 'HONOURS' THEN
OPEN c_report FOR
select student_id, first_name||' '||last_name, gpa, enrollment_date
from students
WHERE gpa >= 3.7
ORDER BY gpa DESC, student_id;
ELSIF v_report = 'PROBATION' THEN
OPEN c_report FOR
select student_id, first_name||' '||last_name, gpa, enrollment_date
from students
WHERE gpa < 3.0
ORDER BY gpa ASC, student_id;
ELSIF v_report = 'NEW_INTAKE' THEN
OPEN c_report FOR
select student_id, first_name||' '||last_name, gpa, enrollment_date
from students
WHERE enrollment_date >= DATE '2024-09-01'
ORDER BY enrollment_date DESC, student_id;
ELSE
dbms_output.put_line('Unknown report type');
END IF;
IF c_report%ISOPEN THEN
dbms_output.put_line('Report: ' || v_report);
LOOP
FETCH c_report INTO v_student_id, v_full_name, v_gpa, v_enrollment_date;
EXIT WHEN c_report%NOTFOUND;
dbms_output.put_line(c_report%ROWCOUNT || '. ' || v_full_name ||
' (' || v_student_id || ') | GPA ' || TO_CHAR(v_gpa, 'FM990.0') ||
' | Enrolled ' || TO_CHAR(v_enrollment_date, 'DD-MON-YY'));
END LOOP;
dbms_output.put_line('Rows fetched: ' || c_report%ROWCOUNT);
CLOSE c_report;
END IF;
EXCEPTION
WHEN OTHERS THEN
IF c_report%ISOPEN THEN
CLOSE c_report;
END IF;
RAISE;
END;
/

-- ===========================================
-- TASK F1: FOR UPDATE and WHERE CURRENT OF, Score Curve for Course 101
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- We lock the graded course 101 scores below 80 and give each one
-- 3 extra points, capped at 100. The letter grade is recalculated
-- as we go, and every change is printed. We count the curved rows
-- and ROLLBACK so the data stays untouched.

set serveroutput on;
DECLARE
CURSOR c_curve IS
select student_id, score, grade
from enrollments
WHERE course_id = 101
AND score IS NOT NULL
AND score < 80
ORDER BY student_id
FOR UPDATE OF score, grade;
v_new_score enrollments.score%TYPE;
v_new_grade enrollments.grade%TYPE;
v_curved    NUMBER := 0;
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
SET score = v_new_score,
grade = v_new_grade
WHERE CURRENT OF c_curve;
v_curved := v_curved + 1;
dbms_output.put_line('Student ' || r.student_id || ': ' || r.score ||
' (' || r.grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
END LOOP;
dbms_output.put_line('Enrollments curved: ' || v_curved);
ROLLBACK;
dbms_output.put_line('Changes rolled back');
END;
/

-- ===========================================
-- TASK G1: Combined Challenge, Computer Science Course Performance Report
-- Students: Nkubana Guy | ID: 29056
--           Kalisa Jedidia | ID: 29565
-- ===========================================
-- For each Computer Science course, an outer cursor walks the courses
-- and an inner parameterised cursor walks its enrollments. All the
-- figures (counts, min, max, average, label, below-average students)
-- are worked out inside the loops, with no aggregate query. A summary
-- at the end shows the best course and the below-average total.
set serveroutput on;
DECLARE
CURSOR c_course IS
select course_id, course_code, course_name, instructor, max_students
from courses
WHERE department = 'Computer Science'
ORDER BY course_code;
r_course c_course%ROWTYPE;

CURSOR c_enr (p_course_id NUMBER) IS
select s.first_name || ' ' || s.last_name AS full_name, e.score
from enrollments e
JOIN students s ON s.student_id = e.student_id
WHERE e.course_id = p_course_id
ORDER BY s.last_name, s.first_name;

v_enrolled     NUMBER;
v_graded       NUMBER;
v_sum          NUMBER;
v_min          NUMBER;
v_max          NUMBER;
v_avg          NUMBER;
v_label        VARCHAR2(20);
v_below        NUMBER;
v_courses      NUMBER := 0;
v_total_below  NUMBER := 0;
v_best_avg     NUMBER := -1;
v_best_code    courses.course_code%TYPE;
v_best_name    courses.course_name%TYPE;
BEGIN
OPEN c_course;
LOOP
FETCH c_course INTO r_course;
EXIT WHEN c_course%NOTFOUND;
v_courses := v_courses + 1;
v_enrolled := 0;
v_graded := 0;
v_sum := 0;
v_min := NULL;
v_max := NULL;
v_avg := NULL;
v_below := 0;
FOR rec IN c_enr(r_course.course_id) LOOP
v_enrolled := v_enrolled + 1;
IF rec.score IS NOT NULL THEN
v_graded := v_graded + 1;
v_sum := v_sum + rec.score;
IF v_min IS NULL OR rec.score < v_min THEN
v_min := rec.score;
END IF;
IF v_max IS NULL OR rec.score > v_max THEN
v_max := rec.score;
END IF;
END IF;
END LOOP;

IF v_graded > 0 THEN
v_avg := v_sum / v_graded;
END IF;

v_label := CASE
WHEN v_graded = 0 THEN 'No results yet'
WHEN v_avg >= 85 THEN 'Strong'
WHEN v_avg >= 75 THEN 'Satisfactory'
ELSE 'Needs Attention'
END;

dbms_output.put_line('----------------------------------------');
dbms_output.put_line(r_course.course_code || ' - ' || r_course.course_name);
dbms_output.put_line('Instructor: ' || r_course.instructor);
dbms_output.put_line('Enrolled: ' || v_enrolled || ' / ' || r_course.max_students);
dbms_output.put_line('Graded: ' || v_graded);
IF v_graded > 0 THEN
dbms_output.put_line('Min: ' || v_min || ' | Max: ' || v_max ||
' | Average: ' || ROUND(v_avg, 2));
ELSE
dbms_output.put_line('Min: N/A | Max: N/A | Average: N/A');
END IF;
dbms_output.put_line('Label: ' || v_label);

-- second pass: students below the course average
IF v_graded > 0 THEN
dbms_output.put_line('Below the course average:');
FOR rec IN c_enr(r_course.course_id) LOOP
IF rec.score IS NOT NULL AND rec.score < v_avg THEN
v_below := v_below + 1;
dbms_output.put_line('  ' || rec.full_name || ' (' || rec.score || ')');
END IF;
END LOOP;
IF v_below = 0 THEN
dbms_output.put_line('  None');
END IF;
v_total_below := v_total_below + v_below;

-- keep the course with the highest average
IF v_avg > v_best_avg THEN
v_best_avg := v_avg;
v_best_code := r_course.course_code;
v_best_name := r_course.course_name;
END IF;
END IF;
END LOOP;
CLOSE c_course;

dbms_output.put_line('========================================');
dbms_output.put_line('SUMMARY');
dbms_output.put_line('Courses processed: ' || v_courses);
IF v_best_avg >= 0 THEN
dbms_output.put_line('Highest average: ' || v_best_code || ' - ' || v_best_name ||
' (' || ROUND(v_best_avg, 2) || ')');
ELSE
dbms_output.put_line('Highest average: N/A (no graded enrollments)');
END IF;
dbms_output.put_line('Below-average students found: ' || v_total_below);
dbms_output.put_line('========================================');
EXCEPTION
WHEN OTHERS THEN
IF c_course%ISOPEN THEN
CLOSE c_course;
END IF;
RAISE;
END;
/



















