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












select * from students;











