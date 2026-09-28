-- by Mark Rwabuneza(28750)

--  ===========================================
-- TASK A: SQL recap 
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================ 


-- A1 (a)
select 
    d.department_name,
    d.location,
    count(e.employee_id) as number_of_employees,
    nvl(sum(e.salary), 0) as total_salary,
    nvl(round(avg(e.salary), 2), 0) as average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS course_count
from departments d
left join employees e on d.department_name = e.department
group by d.department_name, d.location
order by total_salary desc;


-- A1 (b)
select 
    d.department_name,
    d.budget,
    nvl(sum(e.salary), 0) as total_salary,
    nvl(sum(e.salary), 0) - nvl(d.budget, 0) as budget_over
from departments d
left join employees e on d.department_name = e.department
group by d.department_name, d.budget
having nvl(sum(e.salary), 0) > nvl(d.budget, 0);



--  ===========================================
-- TASK B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- B1
declare
    v_course_name varchar2(50) := 'Database Management Systems';
    v_credits number(1) := 4;
    v_semester_start_date date := date '2024-09-01';
    v_is_heavy boolean := (v_credits >= 3);
    v_heavy_text varchar2(5);
begin
    if v_is_heavy then
        v_heavy_text := 'TRUE';
    else
        v_heavy_text := 'FALSE';
    end if;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Semester Start: ' || v_semester_start_date);
    dbms_output.put_line('Is Heavy: ' || v_heavy_text);
end;
/


-- B2
declare
    v_course_name courses.course_name%type;
    v_instructor_name courses.instructor%type;
    v_credits courses.credits%type;
    v_max_students courses.max_students%type;
begin
    select
        course_name,
        instructor,
        credits,
        max_students
    into
        v_course_name,
        v_instructor_name,
        v_credits,
        v_max_students
    from courses
    where course_id = 101;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Instructor: ' || v_instructor_name);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Max students: ' || v_max_students);

    if v_max_students <= 25 then
        dbms_output.put_line('Limited seats available!');
    end if;
end;
/


-- B3
declare
    v_emp employees%rowtype;
    v_hire_year number;
    v_years_worked number;
begin
    select *
    into v_emp
    from employees
    where employee_id = 22;

    v_hire_year := extract(year from v_emp.hire_date);
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Completed Years Worked: ' || v_years_worked);
end;
/


--  ===========================================
-- TASK C: IF / ELSIF / ELSE Conditions
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- C1