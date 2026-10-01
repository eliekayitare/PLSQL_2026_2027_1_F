SET SERVEROUTPUT ON;

-- ===========================================
--SECTION A: SQL RECAP
-- TASK A1(a): Department summary with LEFT JOIN
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
select d.department_name, d.location, count(e.employee_id) as num_employees,
nvl(sum(e.salary), 0) as total_salary_bill,
nvl(round(avg(e.salary), 2), 0) as avg_salary,
(select count(*) from courses c where c.department = d.department_name) as num_courses
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;

