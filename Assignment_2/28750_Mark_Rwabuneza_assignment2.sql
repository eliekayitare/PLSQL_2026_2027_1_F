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
group by d.department_name, d.location;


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