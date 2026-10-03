--==================================================================================================================
--Task: SQL AND PL/SQL QUERIES and dbms_output
--Student:MICO SHINGIRO Abou Nasaire | id:20251SEN235
--===================================================================================================================
 
--SECTION A: SQL Recap
-- A1. This query lists the department_name, location ,number of employees,total salary billrounded
--to the neerest second decimal point and count courses department offers.
SELECT d.department_name, d.location, COUNT(e.employee_id) AS employee_count,
COALESCE(SUM(e.salary), 0) AS total_salary_bill,
COALESCE(ROUND(AVG(e.salary), 2), 0.00) AS average_salary,
(
SELECT COUNT(*)
FROM COURSES c
WHERE c.department = d.department_name
) AS course_count
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, d.location
ORDER BY total_salary_bill DESC;
 
--A1 b)This is for listing the department name budget and total salary bill  whose total salary bill is greater than 
--their budget and the amount over budget.
SELECT d.department_name,d.budget,
SUM(e.salary) AS total_salary_bill,
SUM(e.salary) - d.budget AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

--============================================================================================================================
--SECTION B:Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT 
--============================================================================================================================
--B1. This block declares and initializes variables, then prints all four values in a formatted way.
SET SERVEROUTPUT ON
DECLARE
v_course_name VARCHAR2(100):='Database Management Systems';
v_credits NUMBER(1):= 4;
v_start_date DATE := DATE '2024-09-01';
v_is_heavy BOOLEAN := (v_credits >= 3);
v_heavy_text VARCHAR2(5):='true';
BEGIN
IF v_is_heavy THEN
v_heavy_text := 'TRUE';
ELSE
v_heavy_text := 'FALSE';
END IF;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Semester Start: ' || v_start_date);
DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/
 
--B2  Variables declared with %TYPE, fetch the course name, instructor, 
--credits and max_students of course_id 110 (Machine Learning) and print them using select into.
SET SERVEROUTPUT ON
DECLARE
v_course_name COURSES.course_name%TYPE;
v_instructor COURSES.instructor%TYPE;
v_credits COURSES.credits%TYPE;
v_max_students COURSES.max_students%TYPE;
BEGIN
SELECT course_name, instructor, credits, max_students
INTO v_course_name, v_instructor, v_credits, v_max_students
FROM COURSES
WHERE course_id = 110;
dbms_output.put_line('Course Name: ' || v_course_name);
dbms_output.put_line('Instructor: ' || v_instructor);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Max Students: ' || v_max_students);
IF v_max_students <= 25 THEN
dbms_output.put_line('Limited seats available!');
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
dbms_output.put_line('Course ID 110 was not found.');
WHEN TOO_MANY_ROWS THEN
dbms_output.put_line('Multiple courses found with course ID 110.');
END;
/

--B3 Declaring a variable of type employees%ROWTYPE and fetch the full row for employee_id 22 (Amy, Full Professor)
--into it and print her full name, department, salary and hire year (use EXTRACT(YEAR FROM hire_date)).
SET SERVEROUTPUT ON
DECLARE
v_emp employees%ROWTYPE;    
v_hire_year NUMBER;
v_completed_years NUMBER;
BEGIN
SELECT *
INTO v_emp
FROM EMPLOYEES
WHERE employee_id = 22;
v_hire_year := EXTRACT(YEAR FROM v_emp.hire_date);
v_completed_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);
DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
DBMS_OUTPUT.PUT_LINE('Completed Years Worked: ' || v_completed_years);
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Employee with ID 22 was not found.');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple records found for employee ID 22.');
END;
/

--=========================================================================================================
--SECTION C :IF / ELSIF / ELSE Conditions
--=========================================================================================================
-- C1  Using employee_id 1 (John Manager) print the employee's total potential earnings: salary + (salary * NVL(commission_pct, 0)).
SET SERVEROUTPUT ON
DECLARE
v_salary EMPLOYEES.salary%TYPE;
v_commission_pct EMPLOYEES.commission_pct%TYPE;
v_total_earnings NUMBER;
BEGIN
SELECT salary, commission_pct
INTO v_salary, v_commission_pct
FROM EMPLOYEES
WHERE employee_id = 1;
 v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
ELSE
DBMS_OUTPUT.PUT_LINE('Standard employee profile');
END IF;
DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: ' || v_total_earnings);
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Employee ID 1 was not found.');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple records found for employee ID 1.');
END;
/

--C2 Print the course name, maximum capacity, current enrollment and availability status 
-- checking course availability while fetching course id using pl/sql querry.
SET SERVEROUTPUT ON
DECLARE
v_course_name COURSES.course_name%TYPE;
v_max_students COURSES.max_students%TYPE;
v_enrolled NUMBER := 0;
v_status VARCHAR2(50);
BEGIN
SELECT course_name, max_students
INTO v_course_name, v_max_students
FROM COURSES
WHERE course_id = 103;
SELECT COUNT(*)
INTO v_enrolled
FROM ENROLLMENTS
WHERE course_id = 103;
IF v_enrolled < (v_max_students * 0.5) THEN
v_status := 'Open, plenty of seats available';
ELSIF v_enrolled >= (v_max_students * 0.5) AND v_enrolled <= (v_max_students * 0.8) THEN
v_status := 'Filling up, limited seats';
ELSIF v_enrolled > (v_max_students * 0.8) AND v_enrolled < v_max_students THEN
v_status := 'Almost full, enroll soon';
ELSE
v_status := 'FULL, enrollment closed';
END IF;
DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);
DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);

EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Course ID 103 was not found in COURSES.');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple courses found with course ID 103.');
END;
/

--C3 Student Age Check, Fetching student_id 1020 (Tom Clark) and calculate his age in 
--whole years TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12) Using IF/ELSIF/ELSE .
SET SERVEROUTPUT ON
DECLARE
v_first_name       STUDENTS.first_name%TYPE;
v_last_name        STUDENTS.last_name%TYPE;
v_dob              STUDENTS.date_of_birth%TYPE;
v_enroll_date      STUDENTS.enrollment_date%TYPE;    
v_age              NUMBER;
v_enroll_year      NUMBER;
BEGIN
SELECT first_name, last_name, date_of_birth, enrollment_date
INTO v_first_name, v_last_name, v_dob, v_enroll_date
FROM STUDENTS
WHERE student_id = 1020;
v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
IF v_age < 18 THEN
DBMS_OUTPUT.PUT_LINE('Category: Minor student, parental consent required');
ELSIF v_age BETWEEN 18 AND 25 THEN
DBMS_OUTPUT.PUT_LINE('Category: Traditional student age');
ELSE
DBMS_OUTPUT.PUT_LINE('Category: Mature student, eligible for the evening program');
END IF;
v_enroll_year := EXTRACT(YEAR FROM v_enroll_date);
IF v_enroll_year = 2023 THEN
DBMS_OUTPUT.PUT_LINE('Cohort Note: First-year cohort (2023)');
ELSE
DBMS_OUTPUT.PUT_LINE('Cohort Note: Joined in ' || v_enroll_year);
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Student ID 1020 was not found.');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple records found for student ID 1020.');
END;
/

--====================================================================================================================
--SECTION D: CASE Statements and Expressions
--====================================================================================================================
--D1  Compare your computed grade with the stored grade and print either 'Grade match: YES' or 'Grade match: NO (stored X, computed Y)'. 
SET SERVEROUTPUT ON
DECLARE
v_score ENROLLMENTS.score%TYPE;
v_stored_grade ENROLLMENTS.grade%TYPE;
v_computed_grade VARCHAR2(20);
BEGIN
SELECT score, grade
INTO v_score, v_stored_grade
FROM ENROLLMENTS
WHERE enrollment_id = 5;
v_computed_grade := CASE
WHEN v_score IS NULL THEN 'Not yet graded'
WHEN v_score >= 90   THEN 'A'
WHEN v_score >= 80   THEN 'B'
WHEN v_score >= 70   THEN 'C'
WHEN v_score >= 60   THEN 'D'
ELSE 'F'
END;
IF NVL(v_stored_grade, 'Not yet graded') = v_computed_grade THEN
DBMS_OUTPUT.PUT_LINE('Grade match: YES');
ELSE
DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') || ', computed ' || v_computed_grade || ')');
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Enrollment ID 5 was not found.');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple records found for enrollment ID 5.');
END;
/

--D2 This block uses a simple CASE on department_name to assign a building code: 'Computer Science' 'BLD-CS | ICT Wing', 'Mathematics' 'BLD-MT | Science Wing', 'Business' 'BLD-BS | Commerce Wing', 'Engineering' 'BLD-EN | Technical Wing', 'Psychology' 'BLD-PS | Humanities Wing', 
--any other 'BLD-GN | General Wing' using a CASE expression inside the assignment .
SET SERVEROUTPUT ON
DECLARE
v_dept_name    DEPARTMENTS.department_name%TYPE;
v_budget       DEPARTMENTS.budget%TYPE;
v_building_code VARCHAR2(50);
v_budget_status VARCHAR2(30);
BEGIN
SELECT department_name, budget
INTO v_dept_name, v_budget
FROM DEPARTMENTS
WHERE department_name = 'Computer Science';
CASE v_dept_name
WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
WHEN 'Mathematics' THEN v_building_code := 'BLD-MT | Science Wing';
WHEN 'Business' THEN v_building_code := 'BLD-BS | Commerce Wing';
WHEN 'Engineering' THEN v_building_code := 'BLD-EN | Technical Wing';
WHEN 'Psychology' THEN v_building_code := 'BLD-PS | Humanities Wing';
ELSE v_building_code := 'BLD-GN | General Wing';
END CASE;
v_budget_status := CASE
WHEN v_budget > 600000 THEN 'Well Funded'
WHEN v_budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END;
DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept_name);
DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
DBMS_OUTPUT.PUT_LINE('Budget: ' || v_budget);
DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Department "Computer Science" was not found.');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple rows found for "Computer Science".');
END;
/
 

--D3 Print the employee name, job title, rank number, rank title and salary. Then use an IF to print 'Promotion eligible'
--if the rank is 2 or better and the salary is below 100,000, and 'Not eligible for promotion yet' otherwise to rank jobs. 
SET SERVEROUTPUT ON
DECLARE
v_first_name  EMPLOYEES.first_name%TYPE;
v_last_name   EMPLOYEES.last_name%TYPE;
v_job_title   EMPLOYEES.job_title%TYPE;
v_salary      EMPLOYEES.salary%TYPE;   
v_rank_num    NUMBER;
v_rank_title  VARCHAR2(30);
BEGIN
SELECT first_name, last_name, job_title, salary
INTO v_first_name, v_last_name, v_job_title, v_salary
FROM EMPLOYEES
WHERE employee_id = 14;
CASE
WHEN v_job_title = 'Full Professor' THEN
v_rank_num   := 1;
v_rank_title := 'Senior Academic';
WHEN v_job_title = 'Associate Professor' THEN
v_rank_num   := 2;
v_rank_title := 'Mid Academic';
WHEN v_job_title = 'Assistant Professor' THEN
v_rank_num   := 3;
v_rank_title := 'Junior Academic';
WHEN v_job_title LIKE '%Developer%' OR v_job_title LIKE '%Engineer%' THEN
v_rank_num   := 4;
v_rank_title := 'Technical Staff';
WHEN v_job_title LIKE '%Admin%' OR v_job_title LIKE '%Coordinator%' THEN
v_rank_num   := 5;
v_rank_title := 'Administrative Staff';
ELSE
v_rank_num   := 6;
v_rank_title := 'General Staff';
END CASE;
DBMS_OUTPUT.PUT_LINE('Employee Name: ' || v_first_name || ' ' || v_last_name);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_salary);
IF v_rank_num <= 2 AND v_salary < 100000 THEN
DBMS_OUTPUT.PUT_LINE('Promotion Status: Promotion eligible');
ELSE
DBMS_OUTPUT.PUT_LINE('Promotion Status: Not eligible for promotion yet');
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Employee ID 14 was not found.');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple records found for employee ID 14.');
END;
/

--========================================================================================================
--SECTION E: Loops 
--========================================================================================================
--E1. Using a basic LOOP (LOOP ... EXIT WHEN ... END LOOP), add courses one at a time in course_id order starting from 101, 
-- fetching each course's name and credits from COURSES.
SET SERVEROUTPUT ON
DECLARE
c_tuition_per_credit CONSTANT NUMBER := 150000;    
v_total_credits      NUMBER := 0;
v_total_tuition      NUMBER := 0;
v_avg_cost_per_cred  NUMBER := 0;    
CURSOR c_courses IS
SELECT course_id, course_name, credits
FROM COURSES
WHERE course_id >= 101
ORDER BY course_id ASC;        
v_course_rec c_courses%ROWTYPE;
BEGIN
OPEN c_courses;    
LOOP
FETCH c_courses INTO v_course_rec;
EXIT WHEN c_courses%NOTFOUND;
v_total_credits := v_total_credits + v_course_rec.credits;
v_total_tuition := v_total_credits * c_tuition_per_credit;
DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_rec.course_name ||' (' || v_course_rec.credits || ') | Total: ' || 
v_total_credits || ' credits | RWF ' ||
TO_CHAR(v_total_tuition, '999,999,999'));        
EXIT WHEN v_total_credits >= 15;
END LOOP;   
CLOSE c_courses;    
IF v_total_credits > 0 THEN
v_avg_cost_per_cred := v_total_tuition / v_total_credits;
END IF;    
DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(v_avg_cost_per_cred, '999,999,999'));
EXCEPTION
WHEN OTHERS THEN
IF c_courses%ISOPEN THEN
CLOSE c_courses;
END IF;
DBMS_OUTPUT.PUT_LINE('An error occurred during execution: ' || SQLERRM);
END;
/


--E2 Using a WHILE loop, process every employee in the Computer Science department 
--(you may load them into a collection first, or use an explicit cursor and loop while rows are found).
DECLARE
CURSOR c_dept_emps IS
SELECT first_name, last_name, salary
FROM EMPLOYEES
WHERE department = 'Computer Science';
v_emp_rec           c_dept_emps%ROWTYPE;
v_total_employees   NUMBER := 0;
v_total_salary_bill NUMBER := 0;
v_average_salary    NUMBER := 0;
v_high_earners      NUMBER := 0;
v_low_earners       NUMBER := 0;
v_highest_paid_name VARCHAR2(100) := 'N/A';
v_highest_salary    NUMBER := -1;
BEGIN
OPEN c_dept_emps;
FETCH c_dept_emps INTO v_emp_rec;
WHILE c_dept_emps%FOUND LOOP
v_total_employees   := v_total_employees + 1;
v_total_salary_bill := v_total_salary_bill + v_emp_rec.salary;
IF v_emp_rec.salary > 75000 THEN
v_high_earners := v_high_earners + 1;
END IF;
IF v_emp_rec.salary < 65000 THEN
v_low_earners := v_low_earners + 1;
END IF;
IF v_emp_rec.salary > v_highest_salary THEN
v_highest_salary    := v_emp_rec.salary;
v_highest_paid_name := v_emp_rec.first_name || ' ' || v_emp_rec.last_name;
END IF;
FETCH c_dept_emps INTO v_emp_rec;
END LOOP;
CLOSE c_dept_emps;
IF v_total_employees > 0 THEN
v_average_salary := ROUND(v_total_salary_bill / v_total_employees, 2);
END IF;
DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TRIM(TO_CHAR(v_total_salary_bill, '999,999,999')));
DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TRIM(TO_CHAR(v_average_salary, '999,999,999.00')));
DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_paid_name || ' - RWF ' || TRIM(TO_CHAR(v_highest_salary, '999,999,999')));
DBMS_OUTPUT.PUT_LINE('==========================================');
EXCEPTION
WHEN OTHERS THEN
IF c_dept_emps%ISOPEN THEN
CLOSE c_dept_emps;
END IF;
DBMS_OUTPUT.PUT_LINE('An error occurred during execution: ' || SQLERRM);
END;
/


--E3. Using a numeric FOR loop over student IDs 1001 to 1010, fetch each student's name and
--GPA and count their enrollments and using case.
SET SERVEROUTPUT ON
DECLARE
v_full_name       VARCHAR2(100);
v_gpa             STUDENTS.gpa%TYPE;
v_enroll_count    NUMBER;
v_perf_label      VARCHAR2(30);
v_load_label      VARCHAR2(20);
V_total_printed   NUMBER := 0;
v_cnt_summa       NUMBER := 0;
v_cnt_magna       NUMBER := 0;
v_cnt_cum         NUMBER := 0;
v_cnt_sat         NUMBER := 0;
v_cnt_prob        NUMBER := 0;
BEGIN
FOR v_id IN 1001..1010 LOOP
BEGIN
SELECT first_name || ' ' || last_name, gpa
INTO v_full_name, v_gpa
FROM STUDENTS
WHERE student_id = v_id;
SELECT COUNT(*)
INTO v_enroll_count
FROM ENROLLMENTS
WHERE student_id = v_id;
v_perf_label := CASE
WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
WHEN v_gpa >= 3.5 THEN 'Cum Laude'
WHEN v_gpa >= 3.0 THEN 'Satisfactory'
ELSE 'Probation'
END;
v_load_label := CASE
WHEN v_enroll_count <= 1 THEN 'Under-enrolled'
WHEN v_enroll_count <= 3 THEN 'Normal Load'
ELSE 'Full Load'
END;
CASE v_perf_label
WHEN 'Summa Cum Laude' THEN v_cnt_summa := v_cnt_summa + 1;
WHEN 'Magna Cum Laude' THEN v_cnt_magna := v_cnt_magna + 1;
WHEN 'Cum Laude'       THEN v_cnt_cum   := v_cnt_cum + 1;
WHEN 'Satisfactory'    THEN v_cnt_sat   := v_cnt_sat + 1;
WHEN 'Probation'       THEN v_cnt_prob  := v_cnt_prob + 1;
END CASE;
v_total_printed := v_total_printed + 1;
DBMS_OUTPUT.PUT_LINE('ID:'   || RPAD(TO_CHAR(v_id), 5) || ' | '   || RPAD(v_full_name, 18)  || ' | GPA:' || TO_CHAR(v_gpa, '9.0') || ' | '   || RPAD(v_perf_label, 18) || ' | '   || v_load_label);
EXCEPTION
WHEN NO_DATA_FOUND THEN
NULL;
END;
END LOOP;
DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
DBMS_OUTPUT.PUT_LINE('Total Students Processed: ' || v_total_printed);
DBMS_OUTPUT.PUT_LINE('Performance Label Counts:');
DBMS_OUTPUT.PUT_LINE('  Summa Cum Laude : ' || v_cnt_summa);
DBMS_OUTPUT.PUT_LINE('  Magna Cum Laude : ' || v_cnt_magna);
DBMS_OUTPUT.PUT_LINE('  Cum Laude       : ' || v_cnt_cum);
DBMS_OUTPUT.PUT_LINE('  Satisfactory    : ' || v_cnt_sat);
DBMS_OUTPUT.PUT_LINE('  Probation       : ' || v_cnt_prob);
END;
/
--===================================================================================================
--SECTION F: Combined Challenge
--====================================================================================================
--F1. block that produces an employee profile report for employee_id 5 (Tom Engineer).
SET SERVEROUTPUT ON
DECLARE
-- Step 1: Fetch employee row using %ROWTYPE
v_emp               EMPLOYEES%ROWTYPE;
v_years_service     NUMBER;
v_service_status    VARCHAR2(20);    
-- Step 2: Salary Analysis variables
v_pay_grade         NUMBER;
v_raise_status      VARCHAR2(30);
v_proposed_salary   NUMBER;
-- Step 3: Department Summary variables
v_dept_colleagues   NUMBER := 0;
v_dept_max_salary   NUMBER := 0;
v_colleagues_higher NUMBER := 0;
BEGIN
-- STEP 1: PROFILE
SELECT *
INTO v_emp
FROM EMPLOYEES
WHERE employee_id = 5;
v_years_service := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;
IF v_years_service < 2 THEN
v_service_status := 'Probationary';
ELSIF v_years_service <= 5 THEN
v_service_status := 'Confirmed';
ELSE
v_service_status := 'Senior Staff';
END IF;
-- STEP 2: SALARY ANALYSIS 
v_pay_grade := CASE
WHEN v_emp.salary < 50000  THEN 1
WHEN v_emp.salary < 70000  THEN 2
WHEN v_emp.salary < 90000  THEN 3
WHEN v_emp.salary < 110000 THEN 4
ELSE 5
END;
IF v_years_service > 3 AND v_emp.salary < 85000 THEN
v_raise_status    := 'Raise recommended';
v_proposed_salary := v_emp.salary * 1.10;
ELSE
v_raise_status    := 'No raise due';
v_proposed_salary := v_emp.salary;
END IF;
-- STEP 3: DEPARTMENT SUMMARY
-- FOR loop over all employees in Tom's department
FOR rec IN (
SELECT employee_id, salary 
FROM EMPLOYEES 
WHERE department = v_emp.department) LOOP
IF rec.salary > v_dept_max_salary THEN
v_dept_max_salary := rec.salary;
END IF;
IF rec.employee_id <> v_emp.employee_id THEN
v_dept_colleagues := v_dept_colleagues + 1;            
IF rec.salary > v_emp.salary THEN
v_colleagues_higher := v_colleagues_higher + 1;
END IF;
END IF;
END LOOP;
-- STEP 4: Report
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years_service, 'FM990.0'));
DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_emp.salary, '999,999,999')) || ' | Pay Grade: ' || v_pay_grade);
DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TRIM(TO_CHAR(v_proposed_salary, '999,999,999')));
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_dept_colleagues);
DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_dept_max_salary, '999,999,999')));
DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_colleagues_higher);
DBMS_OUTPUT.PUT_LINE('========================================');
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Error: Employee ID 5 was not found in EMPLOYEES.');
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('An unexpected error occurred: ' || SQLERRM);
END;
/

--=====================================================================================================
--SECTION G: SQL
--====================================================================================================
--G1. Plain SQL query that returns : total employees, total salary bill, average salary, number of high earners,
--number of low earners, and the name and salary of the highest-paid employee in Computer Science. 
SELECT 
COUNT(e.employee_id) AS total_employees,
COALESCE(SUM(e.salary), 0) AS total_salary_bill,
COALESCE(ROUND(AVG(e.salary), 2), 0.00) AS average_salary,
COUNT(CASE WHEN e.salary >= 85000 THEN 1 END) AS high_earners_count,
COUNT(CASE WHEN e.salary < 85000 THEN 1 END) AS low_earners_count,
MAX(e.first_name || ' ' || e.last_name) 
KEEP (DENSE_RANK FIRST ORDER BY e.salary DESC, e.employee_id ASC) AS highest_paid_name,
MAX(e.salary) AS highest_paid_salary
FROM EMPLOYEES e
WHERE e.department = 'Computer Science';