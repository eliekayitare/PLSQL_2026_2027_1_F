SET SERVEROUTPUT ON SIZE UNLIMITED;
-- ============================================
-- TASK A1(a): Department Overview
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS avg_salary,
    (
        SELECT COUNT(*)
        FROM COURSES c
        WHERE c.department = d.department_name
    ) AS num_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ============================================
-- TASK A1(b): Over-Budget Departments
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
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
-- ============================================
-- TASK B1: Variables and DBMS_OUTPUT
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_course_title VARCHAR2(100);
    v_credit_count NUMBER(1);
    v_start_date   DATE := DATE '2024-09-01';
    v_is_heavy     BOOLEAN;
    v_heavy_status VARCHAR2(5);
BEGIN
    -- Pull a real course so the printed values come from the database
    -- rather than being typed in by hand.
    SELECT course_name, credits
    INTO v_course_title, v_credit_count
    FROM COURSES
    WHERE course_id = 101;

    -- BOOLEAN cannot be sent straight to DBMS_OUTPUT, so the flag is
    -- evaluated first and then translated into a printable string.
    v_is_heavy := (v_credit_count >= 3);

    IF v_is_heavy THEN
        v_heavy_status := 'TRUE';
    ELSE
        v_heavy_status := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_title);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credit_count);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task B1: no course found with course_id = 101 - skipped.');
END;
/

-- ============================================
-- TASK B2: %TYPE and Seat Check
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    -- %TYPE binds each variable to the column's own data type, so if the
    -- column width or type changes in the table these follow automatically
    -- and the block still compiles.
    v_name       COURSES.course_name%TYPE;
    v_instructor COURSES.instructor%TYPE;
    v_credits    COURSES.credits%TYPE;
    v_capacity   COURSES.max_students%TYPE;
BEGIN
    -- SELECT INTO moves one row of the query result into the variables.
    SELECT course_name, instructor, credits, max_students
    INTO v_name, v_instructor, v_credits, v_capacity
    FROM COURSES
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_capacity);

    IF v_capacity <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task B2: no course found with course_id = 110 - skipped.');
END;
/

-- ============================================
-- TASK B3: %ROWTYPE and Service Calculation
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    -- %ROWTYPE gives one variable that mirrors the whole row, so a single
    -- SELECT * can replace separate queries for each column.
    v_emp_rec EMPLOYEES%ROWTYPE;
    v_h_year  NUMBER;
    v_service NUMBER;
BEGIN
    SELECT * INTO v_emp_rec
    FROM EMPLOYEES
    WHERE employee_id = 22;

    v_h_year := EXTRACT(YEAR FROM v_emp_rec.hire_date);
    -- MONTHS_BETWEEN returns months including the fraction, so dividing by 12
    -- and applying TRUNC leaves only the completed years.
    v_service := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp_rec.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp_rec.first_name || ' ' || v_emp_rec.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp_rec.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp_rec.salary, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_h_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_service);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task B3: no employee found with employee_id = 22 - skipped.');
END;
/

-- ============================================
-- TASK C1: Employee Commission Checker
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_sal  EMPLOYEES.salary%TYPE;
    v_comm EMPLOYEES.commission_pct%TYPE;
    v_pay  NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_sal, v_comm
    FROM EMPLOYEES
    WHERE employee_id = 1;

    -- commission_pct is NULL for employees who do not earn commission, so
    -- each branch tests it explicitly rather than assuming a value.
    IF v_comm IS NOT NULL AND v_sal > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_comm IS NOT NULL AND v_sal <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_comm IS NULL AND v_sal > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_pay := v_sal + (v_sal * NVL(v_comm, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_pay, 'FM999,999'));
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task C1: no employee found with employee_id = 1 - skipped.');
END;
/

-- ============================================
-- TASK C2: Course Availability Check
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_title    COURSES.course_name%TYPE;
    v_max_cap  COURSES.max_students%TYPE;
    v_enrolled NUMBER;
    v_status   VARCHAR2(60);
BEGIN
    -- Capacity comes from COURSES, the actual headcount from counting
    -- ENROLLMENTS rows, so neither figure is typed in by hand.
    SELECT course_name, max_students INTO v_title, v_max_cap
    FROM COURSES WHERE course_id = 103;

    SELECT COUNT(*) INTO v_enrolled
    FROM ENROLLMENTS WHERE course_id = 103;

    IF v_enrolled < (v_max_cap * 0.5) THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled BETWEEN (v_max_cap * 0.5) AND (v_max_cap * 0.8) THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > (v_max_cap * 0.8) AND v_enrolled < v_max_cap THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_title);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_cap);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task C2: no course found with course_id = 103 - skipped.');
END;
/

-- ============================================
-- TASK C3: Student Age Check
-- ============================================
-- Student: Qketzia Mpole | ID: 29027
-- ============================================
DECLARE
    v_dob    STUDENTS.date_of_birth%TYPE;
    v_joined STUDENTS.enrollment_date%TYPE;
    v_age    NUMBER;
    v_year   NUMBER;
BEGIN
    SELECT date_of_birth, enrollment_date
    INTO v_dob, v_joined
    FROM STUDENTS WHERE student_id = 1020;

   
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

   
    v_year := EXTRACT(YEAR FROM v_joined);
    IF v_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Task C3: no student found with student_id = 1020 - skipped.');
END;
/


