--Section A:SQL RECAP--

-- Task A1(a): List some details and use left join and some subqueries
-- Student:Ineza Ange Promise ID:29803
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS total_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,
    (
        SELECT COUNT(*)
        FROM COURSES c
        WHERE c.department = d.department_name
    ) AS total_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- Task A1(b):List details using group by and having
-- Student: Ineza Ange Promise ID:29803
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


--Section B:Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT --

--Task B1:Declare and initialize variables 
-- Student:Ineza Ange Promise ID:29803
SET SERVEROUTPUT ON;
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_is_heavy BOOLEAN;
    v_heavy_str VARCHAR2(10);
BEGIN
    v_is_heavy := (v_credits >= 3);
    IF v_is_heavy THEN
    v_heavy_str := 'TRUE';
    ELSE
    v_heavy_str := 'FALSE';
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_str);
END;
/

--Task B2:Fetch details using %TYPE
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_instructor  COURSES.instructor%TYPE;
    v_credits     COURSES.credits%TYPE;
    v_max_stud    COURSES.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_stud
    FROM COURSES
    WHERE course_id = 110;
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_stud);
    IF v_max_stud <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/
--Task B3; List details using %ROWTYPE
--Student;Ineza Ange Promise ID:29803
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_hire_year NUMBER;
    v_years_worked NUMBER;
BEGIN
    SELECT * INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 22;
    v_hire_year := EXTRACT(YEAR FROM v_emp.hire_date);
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/


--Section C: Conditional Statements --
-- TASK C1: Employee Commission Checker
-- Student: Ineza ange Promise ID:29803
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_potential_earnings NUMBER;
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 1;
    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;
    v_potential_earnings := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_potential_earnings, '999,999.00'));
END;
/

-- TASK C2: Course Availability Check
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_course COURSES%ROWTYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(100);
BEGIN
    SELECT * INTO v_course FROM COURSES WHERE course_id = 103;
    SELECT COUNT(*) INTO v_enrolled 
    FROM ENROLLMENTS 
    WHERE course_id = v_course.course_id;
    IF v_enrolled < (v_course.max_students * 0.5) THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled BETWEEN (v_course.max_students * 0.5) AND (v_course.max_students * 0.8) THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > (v_course.max_students * 0.8) AND v_enrolled < v_course.max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_course.max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/

-- TASK C3: Student Age Check
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_student STUDENTS%ROWTYPE;
    v_age NUMBER;
    v_enroll_year NUMBER;
BEGIN
    SELECT * INTO v_student FROM STUDENTS WHERE student_id = 1020;
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);
    v_enroll_year := EXTRACT(YEAR FROM v_student.enrollment_date);
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;
    IF v_enroll_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enroll_year);
    END IF;
END;
/


--Section D: Case statements and Expressions

-- TASK D1: Score to Grade Conversion
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_score ENROLLMENTS.score%TYPE;
    v_stored_grade ENROLLMENTS.grade%TYPE;
    v_computed_grade VARCHAR2(2);
BEGIN
    SELECT score, grade INTO v_score, v_stored_grade
    FROM ENROLLMENTS
    WHERE enrollment_id = 5;
    v_computed_grade := CASE 
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        WHEN v_score < 60  THEN 'F'
        ELSE 'Not yet graded'
    END;
    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'N/A') || ', computed ' || v_computed_grade || ')');
    END IF;
END;
/

-- TASK D2: Department Building Codes
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_dept DEPARTMENTS%ROWTYPE;
    v_bld_code VARCHAR2(50);
    v_budget_status VARCHAR2(50);
BEGIN
    SELECT * INTO v_dept FROM DEPARTMENTS WHERE department_name = 'Computer Science';
    CASE v_dept.department_name
        WHEN 'Computer Science' THEN v_bld_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN v_bld_code := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN v_bld_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN v_bld_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN v_bld_code := 'BLD-PS | Humanities Wing';
        ELSE v_bld_code := 'BLD-GN | General Wing';
    END CASE;
    v_budget_status := CASE 
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_bld_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, '999,999') || ' (' || v_budget_status || ')');
END;
/

-- TASK D3: Job Title Rank
-- Student:Ineza Ange Promise ID: 29803
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_rank_num NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 14;
    CASE 
        WHEN v_emp.job_title = 'Full Professor' THEN 
            v_rank_num := 1; v_rank_title := 'Senior Academic';
        WHEN v_emp.job_title = 'Associate Professor' THEN 
            v_rank_num := 2; v_rank_title := 'Mid Academic';
        WHEN v_emp.job_title = 'Assistant Professor' THEN 
            v_rank_num := 3; v_rank_title := 'Junior Academic';
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 
            v_rank_num := 4; v_rank_title := 'Technical Staff';
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 
            v_rank_num := 5; v_rank_title := 'Administrative Staff';
        ELSE 
            v_rank_num := 6; v_rank_title := 'General Staff';
    END CASE;
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank_num || ' (' || v_rank_title || ')');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/


--Section E: Loops

-- Task E1:Tuition Fee Calculator
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_course_id COURSES.course_id%TYPE := 101;
    v_cname COURSES.course_name%TYPE;
    v_credits COURSES.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    c_cost_per_credit CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits INTO v_cname, v_credits
        FROM COURSES
        WHERE course_id = v_course_id;
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_credits * c_cost_per_credit;

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_cname || ' (' || v_credits || ') | Total: ' || 
                             v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));

        EXIT WHEN v_total_credits >= 15;
        v_course_id := v_course_id + 1;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(c_cost_per_credit, '999,999'));
END;
/

-- Task E2:Department Salary Report
-- Student:Ineza Ange Promise ID:29803
DECLARE
    CURSOR c_cs_emp IS
        SELECT first_name, last_name, salary
        FROM EMPLOYEES
        WHERE department = 'Computer Science';
    v_fname EMPLOYEES.first_name%TYPE;
    v_lname EMPLOYEES.last_name%TYPE;
    v_salary EMPLOYEES.salary%TYPE;
    v_total_emp NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_paid_name VARCHAR2(100);
    v_highest_salary NUMBER := 0;
BEGIN
    OPEN c_cs_emp;
    FETCH c_cs_emp INTO v_fname, v_lname, v_salary;
    WHILE c_cs_emp%FOUND LOOP
        v_total_emp := v_total_emp + 1;
        v_total_salary := v_total_salary + v_salary;
        IF v_salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;
        IF v_salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;
        IF v_salary > v_highest_salary THEN
            v_highest_salary := v_salary;
            v_highest_paid_name := v_fname || ' ' || v_lname;
        END IF;
        FETCH c_cs_emp INTO v_fname, v_lname, v_salary;
    END LOOP;
    CLOSE c_cs_emp;
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_emp);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total_salary / NULLIF(v_total_emp, 0), 2), '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_paid_name || ' RWF ' || TO_CHAR(v_highest_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- Task E3:Academic Performance Table
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_name VARCHAR2(100);
    v_gpa STUDENTS.gpa%TYPE;
    v_enroll_cnt NUMBER;
    v_perf_label VARCHAR2(30);
    v_load_label VARCHAR2(30);
    v_printed_cnt NUMBER := 0;
    v_summa_cnt NUMBER := 0;
    v_magna_cnt NUMBER := 0;
    v_cum_cnt NUMBER := 0;
    v_sat_cnt NUMBER := 0;
    v_prob_cnt NUMBER := 0;
BEGIN
    FOR i IN 1001..1010 LOOP
        SELECT first_name || ' ' || last_name, gpa
        INTO v_name, v_gpa
        FROM STUDENTS
        WHERE student_id = i;
        SELECT COUNT(*) INTO v_enroll_cnt
        FROM ENROLLMENTS
        WHERE student_id = i;
        v_perf_label := CASE 
            WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
            WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
            WHEN v_gpa >= 3.5 THEN 'Cum Laude'
            WHEN v_gpa >= 3.0 THEN 'Satisfactory'
            ELSE 'Probation'
        END;
        v_load_label := CASE 
            WHEN v_enroll_cnt <= 1 THEN 'Under-enrolled'
            WHEN v_enroll_cnt BETWEEN 2 AND 3 THEN 'Normal Load'
            ELSE 'Full Load'
        END;
        CASE v_perf_label
            WHEN 'Summa Cum Laude' THEN v_summa_cnt := v_summa_cnt + 1;
            WHEN 'Magna Cum Laude' THEN v_magna_cnt := v_magna_cnt + 1;
            WHEN 'Cum Laude'       THEN v_cum_cnt   := v_cum_cnt + 1;
            WHEN 'Satisfactory'    THEN v_sat_cnt   := v_sat_cnt + 1;
            WHEN 'Probation'       THEN v_prob_cnt  := v_prob_cnt + 1;
        END CASE;
        v_printed_cnt := v_printed_cnt + 1;
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || TO_CHAR(v_gpa, '0.0') || 
    ' | ' || v_perf_label || ' | ' || v_load_label);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Processed: ' || v_printed_cnt);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa_cnt || ' | Magna Cum Laude: ' || v_magna_cnt || 
    ' | Cum Laude: ' || v_cum_cnt || ' | Satisfactory: ' || v_sat_cnt || 
    ' | Probation: ' || v_prob_cnt);
END;
/


--Section F: Combined Challenge

-- TASK F1: Combined Employee Profile Report
-- Student: Ineza Ange Promise ID:29803
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_years_service NUMBER(4,1);
    v_service_status VARCHAR2(30);
    v_pay_grade NUMBER(1);
    v_raise_status VARCHAR2(30);
    v_proposed_salary NUMBER := 0;
    v_dept_colleagues NUMBER := 0;
    v_dept_max_salary NUMBER := 0;
    v_colleagues_earning_more NUMBER := 0;
BEGIN
 -- Step 1: Profile
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 5;
    v_years_service := ROUND(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12, 1);
    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service BETWEEN 2 AND 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;
    -- Step 2: Salary Analysis
    v_pay_grade := CASE 
        WHEN v_emp.salary >= 100000 THEN 1
        WHEN v_emp.salary >= 85000  THEN 2
        WHEN v_emp.salary >= 70000  THEN 3
        WHEN v_emp.salary >= 55000  THEN 4
        ELSE 5
    END;
    IF v_years_service > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_emp.salary;
    END IF;
    -- Step 3: Department Summary
    FOR rec IN (SELECT salary, employee_id FROM EMPLOYEES WHERE department = v_emp.department) LOOP
        IF rec.employee_id != v_emp.employee_id THEN
            v_dept_colleagues := v_dept_colleagues + 1;
            IF rec.salary > v_emp.salary THEN
                v_colleagues_earning_more := v_colleagues_earning_more + 1;
            END IF;
        END IF;
        IF rec.salary > v_dept_max_salary THEN
            v_dept_max_salary := rec.salary;
        END IF;
    END LOOP;
    -- Step 4: Report Formatting
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || '  Years of Service: ' || v_years_service);
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') || ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_dept_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_colleagues_earning_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/


--Section G:SQL 

-- TASK G1:Salary Summary
-- Student:Ineza Ange Promise ID:29803
SELECT 
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,
    COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
    COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
    MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
    MAX(salary) AS highest_salary
FROM EMPLOYEES
WHERE department = 'Computer Science';


