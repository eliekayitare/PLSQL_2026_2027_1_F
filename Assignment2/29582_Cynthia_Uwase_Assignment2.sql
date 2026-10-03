-- TASK A1(a): Department Statistics
-- Student: Cynthia Uwase  ID: 29582

SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (SELECT COUNT(*) FROM COURSES c WHERE c.department = d.department_name) AS num_courses
FROM 
    DEPARTMENTS d
LEFT JOIN 
    EMPLOYEES e ON e.department = d.department_name
GROUP BY 
    d.department_name, 
    d.location
ORDER BY 
    total_salary_bill DESC;

    -- TASK A1(b): Budget vs Salary Bill Check
-- Student: Cynthia Uwase  ID: 29582

SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM 
    DEPARTMENTS d
JOIN 
    EMPLOYEES e ON e.department = d.department_name
GROUP BY 
    d.department_name,
    d.budget
HAVING 
    SUM(e.salary) > d.budget;

    -- TASK B1: Variables and DBMS_OUTPUT
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_course_name COURSES.course_name%TYPE := 'Database Management Systems';
    v_credits     NUMBER(1) := 4;
    v_start_date  DATE := DATE '2024-09-01';
    v_heavy       BOOLEAN := (v_credits >= 3);
    v_heavy_text  VARCHAR2(10);
BEGIN
    IF v_heavy THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- TASK B2: Course Seat Availability Check
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_instructor  COURSES.instructor%TYPE;
    v_credits     COURSES.credits%TYPE;
    v_max_seats   COURSES.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_seats
    FROM COURSES
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_seats);

    IF v_max_seats <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- TASK B3: Employee Service Record
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_emp          EMPLOYEES%ROWTYPE;
    v_hire_year    NUMBER;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 22;

    v_hire_year    := EXTRACT(YEAR FROM v_emp.hire_date);
    v_years_worked := FLOOR(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || v_years_worked || ' complete years');
END;
/

