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