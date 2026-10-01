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