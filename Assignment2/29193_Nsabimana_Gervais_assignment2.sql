--SECTION A: SQL RECAP
-- ===========================================
-- TASK A1(a): Department Summary Report
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--A1(a).Department Summary Report
SELECT d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS number_of_courses
FROM departments d
    LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name,
    d.location
ORDER BY total_salary_bill DESC;
-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--A1(b). Departments Over Budget
SELECT d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
    JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name,
    d.budget
HAVING SUM(e.salary) > d.budget;
--SECTION B: VARIABLES, %TYPE, %ROWTYPE AND DBMS_OUTPUT
-- ===========================================
-- TASK B1: Course Variables
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--B1. Course Variables
SET SERVEROUTPUT ON;
SET SERVEROUTPUT ON;
DECLARE v_course_name VARCHAR2(100) := 'Database Management Systems';
v_credits NUMBER(1) := 4;
v_semester_start DATE := DATE '2024-09-01';
v_heavy_course BOOLEAN;
v_heavy_text VARCHAR2(5);
BEGIN IF v_credits >= 3 THEN v_heavy_course := TRUE;
v_heavy_text := 'TRUE';
ELSE v_heavy_course := FALSE;
v_heavy_text := 'FALSE';
END IF;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE(
    'Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY')
);
DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/
-- ===========================================
-- TASK B2: SELECT INTO and %TYPE
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--B2. SELECT INTO and %TYPE
SET SERVEROUTPUT ON;
DECLARE v_course_name courses.course_name %TYPE;
v_instructor courses.instructor %TYPE;
v_credits courses.credits %TYPE;
v_max_students courses.max_students %TYPE;
BEGIN
SELECT course_name,
    instructor,
    credits,
    max_students INTO v_course_name,
    v_instructor,
    v_credits,
    v_max_students
FROM courses
WHERE course_id = 110;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);
IF v_max_students <= 25 THEN DBMS_OUTPUT.PUT_LINE('Limited seats available!');
END IF;
END;
/
-- ===========================================
-- TASK B3: %ROWTYPE and Employee Information
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--B3. %ROWTYPE and Employee Information
SET SERVEROUTPUT ON;
DECLARE v_employee employees %ROWTYPE;
v_complete_years NUMBER;
BEGIN
SELECT * INTO v_employee
FROM employees
WHERE employee_id = 22;
v_complete_years := TRUNC(
    MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12
);
DBMS_OUTPUT.PUT_LINE(
    'Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name
);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);
DBMS_OUTPUT.PUT_LINE(
    'Hire Year: ' || EXTRACT(
        YEAR
        FROM v_employee.hire_date
    )
);
DBMS_OUTPUT.PUT_LINE(
    'Complete Years Worked: ' || v_complete_years
);
END;
/
--SECTION C: IF / ELSIF / ELSE CONDITIONS
-- ===========================================
-- TASK C1: Employee Commission and Total Potential Earnings
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--C1. Employee Commission and Total Potential Earnings
SET SERVEROUTPUT ON;
DECLARE v_salary employees.salary %TYPE;
v_commission_pct employees.commission_pct %TYPE;
v_total_earnings NUMBER;
BEGIN
SELECT salary,
    commission_pct INTO v_salary,
    v_commission_pct
FROM employees
WHERE employee_id = 1;
IF v_commission_pct IS NOT NULL
AND v_salary > 80000 THEN DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
ELSIF v_commission_pct IS NOT NULL
AND v_salary <= 80000 THEN DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF v_commission_pct IS NULL
AND v_salary > 90000 THEN DBMS_OUTPUT.PUT_LINE(
    'Senior employee, consider adding a commission incentive'
);
ELSE DBMS_OUTPUT.PUT_LINE('Standard employee profile');
END IF;
v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
DBMS_OUTPUT.PUT_LINE(
    'Total potential earnings: ' || v_total_earnings
);
END;
/
-- ===========================================
-- TASK C2: Course Availability
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--C2. Course Availability
SET SERVEROUTPUT ON;
DECLARE v_course_name courses.course_name %TYPE;
v_max_students courses.max_students %TYPE;
v_enrolled NUMBER;
v_status VARCHAR2(100);
BEGIN
SELECT course_name,
    max_students INTO v_course_name,
    v_max_students
FROM courses
WHERE course_id = 103;
SELECT COUNT(*) INTO v_enrolled
FROM enrollments
WHERE course_id = 103;
IF v_enrolled < v_max_students * 0.5 THEN v_status := 'Open, plenty of seats available';
ELSIF v_enrolled <= v_max_students * 0.8 THEN v_status := 'Filling up, limited seats';
ELSIF v_enrolled < v_max_students THEN v_status := 'Almost full, enroll soon';
ELSE v_status := 'FULL, enrollment closed';
END IF;
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/
-- ===========================================
-- TASK C3: Student Age and Enrollment Cohort
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--C3. Student Age and Enrollment Cohort
SET SERVEROUTPUT ON;
DECLARE v_first_name students.first_name %TYPE;
v_last_name students.last_name %TYPE;
v_date_of_birth students.date_of_birth %TYPE;
v_enrollment_date students.enrollment_date %TYPE;
v_age NUMBER;
v_year NUMBER;
BEGIN
SELECT first_name,
    last_name,
    date_of_birth,
    enrollment_date INTO v_first_name,
    v_last_name,
    v_date_of_birth,
    v_enrollment_date
FROM students
WHERE student_id = 1020;
v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);
DBMS_OUTPUT.PUT_LINE(
    'Student: ' || v_first_name || ' ' || v_last_name
);
DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
IF v_age < 18 THEN DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
ELSIF v_age <= 25 THEN DBMS_OUTPUT.PUT_LINE('Traditional student age');
ELSE DBMS_OUTPUT.PUT_LINE(
    'Mature student, eligible for the evening program'
);
END IF;
v_year := EXTRACT(
    YEAR
    FROM v_enrollment_date
);
IF v_year = 2023 THEN DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
ELSE DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
END IF;
END;
/
--SECTION D: CONDITIONAL STATEMENTS
-- ===========================================
-- TASK D1: Stored Grade and Computed Grade
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--D1. Stored Grade and Computed Grade
SET SERVEROUTPUT ON;
DECLARE v_score enrollments.score %TYPE;
v_stored_grade enrollments.grade %TYPE;
v_computed_grade VARCHAR2(20);
BEGIN
SELECT score,
    grade INTO v_score,
    v_stored_grade
FROM enrollments
WHERE enrollment_id = 5;
v_computed_grade := CASE
    WHEN v_score >= 90 THEN 'A'
    WHEN v_score >= 80 THEN 'B'
    WHEN v_score >= 70 THEN 'C'
    WHEN v_score >= 60 THEN 'D'
    WHEN v_score < 60 THEN 'F'
    ELSE 'Not yet graded'
END;
DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);
DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || v_stored_grade);
DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);
IF v_stored_grade = v_computed_grade THEN DBMS_OUTPUT.PUT_LINE('Grade match: YES');
ELSE DBMS_OUTPUT.PUT_LINE(
    'Grade match: NO (stored ' || v_stored_grade || ', computed ' || v_computed_grade || ')'
);
END IF;
END;
/
-- ===========================================
-- TASK D2: Department Building Code and Budget Status
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--D2. Department Building Code and Budget Status
SET SERVEROUTPUT ON;
DECLARE v_department_name departments.department_name %TYPE;
v_budget departments.budget %TYPE;
v_building_code VARCHAR2(50);
v_budget_status VARCHAR2(30);
BEGIN
SELECT department_name,
    budget INTO v_department_name,
    v_budget
FROM departments
WHERE department_name = 'Computer Science';
v_building_code := CASE
    v_department_name
    WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
    WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
    WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
    WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
    WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
    ELSE 'BLD-GN | General Wing'
END;
v_budget_status := CASE
    WHEN v_budget > 600000 THEN 'Well Funded'
    WHEN v_budget >= 400000 THEN 'Adequately Funded'
    ELSE 'Underfunded'
END;
DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
DBMS_OUTPUT.PUT_LINE('Budget: ' || v_budget);
DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/
-- ===========================================
-- TASK D3: Employee Rank and Promotion Eligibility
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--D3. Employee Rank and Promotion Eligibility
SET SERVEROUTPUT ON;
DECLARE v_employee employees %ROWTYPE;
v_rank_number NUMBER;
v_rank_title VARCHAR2(50);
BEGIN
SELECT * INTO v_employee
FROM employees
WHERE employee_id = 14;
v_rank_number := CASE
    WHEN v_employee.job_title = 'Full Professor' THEN 1
    WHEN v_employee.job_title = 'Associate Professor' THEN 2
    WHEN v_employee.job_title = 'Assistant Professor' THEN 3
    WHEN v_employee.job_title LIKE '%Developer%'
    OR v_employee.job_title LIKE '%Engineer%' THEN 4
    WHEN v_employee.job_title LIKE '%Admin%'
    OR v_employee.job_title LIKE '%Coordinator%' THEN 5
    ELSE 6
END;
v_rank_title := CASE
    v_rank_number
    WHEN 1 THEN 'Senior Academic'
    WHEN 2 THEN 'Mid Academic'
    WHEN 3 THEN 'Junior Academic'
    WHEN 4 THEN 'Technical Staff'
    WHEN 5 THEN 'Administrative Staff'
    ELSE 'General Staff'
END;
DBMS_OUTPUT.PUT_LINE(
    'Employee: ' || v_employee.first_name || ' ' || v_employee.last_name
);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title);
DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_number);
DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);
IF v_rank_number <= 2
AND v_employee.salary < 100000 THEN DBMS_OUTPUT.PUT_LINE('Promotion eligible');
ELSE DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
END IF;
END;
/
--SECTION E: LOOPS
-- ===========================================
-- TASK E1: Basic LOOP Tuition Fee Calculator
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--E1. Basic LOOP Tuition Fee Calculator
SET SERVEROUTPUT ON;
DECLARE v_course_id courses.course_id %TYPE := 101;
v_course_name courses.course_name %TYPE;
v_credits courses.credits %TYPE;
v_total_credits NUMBER := 0;
v_total_tuition NUMBER := 0;
c_tuition_per_credit CONSTANT NUMBER := 150000;
BEGIN LOOP
SELECT course_name,
    credits INTO v_course_name,
    v_credits
FROM courses
WHERE course_id = v_course_id;
v_total_credits := v_total_credits + v_credits;
v_total_tuition := v_total_tuition + (v_credits * c_tuition_per_credit);
DBMS_OUTPUT.PUT_LINE(
    'Added: ' || v_course_name || ' (' || v_credits || ')' || ' | Total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999')
);
EXIT
WHEN v_total_credits >= 15;
v_course_id := v_course_id + 1;
END LOOP;
DBMS_OUTPUT.PUT_LINE(
    'Final Total: ' || v_total_credits || ' credits'
);
DBMS_OUTPUT.PUT_LINE(
    'Final Tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999')
);
DBMS_OUTPUT.PUT_LINE(
    'Average Cost per Credit: RWF ' || TO_CHAR(
        v_total_tuition / v_total_credits,
        'FM999,999,999'
    )
);
END;
/
-- ===========================================
-- TASK E2: WHILE Loop Computer Science Salary Report
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--E2. WHILE Loop Computer Science Salary Report
SET SERVEROUTPUT ON;
DECLARE CURSOR c_employees IS
SELECT first_name,
    last_name,
    salary
FROM employees
WHERE department = 'Computer Science'
ORDER BY employee_id;
TYPE employee_table IS TABLE OF c_employees %ROWTYPE INDEX BY PLS_INTEGER;
v_employees employee_table;
v_index NUMBER := 1;
v_total_employees NUMBER := 0;
v_total_salary NUMBER := 0;
v_high_earners NUMBER := 0;
v_low_earners NUMBER := 0;
v_highest_salary NUMBER := 0;
v_highest_name VARCHAR2(100);
BEGIN OPEN c_employees;
FETCH c_employees BULK COLLECT INTO v_employees;
CLOSE c_employees;
WHILE v_index <= v_employees.COUNT LOOP v_total_employees := v_total_employees + 1;
v_total_salary := v_total_salary + v_employees(v_index).salary;
IF v_employees(v_index).salary > 75000 THEN v_high_earners := v_high_earners + 1;
END IF;
IF v_employees(v_index).salary < 65000 THEN v_low_earners := v_low_earners + 1;
END IF;
IF v_employees(v_index).salary > v_highest_salary THEN v_highest_salary := v_employees(v_index).salary;
v_highest_name := v_employees(v_index).first_name || ' ' || v_employees(v_index).last_name;
END IF;
v_index := v_index + 1;
END LOOP;
DBMS_OUTPUT.PUT_LINE(
    '===== Computer Science Salary Report ====='
);
DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
DBMS_OUTPUT.PUT_LINE(
    'Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, 'FM999,999,999')
);
DBMS_OUTPUT.PUT_LINE(
    'Average Salary: RWF ' || TO_CHAR(
        v_total_salary / v_total_employees,
        'FM999,999,999.00'
    )
);
DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
DBMS_OUTPUT.PUT_LINE(
    'Highest Paid: ' || v_highest_name || ' - RWF ' || TO_CHAR(v_highest_salary, 'FM999,999,999')
);
DBMS_OUTPUT.PUT_LINE(
    '=========================================='
);
END;
/
-- ===========================================
-- TASK E3: Numeric FOR Loop Student Performance Report
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--E3. Numeric FOR Loop Student Performance Report
SET SERVEROUTPUT ON;
DECLARE v_first_name students.first_name %TYPE;
v_last_name students.last_name %TYPE;
v_gpa students.gpa %TYPE;
v_enrollments NUMBER;
v_performance VARCHAR2(30);
v_course_load VARCHAR2(30);
v_students_printed NUMBER := 0;
v_summa NUMBER := 0;
v_magna NUMBER := 0;
v_cum_laude NUMBER := 0;
v_satisfactory NUMBER := 0;
v_probation NUMBER := 0;
BEGIN FOR i IN 1001..1010 LOOP
SELECT first_name,
    last_name,
    gpa INTO v_first_name,
    v_last_name,
    v_gpa
FROM students
WHERE student_id = i;
SELECT COUNT(*) INTO v_enrollments
FROM enrollments
WHERE student_id = i;
v_performance := CASE
    WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
    WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
    WHEN v_gpa >= 3.5 THEN 'Cum Laude'
    WHEN v_gpa >= 3.0 THEN 'Satisfactory'
    ELSE 'Probation'
END;
v_course_load := CASE
    WHEN v_enrollments <= 1 THEN 'Under-enrolled'
    WHEN v_enrollments <= 3 THEN 'Normal Load'
    ELSE 'Full Load'
END;
DBMS_OUTPUT.PUT_LINE(
    'ID:' || i || ' | ' || v_first_name || ' ' || v_last_name || ' | GPA:' || v_gpa || ' | ' || v_performance || ' | ' || v_course_load
);
v_students_printed := v_students_printed + 1;
CASE
    v_performance
    WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
WHEN 'Cum Laude' THEN v_cum_laude := v_cum_laude + 1;
WHEN 'Satisfactory' THEN v_satisfactory := v_satisfactory + 1;
WHEN 'Probation' THEN v_probation := v_probation + 1;
END CASE
;
END LOOP;
DBMS_OUTPUT.PUT_LINE(
    'Number of students printed: ' || v_students_printed
);
DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum_laude);
DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/
--SECTION F: COMBINED CHALLENGE
-- ===========================================
-- TASK F1: Employee Profile Report
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--F1. Employee Profile Report
SET SERVEROUTPUT ON;
DECLARE v_employee employees %ROWTYPE;
v_years_of_service NUMBER;
v_service_status VARCHAR2(30);
v_pay_grade NUMBER;
v_raise_status VARCHAR2(30);
v_proposed_salary NUMBER;
v_colleagues NUMBER := 0;
v_highest_salary NUMBER := 0;
v_earning_more NUMBER := 0;
BEGIN
SELECT * INTO v_employee
FROM employees
WHERE employee_id = 5;
v_years_of_service := MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;
IF v_years_of_service < 2 THEN v_service_status := 'Probationary';
ELSIF v_years_of_service <= 5 THEN v_service_status := 'Confirmed';
ELSE v_service_status := 'Senior Staff';
END IF;
v_pay_grade := CASE
    WHEN v_employee.salary < 60000 THEN 1
    WHEN v_employee.salary < 70000 THEN 2
    WHEN v_employee.salary < 80000 THEN 3
    WHEN v_employee.salary < 90000 THEN 4
    ELSE 5
END;
IF v_years_of_service > 3
AND v_employee.salary < 85000 THEN v_raise_status := 'Raise recommended';
v_proposed_salary := v_employee.salary * 1.10;
ELSE v_raise_status := 'No raise due';
v_proposed_salary := v_employee.salary;
END IF;
FOR emp IN (
    SELECT employee_id,
        salary
    FROM employees
    WHERE department = v_employee.department
) LOOP IF emp.employee_id <> v_employee.employee_id THEN v_colleagues := v_colleagues + 1;
IF emp.salary > v_employee.salary THEN v_earning_more := v_earning_more + 1;
END IF;
END IF;
IF emp.salary > v_highest_salary THEN v_highest_salary := emp.salary;
END IF;
END LOOP;
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE(
    'Employee: ' || v_employee.first_name || ' ' || v_employee.last_name || ' (ID: ' || v_employee.employee_id || ')'
);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title);
DBMS_OUTPUT.PUT_LINE(
    'Hire Date: ' || TO_CHAR(v_employee.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years_of_service, 'FM0.0')
);
DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE(
    'Salary: RWF ' || TO_CHAR(v_employee.salary, 'FM999,999,999') || ' | Pay Grade: ' || v_pay_grade
);
DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
DBMS_OUTPUT.PUT_LINE(
    'Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, 'FM999,999,999')
);
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
DBMS_OUTPUT.PUT_LINE(
    'Dept. Highest Salary: RWF ' || TO_CHAR(v_highest_salary, 'FM999,999,999')
);
DBMS_OUTPUT.PUT_LINE(
    'Colleagues Earning More: ' || v_earning_more
);
DBMS_OUTPUT.PUT_LINE('========================================');
END;
/
--SECTION G: SQL
-- ===========================================
-- TASK G1: Computer Science Salary Report
-- Student: Nsabimana Gervais | ID: 29193
-- ===========================================
--G1. Computer Science Salary Report
SELECT COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    AVG(salary) AS average_salary,
    SUM(
        CASE
            WHEN salary > 75000 THEN 1
            ELSE 0
        END
    ) AS high_earners,
    SUM(
        CASE
            WHEN salary < 65000 THEN 1
            ELSE 0
        END
    ) AS low_earners,
    MAX(salary) AS highest_salary,
    MAX(
        CASE
            WHEN salary = (
                SELECT MAX(salary)
                FROM employees
                WHERE department = 'Computer Science'
            ) THEN first_name || ' ' || last_name
        END
    ) AS highest_paid_employee
FROM employees
WHERE department = 'Computer Science';
