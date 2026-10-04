-- SECTION A : SQL Recap.

--------------------------------------------------------------------------------
-- TASK A1: SQL Recap
-- Student: Marvin Sharangabo   ID: 29729
--------------------------------------------------------------------------------

-- (a) Department summary showing employees count, salary bill, avg salary, and courses
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS Number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS Average_salary,
    (
        SELECT COUNT(*) 
        FROM courses c 
        WHERE c.department = d.department_name
    ) AS num_courses
FROM departments d
LEFT JOIN employees e 
       ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- (b) Departments whose total salary bill exceeds their budget
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM departments d
JOIN employees e 
  ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;




-- Section B

--------------------------------------------------------------------------------
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Marvin Sharangabo   ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_course_name  VARCHAR2(100) := 'Database Management Systems';
    v_credits      NUMBER(1)     := 4;
    v_start_date   DATE          := DATE '2024-09-01';
    v_heavy     BOOLEAN;
    v_heavy_text    VARCHAR2(20);
BEGIN
    -- Determine what makes the boolean true.
    v_heavy := (v_credits >= 3);
    
    -- Convert BOOLEAN to text
    IF v_heavy THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;

    -- Print the output
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/


--------------------------------------------------------------------------------
-- TASK B2: Fetch Course Details with %TYPE
-- Student: Marvin Sharangabo    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


--------------------------------------------------------------------------------
-- TASK B3: Employee Record with %ROWTYPE
-- Student: Marvin Sharangabo   ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_emp employees%ROWTYPE;
    v_hire_year NUMBER;
    v_years_worked NUMBER;
BEGIN
    SELECT * INTO v_emp
    FROM employees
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



-- Section C IF/ELSIF/ELSE Conditions


--------------------------------------------------------------------------------
-- TASK C1: Employee Commission Checker
-- Student: Marvin SHarangabo  ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_salary          employees.salary%TYPE;
    v_commission_pct  employees.commission_pct%TYPE;
    v_total_earnings  NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission_pct
    FROM employees
    WHERE employee_id = 1;

    IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_total_earnings, '999,999.00'));
END;
/


--------------------------------------------------------------------------------
-- TASK C2: Course Availability Check
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_course_name  courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled     NUMBER;
    v_status       VARCHAR2(50);
BEGIN
    SELECT c.course_name, c.max_students, COUNT(e.enrollment_id)
    INTO v_course_name, v_max_students, v_enrolled
    FROM courses c
    LEFT JOIN enrollments e ON c.course_id = e.course_id
    WHERE c.course_id = 103
    GROUP BY c.course_name, c.max_students;

    IF v_enrolled <= (v_max_students * 0.5) THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled > (v_max_students * 0.5) AND v_enrolled <= (v_max_students * 0.8) THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > (v_max_students * 0.8) AND v_enrolled <= v_max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status);
END;
/


--------------------------------------------------------------------------------
-- TASK C3: Student Age Check
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_dob             students.date_of_birth%TYPE;
    v_enroll_date     students.enrollment_date%TYPE;
    v_age             NUMBER;
    v_enroll_year     VARCHAR2(4);
BEGIN
    SELECT date_of_birth, enrollment_date
    INTO v_dob, v_enroll_date
    FROM students
    WHERE student_id = 1020;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
    v_enroll_year := TO_CHAR(v_enroll_date, 'YYYY');

    -- Age Calculation
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    -- Checking of Enrollment year
    IF v_enroll_year = '2023' THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enroll_year);
    END IF;
END;
/


-- Section D, CASE Statements and Expressions.

--------------------------------------------------------------------------------
-- TASK D1: Score to Grade Conversion
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_score          enrollments.score%TYPE;
    v_stored_grade   enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(10);
BEGIN
    -- Fetch the score and grade for enrollment_id 5
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    -- Searched CASE to map score to letter grade
    CASE
        WHEN v_score >= 90 THEN v_computed_grade := 'A';
        WHEN v_score >= 80 THEN v_computed_grade := 'B';
        WHEN v_score >= 70 THEN v_computed_grade := 'C';
        WHEN v_score >= 60 THEN v_computed_grade := 'D';
        WHEN v_score <  60 THEN v_computed_grade := 'F';
        ELSE v_computed_grade := 'Not yet graded';
    END CASE;

    -- Compare computed grade with stored grade
    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') || 
                             ', computed ' || v_computed_grade || ')');
    END IF;
END;
/

--------------------------------------------------------------------------------
-- TASK D2: Department Building Codes
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_dept           departments%ROWTYPE;
    v_building_code  VARCHAR2(50);
    v_budget_status  VARCHAR2(30);
BEGIN
    SELECT *
    INTO v_dept
    FROM departments
    WHERE department_name = 'Computer Science';

    -- Simple CASE statement
    CASE v_dept.department_name
        WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN v_building_code := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN v_building_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN v_building_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN v_building_code := 'BLD-PS | Humanities Wing';
        ELSE v_building_code := 'BLD-GN | General Wing';
    END CASE;

    -- Inline CASE expression for budget status
    v_budget_status := CASE
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

--------------------------------------------------------------------------------
-- TASK D3: Job Title Rank
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_emp         employees%ROWTYPE;
    v_rank_num    NUMBER;
    v_rank_title  VARCHAR2(30);
BEGIN
    SELECT *
    INTO v_emp
    FROM employees
    WHERE employee_id = 14;

    -- Searched CASE 
    CASE
        WHEN v_emp.job_title = 'Full Professor' THEN
            v_rank_num := 1;
            v_rank_title := 'Senior Academic';
        WHEN v_emp.job_title = 'Associate Professor' THEN
            v_rank_num := 2;
            v_rank_title := 'Mid Academic';
        WHEN v_emp.job_title = 'Assistant Professor' THEN
            v_rank_num := 3; 
            v_rank_title := 'Junior Academic';
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN
            v_rank_num := 4; 
            v_rank_title := 'Technical Staff';
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
            v_rank_num := 5; 
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank_num := 6; 
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_emp.salary, '999,999'));

    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Not eligible for promotion yet');
    END IF;
END;
/



-- Section E: Loops.

--------------------------------------------------------------------------------
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    cost_per_credit  NUMBER := 150000;
    v_curr_id         courses.course_id%TYPE := 101;
    v_course_name     courses.course_name%TYPE;
    v_credits         courses.credits%TYPE;
    v_total_credits   NUMBER := 0;
    v_total_tuition   NUMBER := 0;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_curr_id;

        -- CHECK: If adding this course exceeds 15 credits, stop immediately
        EXIT WHEN (v_total_credits + v_credits) > 15;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_credits * cost_per_credit;

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ') Total: ' || 
                             v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));

        EXIT WHEN v_total_credits = 15;
        v_curr_id := v_curr_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('====================================================');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(cost_per_credit, '999,999'));
END;
/

--------------------------------------------------------------------------------
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------


SET SERVEROUTPUT ON;

DECLARE
    CURSOR cs_emps IS
        SELECT first_name || ' ' || last_name AS full_name, salary
        FROM employees
        WHERE department = 'Computer Science';
        
    v_emp_rec           cs_emps%ROWTYPE;
    v_total_emps        NUMBER := 0;
    v_total_salary      NUMBER := 0;
    v_high_earners      NUMBER := 0;
    v_low_earners       NUMBER := 0;
    v_highest_paid_name VARCHAR2(100);
    v_highest_salary     NUMBER := 0;
BEGIN
    OPEN cs_emps;
    FETCH cs_emps INTO v_emp_rec;

    WHILE cs_emps%FOUND LOOP
        v_total_emps   := v_total_emps + 1;
        v_total_salary := v_total_salary + v_emp_rec.salary;

        IF v_emp_rec.salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;

        IF v_emp_rec.salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_emp_rec.salary > v_highest_salary THEN
            v_highest_salary    := v_emp_rec.salary;
            v_highest_paid_name := v_emp_rec.full_name;
        END IF;

        FETCH cs_emps INTO v_emp_rec;
    END LOOP;
    CLOSE cs_emps;

    -- Output formatted report
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_emps);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill:' || v_total_salary);
    IF v_total_emps > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || ROUND(v_total_salary / v_total_emps, 2));
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_paid_name || ' ' || v_highest_salary);
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

--------------------------------------------------------------------------------
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_name              VARCHAR2(100);
    v_gpa               students.gpa%TYPE;
    v_enroll_count      NUMBER;
    v_perf_label        VARCHAR2(30);
    v_load_label        VARCHAR2(30);
    
    v_printed_count     NUMBER := 0;
    v_count_summa         NUMBER := 0;
    v_count_magna         NUMBER := 0;
    v_count_cum           NUMBER := 0;
    v_count_satisfactory  NUMBER := 0;
    v_count_probation     NUMBER := 0;
BEGIN
    FOR i IN 1001..1010 LOOP
        SELECT s.first_name || ' ' || s.last_name, NVL(s.gpa, 0), COUNT(e.enrollment_id)
        INTO v_name, v_gpa, v_enroll_count
        FROM students s
        LEFT JOIN enrollments e ON s.student_id = e.student_id
        WHERE s.student_id = i
        GROUP BY s.first_name, s.last_name, s.gpa;

        -- CASE 1: Performance 
        CASE
            WHEN v_gpa >= 3.9 THEN 
                v_perf_label := 'Summa Cum Laude'; v_count_summa := v_count_summa + 1;
            WHEN v_gpa >= 3.7 THEN 
                v_perf_label := 'Magna Cum Laude'; v_count_magna := v_count_magna + 1;
            WHEN v_gpa >= 3.5 THEN 
                v_perf_label := 'Cum Laude';       v_count_cum := v_count_cum + 1;
            WHEN v_gpa >= 3.0 THEN 
                v_perf_label := 'Satisfactory';    v_count_satisfactory := v_count_satisfactory + 1;
            ELSE 
                v_perf_label := 'Probation';       v_count_probation := v_count_probation + 1;
        END CASE;

        -- CASE 2: Course load 
        CASE
            WHEN v_enroll_count <= 1 THEN v_load_label := 'Under-enrolled';
            WHEN v_enroll_count <= 3 THEN v_load_label := 'Normal Load';
            ELSE v_load_label := 'Full Load';
        END CASE;

        v_printed_count := v_printed_count + 1;

        -- Output row format
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || TO_CHAR(v_gpa, '0.0') || 
                             ' | ' || v_perf_label || ' | ' || v_load_label);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Processed: ' || v_printed_count);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_count_summa || ' | Magna Cum Laude: ' || v_count_magna || 
                         ' | Cum Laude: ' || v_count_cum || ' | Satisfactory: ' || v_count_satisfactory || 
                         ' | Probation: ' || v_count_probation);
END;
/



-- Sectoin F Combined Challenge.

--------------------------------------------------------------------------------
-- TASK F1: Employee Profile Report
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    -- Step 1 Variables
    v_emp               employees%ROWTYPE;
    v_years_service     NUMBER;
    v_service_status    VARCHAR2(20);

    -- Step 2 Variables
    v_pay_grade         NUMBER;
    v_raise_status      VARCHAR2(30);
    v_proposed_salary   NUMBER;

    -- Step 3 Variables
    v_colleague_count   NUMBER := 0;
    v_highest_dept_sal  NUMBER := 0;
    v_earning_more_cnt  NUMBER := 0;
BEGIN
    -- -------------------------------------------------------------------------
    -- STEP 1: Profile Retrieval & Service Classification
    -- -------------------------------------------------------------------------
    SELECT * INTO v_emp FROM employees WHERE employee_id = 5;

    v_years_service := ROUND(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12, 1);

    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service BETWEEN 2 AND 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- STEP 2: Salary Analysis & Pay Grade Assignment
    -- Pay Grade Ranges: 
    -- Grade 1: < 50,000 | Grade 2: 50,000 - 69,999 | Grade 3: 70,000 - 89,999
    -- Grade 4: 90,000 - 109,999 | Grade 5: >= 110,000
    -- -------------------------------------------------------------------------
    v_pay_grade := CASE
        WHEN v_emp.salary < 50000 THEN 1
        WHEN v_emp.salary < 70000 THEN 2
        WHEN v_emp.salary < 90000 THEN 3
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

    -- STEP 3: Department Summary via FOR Loop
    -- -------------------------------------------------------------------------
    FOR col IN (SELECT salary FROM employees WHERE department = v_emp.department AND employee_id <> v_emp.employee_id) LOOP
        v_colleague_count := v_colleague_count + 1;

        IF col.salary > v_highest_dept_sal THEN
            v_highest_dept_sal := col.salary;
        END IF;

        IF col.salary > v_emp.salary THEN
            v_earning_more_cnt := v_earning_more_cnt + 1;
        END IF;
    END LOOP;

    -- Consider Tom's salary for maximum department salary 
    IF v_emp.salary > v_highest_dept_sal THEN
        v_highest_dept_sal := v_emp.salary;
    END IF;
    -- STEP 4: Output Report Formatting
    -- -------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' Years of Service: ' || v_years_service);
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') || ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleague_count);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_highest_dept_sal, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more_cnt);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/


-- Section G. SQL query to give E2 results.

-- TASK G1: Plain SQL Equivalent to Task E2
-- Student: Marvin    ID: 29729 
select 
    total_employees,
    total_salary_bill,
    average_salary,
    high_earners,
    low_earners,
    (select first_name ||' '||last_name from employees 
    where department='Computer Science' and salary = highest_pay)
     as Highest_paid_employee,
    highest_pay
    from ( select 
            count(employee_id) as total_employees,
            sum(salary) as total_salary_bill,
            round(avg(salary),2) as average_salary,
            sum(case  when salary>75000 then 1  else 0 end) as high_earners,
            sum(case  when salary <65000 then 1 else 0 end) as low_earners,
            max(salary) as highest_pay
        from employees
        where department = 'Computer Science'
);
