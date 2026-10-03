SET SERVEROUTPUT ON;

-- Section A

-- ===========================================
-- TASK A1(a): Department Summary
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

SELECT D.department_name, D.LOCATION,
COUNT(E.employee_id) AS number_of_employees,
nvl(SUM(E.salary), 0) AS total_salary_bill,
nvl(ROUND(AVG(E.salary), 2), 0) AS average_salary,

-- Correlated subquery counts courses belonging
-- to the current department.
(
SELECT COUNT(*) FROM courses C
WHERE C.department = D.department_name ) AS number_of_courses
FROM departments D

-- LEFT JOIN keeps departments that have no employees.
LEFT JOIN employees E
ON E.department = D.department_name

GROUP BY D.department_name, D.LOCATION

ORDER BY total_salary_bill DESC;


-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

SELECT D.department_name, D.budget,
-- SUM adds all employee salaries belonging to the department.
SUM(E.salary) AS total_salary_bill,
SUM(E.salary) - D.budget AS amount_over_budget
FROM departments D
-- JOIN connects each department to its employees.
JOIN employees E
ON E.department = D.department_name
-- GROUP BY creates one result group for each department.
GROUP BY D.department_name, D.budget
-- HAVING filters the grouped results.
HAVING SUM(E.salary) > D.budget
ORDER BY amount_over_budget DESC;

-- Section B

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

-- create and initialize variables.
DECLARE
v_course_name VARCHAR2(100) := 'Database Management Systems';
v_credits NUMBER(1) := 4;
v_semester_date DATE := DATE '2024-09-01';
v_heavy_course BOOLEAN;

BEGIN
-- A course with 3 or more credits is considered a heavy course.
IF v_credits >= 3 THEN v_heavy_course := TRUE;
ELSE
v_heavy_course := FALSE;
END IF;

-- DBMS_OUTPUT.PUT_LINE displays text in SQL Developer.
dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Semester Start: ' || to_char(v_semester_date, 'DD-MON-RR'));
-- IF is used to convert BOOLEAN into the text TRUE or FALSE.
IF v_heavy_course THEN
dbms_output.put_line('Heavy Course: TRUE');
ELSE
dbms_output.put_line('Heavy Course: FALSE');
END IF;

END;
/


-- ===========================================
-- TASK B2: SELECT INTO WITH %TYPE
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
-- %TYPE makes each variable use the same data type.
v_course_name courses.course_name%TYPE;
v_instructor courses.instructor%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;

BEGIN
-- SELECT INTO retrieves the values of one course and stores them in the PL/SQL variables.
SELECT course_name, instructor, credits, max_students
INTO v_course_name, v_instructor, v_credits, v_max_students
FROM courses
WHERE course_id = 110;

-- Display the values that were retrieved.
dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Instructor: ' || v_instructor);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Maximum Students: ' || v_max_students);

-- Check whether the course has 25 or fewer seats.
IF v_max_students <= 25 THEN
dbms_output.put_line('Limited seats available!');
END IF;

END;
/


-- ===========================================
-- TASK B3: Employee %ROWTYPE
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
-- %ROWTYPE creates a record containing all columns from the EMPLOYEES table.
v_employee employees%rowtype;
v_years_worked NUMBER;

BEGIN
-- SELECT * retrieves the complete employee row.
SELECT * INTO v_employee
FROM employees
WHERE employee_id = 22;
-- MONTHS_BETWEEN calculates the number of months and Dividing by 12 converts months into years.
-- TRUNC removes incomplete years.
v_years_worked :=
TRUNC( months_between( sysdate, v_employee.hire_date ) / 12 );

dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name);
dbms_output.put_line('Department: ' || v_employee.department);
dbms_output.put_line('Salary: RWF ' || v_employee.salary);
-- EXTRACT gets only the year from the hire date.
dbms_output.put_line('Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
dbms_output.put_line('Complete Years Worked: ' || v_years_worked);

END;
/


-- Section C

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_salary employees.salary%TYPE;
v_commission_pct employees.commission_pct%TYPE;
v_total_earnings NUMBER;

BEGIN
-- Retrieve the salary and commission percentage of employee 1.
SELECT salary, commission_pct INTO v_salary, v_commission_pct
FROM employees WHERE employee_id = 1;
-- NVL changes a NULL commission to 0.
v_total_earnings := v_salary + (v_salary * nvl(v_commission_pct, 0));

IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
dbms_output.put_line('High-value manager with commission');
ELSIF
v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
dbms_output.put_line('Manager with commission, standard tier');
ELSIF
v_commission_pct IS NULL AND v_salary > 90000 THEN
dbms_output.put_line('Senior employee, consider adding a commission incentive');
ELSE
dbms_output.put_line('Standard employee profile');
END IF;
-- Display salary plus the calculated commission amount.
dbms_output.put_line('Total Potential Earnings: RWF ' || v_total_earnings);

END;
/


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_course_name courses.course_name%TYPE;
v_max_students courses.max_students%TYPE;
v_enrolled NUMBER;
v_status VARCHAR2(100);

BEGIN
-- retrieve the course name and maximum capacity.
SELECT course_name, max_students INTO v_course_name, v_max_students
FROM courses WHERE course_id = 103;
-- Count how many students currently have an enrollment record for course 103.
SELECT COUNT(*) INTO v_enrolled
FROM enrollments WHERE course_id = 103;

IF v_enrolled < v_max_students * 0.5 THEN v_status := 'Open, plenty of seats available';
ELSIF
v_enrolled <= v_max_students * 0.8 THEN v_status := 'Filling up, limited seats';
ELSIF
v_enrolled < v_max_students THEN v_status := 'Almost full, enroll soon';
ELSE
v_status := 'FULL, enrollment closed';
END IF;

dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Maximum Capacity: ' || v_max_students);
dbms_output.put_line('Current Enrollment: ' || v_enrolled);
dbms_output.put_line('Availability: ' || v_status);

END;
/


-- ===========================================
-- TASK C3: Student Age Check
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_first_name students.first_name%TYPE;
v_last_name students.last_name%TYPE;
v_date_of_birth students.date_of_birth%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
v_age NUMBER;
v_join_year NUMBER;

BEGIN
-- Retrieve the required student information.
SELECT first_name, last_name, date_of_birth, enrollment_date
INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
FROM students WHERE student_id = 1020;
-- MONTHS_BETWEEN calculates the difference in months then Dividing by 12 converts the result to years.
-- TRUNC keeps only complete years.
v_age := TRUNC( months_between ( sysdate, v_date_of_birth ) / 12 );
-- EXTRACT gets the enrollment year from the date.
v_join_year := EXTRACT(YEAR FROM v_enrollment_date);

dbms_output.put_line('Student: ' || v_first_name || ' ' || v_last_name);
dbms_output.put_line('Age: ' || v_age);
-- Classify the student according to age.
IF v_age < 18 THEN
dbms_output.put_line('Minor student, parental consent required');
ELSIF v_age <= 25 THEN
dbms_output.put_line('Traditional student age');
ELSE
dbms_output.put_line('Mature student, eligible for the evening program');
END IF;
-- This is a separate IF.
IF v_join_year = 2023 THEN
dbms_output.put_line('First-year cohort (2023)');
ELSE
dbms_output.put_line('Joined in ' || v_join_year);
END IF;

END;
/


-- Section D

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_score enrollments.score%TYPE;
v_stored_grade enrollments.grade%TYPE;
v_computed_grade VARCHAR2(20);

BEGIN
-- Retrieve the score and the grade already stored for enrollment 5.
SELECT score, grade INTO v_score, v_stored_grade
FROM enrollments WHERE enrollment_id = 5;
-- CASE is used to choose what value to return based on a condition
v_computed_grade :=
CASE
WHEN v_score IS NULL THEN 'Not yet graded'
WHEN v_score >= 90 THEN 'A'
WHEN v_score >= 80 THEN 'B'
WHEN v_score >= 70 THEN 'C'
WHEN v_score >= 60 THEN 'D'
ELSE 'F'
END;

dbms_output.put_line('Score: ' || nvl(to_char(v_score), 'NULL'));
dbms_output.put_line('Stored Grade: ' || nvl(v_stored_grade, 'NULL'));
dbms_output.put_line('Computed Grade: ' || v_computed_grade);

-- Comparing the grade calculated by our CASE with the grade stored in the database.
IF v_stored_grade = v_computed_grade THEN
dbms_output.put_line('Grade match: YES');
ELSE
dbms_output.put_line('Grade match: NO (stored ' || nvl(v_stored_grade, 'NULL') || ', computed ' || v_computed_grade || ')');
END IF;

END;
/


-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_department_name departments.department_name%TYPE;
v_budget departments.budget%TYPE;
v_building_code VARCHAR2(50);
v_budget_status VARCHAR2(30);

BEGIN
-- Retrieve the Computer Science department information.
SELECT department_name, budget INTO v_department_name, v_budget
FROM departments WHERE department_name = 'Computer Science';

v_building_code :=
CASE v_department_name
WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
ELSE 'BLD-GN | General Wing'
END;
-- This CASE is a searched CASE because it tests ranges of budget values.
v_budget_status :=
CASE
WHEN v_budget > 600000 THEN 'Well Funded'
WHEN v_budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END;

dbms_output.put_line('Department: ' || v_department_name);
dbms_output.put_line('Building Code: ' || v_building_code);
dbms_output.put_line('Budget: RWF ' || v_budget);
dbms_output.put_line('Budget Status: ' || v_budget_status);

END;
/


-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_first_name employees.first_name%TYPE;
v_last_name employees.last_name%TYPE;
v_job_title employees.job_title%TYPE;
v_salary employees.salary%TYPE;
v_rank_number NUMBER;
v_rank_title VARCHAR2(50);

BEGIN
-- Retrieve the employee information needed for the ranking.
SELECT first_name, last_name, job_title, salary
INTO v_first_name, v_last_name, v_job_title, v_salary
FROM employees WHERE employee_id = 14;

-- A searched CASE is used because some conditions test whether the job title contains certain words.
CASE
WHEN v_job_title = 'Full Professor' THEN v_rank_number := 1; v_rank_title := 'Senior Academic';
WHEN v_job_title = 'Associate Professor' THEN v_rank_number := 2; v_rank_title := 'Mid Academic';
WHEN v_job_title = 'Assistant Professor' THEN v_rank_number := 3; v_rank_title := 'Junior Academic';

-- UPPER makes the comparison case-insensitive.
WHEN UPPER(v_job_title) LIKE '%DEVELOPER%' OR UPPER(v_job_title) LIKE '%ENGINEER%' THEN v_rank_number := 4;
v_rank_title := 'Technical Staff';
WHEN UPPER(v_job_title) LIKE '%ADMIN%' OR UPPER(v_job_title) LIKE '%COORDINATOR%' THEN v_rank_number := 5;
v_rank_title := 'Administrative Staff';
ELSE
v_rank_number := 6; v_rank_title := 'General Staff';
END CASE;

dbms_output.put_line('Employee: ' || v_first_name || ' ' || v_last_name);
dbms_output.put_line('Job Title: ' || v_job_title);
dbms_output.put_line('Rank Number: ' || v_rank_number);
dbms_output.put_line('Rank Title: ' || v_rank_title);
dbms_output.put_line('Salary: RWF ' || v_salary);

-- The employee is promotion eligible only when both conditions are TRUE.
IF v_rank_number <= 2 AND v_salary < 100000 THEN
dbms_output.put_line('Promotion eligible');
ELSE
dbms_output.put_line('Not eligible for promotion yet');
END IF;

END;
/


-- Section E

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_course_id courses.course_id%TYPE := 101;
v_course_name courses.course_name%TYPE;
v_credits courses.credits%TYPE;
-- These variables keep running totals.
v_total_credits NUMBER := 0;
v_total_tuition NUMBER := 0;
-- Tuition is fixed at RWF 150,000 per credit.
v_tuition_per_credit CONSTANT NUMBER := 150000;

BEGIN
-- Basic LOOP repeats the statements until the EXIT WHEN condition becomes TRUE.
LOOP
-- Retrieve the current course.
SELECT course_name, credits INTO v_course_name, v_credits
FROM courses WHERE course_id = v_course_id;

-- Add the current course credits to the running total.
v_total_credits := v_total_credits + v_credits;

-- Calculate tuition for the current course and add it to the running tuition total.
v_total_tuition := v_total_tuition + (v_credits * v_tuition_per_credit);

-- Display the result.
dbms_output.put_line('Added: ' || v_course_name || ' (' || v_credits || ')' || ' | Total: ' || v_total_credits ||' credits | RWF ' || to_char
(v_total_tuition, '999,999,999'));

EXIT WHEN v_total_credits >= 15;
-- Increase the course ID so the next iteration processes the next course.
v_course_id := v_course_id + 1;
END LOOP;

-- Display the final totals after the loop ends.
dbms_output.put_line('Final Total Credits: ' || v_total_credits);
dbms_output.put_line('Final Tuition: RWF ' || to_char( v_total_tuition, '999,999,999'));

-- Total tuition divided by total credits gives the average cost per credit.
dbms_output.put_line('Average Cost Per Credit: RWF ' || to_char( v_total_tuition / v_total_credits, '999,999'));

END;
/


-- ===========================================
-- TASK E2: WHILE LOOP - Department Salary Report
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
-- The cursor retrieves all employees from the Computer Science department.
CURSOR c_cs_employees IS
SELECT employee_id, first_name, last_name, salary
FROM employees WHERE department = 'Computer Science'
ORDER BY employee_id;

v_employee_id employees.employee_id%TYPE;
v_first_name employees.first_name%TYPE;
v_last_name employees.last_name%TYPE;
v_salary employees.salary%TYPE;

-- These variables store the running calculations.
v_total_employees NUMBER := 0;
v_total_salary NUMBER := 0;
v_high_earners NUMBER := 0;
v_low_earners NUMBER := 0;

-- These variables track the highest-paid employee.
v_highest_salary NUMBER := 0;
v_highest_name VARCHAR2(100);

BEGIN
-- OPEN starts the cursor and makes its rows available.
OPEN c_cs_employees;

-- FETCH retrieves the first employee from the cursor.
FETCH c_cs_employees INTO v_employee_id, v_first_name, v_last_name, v_salary;

-- %FOUND is TRUE when the previous FETCH successfully retrieved a row.
WHILE c_cs_employees%found LOOP

-- Count the current employee.
v_total_employees := v_total_employees + 1;

-- Add the employee salary to the running total.
v_total_salary := v_total_salary + v_salary;

-- Count employees earning more than 75,000.
IF v_salary > 75000 THEN v_high_earners := v_high_earners + 1;
END IF;

-- Count employees earning less than 65,000.
IF v_salary < 65000 THEN v_low_earners := v_low_earners + 1;
END IF;

-- Comparing the current salary with the highest salary found so far.
IF v_salary > v_highest_salary THEN v_highest_salary := v_salary;
v_highest_name := v_first_name || ' ' || v_last_name;
END IF;

-- Fetch the next employee before the WHILE condition is checked again.
FETCH c_cs_employees INTO v_employee_id, v_first_name, v_last_name, v_salary;
END LOOP;

-- CLOSE releases the cursor after all rows are processed.
CLOSE c_cs_employees;

dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_total_employees);
dbms_output.put_line('Total Salary Bill: RWF ' || to_char( v_total_salary, '999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || to_char( v_total_salary / v_total_employees, '999,999.00'));
dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
dbms_output.put_line('Highest Paid: ' || v_highest_name || ' - RWF ' || to_char( v_highest_salary, '999,999'));
dbms_output.put_line('==========================================');

END;
/


-- ===========================================
-- TASK E3: FOR LOOP - Academic Performance Table
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
v_first_name students.first_name%TYPE;
v_last_name students.last_name%TYPE;
v_gpa students.gpa%TYPE;
v_enrollments NUMBER;
v_performance VARCHAR2(30);
v_course_load VARCHAR2(30);

-- Stores the total number of students processed.
v_students_printed NUMBER := 0;

-- These variables count each performance category.
v_summa_count NUMBER := 0;
v_magna_count NUMBER := 0;
v_cum_count NUMBER := 0;
v_satisfactory_count NUMBER := 0;
v_probation_count NUMBER := 0;

BEGIN
-- Numeric FOR automatically starts at 1001 and increases by one each time, and stops at 1010.
FOR v_id IN 1001..1010 LOOP

-- Retrieve the student's name and GPA.
SELECT first_name, last_name, gpa INTO v_first_name, v_last_name, v_gpa
FROM students WHERE student_id = v_id;

-- Count how many enrollment records belong to the current student.
SELECT COUNT(*) INTO v_enrollments
FROM enrollments WHERE student_id = v_id;

-- The first CASE converts GPA into a performance label.
v_performance :=
CASE
WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
WHEN v_gpa >= 3.5 THEN 'Cum Laude'
WHEN v_gpa >= 3.0 THEN 'Satisfactory'
ELSE 'Probation'
END;

-- The second CASE converts the number of enrollments into a course-load category.
v_course_load :=
CASE
WHEN v_enrollments <= 1 THEN 'Under-enrolled'
WHEN v_enrollments <= 3 THEN 'Normal Load'
ELSE 'Full Load'

END;

-- Print one formatted line for the current student.
dbms_output.put_line( 'ID:' || v_id || ' | ' || v_first_name || ' ' || v_last_name || ' | GPA:' || v_gpa || ' | ' || v_performance ||
' | ' || v_course_load);
v_students_printed := v_students_printed + 1;

-- Counting the performance category using the value produced by the first CASE.
CASE v_performance
WHEN 'Summa Cum Laude' THEN v_summa_count := v_summa_count + 1;
WHEN 'Magna Cum Laude' THEN v_magna_count := v_magna_count + 1;
WHEN 'Cum Laude' THEN v_cum_count := v_cum_count + 1;
WHEN 'Satisfactory' THEN v_satisfactory_count := v_satisfactory_count + 1;
WHEN 'Probation' THEN v_probation_count := v_probation_count + 1;
END CASE;

END LOOP;

dbms_output.put_line('------------------------------------------');
dbms_output.put_line('Students Printed: ' || v_students_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa_count);
dbms_output.put_line('Magna Cum Laude: ' || v_magna_count);
dbms_output.put_line('Cum Laude: ' || v_cum_count);
dbms_output.put_line('Satisfactory: ' || v_satisfactory_count);
dbms_output.put_line('Probation: ' || v_probation_count);

END;
/


-- Section F

-- ===========================================
-- TASK F1: Combined Employee Profile Report
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

DECLARE
-- %ROWTYPE stores the complete row of employee 5.
v_employee employees%rowtype;
v_years_service NUMBER;
v_service_status VARCHAR2(30);
v_pay_grade NUMBER;
v_raise_status VARCHAR2(30);
v_proposed_salary NUMBER;

-- Variables for the department summary.
v_colleagues NUMBER := 0;
v_highest_salary NUMBER := 0;
v_colleagues_more NUMBER := 0;

BEGIN

-- =========================================
-- STEP 1: PROFILE
-- =========================================

-- Retrieve the complete employee record for employee 5.
SELECT * INTO v_employee
FROM employees WHERE employee_id = 5;

-- MONTHS_BETWEEN gives the number of months between today's date and the employee's hire date.
v_years_service := months_between( sysdate, v_employee.hire_date ) / 12;

-- Classify the employee according to years of service.
IF v_years_service < 2 THEN v_service_status := 'Probationary';
ELSIF v_years_service <= 5 THEN v_service_status := 'Confirmed';
ELSE
v_service_status := 'Senior Staff';

END IF;


-- =========================================
-- STEP 2: SALARY ANALYSIS
-- =========================================

-- CASE assigns a pay grade according to the salary range.
v_pay_grade :=
CASE
WHEN v_employee.salary >= 100000 THEN 1
WHEN v_employee.salary >= 90000 THEN 2
WHEN v_employee.salary >= 80000 THEN 3
WHEN v_employee.salary >= 70000 THEN 4
ELSE 5
END;

-- A raise is recommended only when BOTH conditions are satisfied.
IF v_years_service > 3 AND v_employee.salary < 85000 THEN
v_raise_status := 'Raise recommended';

-- Increase the current salary by 10%.
v_proposed_salary := v_employee.salary * 1.10;
ELSE
v_raise_status := 'No raise due';

-- If no raise is recommended, keep the current salary.
v_proposed_salary := v_employee.salary;

END IF;


-- =========================================
-- STEP 3: DEPARTMENT SUMMARY
-- =========================================

-- Initially assume Tom's salary is the highest.
v_highest_salary := v_employee.salary;

-- The FOR loop automatically processes every employee belonging to Tom's department.
FOR emp IN ( SELECT employee_id, first_name, last_name, salary
FROM employees
WHERE department = v_employee.department) LOOP

-- Tom should not be counted as his own colleague.
IF emp.employee_id <> v_employee.employee_id THEN v_colleagues := v_colleagues + 1;

-- Check whether this colleague earns more than Tom.
IF emp.salary > v_employee.salary THEN v_colleagues_more := v_colleagues_more + 1;
END IF;

END IF;

-- Compare each department salary with the highest salary found so far.
IF emp.salary > v_highest_salary THEN v_highest_salary := emp.salary;
END IF;

END LOOP;


-- =========================================
-- STEP 4: REPORT
-- =========================================

dbms_output.put_line('========================================');
dbms_output.put_line('EMPLOYEE PROFILE REPORT');
dbms_output.put_line('AUCA Staff Records System');
dbms_output.put_line('========================================');
dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name || ' (ID: ' || v_employee.employee_id || ')');
dbms_output.put_line('Department: ' || v_employee.department);
dbms_output.put_line('Job Title: ' || v_employee.job_title);

-- TO_CHAR formats the hire date for display.
dbms_output.put_line('Hire Date: ' || to_char( v_employee.hire_date, 'DD-MON-RR' ) || ' | Years of Service: ' || to_char( v_years_service, '0.0'));
dbms_output.put_line('Service Status: ' || v_service_status);
dbms_output.put_line('----------------------------------------');

-- TO_CHAR with 999,999 adds thousands separators when displaying the salary.
dbms_output.put_line('Salary: RWF ' || to_char( v_employee.salary, '999,999' ) || ' | Pay Grade: ' || v_pay_grade);
dbms_output.put_line('Raise Status: ' || v_raise_status);
dbms_output.put_line('Proposed Salary: RWF ' || to_char( v_proposed_salary, '999,999'));
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char( v_highest_salary, '999,999'));
dbms_output.put_line('Colleagues Earning More: ' || v_colleagues_more);
dbms_output.put_line('========================================');

END;
/


-- Section G

-- ===========================================
-- TASK G1: Computer Science Salary Summary
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ===========================================

SELECT
-- COUNT gives the total number of employees in the Computer Science department.
COUNT(*) AS total_employees,

-- SUM adds all salaries to produce the total salary bill.
SUM(E.salary) AS total_salary_bill,

-- AVG calculates the average salary.
-- ROUND keeps two decimal places.
ROUND(AVG(E.salary), 2) AS average_salary,

-- CASE returns 1 for every high earner and 0 otherwise.
-- SUM then counts all employees earning above 75,000.
SUM(
CASE
WHEN E.salary > 75000 THEN 1
ELSE 0
END
) AS high_earners,

-- The same technique counts employees earning below 65,000.
SUM(
CASE
WHEN E.salary < 65000 THEN 1
ELSE 0
END
) AS low_earners,

-- The subquery finds the highest salary in Computer Science.
-- The CASE then returns the name of the employee whose salary equals that highest salary.
MAX(
CASE
WHEN E.salary = (
SELECT MAX(e2.salary)
FROM employees e2
WHERE e2.department = 'Computer Science'
)
THEN E.first_name || ' ' || E.last_name
END
) AS highest_paid_employee,

-- MAX(e.salary) returns the highest salary in the department.
MAX(E.salary) AS highest_salary
FROM employees E

-- Restrict the calculation to Computer Science employees.
WHERE E.department = 'Computer Science';
