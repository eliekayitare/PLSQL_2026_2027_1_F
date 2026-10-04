SET SERVEROUTPUT ON

-- ===========================================
-- TASK A1(a): Department Summary
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This query displays every department together with the number of employees, total salary bill,average salary, and number of courses offered.
-- A LEFT JOIN is used so departments without employees are still included.
-- A correlated subquery is used to count courses belonging to each department.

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

-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This query groups employees by department and compares the total salary bill with the department budget.
-- HAVING is used to keep only departments whose total salary bill is greater than their budget.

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
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247               
-- ===========================================
-- This block declares and initializes variables for
-- a course name, number of credits, semester start date,
-- and a Boolean indicating whether the course is a heavy course.
-- The Boolean value is converted to text before printing.

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
    v_heavy_course := v_credits >= 3;

    IF v_heavy_course THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' ||
                         TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block retrieves the details of course 110
-- using SELECT INTO and variables declared with %TYPE.
-- It also checks whether the course has limited seats.

DECLARE
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
    SELECT course_name,
           instructor,
           credits,
           max_students
    INTO v_course_name,
         v_instructor,
         v_credits,
         v_max_students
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

-- ===========================================
-- TASK B3: %ROWTYPE Employee Record
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block uses %ROWTYPE to retrieve the complete
-- employee record for employee 22.
-- It prints the employee's name, department, salary,
-- hire year, and complete years of service.

DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    v_years_worked :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_employee.first_name || ' ' ||
        v_employee.last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_employee.department
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Complete Years Worked: ' || v_years_worked
    );
END;
/

-- ===========================================
-- TASK C1: Employee Salary and Commission
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247   
-- ===========================================
-- This block retrieves employee 1 and uses IF/ELSIF/ELSE
-- to classify the employee based on commission and salary.
-- It also calculates the employee's total potential earnings.

DECLARE
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_salary employees.salary%TYPE;
    v_commission employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT first_name,
           last_name,
           salary,
           commission_pct
    INTO v_first_name,
         v_last_name,
         v_salary,
         v_commission
    FROM employees
    WHERE employee_id = 1;

    v_total_earnings :=
        v_salary + (v_salary * NVL(v_commission, 0));

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_first_name || ' ' || v_last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_salary, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Commission: ' || NVL(TO_CHAR(v_commission), '0')
    );

    IF v_commission IS NULL OR v_commission = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No commission');
    ELSIF v_salary >= 1000000 THEN
        DBMS_OUTPUT.PUT_LINE('High salary employee');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Commission-based employee');
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: RWF ' ||
        TO_CHAR(v_total_earnings, '999,999')
    );
END;
/

-- ===========================================
-- TASK C2: Course Enrollment Availability
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block retrieves course 103 and counts the number
-- of students enrolled in the course.
-- IF/ELSIF/ELSE is used to determine course availability
-- based on the number of enrolled students.

DECLARE
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled_students NUMBER;
BEGIN
    SELECT course_name,
           max_students
    INTO v_course_name,
         v_max_students
    FROM courses
    WHERE course_id = 103;

    SELECT COUNT(*)
    INTO v_enrolled_students
    FROM enrollments
    WHERE course_id = 103;

    DBMS_OUTPUT.PUT_LINE(
        'Course: ' || v_course_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Maximum Students: ' || v_max_students
    );

    DBMS_OUTPUT.PUT_LINE(
        'Enrolled Students: ' || v_enrolled_students
    );

    IF v_enrolled_students >= v_max_students THEN
        DBMS_OUTPUT.PUT_LINE('Course is full');
    ELSIF v_enrolled_students >= v_max_students * 0.8 THEN
        DBMS_OUTPUT.PUT_LINE('Limited availability');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Seats available');
    END IF;
END;
/

-- ===========================================
-- TASK C3: Student Age and Enrollment Check
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block retrieves student 1020 and calculates
-- the student's age.
-- IF/ELSIF/ELSE is used to classify the student's age.
-- A separate IF checks whether the student enrolled in 2023.

DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_age NUMBER;
    v_enrolled_2023 NUMBER;
BEGIN
    SELECT first_name,
           last_name,
           date_of_birth
    INTO v_first_name,
         v_last_name,
         v_date_of_birth
    FROM students
    WHERE student_id = 1020;

    v_age :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    SELECT COUNT(*)
    INTO v_enrolled_2023
    FROM enrollments
    WHERE student_id = 1020
      AND EXTRACT(YEAR FROM enrollment_date) = 2023;

    DBMS_OUTPUT.PUT_LINE(
        'Student: ' || v_first_name || ' ' || v_last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Age: ' || v_age
    );

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Student is a minor');
    ELSIF v_age < 25 THEN
        DBMS_OUTPUT.PUT_LINE('Student is a young adult');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Student is an adult');
    END IF;

    IF v_enrolled_2023 > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Student enrolled in 2023'
        );
    END IF;
END;
/

-- ===========================================
-- TASK D1: Searched CASE Grade Evaluation
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247                           
-- ===========================================
-- This block retrieves enrollment 5 and determines
-- a grade from the score using a searched CASE statement.
-- The calculated grade is then compared with the stored grade.

DECLARE
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_calculated_grade VARCHAR2(1);
BEGIN
    SELECT score,
           grade
    INTO v_score,
         v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    v_calculated_grade :=
        CASE
            WHEN v_score >= 90 THEN 'A'
            WHEN v_score >= 80 THEN 'B'
            WHEN v_score >= 70 THEN 'C'
            WHEN v_score >= 60 THEN 'D'
            ELSE 'F'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Score: ' || v_score
    );

    DBMS_OUTPUT.PUT_LINE(
        'Stored Grade: ' || v_stored_grade
    );

    DBMS_OUTPUT.PUT_LINE(
        'Calculated Grade: ' || v_calculated_grade
    );

    IF v_calculated_grade = v_stored_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade matches stored grade');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade does not match stored grade');
    END IF;
END;
/

-- ===========================================
-- TASK D2: Department CASE Statements
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block retrieves the Computer Science department.
-- A simple CASE determines its building code.
-- A CASE expression determines the department budget status.

DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(10);
    v_budget_status VARCHAR2(30);
BEGIN
    SELECT department_name,
           budget
    INTO v_department_name,
         v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'CS-BLDG'
            WHEN 'Physics' THEN 'PHY-BLDG'
            WHEN 'History' THEN 'HIS-BLDG'
            ELSE 'OTHER'
        END;

    v_budget_status :=
        CASE
            WHEN v_budget >= 10000000 THEN 'High Budget'
            WHEN v_budget >= 5000000 THEN 'Medium Budget'
            ELSE 'Low Budget'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_department_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Building Code: ' || v_building_code
    );

    DBMS_OUTPUT.PUT_LINE(
        'Budget: RWF ' || TO_CHAR(v_budget, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Budget Status: ' || v_budget_status
    );
END;
/

-- ===========================================
-- TASK D3: Employee Rank and Promotion
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block retrieves employee 14, Nina Assistant Professor.
-- A searched CASE determines the employee's rank/title.
-- IF conditions are then used to determine promotion eligibility.

DECLARE
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_job_title employees.job_title%TYPE;
    v_salary employees.salary%TYPE;
    v_rank VARCHAR2(30);
BEGIN
    SELECT first_name,
           last_name,
           job_title,
           salary
    INTO v_first_name,
         v_last_name,
         v_job_title,
         v_salary
    FROM employees
    WHERE employee_id = 14;

    v_rank :=
        CASE
            WHEN v_job_title LIKE '%Professor%' THEN 'Professor Rank'
            WHEN v_job_title LIKE '%Associate%' THEN 'Associate Rank'
            WHEN v_job_title LIKE '%Assistant%' THEN 'Assistant Rank'
            ELSE 'Other Staff'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_first_name || ' ' || v_last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_job_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rank: ' || v_rank
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_salary, '999,999')
    );

    IF v_job_title = 'Assistant Professor'
       AND v_salary >= 800000 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Promotion eligible'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Not currently eligible for promotion'
        );
    END IF;
END;
/


-- ===========================================
-- TASK E1: Basic LOOP - Course Credits
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247       
-- ===========================================
-- This block uses a basic LOOP to process courses
-- starting from course 101.
-- The course cost is calculated using RWF 150,000
-- per credit, and the loop continues until
-- at least 15 credits have been reached.

DECLARE
    v_course_id courses.course_id%TYPE := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_cost NUMBER := 0;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_cost := v_total_cost + (v_credits * 150000);

        DBMS_OUTPUT.PUT_LINE(
            'Course ID: ' || v_course_id ||
            ' | Course: ' || v_course_name ||
            ' | Credits: ' || v_credits
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total Credits: ' || v_total_credits
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Cost: RWF ' ||
        TO_CHAR(v_total_cost, '999,999,999')
    );
END;
/

-- ===========================================
-- TASK E2: WHILE LOOP - Computer Science Report
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block uses a WHILE LOOP to process employees
-- belonging to the Computer Science department.
-- It calculates the total salary, counts high and low
-- earners, and identifies the highest-paid employee.

DECLARE
    v_employee_id employees.employee_id%TYPE;
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_salary employees.salary%TYPE;

    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_salary NUMBER := 0;
    v_highest_employee VARCHAR2(100);

    v_count NUMBER;
    v_position NUMBER := 1;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM employees
    WHERE department = 'Computer Science';

    WHILE v_position <= v_count LOOP

        SELECT employee_id,
               first_name,
               last_name,
               salary
        INTO v_employee_id,
             v_first_name,
             v_last_name,
             v_salary
        FROM (
            SELECT employee_id,
                   first_name,
                   last_name,
                   salary,
                   ROW_NUMBER() OVER (ORDER BY employee_id) AS rn
            FROM employees
            WHERE department = 'Computer Science'
        )
        WHERE rn = v_position;

        v_total_salary := v_total_salary + v_salary;

        IF v_salary >= 1000000 THEN
            v_high_earners := v_high_earners + 1;
        ELSE
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_salary > v_highest_salary THEN
            v_highest_salary := v_salary;
            v_highest_employee :=
                v_first_name || ' ' || v_last_name;
        END IF;

        v_position := v_position + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Department: Computer Science'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Salary: RWF ' ||
        TO_CHAR(v_total_salary, '999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'High Earners: ' || v_high_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Low Earners: ' || v_low_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid Employee: ' || v_highest_employee
    );

    DBMS_OUTPUT.PUT_LINE(
        'Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, '999,999,999')
    );
END;
/

-- ===========================================
-- TASK E3: Numeric FOR LOOP - Student Report
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block uses a numeric FOR LOOP to process
-- students with IDs from 1001 to 1010.
-- It displays each student's GPA and enrollment count
-- and uses CASE statements to classify performance
-- and course load.

DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_enrollment_count NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(30);

    v_total_students NUMBER := 0;
    v_total_enrollments NUMBER := 0;
BEGIN
    FOR v_student_id IN 1001..1010 LOOP

        BEGIN
            SELECT first_name,
                   last_name,
                   gpa
            INTO v_first_name,
                 v_last_name,
                 v_gpa
            FROM students
            WHERE student_id = v_student_id;

            SELECT COUNT(*)
            INTO v_enrollment_count
            FROM enrollments
            WHERE student_id = v_student_id;

            v_performance :=
                CASE
                    WHEN v_gpa >= 3.7 THEN 'Excellent'
                    WHEN v_gpa >= 3.0 THEN 'Good'
                    WHEN v_gpa >= 2.0 THEN 'Satisfactory'
                    ELSE 'Needs Improvement'
                END;

            v_course_load :=
                CASE
                    WHEN v_enrollment_count >= 4 THEN 'Heavy'
                    WHEN v_enrollment_count >= 2 THEN 'Normal'
                    ELSE 'Light'
                END;

            DBMS_OUTPUT.PUT_LINE(
                'Student ID: ' || v_student_id ||
                ' | Name: ' || v_first_name || ' ' || v_last_name ||
                ' | GPA: ' || v_gpa ||
                ' | Enrollments: ' || v_enrollment_count ||
                ' | Performance: ' || v_performance ||
                ' | Course Load: ' || v_course_load
            );

            v_total_students := v_total_students + 1;
            v_total_enrollments :=
                v_total_enrollments + v_enrollment_count;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE(
                    'Student ID ' || v_student_id ||
                    ' was not found.'
                );
        END;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Total Students Processed: ' || v_total_students
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Enrollments: ' || v_total_enrollments
    );
END;
/

-- ===========================================
-- TASK F1: Combined Employee Analysis
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This block uses %ROWTYPE to retrieve employee 5.
-- It calculates years of service, classifies the employee,
-- assigns a pay grade using CASE, recommends a raise,
-- and uses a FOR LOOP to display colleagues in the
-- same department.

DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_years_of_service NUMBER(4,1);
    v_service_status   VARCHAR2(20);
    v_pay_grade        NUMBER(1);
    v_raise_status     VARCHAR2(50);
    v_proposed_salary  NUMBER;
    v_dept_colleagues   NUMBER := 0;
    v_dept_high_salary  NUMBER := 0;
    v_earning_more      NUMBER := 0;

BEGIN
    SELECT * INTO v_emp 
    FROM EMPLOYEES 
    WHERE employee_id = 5;

    v_years_of_service := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years_of_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_of_service <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;
    CASE 
        WHEN v_emp.salary < 50000 THEN v_pay_grade := 1;
        WHEN v_emp.salary < 80000 THEN v_pay_grade := 2;
        WHEN v_emp.salary < 120000 THEN v_pay_grade := 3;
        WHEN v_emp.salary <= 150000 THEN v_pay_grade := 4;
        ELSE v_pay_grade := 5;
    END CASE;

    IF v_years_of_service > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_emp.salary; 
    END IF;


    FOR rec IN (SELECT salary, employee_id FROM EMPLOYEES WHERE department = v_emp.department) LOOP
      
        IF rec.salary > v_dept_high_salary THEN
            v_dept_high_salary := rec.salary;
        END IF;
        IF rec.employee_id != v_emp.employee_id THEN
            v_dept_colleagues := v_dept_colleagues + 1;
            
            IF rec.salary > v_emp.salary THEN
                v_earning_more := v_earning_more + 1;
            END IF;
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || ROUND(v_years_of_service, 1));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_emp.salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TRIM(TO_CHAR(v_proposed_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_dept_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_dept_high_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more);
    DBMS_OUTPUT.PUT_LINE('========================================');

END;
/


-- ===========================================
-- TASK G1: SQL Comparison with E2
-- Student: Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
-- This query produces the same Computer Science
-- employee summary figures as E2 using plain SQL.
-- The result can be compared with the E2 PL/SQL output.

SELECT
    'Computer Science' AS department,
    NVL(SUM(salary), 0) AS total_salary,
    SUM(
        CASE
            WHEN salary >= 1000000 THEN 1
            ELSE 0
        END
    ) AS high_earners,
    SUM(
        CASE
            WHEN salary < 1000000 THEN 1
            ELSE 0
        END
    ) AS low_earners,
    MAX(salary) AS highest_salary
FROM employees
WHERE department = 'Computer Science';