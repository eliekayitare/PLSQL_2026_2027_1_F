--SECTION A
--A1.a)the department name, location, number of employees, total salary bill, average salary (rounded to 2 decimal places) and the number of courses the department offersSELECT
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS number_of_courses
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.location
ORDER BY total_salary_bill DESC;

--A1.b) only the departments whose total salary bill is greater than their budget, showing department name, budget, total salary bill and the amount over budget.

SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING SUM(e.salary) > d.budget;

--SECTION B
--B1 block that declares and initializes the following variables, then prints all four values in a formatted way
    SET SERVEROUTPUT ON;

DECLARE
    v_course        VARCHAR2(100) := 'Database Management Systems';
    v_credits       NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course  BOOLEAN;
    v_heavy_text    VARCHAR2(5);
BEGIN
    -- Set BOOLEAN value
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
    ELSE
        v_heavy_course := FALSE;
    END IF;
    -- Convert BOOLEAN to text
    IF v_heavy_course THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;
    -- Print formatted output
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/


--B2  the course name, instructor, credits and max_students of course_id 110 (Machine Learning) and print them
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

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

--B3  type employees%ROWTYPE and fetch the full row for  employee_id 22 (Amy, Full Professor) into it
SET SERVEROUTPUT ON;

DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    -- Fetch the complete employee row
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    -- Calculate complete years worked
    v_years_worked := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12
    );

    -- Print employee information
    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/

--SECTION C
--C1 Fetching employee_id 1 (John Manager).while using IF/ELSIF/ELSE, 

SET SERVEROUTPUT ON;
DECLARE
    v_employee employees%ROWTYPE;
    v_total_earnings NUMBER;
BEGIN
    -- Fetch employee 1
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 1;
    -- Calculate total potential earnings
    v_total_earnings := v_employee.salary +
                         (v_employee.salary * NVL(v_employee.commission_pct, 0));
    -- Check employee category
    IF v_employee.commission_pct IS NOT NULL
       AND v_employee.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_employee.commission_pct IS NOT NULL
          AND v_employee.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_employee.commission_pct IS NULL
          AND v_employee.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;
    -- Print total potential earnings
    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: ' || v_total_earnings
    );
END;
/

--C2  Fetching  course_id 103 (PL/SQL Programming) and counting the students enrolled in it using the ENROLLMENTS table

SET SERVEROUTPUT ON;

DECLARE
    v_course_name    courses.course_name%TYPE;
    v_max_students   courses.max_students%TYPE;
    v_enrolled       NUMBER;
    v_status         VARCHAR2(50);
BEGIN
    -- Fetch course information
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
    FROM courses
    WHERE course_id = 103;

    -- Count students enrolled in the course
    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = 103;

    -- Determine availability
    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';

    ELSIF v_enrolled <= v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';

    ELSIF v_enrolled < v_max_students THEN
        v_status := 'Almost full, enroll soon';

    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    -- Print results
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status);
END;
/

--C3 Fetching student_id 1020 (Tom Clark) and calculate his age in whole years TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12)

SET SERVEROUTPUT ON;

DECLARE
    v_student students%ROWTYPE;
    v_age NUMBER;
    v_enrollment_year NUMBER;
BEGIN
    -- Fetch student 1020
    SELECT *
    INTO v_student
    FROM students
    WHERE student_id = 1020;

    -- Calculate age in complete years
    v_age := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12
    );

    -- Print student information
    DBMS_OUTPUT.PUT_LINE(
        'Student: ' || v_student.first_name || ' ' || v_student.last_name
    );
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    -- Determine student age category
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Minor student, parental consent required'
        );

    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Traditional student age'
        );

    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Mature student, eligible for the evening program'
        );
    END IF;

    -- Get enrollment year
    v_enrollment_year := EXTRACT(
        YEAR FROM v_student.enrollment_date
    );

    -- Check enrollment cohort
    IF v_enrollment_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE(
            'First-year cohort (2023)'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Joined in ' || v_enrollment_year
        );
    END IF;
END;
/

--SECTION D
--D1 Fetch the score and stored grade of enrollment_id 5

SET SERVEROUTPUT ON;

DECLARE
    v_score         enrollments.score%TYPE;
    v_stored_grade  enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    -- Fetch score and stored grade for enrollment_id 5
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    -- Convert score to letter grade using searched CASE
    v_computed_grade := CASE
        WHEN v_score IS NULL THEN 'Not yet graded'
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        ELSE 'F'
    END;

    -- Compare stored grade with computed grade
    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Grade match: NO (stored ' || v_stored_grade ||
            ', computed ' || v_computed_grade || ')'
        );
    END IF;
END;
/

--D2 FetchONG the Computer Science row from DEPARTMENTS. UsING a simple CASE on department_name to assign a building code

SET SERVEROUTPUT ON;

DECLARE
    v_department departments%ROWTYPE;
    v_building_code VARCHAR2(50);
BEGIN
    -- Fetch Computer Science department
    SELECT *
    INTO v_department
    FROM departments
    WHERE department_name = 'Computer Science';

    -- Simple CASE for building code
    v_building_code := CASE v_department.department_name
        WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
        WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
        WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
        WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
        WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
        ELSE 'BLD-GN | General Wing'
    END;

    -- Print department information
    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_department.department_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Building Code: ' || v_building_code
    );

    DBMS_OUTPUT.PUT_LINE(
        'Budget: ' || v_department.budget
    );

    -- CASE expression for budget status
    DBMS_OUTPUT.PUT_LINE(
        'Budget Status: ' ||
        CASE
            WHEN v_department.budget > 600000 THEN 'Well Funded'
            WHEN v_department.budget >= 400000
                 AND v_department.budget <= 600000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END
    );
END;
/

--D3 Fetching employee_id 14 (Nina, Assistant Professor). Use a searched CASE on job_title to assign a rank number and rank title

SET SERVEROUTPUT ON;

DECLARE
    v_employee employees%ROWTYPE;
    v_rank_number NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    -- Fetch employee 14
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 14;

    -- Assign rank number and rank title
    CASE
        WHEN v_employee.job_title = 'Full Professor' THEN
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';

        WHEN v_employee.job_title = 'Associate Professor' THEN
            v_rank_number := 2;
            v_rank_title := 'Mid Academic';

        WHEN v_employee.job_title = 'Assistant Professor' THEN
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';

        WHEN v_employee.job_title LIKE '%Developer%'
             OR v_employee.job_title LIKE '%Engineer%' THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';

        WHEN v_employee.job_title LIKE '%Admin%'
             OR v_employee.job_title LIKE '%Coordinator%' THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';

        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;

    -- Print employee information
    DBMS_OUTPUT.PUT_LINE(
        'Employee Name: ' ||
        v_employee.first_name || ' ' || v_employee.last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_employee.job_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rank Number: ' || v_rank_number
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rank Title: ' || v_rank_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: ' || v_employee.salary
    );

    -- Check promotion eligibility
    IF v_rank_number <= 2
       AND v_employee.salary < 100000 THEN

        DBMS_OUTPUT.PUT_LINE('Promotion eligible');

    ELSE

        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');

    END IF;
END;
/

--SECTION E
--E1 adding  courses one at a time in course_id order starting from 101, fetching each course's name and credits from COURSES

SET SERVEROUTPUT ON;

DECLARE
    v_course_id      courses.course_id%TYPE := 101;
    v_course_name    courses.course_name%TYPE;
    v_credits        courses.credits%TYPE;

    v_total_credits  NUMBER := 0;
    v_total_tuition  NUMBER := 0;
    v_tuition        NUMBER;
    v_average_cost   NUMBER;

    c_cost_per_credit CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        -- Fetch course name and credits
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        -- Calculate tuition for this course
        v_tuition := v_credits * c_cost_per_credit;

        -- Update running totals
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + v_tuition;

        -- Print current course and totals
        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name ||
            ' (' || v_credits || ') | Total: ' ||
            v_total_credits || ' credits | RWF ' ||
            TO_CHAR(v_total_tuition, 'FM999,999,999')
        );

        -- Exit when total credits reach 15 or more
        EXIT WHEN v_total_credits >= 15;

        -- Move to next course
        v_course_id := v_course_id + 1;
    END LOOP;

    -- Calculate average cost per credit
    v_average_cost := v_total_tuition / v_total_credits;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE(
        'Final Total: ' || v_total_credits ||
        ' credits | RWF ' ||
        TO_CHAR(v_total_tuition, 'FM999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Cost per Credit: RWF ' ||
        TO_CHAR(v_average_cost, 'FM999,999,999')
    );
END;
/

--E2  I'm using a WHILE loop, to process every employee in the Computer Science department (i may load them into a collection first, or use an explicit cursor and loop while rows are found)
SET SERVEROUTPUT ON;

DECLARE
    CURSOR emp_cursor IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;

    v_employee_id   employees.employee_id%TYPE;
    v_first_name    employees.first_name%TYPE;
    v_last_name     employees.last_name%TYPE;
    v_salary        employees.salary%TYPE;

    v_total_employees NUMBER := 0;
    v_total_salary    NUMBER := 0;
    v_high_earners    NUMBER := 0;
    v_low_earners     NUMBER := 0;

    v_highest_salary  NUMBER := 0;
    v_highest_name    VARCHAR2(200);

BEGIN
    OPEN emp_cursor;

    FETCH emp_cursor
    INTO v_employee_id, v_first_name, v_last_name, v_salary;

    WHILE emp_cursor%FOUND LOOP

        -- Count employee and add salary
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_salary;

        -- Count high earners
        IF v_salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;

        -- Count low earners
        IF v_salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;

        -- Track highest-paid employee
        IF v_salary > v_highest_salary THEN
            v_highest_salary := v_salary;
            v_highest_name := v_first_name || ' ' || v_last_name;
        END IF;

        -- Fetch next employee
        FETCH emp_cursor
        INTO v_employee_id, v_first_name, v_last_name, v_salary;

    END LOOP;

    CLOSE emp_cursor;

    -- Print report
    DBMS_OUTPUT.PUT_LINE(
        '===== Computer Science Salary Report ====='
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Employees: ' || v_total_employees
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, 'FM999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Salary: RWF ' ||
        TO_CHAR(v_total_salary / v_total_employees, 'FM999,999,999.00')
    );

    DBMS_OUTPUT.PUT_LINE(
        'High Earners (>75k): ' || v_high_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Low Earners (<65k): ' || v_low_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid: ' || v_highest_name ||
        ' - RWF ' ||
        TO_CHAR(v_highest_salary, 'FM999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        '=========================================='
    );
END;
/

--E3 Using a CASE to assign a performance label (GPA 3.9 and above 'Summa Cum Laude', 3.7 to 3.89 'Magna Cum Laude', 3.5 to 3.69 'Cum Laude', 3.0 to 3.49 'Satisfactory', below 3.0 'Probation') and a second CASE for the course load 

SET SERVEROUTPUT ON;

DECLARE
    v_first_name       students.first_name%TYPE;
    v_last_name        students.last_name%TYPE;
    v_gpa              students.gpa%TYPE;
    v_enrollments      NUMBER;

    v_performance      VARCHAR2(30);
    v_course_load      VARCHAR2(20);

    v_students_printed NUMBER := 0;

    v_summa            NUMBER := 0;
    v_magna            NUMBER := 0;
    v_cum_laude        NUMBER := 0;
    v_satisfactory     NUMBER := 0;
    v_probation        NUMBER := 0;

BEGIN
    -- Loop through student IDs 1001 to 1010
    FOR i IN 1001..1010 LOOP

        -- Fetch student name and GPA
        SELECT first_name, last_name, gpa
        INTO v_first_name, v_last_name, v_gpa
        FROM students
        WHERE student_id = i;

        -- Count enrollments
        SELECT COUNT(*)
        INTO v_enrollments
        FROM enrollments
        WHERE student_id = i;

        -- Performance label
        v_performance := CASE
            WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
            WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
            WHEN v_gpa >= 3.5 THEN 'Cum Laude'
            WHEN v_gpa >= 3.0 THEN 'Satisfactory'
            ELSE 'Probation'
        END;

        -- Course load
        v_course_load := CASE
            WHEN v_enrollments <= 1 THEN 'Under-enrolled'
            WHEN v_enrollments <= 3 THEN 'Normal Load'
            ELSE 'Full Load'
        END;

        -- Print formatted student row
        DBMS_OUTPUT.PUT_LINE(
            'ID:' || i ||
            ' | ' ||
            RPAD(v_first_name || ' ' || v_last_name, 16) ||
            '| GPA:' || TO_CHAR(v_gpa, 'FM0.0') ||
            ' | ' || RPAD(v_performance, 18) ||
            ' | ' || v_course_load
        );

        -- Count students printed
        v_students_printed := v_students_printed + 1;

        -- Count performance labels
        CASE v_performance
            WHEN 'Summa Cum Laude' THEN
                v_summa := v_summa + 1;

            WHEN 'Magna Cum Laude' THEN
                v_magna := v_magna + 1;

            WHEN 'Cum Laude' THEN
                v_cum_laude := v_cum_laude + 1;

            WHEN 'Satisfactory' THEN
                v_satisfactory := v_satisfactory + 1;

            WHEN 'Probation' THEN
                v_probation := v_probation + 1;
        END CASE;

    END LOOP;

    -- Final summary
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('===== Academic Performance Summary =====');
    DBMS_OUTPUT.PUT_LINE(
        'Students Printed: ' || v_students_printed
    );

    DBMS_OUTPUT.PUT_LINE(
        'Summa Cum Laude: ' || v_summa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Magna Cum Laude: ' || v_magna
    );

    DBMS_OUTPUT.PUT_LINE(
        'Cum Laude: ' || v_cum_laude
    );

    DBMS_OUTPUT.PUT_LINE(
        'Satisfactory: ' || v_satisfactory
    );

    DBMS_OUTPUT.PUT_LINE(
        'Probation: ' || v_probation
    );

    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
END;
/

--SECTION F
--F1 a single anonymous block that produces an employee profile report for employee_id 5 (Tom Engineer)
SET SERVEROUTPUT ON;

DECLARE
    -- Step 1: Employee profile
    v_employee       employees%ROWTYPE;
    v_years_service  NUMBER;
    v_service_status VARCHAR2(30);

    -- Step 2: Salary analysis
    v_pay_grade      NUMBER;
    v_raise_status   VARCHAR2(50);
    v_proposed_salary NUMBER;

    -- Step 3: Department summary
    v_colleagues             NUMBER := 0;
    v_highest_salary         NUMBER := 0;
    v_colleagues_earning_more NUMBER := 0;

BEGIN

    /* =====================================================
       STEP 1: PROFILE
       ===================================================== */

    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    v_years_service :=
        MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;

    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;


    /* =====================================================
       STEP 2: SALARY ANALYSIS
       
       Pay Grade Ranges:
       Grade 1: Salary < 60,000
       Grade 2: 60,000 - 69,999
       Grade 3: 70,000 - 79,999
       Grade 4: 80,000 - 89,999
       Grade 5: Salary >= 90,000
       ===================================================== */

    v_pay_grade := CASE
        WHEN v_employee.salary < 60000 THEN 1
        WHEN v_employee.salary < 70000 THEN 2
        WHEN v_employee.salary < 80000 THEN 3
        WHEN v_employee.salary < 90000 THEN 4
        ELSE 5
    END;

    IF v_years_service > 3
       AND v_employee.salary < 85000 THEN

        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;

    ELSE

        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;

    END IF;


    /* =====================================================
       STEP 3: DEPARTMENT SUMMARY
       ===================================================== */

    FOR emp IN (
        SELECT employee_id, salary
        FROM employees
        WHERE department = v_employee.department
    )
    LOOP

        -- Exclude Tom
        IF emp.employee_id <> v_employee.employee_id THEN

            v_colleagues := v_colleagues + 1;

            -- Find highest colleague salary
            IF emp.salary > v_highest_salary THEN
                v_highest_salary := emp.salary;
            END IF;

            -- Count colleagues earning more than Tom
            IF emp.salary > v_employee.salary THEN
                v_colleagues_earning_more :=
                    v_colleagues_earning_more + 1;
            END IF;

        END IF;

    END LOOP;


    /* =====================================================
       STEP 4: REPORT
       ===================================================== */

    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );
    DBMS_OUTPUT.PUT_LINE(
        'EMPLOYEE PROFILE REPORT'
    );
    DBMS_OUTPUT.PUT_LINE(
        'AUCA Staff Records System'
    );
    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' ||
        v_employee.first_name || ' ' ||
        v_employee.last_name ||
        ' (ID: ' || v_employee.employee_id || ')'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_employee.department
    );

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_employee.job_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Hire Date: ' ||
        TO_CHAR(v_employee.hire_date, 'DD-MON-YY') ||
        ' | Years of Service: ' ||
        TO_CHAR(v_years_service, 'FM0.0')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Service Status: ' || v_service_status
    );

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, 'FM999,999')
        || ' | Pay Grade: ' || v_pay_grade
    );

    DBMS_OUTPUT.PUT_LINE(
        'Raise Status: ' || v_raise_status
    );

    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(v_proposed_salary, 'FM999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Colleagues: ' || v_colleagues
    );

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, 'FM999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Colleagues Earning More: ' ||
        v_colleagues_earning_more
    );

    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );

END;
/

--SECTION G
--G1 one plain SQL query (no PL/SQL) that returns the same figures as your E2 report: total employees, total salary bill, average salary, number of high earners, number of low earners, and the name and salary of the highest-paid employee in Computer Science

SELECT
    COUNT(*) AS total_employees,
    SUM(e.salary) AS total_salary_bill,
    ROUND(AVG(e.salary), 2) AS average_salary,
    COUNT(CASE WHEN e.salary > 75000 THEN 1 END) AS high_earners,
    COUNT(CASE WHEN e.salary < 65000 THEN 1 END) AS low_earners,
    MAX(e.salary) AS highest_salary,
    MAX(CASE
        WHEN e.salary = (
            SELECT MAX(e2.salary)
            FROM employees e2
            WHERE e2.department = 'Computer Science'
        )
        THEN e.first_name || ' ' || e.last_name
    END) AS highest_paid_employee
FROM employees e
WHERE e.department = 'Computer Science';