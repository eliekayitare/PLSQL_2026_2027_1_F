-- Task A1(a): Departmental Summary Query
SELECT 
    d.department_name,
    d.location,
    COUNT(DISTINCT e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS avg_salary,
    (
        SELECT COUNT(*) 
        FROM COURSES c 
        WHERE c.department = d.department_name
    ) AS num_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;
/*Comment: This query uses a LEFT JOIN between DEPARTMENTS and EMPLOYEES to ensure departments without employees 
still appear with a salary bill of 0. It handles course counts using an independent correlated subquery rather 
than a direct join to avoid a Cartesian product, which would multiply rows and skew employee and salary totals*/

-- Task A1(b): Over-Budget Departments Query
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;
/*Comment: This query groups employee salaries by department and uses the HAVING clause to filter out any departments 
whose total salary expenditure is within budget.The difference (SUM(e.salary) - d.budget) calculates the exact over-budget amount*/

Section B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT

-- TASK B1: Variables and DBMS_OUTPUT

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_is_heavy BOOLEAN;
    v_heavy_str VARCHAR2(5);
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
/*Comment: Demonstrates standard variable initialization and conditional evaluation. Because DBMS_OUTPUT.PUT_LINE cannot 
process PL/SQL BOOLEAN variables directly, the block converts v_is_heavy into a text string (v_heavy_str) before printing*/
-- TASK B2: Course Info via SELECT INTO with %TYPE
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

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/
/*Comment: Uses the %TYPE attribute to anchor PL/SQL variable types dynamically to column definitions in the COURSES table.
 It retrieves course 110 details via SELECT INTO and conditionally prints a seat capacity warning if max_students <= 25*/
-- TASK B3: Employee Row Processing with %ROWTYPE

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
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || v_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || v_years_worked);
END;
/
/*Comment: Employs %ROWTYPE to fetch a complete row from EMPLOYEES into a single record variable. It uses EXTRACT(YEAR FROM ...) 
to pull out the hire year and TRUNC(MONTHS_BETWEEN(...)/12) to compute complete years of service*/

Section C: IF/ELSIF/ELSE Conditions
-- TASK C1: Employee Commission Checker
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT * INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 1;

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
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || v_total_earnings);
END;
/
/*Comment: Implements multi-branch IF/ELSIF/ELSE logic to categorize employee compensation profiles based on salary and commission availability. 
It uses NVL(commission_pct, 0) to safely calculate potential earnings when commission_pct is NULL*/
TASK C2: Course Availability Check

DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_max_students COURSES.max_students%TYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(100);
BEGIN
    SELECT course_name, max_students 
    INTO v_course_name, v_max_students
    FROM COURSES 
    WHERE course_id = 103;

    SELECT COUNT(*) 
    INTO v_enrolled 
    FROM ENROLLMENTS 
    WHERE course_id = 103;

    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled BETWEEN v_max_students * 0.5 AND v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > v_max_students * 0.8 AND v_enrolled < v_max_students THEN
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
/*Comment: Queries the ENROLLMENTS table to calculate current course registration, then checks enrollment percentages against 
capacity boundaries (max_students) using IF/ELSIF to output course availability*/
TASK C3: Student Age Check

DECLARE
    v_student STUDENTS%ROWTYPE;
    v_age NUMBER;
    v_enroll_year NUMBER;
BEGIN
    SELECT * INTO v_student
    FROM STUDENTS
    WHERE student_id = 1020;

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
/*Comment: Calculates a student's age in years and uses one IF/ELSIF/ELSE block to evaluate age categories (Minor, Traditional, Mature). 
A second independent IF block evaluates enrollment year to determine cohort status*/
Section D: CASE Statements and Expressions
-- TASK D1: Score to Grade Conversion
DECLARE
    v_score ENROLLMENTS.score%TYPE;
    v_stored_grade ENROLLMENTS.grade%TYPE;
    v_computed_grade VARCHAR2(2);
BEGIN
    SELECT score, grade INTO v_score, v_stored_grade
    FROM ENROLLMENTS
    WHERE enrollment_id = 5;

    v_computed_grade := CASE 
        WHEN v_score IS NULL THEN 'Not yet graded'
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        ELSE 'F'
    END;

    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored_grade || ', computed ' || v_computed_grade || ')');
    END IF;
END;
/
/*Comment: Employs a searched CASE expression to map numeric scores to letter grades while handling unmapped (NULL) scores. 
It then compares the dynamically calculated grade against the stored database value*/
 TASK D2: Department Building Codes & Budget Status

DECLARE
    v_dept DEPARTMENTS%ROWTYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(50);
BEGIN
    SELECT * INTO v_dept
    FROM DEPARTMENTS
    WHERE department_name = 'Computer Science';

    CASE v_dept.department_name
        WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN v_building_code := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN v_building_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN v_building_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN v_building_code := 'BLD-PS | Humanities Wing';
        ELSE                         v_building_code := 'BLD-GN | General Wing';
    END CASE;

    v_budget_status := CASE 
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || v_dept.budget || ' (' || v_budget_status || ')');
END;
/
/*Comment: Demonstrates two varieties of CASE: a simple CASE statement to assign building codes based on discrete department names, 
and a searched CASE expression to evaluate continuous budget ranges*/
TASK D3: Job Title Rank

DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_rank_num NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    SELECT * INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 14;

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

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || v_emp.salary);

    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/
/*Comment: Combines exact string matching and wildcard pattern matching (LIKE) inside a searched CASE statement to assign job ranks. 
An IF condition subsequently checks if the assigned rank and current salary qualify the employee for a promotion*/
Section E: Loops
TASK E1: Basic LOOP - Tuition Fee Calculator

DECLARE
    v_curr_id COURSES.course_id%TYPE := 101;
    v_course_name COURSES.course_name%TYPE;
    v_credits COURSES.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    c_rate CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits INTO v_course_name, v_credits
        FROM COURSES
        WHERE course_id = v_curr_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_rate);

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ') Total: ' || 
                             v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));

        EXIT WHEN v_total_credits >= 15;
        v_curr_id := v_curr_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(v_total_tuition / v_total_credits, '999,999.00'));
END;
/
/*Comment: Implements a basic LOOP structure (LOOP ... EXIT WHEN ... END LOOP) to sequentially add courses starting 
from ID 101. It accumulates total credits and costs until reaching at least 15 credits, printing course line items and final summary statistics*/
TASK E2: WHILE Loop - Department Salary Report

DECLARE
    CURSOR c_cs_emp IS 
        SELECT first_name, last_name, salary 
        FROM EMPLOYEES 
        WHERE department = 'Computer Science';
    
    v_emp c_cs_emp%ROWTYPE;
    v_count NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_name VARCHAR2(100) := '';
    v_highest_salary NUMBER := 0;
BEGIN
    OPEN c_cs_emp;
    FETCH c_cs_emp INTO v_emp;
    
    WHILE c_cs_emp%FOUND LOOP
        v_count := v_count + 1;
        v_total_salary := v_total_salary + v_emp.salary;

        IF v_emp.salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;

        IF v_emp.salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_emp.salary > v_highest_salary THEN
            v_highest_salary := v_emp.salary;
            v_highest_name := v_emp.first_name || ' ' || v_emp.last_name;
        END IF;

        FETCH c_cs_emp INTO v_emp;
    END LOOP;
    CLOSE c_cs_emp;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999,999'));
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total_salary / v_count, 2), '999,999.00'));
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' RWF ' || TO_CHAR(v_highest_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/
/*Comment: Uses an explicit cursor with a WHILE loop to iterate through every employee in Computer Science. It aggregates 
total salary expenditure, tallies high/low earners, and identifies the highest-earning individual*/
TASK E3: FOR Loop - Academic Performance Table

DECLARE
    v_name VARCHAR2(100);
    v_gpa STUDENTS.gpa%TYPE;
    v_enroll_count NUMBER;
    v_perf_label VARCHAR2(30);
    v_load_label VARCHAR2(30);
    
    v_printed_count NUMBER := 0;
    v_summa_cnt NUMBER := 0;
    v_magna_cnt NUMBER := 0;
    v_cum_cnt NUMBER := 0;
    v_sat_cnt NUMBER := 0;
    v_prob_cnt NUMBER := 0;
BEGIN
    FOR sid IN 1001..1010 LOOP
        SELECT first_name || ' ' || last_name, gpa
        INTO v_name, v_gpa
        FROM STUDENTS
        WHERE student_id = sid;

        SELECT COUNT(*)
        INTO v_enroll_count
        FROM ENROLLMENTS
        WHERE student_id = sid;

        v_perf_label := CASE 
            WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
            WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
            WHEN v_gpa >= 3.5 THEN 'Cum Laude'
            WHEN v_gpa >= 3.0 THEN 'Satisfactory'
            ELSE 'Probation'
        END;

        CASE v_perf_label
            WHEN 'Summa Cum Laude' THEN v_summa_cnt := v_summa_cnt + 1;
            WHEN 'Magna Cum Laude' THEN v_magna_cnt := v_magna_cnt + 1;
            WHEN 'Cum Laude'       THEN v_cum_cnt   := v_cum_cnt + 1;
            WHEN 'Satisfactory'    THEN v_sat_cnt   := v_sat_cnt + 1;
            WHEN 'Probation'       THEN v_prob_cnt  := v_prob_cnt + 1;
        END CASE;

        v_load_label := CASE 
            WHEN v_enroll_count <= 1 THEN 'Under-enrolled'
            WHEN v_enroll_count BETWEEN 2 AND 3 THEN 'Normal Load'
            ELSE 'Full Load'
        END;

        v_printed_count := v_printed_count + 1;

        DBMS_OUTPUT.PUT_LINE('ID:' || sid || ' | ' || RPAD(v_name, 20) || ' | GPA:' || TO_CHAR(v_gpa, '0.0') || 
                             ' | ' || RPAD(v_perf_label, 18) || ' | ' || v_load_label);
    END FOR;

    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Printed: ' || v_printed_count);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa_cnt);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna_cnt);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || v_cum_cnt);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || v_sat_cnt);
    DBMS_OUTPUT.PUT_LINE('Probation: '       || v_prob_cnt);
END;
/
/*Comment: Leverages a numeric FOR loop to iterate over student IDs 1001 through 1010. Two separate CASE structures evaluate academic 
standing based on GPA and workload classification based on enrollment counts, tracking aggregate totals across the loop*/
Section F: Combined Challenge
TASK F1: Comprehensive Employee Profile Report
/*
Pay Grade Design Scheme:
Grade 1: Salary < 50,000
Grade 2: 50,000 <= Salary < 70,000
Grade 3: 70,000 <= Salary < 90,000
Grade 4: 90,000 <= Salary < 110,000
Grade 5: Salary >= 110,000
*/
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_years_service NUMBER;
    v_service_status VARCHAR2(30);
    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(30);
    v_proposed_salary NUMBER;
    
    v_colleagues_count NUMBER := 0;
    v_highest_dept_salary NUMBER := 0;
    v_colleagues_higher NUMBER := 0;
BEGIN
    -- Step 1: Profile Retrieval & Service Calculation
    SELECT * INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 5;

    v_years_service := ROUND(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12, 1);

    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service BETWEEN 2 AND 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- Step 2: Pay Grade & Salary Analysis
    v_pay_grade := CASE 
        WHEN v_emp.salary < 50000 THEN 1
        WHEN v_emp.salary < 70000 THEN 2
        WHEN v_emp.salary < 90000 THEN 3
        WHEN v_emp.salary < 110000 THEN 4
        ELSE 5
    END;

    IF v_years_service > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_emp.salary;
    END IF;

    -- Step 3: Department Context Loop
    FOR r IN (SELECT salary FROM EMPLOYEES WHERE department = v_emp.department AND employee_id <> v_emp.employee_id) LOOP
        v_colleagues_count := v_colleagues_count + 1;

        IF r.salary > v_highest_dept_salary THEN
            v_highest_dept_salary := r.salary;
        END IF;

        IF r.salary > v_emp.salary THEN
            v_colleagues_higher := v_colleagues_higher + 1;
        END IF;
    END LOOP;

    -- Ensure department high salary reflects current employee if higher than colleagues
    IF v_emp.salary > v_highest_dept_salary THEN
        v_highest_dept_salary := v_emp.salary;
    END IF;

    -- Step 4: Report Formatting & Output
    DBMS_OUTPUT.PUT_LINE('====================================================');
    DBMS_OUTPUT.PUT_LINE('              EMPLOYEE PROFILE REPORT              ');
    DBMS_OUTPUT.PUT_LINE('             AUCA Staff Records System             ');
    DBMS_OUTPUT.PUT_LINE('====================================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years_service, '990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_emp.salary, '999,999')) || ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TRIM(TO_CHAR(v_proposed_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues_count);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_highest_dept_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_colleagues_higher);
    DBMS_OUTPUT.PUT_LINE('====================================================');
END;
/
/*Comment: Integrates variable declarations, IF/ELSIF status logic, CASE pay-grade mapping, and a cursor FOR loop into a comprehensive 
single block. It calculates colleague statistics, evaluates raise eligibility (10% bump if service > 3 years and salary < 85,000),
and outputs a formatted report using TO_CHAR with number format masks*/

Section G: SQL Comparison
Task G1
SELECT 
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS avg_salary,
    COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
    COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
    MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
    MAX(salary) AS highest_paid_salary
FROM EMPLOYEES
WHERE department = 'Computer Science';
/*Comment: This query uses conditional aggregation (COUNT(CASE WHEN ... THEN 1 END)) and Oracle's KEEP (DENSE_RANK FIRST ...) 
clause to extract the exact departmental statistics produced procedurally in Task E2 within a single SQL statement*/



