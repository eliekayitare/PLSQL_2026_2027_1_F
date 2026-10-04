-- Assignment 2
-- NAMES: Carmel Niyokwizigirwa  
-- ID: 29559
-- ================================

-- Section A: SQL Recap 
-- ====================================
-- A1.
--names: Niyokwizigirwa Carmel 29559
-- a)Department Summary Query
-- --------------------------
select 
    d.department_name,
    d.location,
    count(distinct e.employee_id) as number_of_employees,
    NVL(SUM(e.salary), 0) as total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) as average_salary,
    (select COUNT(*)from COURSES c where c.department = d.department_name) as number_of_courses
from DEPARTMENTS d
left join EMPLOYEES e 
    on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill DESC;

-- A1.
--names: Niyokwizigirwa Carmel 29559
-- b)Department over budget
-- --------------------------

select d.department_name,d.budget,SUM(e.salary) as total_Bill,
SUM(e.salary) - d.budget as amount_over_budget
from departments d
join employees e
    on e.department = d.department_name
group by d.department_name, d.budget
having SUM(e.salary) > d.budget
order by amount_over_budget DESC;

-- Section B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
-- Names: Niyokwizigirwa Carmel 29559
-- ====================================
-- B1. Write an anonymous block that declares and initializes the following variables, then
--prints all four values in a formatted way alter.
-- ------------------------------

set serveroutput on;
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_heavy BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
    v_heavy := v_credits >= 3;
    IF v_heavy THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-RR')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/
-- ===========================================
-- B2: SELECT INTO with %TYPE
-- Student: Niyokwizigirwa Carmel | ID: 29559
-- ===========================================
set serveroutput on;
declare
    v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
begin
    select course_name, instructor, credits, max_students
      into v_course_name, v_instructor, v_credits, v_max_students
      from courses
     where course_id = 110;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Instructor: ' || v_instructor);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Maximum Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        dbms_output.put_line('Limited seats available!');
    END IF;
end;
/
-- ===========================================
-- B3: Employee %ROWTYPE
-- Student: Niyokwizigirwa Carmel | ID: 29559
-- ------------------------------------------
set serveroutput on;
declare
    v_employee employees%ROWTYPE;
    v_years    NUMBER;
begin
    select *
      into v_employee
      from employees
     where employee_id = 22;

    v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    dbms_output.put_line('Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    dbms_output.put_line('Department: ' || v_employee.department);
    dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999'));
    dbms_output.put_line('Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
    dbms_output.put_line('Complete Years Worked: ' || v_years);
end;
/