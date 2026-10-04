SET SERVEROUTPUT ON;

-- TASK A1(a): Department Summary
-- Student: [Mugisha Ismael] | ID: [20251SEN180]
-- Show employee and course information for each department.

SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS number_courses
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.location
ORDER BY total_salary_bill DESC;

-- TASK A1(b): Departments Over Budget
-- Show departments where the employee salary bill is above the budget.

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


-- TASK B1: Variables and DBMS_OUTPUT

-- Store course details in variables and print the values.

DECLARE
    v_course_name   VARCHAR2(100) := 'Database Management Systems';
    v_credits       NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course  BOOLEAN;
BEGIN
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
    ELSE
        v_heavy_course := FALSE;
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-RR')
    );

    IF v_heavy_course THEN
        DBMS_OUTPUT.PUT_LINE('Heavy Course: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Heavy Course: FALSE');
    END IF;
END;
/


-- TASK B2: SELECT INTO and %TYPE
-- Fetch course 110 and display its details.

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
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- TASK B3: %ROWTYPE Employee Record
-- Fetch the complete employee record and display selected details.

DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    v_years_worked := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12
    );

    DBMS_OUTPUT.PUT_LINE(
        'Name: ' || v_employee.first_name || ' ' || v_employee.last_name
    );
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);
    DBMS_OUTPUT.PUT_LINE(
        'Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date)
    );
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/


-- TASK C1: Employee Classification

-- Classify the employee based on salary and commission.

DECLARE
    v_salary         employees.salary%TYPE;
    v_commission     employees.commission_pct%TYPE;
    v_message        VARCHAR2(100);
    v_total_earnings NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission
    FROM employees
    WHERE employee_id = 1;

    IF v_commission IS NOT NULL AND v_salary > 80000 THEN
        v_message := 'High-value manager with commission';
    ELSIF v_commission IS NOT NULL AND v_salary <= 80000 THEN
        v_message := 'Manager with commission, standard tier';
    ELSIF v_commission IS NULL AND v_salary > 90000 THEN
        v_message := 'Senior employee, consider adding a commission incentive';
    ELSE
        v_message := 'Standard employee profile';
    END IF;

    v_total_earnings :=
        v_salary + (v_salary * NVL(v_commission, 0));

    DBMS_OUTPUT.PUT_LINE('Employee: John Manager');
    DBMS_OUTPUT.PUT_LINE('Classification: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' ||
                         TO_CHAR(v_total_earnings, 'FM999,999'));
END;
/



-- C2: Check course capacity and availability
DECLARE
    v_max_students courses.max_students%TYPE;
    v_enrolled      NUMBER;
    v_course_id     courses.course_id%TYPE := 103;
BEGIN
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = v_course_id;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = v_course_id;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_id);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Enrolled Students: ' || v_enrolled);

    IF v_enrolled >= v_max_students THEN
        DBMS_OUTPUT.PUT_LINE('Availability: Full');
    ELSIF v_enrolled >= v_max_students * 0.5 THEN
        DBMS_OUTPUT.PUT_LINE('Availability: Limited seats available');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Availability: Open, plenty of seats');
    END IF;
END;
/


-- C3: Calculate student age and enrollment year
DECLARE
    v_student students%ROWTYPE;
    v_age     NUMBER;
BEGIN
    SELECT *
    INTO v_student
    FROM students
    WHERE student_id = 1020;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_student.first_name || ' ' || v_student.last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF EXTRACT(YEAR FROM v_student.enrollment_date) = 2024 THEN
        DBMS_OUTPUT.PUT_LINE('Joined in 2024');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_student.enrollment_date));
    END IF;
END;
/

-- D1: Verify the stored grade against the score
DECLARE
    v_grade  enrollments.grade%TYPE;
    v_score  enrollments.score%TYPE;
BEGIN
    SELECT grade, score
    INTO v_grade, v_score
    FROM enrollments
    WHERE enrollment_id = 5;

    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || v_grade);
    DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);

    CASE
        WHEN v_score >= 90 AND v_grade = 'A' THEN
            DBMS_OUTPUT.PUT_LINE('Grade match: YES');
        WHEN v_score >= 80 AND v_score < 90 AND v_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('Grade match: YES');
        WHEN v_score >= 70 AND v_score < 80 AND v_grade = 'C' THEN
            DBMS_OUTPUT.PUT_LINE('Grade match: YES');
        WHEN v_score >= 60 AND v_score < 70 AND v_grade = 'D' THEN
            DBMS_OUTPUT.PUT_LINE('Grade match: YES');
        WHEN v_score < 60 AND v_grade = 'F' THEN
            DBMS_OUTPUT.PUT_LINE('Grade match: YES');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Grade match: NO');
    END CASE;
END;
/

-- D2: Assign building and classify department budget
DECLARE
    v_department  departments.department_name%TYPE;
    v_budget      departments.budget%TYPE;
BEGIN
    SELECT department_name, budget
    INTO v_department, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    CASE
        WHEN v_department = 'Computer Science' THEN
            DBMS_OUTPUT.PUT_LINE('Building: BLD-CS | ICT Wing');
        WHEN v_department = 'Business' THEN
            DBMS_OUTPUT.PUT_LINE('Building: BLD-BUS | Administration Wing');
        WHEN v_department = 'Engineering' THEN
            DBMS_OUTPUT.PUT_LINE('Building: BLD-ENG | Engineering Wing');
        WHEN v_department = 'Mathematics' THEN
            DBMS_OUTPUT.PUT_LINE('Building: BLD-MATH | Science Wing');
        WHEN v_department = 'Psychology' THEN
            DBMS_OUTPUT.PUT_LINE('Building: BLD-PSY | Humanities Wing');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Building: General Academic Wing');
    END CASE;

    IF v_budget >= 700000 THEN
        DBMS_OUTPUT.PUT_LINE('Budget Category: Well Funded');
    ELSIF v_budget >= 500000 THEN
        DBMS_OUTPUT.PUT_LINE('Budget Category: Adequately Funded');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Budget Category: Limited Funding');
    END IF;
END;
/


-- D3: Determine academic rank and promotion eligibility
DECLARE
    v_employee employees%ROWTYPE;
    v_rank     NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 14;

    IF v_employee.job_title = 'Full Professor' THEN
        v_rank := 1;
    ELSIF v_employee.job_title = 'Associate Professor' THEN
        v_rank := 2;
    ELSIF v_employee.job_title = 'Assistant Professor' THEN
        v_rank := 3;
    ELSE
        v_rank := 4;
    END IF;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Academic Rank: ' || v_rank);

    IF v_rank <= 2 AND v_employee.salary >= 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion Eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not Eligible for Promotion');
    END IF;
END;
/

-- E1: Process courses until at least 15 credits are reached
DECLARE
    v_course_id    courses.course_id%TYPE := 101;
    v_credits      courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
BEGIN
    LOOP
        SELECT credits
        INTO v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * 150000);

        DBMS_OUTPUT.PUT_LINE(
            'Course ' || v_course_id || ': ' ||
            v_credits || ' credits'
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Courses Processed: ' || (v_course_id - 100));
    DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Total Tuition: RWF ' || v_total_tuition);
    DBMS_OUTPUT.PUT_LINE(
        'Average Cost per Credit: RWF ' ||
        ROUND(v_total_tuition / v_total_credits, 2)
    );
END;
/

-- E2: Generate salary report for Computer Science
DECLARE
    v_total_employees NUMBER := 0;
    v_total_salary    NUMBER := 0;
    v_average_salary  NUMBER := 0;
    v_high_earners    NUMBER := 0;
    v_low_earners     NUMBER := 0;
    v_highest_name    employees.first_name%TYPE;
    v_highest_salary  employees.salary%TYPE;
BEGIN
    SELECT COUNT(*),
           NVL(SUM(salary), 0),
           NVL(ROUND(AVG(salary), 2), 0)
    INTO v_total_employees,
         v_total_salary,
         v_average_salary
    FROM employees
    WHERE department = 'Computer Science';

    SELECT COUNT(*)
    INTO v_high_earners
    FROM employees
    WHERE department = 'Computer Science'
      AND salary > 75000;

    SELECT COUNT(*)
    INTO v_low_earners
    FROM employees
    WHERE department = 'Computer Science'
      AND salary < 65000;

    SELECT first_name || ' ' || last_name, salary
    INTO v_highest_name, v_highest_salary
    FROM employees
    WHERE department = 'Computer Science'
      AND salary = (
          SELECT MAX(salary)
          FROM employees
          WHERE department = 'Computer Science'
      );

    DBMS_OUTPUT.PUT_LINE('Department: Computer Science');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || v_total_salary);
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_average_salary, 'FM999,999,990.00'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name ||
                         ' - RWF ' || v_highest_salary);
END;
/

-- E3: Academic Performance Table
DECLARE
    v_name          students.first_name%TYPE;
    v_gpa           students.gpa%TYPE;
    v_enrollments   NUMBER;
    v_performance   VARCHAR2(30);
    v_course_load   VARCHAR2(20);
    v_printed       NUMBER := 0;

    v_summa         NUMBER := 0;
    v_magna         NUMBER := 0;
    v_cum           NUMBER := 0;
    v_satisfactory  NUMBER := 0;
    v_probation     NUMBER := 0;
BEGIN
    FOR v_id IN 1001..1010
    LOOP
        SELECT first_name || ' ' || last_name, gpa
        INTO v_name, v_gpa
        FROM students
        WHERE student_id = v_id;

        SELECT COUNT(*)
        INTO v_enrollments
        FROM enrollments
        WHERE student_id = v_id;

        CASE
            WHEN v_gpa >= 3.9 THEN
                v_performance := 'Summa Cum Laude';
                v_summa := v_summa + 1;
            WHEN v_gpa >= 3.7 THEN
                v_performance := 'Magna Cum Laude';
                v_magna := v_magna + 1;
            WHEN v_gpa >= 3.5 THEN
                v_performance := 'Cum Laude';
                v_cum := v_cum + 1;
            WHEN v_gpa >= 3.0 THEN
                v_performance := 'Satisfactory';
                v_satisfactory := v_satisfactory + 1;
            ELSE
                v_performance := 'Probation';
                v_probation := v_probation + 1;
        END CASE;

        CASE
            WHEN v_enrollments <= 1 THEN
                v_course_load := 'Under-enrolled';
            WHEN v_enrollments <= 3 THEN
                v_course_load := 'Normal Load';
            ELSE
                v_course_load := 'Full Load';
        END CASE;

        DBMS_OUTPUT.PUT_LINE(
            'ID:' || v_id ||
            ' | ' || v_name ||
            ' | GPA:' || v_gpa ||
            ' | ' || v_performance ||
            ' | ' || v_course_load
        );

        v_printed := v_printed + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Students Printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/

-- F1: Combined employee profile report
DECLARE
    v_employee          employees%ROWTYPE;
    v_years_service     NUMBER;
    v_service_status    VARCHAR2(30);
    v_pay_grade         NUMBER;
    v_raise_status      VARCHAR2(30);
    v_proposed_salary   NUMBER;

    v_colleagues        NUMBER := 0;
    v_highest_salary    employees.salary%TYPE := 0;
    v_higher_count      NUMBER := 0;
BEGIN
    -- Step 1: Fetch Tom's full employee record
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

    -- Step 2: Pay grades: 1 < 60k, 2 = 60k-74,999,
    -- 3 = 75k-84,999, 4 = 85k-99,999, 5 = 100k and above.
    CASE
        WHEN v_employee.salary < 60000 THEN
            v_pay_grade := 1;
        WHEN v_employee.salary < 75000 THEN
            v_pay_grade := 2;
        WHEN v_employee.salary < 85000 THEN
            v_pay_grade := 3;
        WHEN v_employee.salary < 100000 THEN
            v_pay_grade := 4;
        ELSE
            v_pay_grade := 5;
    END CASE;

    IF v_years_service > 3 AND v_employee.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;
    END IF;

    -- Step 3: Summarize Tom's department
    FOR r IN (
        SELECT employee_id, salary
        FROM employees
        WHERE department = v_employee.department
    )
    LOOP
        IF r.employee_id <> v_employee.employee_id THEN
            v_colleagues := v_colleagues + 1;

            IF r.salary > v_employee.salary THEN
                v_higher_count := v_higher_count + 1;
            END IF;
        END IF;

        IF r.salary > v_highest_salary THEN
            v_highest_salary := r.salary;
        END IF;
    END LOOP;

    -- Step 4: Print the employee profile report
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_employee.first_name || ' ' ||
        v_employee.last_name || ' (ID: ' || v_employee.employee_id || ')'
    );
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title);
    DBMS_OUTPUT.PUT_LINE(
        'Hire Date: ' || TO_CHAR(v_employee.hire_date, 'DD-MON-YY') ||
        ' | Years of Service: ' || TO_CHAR(v_years_service, 'FM990.0')
    );
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, 'FM999,999') ||
        ' | Pay Grade: ' || v_pay_grade
    );
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(v_proposed_salary, 'FM999,999')
    );
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, 'FM999,999')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Colleagues Earning More: ' || v_higher_count
    );
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- G1: Computer Science salary report
SELECT
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
    MAX(first_name || ' ' || last_name)
        KEEP (DENSE_RANK LAST ORDER BY salary) AS highest_paid,
    MAX(salary) AS highest_salary
FROM employees
WHERE department = 'Computer Science';