-- =========================================== 
-- TASK A: SQL Recap 
-- Student: [Mugisha Uwase Talia] | ID: [29211] 
-- =========================================== 
--A1a 
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS employee_count,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,

    -- Correlated subquery: count courses belonging to this department
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS course_count

FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name

GROUP BY
    d.department_name,
    d.location

ORDER BY total_salary_bill DESC;


--A1b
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

-- =========================================== 
-- TASK B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT 
-- Student: [Mugisha Uwase Talia] | ID: [29211] 
-- =========================================== 
--B1
DECLARE
    v_course_name   VARCHAR2(100) := 'Database Management Systems';
    v_credits       NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course  BOOLEAN;

    v_heavy_text VARCHAR2(5);
BEGIN
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_course := FALSE;
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-RR')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/
--B2
DECLARE
    v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN

    SELECT course_name,
           instructor,
           credits,
           max_students
    INTO   v_course_name,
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
--B3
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

    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_employee.full_name);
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
-- =========================================== 
-- TASK C:  IF / ELSIF / ELSE Conditions 
-- Student: [Mugisha Uwase Talia] | ID: [29211] 
-- =========================================== 
--C1
DECLARE
    v_salary employees.salary%TYPE;
    v_commission employees.commission_pct%TYPE;
    v_total NUMBER;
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
        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive'
        );

    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total := v_salary + (v_salary * NVL(v_commission, 0));

    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: RWF ' || v_total
    );

END;

--C2
IF v_enrolled < v_max_students * 0.5 THEN
    ...
ELSIF v_enrolled <= v_max_students * 0.8 THEN
    ...
ELSIF v_enrolled < v_max_students THEN
    ...
ELSE
    ...
END IF;
--C3
IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
ELSE
    DBMS_OUTPUT.PUT_LINE(
        'Joined in ' || EXTRACT(YEAR FROM v_enrollment_date)
    );
END IF;

-- =========================================== 
--Task D: CASE Statements and Expressions 
-- Student: [Mugisha Uwase Talia] | ID: [29211] 
-- =========================================== 

--D1
DECLARE
    v_score       enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(2);
BEGIN
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    CASE
        WHEN v_score IS NULL THEN
            v_computed_grade := 'Not yet graded';
        WHEN v_score >= 90 THEN
            v_computed_grade := 'A';
        WHEN v_score >= 80 THEN
            v_computed_grade := 'B';
        -- continue the remaining score ranges from the assignment
    END CASE;

    -- Print stored grade and computed grade.
    -- Compare them and print YES or NO.
END;
/
--D2
CASE v_department_name
    WHEN 'Computer Science' THEN
        -- BLD-CS | ICT Wing
    WHEN 'Mathematics' THEN
        -- BLD-MT | Science Wing
    WHEN 'Business' THEN
        -- BLD-BS | Commerce Wing
    WHEN 'Engineering' THEN
        -- BLD-EN | Technical Wing
    WHEN 'Psychology' THEN
        -- BLD-PS | Humanities Wing
    ELSE
        -- BLD-GN | General Wing
END CASE;

CASE
        
    WHEN v_budget > 600000 THEN
        'Well Funded'
    WHEN v_budget >= 400000 THEN
        'Adequately Funded'
    ELSE
        'Underfunded'
END
    --D3
    v_rank_title :=
    CASE
        WHEN v_job_title = 'Full Professor'
            THEN 'Senior Academic'
        WHEN v_job_title = 'Associate Professor'
            THEN 'Mid Academic'
        WHEN v_job_title = 'Assistant Professor'
            THEN 'Junior Academic'
        WHEN v_job_title LIKE '%Developer%'
          OR v_job_title LIKE '%Engineer%'
            THEN 'Technical Staff'
        WHEN v_job_title LIKE '%Admin%'
          OR v_job_title LIKE '%Coordinator%'
            THEN 'Administrative Staff'
        ELSE 'General Staff'
    END;

    
    -- =========================================== 
-- Task E: Loops 
-- Student: [Mugisha Uwase Talia] | ID: [29211] 
-- =========================================== 
--E1
DECLARE
    v_course_id       NUMBER := 101;
    v_course_name     courses.course_name%TYPE;
    v_credits         courses.credits%TYPE;
    v_total_credits   NUMBER := 0;
    v_total_tuition   NUMBER := 0;
    v_tuition_per_credit CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition +
                           v_credits * v_tuition_per_credit;

        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course_name ||
            ' | Credits: ' || v_credits
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;


END;
/
--E2
CURSOR c_employees IS
    SELECT full_name, salary
    FROM employees
    WHERE department = 'Computer Science'
    ORDER BY employee_id;
    --E3
    CASE
    WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
    WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
    WHEN v_gpa >= 3.5 THEN 'Cum Laude'
    WHEN v_gpa >= 3.0 THEN 'Satisfactory'
    ELSE 'Probation'
END
    -- =========================================== 
--Task F: Combined Challenge  
-- Student: [Mugisha Uwase Talia] | ID: [29211] 
-- =========================================== 
--F1a
IF v_years_service < 2 THEN
    v_service_status := 'Probationary';
ELSIF v_years_service <= 5 THEN
    v_service_status := 'Confirmed';
ELSE
    v_service_status := 'Senior Staff';
END IF;
--F1b
IF v_years_service > 3
   AND v_employee.salary < 85000
THEN
    v_raise_status := 'Raise recommended';
    v_proposed_salary := v_employee.salary * 1.10;
ELSE
    v_raise_status := 'No raise due';
    v_proposed_salary := v_employee.salary;
END IF;
--F1c
FOR emp IN (
    SELECT employee_id, salary
    FROM employees
    WHERE department = v_employee.department
) LOOP

    IF emp.employee_id <> v_employee.employee_id THEN
        v_colleagues := v_colleagues + 1;

        IF emp.salary > v_employee.salary THEN
            v_earning_more := v_earning_more + 1;
        END IF;
    END IF;

    IF emp.salary > v_dept_highest THEN
        v_dept_highest := emp.salary;
    END IF;

END LOOP;

    -- =========================================== 
--Section G: SQL  
-- Student: [Mugisha Uwase Talia] | ID: [29211] 
-- =========================================== 
--G1
SELECT
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
    (SELECT full_name
     FROM employees
     WHERE department = 'Computer Science'
       AND salary = (
           SELECT MAX(salary)
           FROM employees
           WHERE department = 'Computer Science'
       )
       AND ROWNUM = 1) AS highest_paid_employee,
    MAX(salary) AS highest_salary
FROM employees
WHERE department = 'Computer Science';
--G2

