-- ===========================================
-- TASK A1(a): Department Summary
-- Student: Manirarora Izabayo Remy 
--ID: 28949
-- ===========================================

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
ORDER BY
    total_salary_bill DESC;
    
    
    
    
-- A1(b)
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SELECT d.department_id,
       d.department_name,
       d.budget,
       SUM(e.salary) AS total_salary
FROM departments d
JOIN employees e
     ON d.department_name = e.department
GROUP BY d.department_id, d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


-----SECTION B------

-- B1
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    v_course_name    VARCHAR2(100) := 'Database Management Systems';
    v_credits        NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course   BOOLEAN;
BEGIN
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
    ELSE
        v_heavy_course := FALSE;
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' ||
                         TO_CHAR(v_semester_start, 'DD-MON-YY'));

    IF v_heavy_course THEN
        DBMS_OUTPUT.PUT_LINE('Heavy Course: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Heavy Course: FALSE');
    END IF;
END;
/


-- B2
-- Student: Manirarora Izabayo Remy
-- ID: 28949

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
    WHERE course_id = '110';

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/



-- B3
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    DBMS_OUTPUT.PUT_LINE('Full Name: ' ||
                         v_employee.first_name || ' ' ||
                         v_employee.last_name);

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);

    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);

    DBMS_OUTPUT.PUT_LINE('Hire Year: ' ||
                         EXTRACT(YEAR FROM v_employee.hire_date));

    v_years_worked :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' ||
                         v_years_worked);
END;
/

-------SECTION C-------


-- C1
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    v_salary         employees.salary%TYPE;
    v_commission     employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission
    FROM employees
    WHERE employee_id = 1;

    IF v_commission IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');

    ELSIF v_commission IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');

    ELSIF v_commission IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');

    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings := v_salary +
                        (v_salary * NVL(v_commission, 0));

    DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' ||
                         v_total_earnings);
END;
/

-- C2
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    v_course_name    courses.course_name%TYPE;
    v_max_students   courses.max_students%TYPE;
    v_enrolled       NUMBER;
    v_status         VARCHAR2(100);
BEGIN
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
    FROM courses
    WHERE course_id = '103';

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = 103;

    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';

    ELSIF v_enrolled <= v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';

    ELSIF v_enrolled < v_max_students THEN
        v_status := 'Almost full, enroll soon';

    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status);
END;
/


```sql
-- C3
-- Student: Manirarora Izabayo Remy
-- ID: 28949
SET SERVEROUTPUT ON;
DECLARE
    v_date_of_birth    students.date_of_birth%TYPE;
    v_enrollment_date  students.enrollment_date%TYPE;
    v_age              NUMBER;
BEGIN
    SELECT date_of_birth, enrollment_date
    INTO v_date_of_birth, v_enrollment_date
    FROM students
    WHERE student_id = 1020;

    v_age := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12
    );

    DBMS_OUTPUT.PUT_LINE('Student Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Minor student, parental consent required'
        );

    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Traditional student age'
        );

    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Mature student, eligible for the evening program'
        );
    END IF;

    IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Joined in ' || EXTRACT(YEAR FROM v_enrollment_date)
        );
    END IF;
END;
/


-- D1
-- Student: Manirarora Izabayo Remy
-- ID: 28949
SET SERVEROUTPUT ON;
DECLARE
    v_score          enrollments.score%TYPE;
    v_stored_grade   enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    v_computed_grade :=
        CASE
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
        DBMS_OUTPUT.PUT_LINE(
            'Grade match: NO (stored ' ||
            v_stored_grade ||
            ', computed ' ||
            v_computed_grade || ')'
        );
    END IF;
END;
/


```sql
-- D2
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget          departments.budget%TYPE;
    v_building_code   VARCHAR2(50);
BEGIN
    SELECT department_name, budget
    INTO v_department_name, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);

    DBMS_OUTPUT.PUT_LINE(
        'Budget Status: ' ||
        CASE
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END
    );
END;
/



-- D3
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    v_first_name   employees.first_name%TYPE;
    v_last_name    employees.last_name%TYPE;
    v_job_title    employees.job_title%TYPE;
    v_salary       employees.salary%TYPE;
    v_rank_number  NUMBER;
    v_rank_title   VARCHAR2(50);
BEGIN
    SELECT first_name, last_name, job_title, salary
    INTO v_first_name, v_last_name, v_job_title, v_salary
    FROM employees
    WHERE employee_id = 14;

    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';

        WHEN v_job_title = 'Associate Professor' THEN
            v_rank_number := 2;
            v_rank_title := 'Mid Academic';

        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';

        WHEN UPPER(v_job_title) LIKE '%DEVELOPER%'
          OR UPPER(v_job_title) LIKE '%ENGINEER%' THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';

        WHEN UPPER(v_job_title) LIKE '%ADMIN%'
          OR UPPER(v_job_title) LIKE '%COORDINATOR%' THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';

        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee Name: ' ||
                         v_first_name || ' ' || v_last_name);

    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_number);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_salary);

    IF v_rank_number <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/


-----SECTION E----


-- E1
-- Student: Manirarora Izabayo Remy
-- ID: 28949


SET SERVEROUTPUT ON;
DECLARE
    v_course_id          courses.course_id%TYPE := 101;
    v_course_name        courses.course_name%TYPE;
    v_credits            courses.credits%TYPE;
    v_total_credits      NUMBER := 0;
    v_total_tuition      NUMBER := 0;
    v_tuition_per_credit NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition +
                           (v_credits * v_tuition_per_credit);

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name ||
            ' (' || v_credits || ') | Total: ' ||
            v_total_credits || ' credits | RWF ' ||
            TO_CHAR(v_total_tuition, 'FM999,999,999')
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Final Total: ' || v_total_credits || ' credits | RWF ' ||
        TO_CHAR(v_total_tuition, 'FM999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Cost per Credit: RWF ' ||
        TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999')
    );
END;
/



-- E2
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    CURSOR emp_cursor IS
        SELECT first_name, last_name, salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;

    v_first_name       employees.first_name%TYPE;
    v_last_name        employees.last_name%TYPE;
    v_salary           employees.salary%TYPE;

    v_total_employees NUMBER := 0;
    v_total_salary    NUMBER := 0;
    v_high_earners    NUMBER := 0;
    v_low_earners     NUMBER := 0;

    v_highest_salary  NUMBER := 0;
    v_highest_name    VARCHAR2(100);

BEGIN
    OPEN emp_cursor;

    FETCH emp_cursor INTO v_first_name, v_last_name, v_salary;

    WHILE emp_cursor%FOUND LOOP

        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_salary;

        IF v_salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;

        IF v_salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_salary > v_highest_salary THEN
            v_highest_salary := v_salary;
            v_highest_name := v_first_name || ' ' || v_last_name;
        END IF;

        FETCH emp_cursor INTO v_first_name, v_last_name, v_salary;

    END LOOP;

    CLOSE emp_cursor;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');

    DBMS_OUTPUT.PUT_LINE(
        'Total Employees: ' || v_total_employees
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, 'FM999,999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Salary: RWF ' ||
        TO_CHAR(v_total_salary / v_total_employees,
                'FM999,999,999')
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




-- E3
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SET SERVEROUTPUT ON;
DECLARE
    v_full_name       VARCHAR2(100);
    v_gpa             students.gpa%TYPE;
    v_enrollments     NUMBER;
    v_performance     VARCHAR2(30);
    v_course_load     VARCHAR2(20);

    v_students_printed NUMBER := 0;

    v_summa            NUMBER := 0;
    v_magna            NUMBER := 0;
    v_cum_laude        NUMBER := 0;
    v_satisfactory     NUMBER := 0;
    v_probation        NUMBER := 0;
BEGIN
    FOR v_student_id IN 1001..1010 LOOP

        BEGIN
            SELECT first_name || ' ' || last_name, gpa
            INTO v_full_name, v_gpa
            FROM students
            WHERE student_id = v_student_id;

            SELECT COUNT(*)
            INTO v_enrollments
            FROM enrollments
            WHERE student_id = v_student_id;

            v_performance :=
                CASE
                    WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                    WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                    WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                    WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                    ELSE 'Probation'
                END;

            v_course_load :=
                CASE
                    WHEN v_enrollments <= 1 THEN 'Under-enrolled'
                    WHEN v_enrollments <= 3 THEN 'Normal Load'
                    ELSE 'Full Load'
                END;

            DBMS_OUTPUT.PUT_LINE(
                'ID:' || v_student_id ||
                ' | ' || v_full_name ||
                ' | GPA:' || v_gpa ||
                ' | ' || v_performance ||
                ' | ' || v_course_load
            );

            v_students_printed := v_students_printed + 1;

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

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE(
        'Students Printed: ' || v_students_printed
    );

    DBMS_OUTPUT.PUT_LINE('Performance Counts:');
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
END;
/


-- F1
-- Student: Manirarora Izabayo Remy
-- ID: 28949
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

    -- Pay Grade ranges:
    -- Grade 1: salary below 60,000
    -- Grade 2: 60,000 to 69,999
    -- Grade 3: 70,000 to 79,999
    -- Grade 4: 80,000 to 89,999
    -- Grade 5: 90,000 and above

    -- Step 3: Department summary
    v_colleagues          NUMBER := 0;
    v_highest_salary      NUMBER := 0;
    v_earning_more        NUMBER := 0;

BEGIN
    --------------------------------------------------
    -- STEP 1: PROFILE
    --------------------------------------------------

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


    --------------------------------------------------
    -- STEP 2: SALARY ANALYSIS
    --------------------------------------------------

    v_pay_grade :=
        CASE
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


    --------------------------------------------------
    -- STEP 3: DEPARTMENT SUMMARY
    --------------------------------------------------

    FOR emp IN (
        SELECT employee_id, salary
        FROM employees
        WHERE department = v_employee.department
    )
    LOOP

        -- Exclude Tom
        IF emp.employee_id <> v_employee.employee_id THEN
            v_colleagues := v_colleagues + 1;

            IF emp.salary > v_employee.salary THEN
                v_earning_more := v_earning_more + 1;
            END IF;
        END IF;

        -- Find highest salary in the department
        IF emp.salary > v_highest_salary THEN
            v_highest_salary := emp.salary;
        END IF;

    END LOOP;


    --------------------------------------------------
    -- STEP 4: REPORT
    --------------------------------------------------

    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');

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
        TO_CHAR(v_years_service, 'FM990.0')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Service Status: ' || v_service_status
    );

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, 'FM999,999') ||
        ' | Pay Grade: ' || v_pay_grade
    );

    DBMS_OUTPUT.PUT_LINE(
        'Raise Status: ' || v_raise_status
    );

    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(v_proposed_salary, 'FM999,999')
    );

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Colleagues: ' || v_colleagues
    );

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, 'FM999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Colleagues Earning More: ' || v_earning_more
    );

    DBMS_OUTPUT.PUT_LINE('========================================');

END;
/


----SECTION G----
-- G1
-- Student: Manirarora Izabayo Remy
-- ID: 28949

SELECT
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    AVG(salary) AS average_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
    MAX(salary) AS highest_salary,
    MAX(first_name || ' ' || last_name)
        KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_employee
FROM employees
WHERE department = 'Computer Science';










