--Section A:SQL RECAP--

-- Task A1(a): List some details and use left join and some subqueries
-- Student:Ineza Ange Promise ID:29803
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS total_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,
    (
        SELECT COUNT(*)
        FROM COURSES c
        WHERE c.department = d.department_name
    ) AS total_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- Task A1(b):List details using group by and having
-- Student: Ineza Ange Promise ID:29803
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


--Section B:Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT --

--Task B1:Declare and initialize variables 
-- Student:Ineza Ange Promise ID:29803
SET SERVEROUTPUT ON;
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_is_heavy BOOLEAN;
    v_heavy_str VARCHAR2(10);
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

--Task B2:Fetch details using %TYPE
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_instructor  COURSES.instructor%TYPE;
    v_credits     COURSES.credits%TYPE;
    v_max_stud    COURSES.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_stud
    FROM COURSES
    WHERE course_id = 110;
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_stud);
    IF v_max_stud <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- Task B3:Print some details using %ROWTYPE
-- Student:Ineza Ange Promise  ID:29803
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
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/


