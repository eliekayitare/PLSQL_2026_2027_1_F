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
