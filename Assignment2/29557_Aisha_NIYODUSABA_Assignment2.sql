SET SERVEROUTPUT ON;
-- TASK A1(a): Department Summary
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary,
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
ORDER BY total_salary DESC;
--======================================================================================================================
-- TASK A1(b): Departments Over Budget
SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary,
    SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING SUM(e.salary) > d.budget;
--=============================================================================================================
-- TASK B1: Variables and DBMS_OUTPUT

DECLARE
    course_name VARCHAR2(100) := 'Database Management Systems';
    credits NUMBER(1) := 4;
    semester_start DATE := DATE '2024-09-01';
    heavy_course BOOLEAN;
BEGIN

    -- Check if the course is heavy
    IF credits >= 3 THEN
        heavy_course := TRUE;
    ELSE
        heavy_course := FALSE;
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(semester_start, 'DD-MON-YY')
    );

    IF heavy_course THEN
        DBMS_OUTPUT.PUT_LINE('Heavy Course: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Heavy Course: FALSE');
    END IF;

END;
/
--==================================================================================================================
-- TASK B2: SELECT INTO and %TYPE
DECLARE
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN

    -- Get course 110
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    -- Display course details
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);

    -- Check available seats
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;

END;
/
--========================================================================================

-- TASK B3: %ROWTYPE
DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN

    -- Get employee 22
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    -- Calculate years worked
    v_years_worked :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    -- Display employee details
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_employee.first_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || v_employee.salary);
    DBMS_OUTPUT.PUT_LINE(
        'Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date)
    );
    DBMS_OUTPUT.PUT_LINE(
        'Complete Years Worked: ' || v_years_worked
    );

END;
/
--=====================================================================================================================
-- TASK C1
DECLARE
    v_salary employees.salary%TYPE;
    v_commission employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN

    -- Get John's salary and commission
    SELECT salary, commission_pct
    INTO v_salary, v_commission
    FROM employees
    WHERE employee_id = 1;

    -- Calculate total earnings
    v_total_earnings :=
        v_salary + (v_salary * NVL(v_commission, 0));

    -- Check employee category
    IF v_commission IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');

    ELSIF v_commission IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');

    ELSIF v_commission IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive'
        );

    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    -- Display total earnings
    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: RWF ' || v_total_earnings
    );

END;
/
--==========================================================================================================================
-- TASK C2
DECLARE
    v_average_score NUMBER;
    v_enrollment_count NUMBER;
BEGIN

    -- Get average score and enrollment count
    SELECT AVG(score), COUNT(*)
    INTO v_average_score, v_enrollment_count
    FROM enrollments
    WHERE course_id = 110;

    -- Check course performance
    IF v_average_score >= 85 AND v_enrollment_count >= 20 THEN
        DBMS_OUTPUT.PUT_LINE('Excellent performance - High demand!');

    ELSIF v_average_score >= 75 AND v_enrollment_count >= 15 THEN
        DBMS_OUTPUT.PUT_LINE('Good performance - Popular course');

    ELSIF v_average_score < 60 OR v_enrollment_count < 10 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Needs improvement - Consider course review'
        );

    ELSE
        DBMS_OUTPUT.PUT_LINE('Average performance');
    END IF;

    -- Display results
    DBMS_OUTPUT.PUT_LINE('Average Score: ' || v_average_score);
    DBMS_OUTPUT.PUT_LINE('Enrollment Count: ' || v_enrollment_count);

END;
/
--==============================================================================================================================
-- TASK C3: Student Age Check
DECLARE
    v_name students.first_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_age NUMBER;
BEGIN

    -- Get Tom's details
    SELECT first_name, date_of_birth
    INTO v_name, v_date_of_birth
    FROM students
    WHERE student_id = 1020;

    -- Calculate age
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    -- Check age
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Minor student, parental consent required'
        );

    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');

    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Mature student, eligible for the evening program'
        );
    END IF;
    -- Display student details
    DBMS_OUTPUT.PUT_LINE('Student: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

END;
/
--=============================================================================================================================
-- TASK D1
DECLARE
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN

    SELECT score, grade
    INTO v_score, v_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    CASE
        WHEN v_score IS NULL THEN
            v_computed_grade := 'Not yet graded';
        WHEN v_score >= 90 THEN
            v_computed_grade := 'A';
        WHEN v_score >= 80 THEN
            v_computed_grade := 'B';
        WHEN v_score >= 70 THEN
            v_computed_grade := 'C';
        WHEN v_score >= 60 THEN
            v_computed_grade := 'D';
        ELSE
            v_computed_grade := 'F';
    END CASE;

    IF v_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Grade match: NO (stored ' || v_grade ||
            ', computed ' || v_computed_grade || ')'
        );
    END IF;

END;
/

--===========================================================================================================================
-- TASK D2
DECLARE
    v_department departments.department_name%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(30);
BEGIN

    -- Get Computer Science details
    SELECT department_name, budget
    INTO v_department, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    -- Assign building code
    v_building_code :=
        CASE v_department
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;

    -- Check budget status
    v_budget_status :=
        CASE
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || v_budget);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);

END;
/
--==============================================================================================================================
-- TASK D3
DECLARE
    v_name employees.first_name%TYPE;
    v_job_title employees.job_title%TYPE;
    v_salary employees.salary%TYPE;
    v_rank NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN

    -- Get Nina's details
    SELECT first_name, job_title, salary
    INTO v_name, v_job_title, v_salary
    FROM employees
    WHERE employee_id = 14;

    -- Assign rank based on job title
    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank := 1;
            v_rank_title := 'Senior Academic';

        WHEN v_job_title = 'Associate Professor' THEN
            v_rank := 2;
            v_rank_title := 'Mid Academic';

        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank := 3;
            v_rank_title := 'Junior Academic';

        WHEN v_job_title LIKE '%Developer%'
          OR v_job_title LIKE '%Engineer%' THEN
            v_rank := 4;
            v_rank_title := 'Technical Staff';

        WHEN v_job_title LIKE '%Admin%'
          OR v_job_title LIKE '%Coordinator%' THEN
            v_rank := 5;
            v_rank_title := 'Administrative Staff';

        ELSE
            v_rank := 6;
            v_rank_title := 'General Staff';
    END CASE;

    -- Check promotion eligibility
    IF v_rank <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;

    -- Display results
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || v_salary);

END;
/
--===========================================================================================================================
-- TASK E1
DECLARE
    v_course_id courses.course_id%TYPE := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
BEGIN

    LOOP

        -- Get course details
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        -- Add credits and tuition
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * 150000);

        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course_id || ' - ' || v_course_name
        );

        DBMS_OUTPUT.PUT_LINE(
            'Credits: ' || v_credits
        );

        DBMS_OUTPUT.PUT_LINE(
            'Tuition: RWF ' || (v_credits * 150000)
        );

        -- Stop when credits reach 15
        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Total Tuition: RWF ' || v_total_tuition);

END;
/
--=========================================================================================================================
-- TASK E2
DECLARE
 v_employee_id employees.employee_id%TYPE;
 v_name employees.first_name%TYPE;
 v_salary employees.salary%TYPE;

 v_total_salary NUMBER := 0;
 v_total_employees NUMBER := 0;
 v_high_earners NUMBER := 0;
 v_low_earners NUMBER := 0;

 v_highest_salary NUMBER := 0;
 v_highest_name VARCHAR2(50);

 v_done BOOLEAN := FALSE;

 CURSOR emp_cursor IS
 SELECT employee_id, first_name, salary
 FROM employees
 WHERE department = 'Computer Science'
 ORDER BY employee_id;

BEGIN
 OPEN emp_cursor;
 WHILE NOT v_done LOOP
 FETCH emp_cursor INTO v_employee_id, v_name, v_salary;
 IF emp_cursor%NOTFOUND THEN
            v_done := TRUE;
 ELSE
            -- Count employees and add salary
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

            -- Find highest salary
 IF v_salary > v_highest_salary THEN
                v_highest_salary := v_salary;
                v_highest_name := v_name;
 END IF;

 END IF;

 END LOOP;

 CLOSE emp_cursor;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || v_total_salary);
    DBMS_OUTPUT.PUT_LINE(
        'Average Salary: RWF ' ||
        ROUND(v_total_salary / v_total_employees, 2)
    );
    DBMS_OUTPUT.PUT_LINE(
        'High Earners (>75k): ' || v_high_earners
    );
    DBMS_OUTPUT.PUT_LINE(
        'Low Earners (<65k): ' || v_low_earners
    );
    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid: ' || v_highest_name ||
        ' - RWF ' || v_highest_salary
    );
    DBMS_OUTPUT.PUT_LINE('==========================================');

 END;
/
--=============================================================================================================================
-- TASK E3
DECLARE
    v_name students.first_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_count NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(30);

BEGIN

    FOR v_id IN 1001..1010 LOOP

        -- Get student name and GPA
        SELECT first_name, gpa
        INTO v_name, v_gpa
        FROM students
        WHERE student_id = v_id;

        -- Count the student's courses
        SELECT COUNT(*)
        INTO v_course_count
        FROM enrollments
        WHERE student_id = v_id;

        -- Classify GPA
        CASE
            WHEN v_gpa >= 3.9 THEN
                v_performance := 'Summa Cum Laude';

            WHEN v_gpa >= 3.7 THEN
                v_performance := 'Magna Cum Laude';

            WHEN v_gpa >= 3.5 THEN
                v_performance := 'Cum Laude';

            WHEN v_gpa >= 3.0 THEN
                v_performance := 'Satisfactory';

            ELSE
                v_performance := 'Probation';
        END CASE;

        -- Classify course load
        CASE
            WHEN v_course_count <= 1 THEN
                v_course_load := 'Under-enrolled';

            WHEN v_course_count <= 3 THEN
                v_course_load := 'Normal Load';

            ELSE
                v_course_load := 'Full Load';
        END CASE;

 DBMS_OUTPUT.PUT_LINE(
 v_id || ' | ' ||
 v_name || ' | GPA: ' ||
 v_gpa || ' | Courses: ' ||
  v_course_count || ' | ' ||
 v_performance || ' | ' ||
 v_course_load);

    END LOOP;

END;
/
--======================================================================================================================================

DECLARE
    v_name students.first_name%TYPE;
    v_gpa students.gpa%TYPE;
    v_courses NUMBER;
    v_performance VARCHAR2(30);
    v_load VARCHAR2(20);
    v_total NUMBER := 0;

BEGIN
    FOR v_id IN 1001..1010 LOOP

        SELECT first_name, gpa
        INTO v_name, v_gpa
        FROM students
        WHERE student_id = v_id;

        SELECT COUNT(*)
        INTO v_courses
        FROM enrollments
        WHERE student_id = v_id;

        CASE
            WHEN v_gpa >= 3.9 THEN
                v_performance := 'Summa Cum Laude';
            WHEN v_gpa >= 3.7 THEN
                v_performance := 'Magna Cum Laude';
            WHEN v_gpa >= 3.5 THEN
                v_performance := 'Cum Laude';
            WHEN v_gpa >= 3.0 THEN
                v_performance := 'Satisfactory';
            ELSE
                v_performance := 'Probation';
        END CASE;

        CASE
            WHEN v_courses <= 1 THEN
                v_load := 'Under-enrolled';
            WHEN v_courses <= 3 THEN
                v_load := 'Normal Load';
            ELSE
                v_load := 'Full Load';
        END CASE;

        DBMS_OUTPUT.PUT_LINE(
            'ID:' || v_id || ' | ' || v_name ||
            ' | GPA:' || v_gpa ||
            ' | ' || v_performance ||
            ' | ' || v_load );

        v_total := v_total + 1;

    END LOOP;

 DBMS_OUTPUT.PUT_LINE('Students Printed: ' || v_total);

END;
/
--===========================================================================================================================
-- TASK F1
DECLARE
    v_employee employees%ROWTYPE;

    v_years NUMBER;
    v_service_status VARCHAR2(30);

    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(30);
    v_proposed_salary NUMBER;

    v_colleagues NUMBER := 0;
    v_highest_salary NUMBER := 0;
    v_more_than_tom NUMBER := 0;

BEGIN

    -- Get Tom's full record
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    -- Calculate years of service
    v_years := MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;

    -- Check service status
    IF v_years < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- Pay grades:
    -- Grade 1: 100000 and above
    -- Grade 2: 90000 to 99999
    -- Grade 3: 80000 to 89999
    -- Grade 4: 70000 to 79999
    -- Grade 5: below 70000

    CASE
        WHEN v_employee.salary >= 100000 THEN
            v_pay_grade := 1;
        WHEN v_employee.salary >= 90000 THEN
            v_pay_grade := 2;
        WHEN v_employee.salary >= 80000 THEN
            v_pay_grade := 3;
        WHEN v_employee.salary >= 70000 THEN
            v_pay_grade := 4;
        ELSE
            v_pay_grade := 5;
    END CASE;

    -- Check for a raise
    IF v_years > 3 AND v_employee.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;
    END IF;

    -- Check Tom's department
    FOR emp IN (
        SELECT employee_id, salary
        FROM employees
        WHERE department = v_employee.department
    ) LOOP

        IF emp.employee_id <> v_employee.employee_id THEN
            v_colleagues := v_colleagues + 1;

            IF emp.salary > v_highest_salary THEN
                v_highest_salary := emp.salary;
            END IF;

            IF emp.salary > v_employee.salary THEN
                v_more_than_tom := v_more_than_tom + 1;
            END IF;
        END IF;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('   EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('   AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' || v_employee.first_name ||
        ' ' || v_employee.last_name ||
        ' (ID: ' || v_employee.employee_id || ')'
    );

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title);

    DBMS_OUTPUT.PUT_LINE(
        'Hire Date: ' || TO_CHAR(v_employee.hire_date, 'DD-MON-YY') ||
        ' | Years of Service: ' || ROUND(v_years, 1) );

    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999'));

    DBMS_OUTPUT.PUT_LINE('Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);

    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(v_proposed_salary, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');

    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(v_highest_salary, '999,999'));

    DBMS_OUTPUT.PUT_LINE(
        'Colleagues Earning More: ' || v_more_than_tom);

    DBMS_OUTPUT.PUT_LINE('========================================');

END;
/
--=========================================================================================================================
```sql
-- TASK G1

SELECT
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,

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
                WHERE department = 'Computer Science')
            THEN first_name || ' ' || last_name
        END
    ) AS highest_paid_employee
FROM employees
WHERE department = 'Computer Science';
```