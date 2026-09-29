SET SERVEROUTPUT ON FORMAT WRAPPED

-- ===========================================
-- TASK A1(a): Department summary
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- LEFT JOIN keeps departments with no employees; the correlated subquery counts courses per department
-- so the employees join does not multiply the course count
SELECT d.department_name,
d.location,
COUNT(e.employee_id) AS employee_count,
NVL(SUM(e.salary), 0) AS total_salary_bill,
NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,
(SELECT COUNT(*) FROM courses c WHERE c.department = d.department_name) AS course_count
FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;


-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- GROUP BY builds one salary total per department; HAVING keeps only the groups where that total is bigger than the budget
SELECT d.department_name,
d.budget,
SUM(e.salary) AS total_salary_bill,
SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- four variables declared and initialized; types are the ones the task states (same as the courses columns)
-- a BOOLEAN cannot be printed directly, so a CASE turns it into the text TRUE or FALSE
DECLARE
v_course_name VARCHAR2(100) := 'Database Management Systems';
v_credits NUMBER(1) := 4;
v_semester_start DATE := DATE '2024-09-01';
v_heavy BOOLEAN;
BEGIN
v_heavy := (v_credits >= 3);
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY'));
DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/


-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- each variable copies its data type from the matching column, so I do not have to guess the type
-- course_id 110 is the ID given in the task, so it is used as given
-- the IF prints the warning only when the course has 25 or fewer seats
DECLARE
v_course_name courses.course_name%TYPE;
v_instructor courses.instructor%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;
BEGIN
SELECT course_name, instructor, credits, max_students
INTO v_course_name, v_instructor, v_credits, v_max_students
FROM courses
WHERE course_id = 110;

DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

IF v_max_students <= 25 THEN
DBMS_OUTPUT.PUT_LINE('Limited seats available!');
END IF;
END;
/


-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- v_emp is a record that holds a whole row of the employees table, so each column is read as v_emp.column_name
-- employee_id 22 is the ID given in the task, so it is used as given
-- complete years of service = months between today and the hire date, divided by 12, with TRUNC to cut off the part-year
DECLARE
v_emp employees%ROWTYPE;
v_years_worked NUMBER;
BEGIN
SELECT *
INTO v_emp
FROM employees
WHERE employee_id = 22;

v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/


-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- v_emp holds the whole row for employee_id 1 (the ID given in the task)
-- the IF/ELSIF/ELSE picks exactly one message; conditions are checked from top to bottom and the first true one wins
-- NVL turns a NULL commission into 0 so the earnings calculation never returns NULL
DECLARE
v_emp employees%ROWTYPE;
v_total_earnings NUMBER;
BEGIN
SELECT *
INTO v_emp
FROM employees
WHERE employee_id = 1;

DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
DBMS_OUTPUT.PUT_LINE('Commission: ' || NVL(TO_CHAR(v_emp.commission_pct), 'None'));

IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
ELSE
DBMS_OUTPUT.PUT_LINE('Standard employee profile');
END IF;

v_total_earnings := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: ' || v_total_earnings);
END;
/


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- course_id 103 is the ID given in the task, so it is used as given
-- the enrollment count is not stored anywhere, so COUNT(*) on ENROLLMENTS derives it instead of typing a number
-- the IF/ELSIF follows the four bands from the task; max_students * 0.5 and * 0.8 are the band limits
DECLARE
v_course_name courses.course_name%TYPE;
v_max_students courses.max_students%TYPE;
v_enrolled NUMBER;
v_status VARCHAR2(50);
BEGIN
SELECT course_name, max_students
INTO v_course_name, v_max_students
FROM courses
WHERE course_id = 103;

SELECT COUNT(*)
INTO v_enrolled
FROM enrollments
WHERE course_id = 103;

IF v_enrolled < v_max_students * 0.5 THEN
v_status := 'Open, plenty of seats available';
ELSIF v_enrolled >= v_max_students * 0.5 AND v_enrolled <= v_max_students * 0.8 THEN
v_status := 'Filling up, limited seats';
ELSIF v_enrolled > v_max_students * 0.8 AND v_enrolled < v_max_students THEN
v_status := 'Almost full, enroll soon';
ELSIF v_enrolled >= v_max_students THEN
v_status := 'FULL, enrollment closed';
END IF;

DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/


-- ===========================================
-- TASK C3: Student Age Check
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- student_id 1020 is the ID given in the task, so it is used as given
-- age in whole years = months between today and the birth date, divided by 12, with TRUNC to cut off the part-year
-- the first IF/ELSIF/ELSE gives the age category; the second, separate IF gives the cohort note from the enrollment year
DECLARE
v_first_name students.first_name%TYPE;
v_last_name students.last_name%TYPE;
v_dob students.date_of_birth%TYPE;
v_enroll_date students.enrollment_date%TYPE;
v_age NUMBER;
BEGIN
SELECT first_name, last_name, date_of_birth, enrollment_date
INTO v_first_name, v_last_name, v_dob, v_enroll_date
FROM students
WHERE student_id = 1020;

v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

IF v_age < 18 THEN
DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
ELSIF v_age BETWEEN 18 AND 25 THEN
DBMS_OUTPUT.PUT_LINE('Traditional student age');
ELSE
DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
END IF;

IF EXTRACT(YEAR FROM v_enroll_date) = 2023 THEN
DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
ELSE
DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enroll_date));
END IF;
END;
/


-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- enrollment_id 5 is the ID given in the task, so it is used as given
-- searched CASE statement: each WHEN has its own condition and the first true one wins
-- the NULL check goes first, because a NULL score would never be true for the number comparisons and would fall into the wrong branch
DECLARE
v_score enrollments.score%TYPE;
v_stored_grade enrollments.grade%TYPE;
v_computed_grade VARCHAR2(20);
BEGIN
SELECT score, grade
INTO v_score, v_stored_grade
FROM enrollments
WHERE enrollment_id = 5;

CASE
WHEN v_score IS NULL THEN v_computed_grade := 'Not yet graded';
WHEN v_score >= 90 THEN v_computed_grade := 'A';
WHEN v_score >= 80 THEN v_computed_grade := 'B';
WHEN v_score >= 70 THEN v_computed_grade := 'C';
WHEN v_score >= 60 THEN v_computed_grade := 'D';
ELSE v_computed_grade := 'F';
END CASE;

DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);
DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || v_stored_grade);
DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);

IF v_stored_grade = v_computed_grade THEN
DBMS_OUTPUT.PUT_LINE('Grade match: YES');
ELSE
DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored_grade || ', computed ' || v_computed_grade || ')');
END IF;
END;
/


-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- v_dept holds the whole Computer Science row, fetched by its name as the task says
-- simple CASE: one expression (department_name) compared against fixed values, so no conditions are needed in the WHENs
-- the budget status is a CASE expression written inside PUT_LINE, so it returns a value instead of running statements
DECLARE
v_dept departments%ROWTYPE;
v_building_code VARCHAR2(50);
BEGIN
SELECT *
INTO v_dept
FROM departments
WHERE department_name = 'Computer Science';

v_building_code := CASE v_dept.department_name
WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
ELSE 'BLD-GN | General Wing'
END;

DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
DBMS_OUTPUT.PUT_LINE('Location: ' || v_dept.location);
DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
DBMS_OUTPUT.PUT_LINE('Budget: ' || v_dept.budget);
DBMS_OUTPUT.PUT_LINE('Budget Status: ' ||
CASE
WHEN v_dept.budget > 600000 THEN 'Well Funded'
WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END);
END;
/


-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- employee_id 14 is the ID given in the task, so it is used as given
-- searched CASE on job_title: the exact professor titles are checked first, then LIKE finds the words inside other titles
-- both the rank number and the rank title are set inside each WHEN, so one CASE fills both variables
-- rank 1 is the best, so "rank 2 or better" means rank <= 2
DECLARE
v_emp employees%ROWTYPE;
v_rank_no NUMBER;
v_rank_title VARCHAR2(50);
BEGIN
SELECT *
INTO v_emp
FROM employees
WHERE employee_id = 14;

CASE
WHEN v_emp.job_title = 'Full Professor' THEN
v_rank_no := 1;
v_rank_title := 'Senior Academic';
WHEN v_emp.job_title = 'Associate Professor' THEN
v_rank_no := 2;
v_rank_title := 'Mid Academic';
WHEN v_emp.job_title = 'Assistant Professor' THEN
v_rank_no := 3;
v_rank_title := 'Junior Academic';
WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN
v_rank_no := 4;
v_rank_title := 'Technical Staff';
WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
v_rank_no := 5;
v_rank_title := 'Administrative Staff';
ELSE
v_rank_no := 6;
v_rank_title := 'General Staff';
END CASE;

DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank_no);
DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);

IF v_rank_no <= 2 AND v_emp.salary < 100000 THEN
DBMS_OUTPUT.PUT_LINE('Promotion eligible');
ELSE
DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
END IF;
END;
/


-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- 150000 per credit and the 15 credit target are given in the task, so they are declared once as constants
-- the loop starts at course_id 101 (given in the task) and adds one course per pass, moving to the next id at the end of each pass
-- EXIT WHEN is checked after printing, so the course that reaches 15 credits or more is still added and shown
-- FM in TO_CHAR removes the extra leading spaces so the numbers print like RWF 450,000
DECLARE
c_fee_per_credit CONSTANT NUMBER := 150000;
c_credit_target CONSTANT NUMBER := 15;
v_course_id courses.course_id%TYPE := 101;
v_course_name courses.course_name%TYPE;
v_credits courses.credits%TYPE;
v_total_credits NUMBER := 0;
v_total_tuition NUMBER := 0;
BEGIN
LOOP
SELECT course_name, credits
INTO v_course_name, v_credits
FROM courses
WHERE course_id = v_course_id;

v_total_credits := v_total_credits + v_credits;
v_total_tuition := v_total_credits * c_fee_per_credit;

DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ') | Total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));

EXIT WHEN v_total_credits >= c_credit_target;
v_course_id := v_course_id + 1;
END LOOP;

DBMS_OUTPUT.PUT_LINE('Final Total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(ROUND(v_total_tuition / v_total_credits), 'FM999,999,999'));
END;
/


-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- explicit cursor: the department name is kept in one variable, so the report is not tied to typed numbers
-- first FETCH happens before the loop; the WHILE runs as long as the last FETCH found a row, and a new FETCH closes each pass
-- thresholds 75000 and 65000 are the ones given in the task; the highest paid is tracked by comparing every salary with the best one seen so far
-- totals are derived by the loop itself, so they must agree with the Computer Science row of A1(a)
DECLARE
v_dept departments.department_name%TYPE := 'Computer Science';
CURSOR c_emp IS
SELECT first_name, last_name, salary
FROM employees
WHERE department = v_dept;
v_first employees.first_name%TYPE;
v_last employees.last_name%TYPE;
v_salary employees.salary%TYPE;
v_count NUMBER := 0;
v_total NUMBER := 0;
v_high NUMBER := 0;
v_low NUMBER := 0;
v_max_salary employees.salary%TYPE := 0;
v_max_name VARCHAR2(100);
BEGIN
OPEN c_emp;
FETCH c_emp INTO v_first, v_last, v_salary;

WHILE c_emp%FOUND LOOP
v_count := v_count + 1;
v_total := v_total + v_salary;

IF v_salary > 75000 THEN
v_high := v_high + 1;
END IF;
IF v_salary < 65000 THEN
v_low := v_low + 1;
END IF;

IF v_salary > v_max_salary THEN
v_max_salary := v_salary;
v_max_name := v_first || ' ' || v_last;
END IF;

FETCH c_emp INTO v_first, v_last, v_salary;
END LOOP;
CLOSE c_emp;

DBMS_OUTPUT.PUT_LINE('===== ' || v_dept || ' Salary Report =====');
DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.99'));
DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || TO_CHAR(v_max_salary, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/


-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- numeric FOR loop over the student IDs 1001 to 1010 given in the task; the loop counter i is the student_id
-- the enrollment count is derived with COUNT(*) on ENROLLMENTS, not typed in
-- first searched CASE gives the performance label from the GPA, second searched CASE gives the course load from the enrollment count
-- one counter per label is increased inside the loop, so the summary at the end is also derived and not hardcoded
DECLARE
v_first students.first_name%TYPE;
v_last students.last_name%TYPE;
v_gpa students.gpa%TYPE;
v_enrolled NUMBER;
v_label VARCHAR2(30);
v_load VARCHAR2(20);
v_printed NUMBER := 0;
v_summa NUMBER := 0;
v_magna NUMBER := 0;
v_cum NUMBER := 0;
v_satisfactory NUMBER := 0;
v_probation NUMBER := 0;
BEGIN
FOR i IN 1001..1010 LOOP
SELECT first_name, last_name, gpa
INTO v_first, v_last, v_gpa
FROM students
WHERE student_id = i;

SELECT COUNT(*)
INTO v_enrolled
FROM enrollments
WHERE student_id = i;

CASE
WHEN v_gpa >= 3.9 THEN
v_label := 'Summa Cum Laude';
v_summa := v_summa + 1;
WHEN v_gpa >= 3.7 THEN
v_label := 'Magna Cum Laude';
v_magna := v_magna + 1;
WHEN v_gpa >= 3.5 THEN
v_label := 'Cum Laude';
v_cum := v_cum + 1;
WHEN v_gpa >= 3.0 THEN
v_label := 'Satisfactory';
v_satisfactory := v_satisfactory + 1;
ELSE
v_label := 'Probation';
v_probation := v_probation + 1;
END CASE;

CASE
WHEN v_enrolled <= 1 THEN v_load := 'Under-enrolled';
WHEN v_enrolled <= 3 THEN v_load := 'Normal Load';
ELSE v_load := 'Full Load';
END CASE;

DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first || ' ' || v_last || ' | GPA:' || v_gpa || ' | ' || v_label || ' | ' || v_load);
v_printed := v_printed + 1;
END LOOP;

DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/


-- ===========================================
-- TASK F1: Employee Profile Report
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- employee_id 5 is the ID given in the task, so it is kept in one constant and used as given
-- STEP 1: the whole row is fetched with %ROWTYPE; years of service = MONTHS_BETWEEN(SYSDATE, hire_date) / 12
-- STEP 2: pay grade ranges I designed: under 50000 = grade 1, 50000-64999 = grade 2, 65000-79999 = grade 3, 80000-94999 = grade 4, 95000 and above = grade 5
-- STEP 3: a FOR loop goes through every employee in Tom's department; the department name comes from his row, not typed in
-- FM in TO_CHAR removes the extra leading space, so the salary still has thousands separators like 80,000
DECLARE
c_emp_id CONSTANT employees.employee_id%TYPE := 5;
v_emp employees%ROWTYPE;
v_years NUMBER;
v_service_status VARCHAR2(20);
v_pay_grade NUMBER(1);
v_raise_status VARCHAR2(30);
v_proposed employees.salary%TYPE;
v_colleagues NUMBER := 0;
v_dept_max employees.salary%TYPE := 0;
v_earn_more NUMBER := 0;
BEGIN
-- Step 1: profile
SELECT *
INTO v_emp
FROM employees
WHERE employee_id = c_emp_id;

v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

IF v_years < 2 THEN
v_service_status := 'Probationary';
ELSIF v_years <= 5 THEN
v_service_status := 'Confirmed';
ELSE
v_service_status := 'Senior Staff';
END IF;

-- Step 2: salary analysis
CASE
WHEN v_emp.salary < 50000 THEN v_pay_grade := 1;
WHEN v_emp.salary < 65000 THEN v_pay_grade := 2;
WHEN v_emp.salary < 80000 THEN v_pay_grade := 3;
WHEN v_emp.salary < 95000 THEN v_pay_grade := 4;
ELSE v_pay_grade := 5;
END CASE;

v_proposed := v_emp.salary;
IF v_years > 3 AND v_emp.salary < 85000 THEN
v_raise_status := 'Raise recommended';
v_proposed := ROUND(v_emp.salary * 1.10);
ELSE
v_raise_status := 'No raise due';
END IF;

-- Step 3: department summary
FOR r IN (SELECT employee_id, salary FROM employees WHERE department = v_emp.department) LOOP
IF r.employee_id <> v_emp.employee_id THEN
v_colleagues := v_colleagues + 1;
END IF;
IF r.salary > v_dept_max THEN
v_dept_max := r.salary;
END IF;
IF r.salary > v_emp.salary THEN
v_earn_more := v_earn_more + 1;
END IF;
END LOOP;

-- Step 4: report
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(ROUND(v_years, 1), 'FM990.0'));
DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') || ' | Pay Grade: ' || v_pay_grade);
DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, 'FM999,999'));
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max, 'FM999,999'));
DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
DBMS_OUTPUT.PUT_LINE('========================================');
END;
/


-- ===========================================
-- TASK G1: Plain SQL version of the E2 report
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- ===========================================
-- one SELECT over the Computer Science employees gives the same figures as the E2 loop
-- COUNT(CASE ...) counts only the rows where the condition is true, which replaces the IF counters from E2
-- KEEP (DENSE_RANK LAST ORDER BY salary) picks the name from the row with the highest salary, so no name or number is typed in
SELECT COUNT(*) AS total_employees,
SUM(salary) AS total_salary_bill,
ROUND(AVG(salary), 2) AS average_salary,
COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK LAST ORDER BY salary) AS highest_paid,
MAX(salary) AS highest_salary
FROM employees
WHERE department = 'Computer Science';
