-- ===============================
-- Names: Iribagiza Benitha Laura
-- Student Id: 29594
-- Assignment 2
-- PL/SQL
-- ===============================


-- ================================
-- Section A
-- A1:a. Department overview plus employee and course counts
-- Student:Benitha Laura Iribagiza  ID:29594
Select d.department_name, d.location, Count(distinct e.employee_id) as total_employee,
NVL(Sum(e.salary),0) as total_salary,
Round(NVL(AVG(e.salary),0),2) as average_salary,
(
    Select Count(*)
    from courses c
    where c.department=d.department_name
) as total_courses
From departments d
left join employees e 
on d.department_name=e.department
group by d.department_name,d.location
order by total_salary desc;


-- A1:b. Over budget departments
-- Student: Benitha Laura Iribagiza ID:29594
Select d.department_name, d.budget, Sum(e.salary) as total_salary,
(sum(e.salary) - d.budget) as over_budget
From departments d
join employees e 
on d.department_name=e.department 
Group by d.department_name, d.budget
Having sum(e.salary)>d.budget;


--SECTION B: Variables, TYPE, ROWTYPE and DBMS_OUTPUT
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Iribagiza Benitha Laura ID: 29594

SET SERVEROUTPUT ON;
DECLARE
    v_coursename   VARCHAR2(100) := 'Data Structures';
    v_credits       NUMBER(1)     := 4;
    v_startdate    DATE          := DATE '2024-09-01';
    v_bool      BOOLEAN;
    v_text    VARCHAR2(5);
BEGIN
    v_bool := (v_credits >= 3);
    IF v_bool THEN
        v_text := 'TRUE';
    ELSE
        v_bool := FALSE;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_coursename);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_startdate, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_text);
END;
/



-- TASK B2: SELECT INTO and %TYPE
-- Student: Benitha Laura Iribagiza  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    c_coursename   COURSES.course_name%TYPE;
    c_instructor    COURSES.instructor%TYPE;
    c_credits       COURSES.credits%TYPE;
    c_maxstudents  COURSES.max_students%TYPE;
BEGIN
    
    SELECT course_name, instructor, credits, max_students
    INTO c_coursename, c_instructor, c_credits, c_maxstudents
    FROM COURSES
    WHERE course_id = 110;
    DBMS_OUTPUT.PUT_LINE('Course: ' || c_coursename);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || c_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || c_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || c_maxstudents);
    IF c_maxstudents <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


-- TASK B3: Using %ROWTYPE for Employee Records
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    e_emp EMPLOYEES%ROWTYPE;
    e_hireyear NUMBER;
    e_yearsworked NUMBER;
BEGIN
    
    SELECT *
    INTO e_emp
    FROM EMPLOYEES
    WHERE employee_id = 22;
    e_hireyear := EXTRACT(YEAR FROM e_emp.hire_date);
    e_yearsworked := TRUNC(MONTHS_BETWEEN(SYSDATE, e_emp.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Name: ' || e_emp.first_name || ' ' || e_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || e_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || e_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || e_hireyear);
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || e_yearsworked );
END;
/




