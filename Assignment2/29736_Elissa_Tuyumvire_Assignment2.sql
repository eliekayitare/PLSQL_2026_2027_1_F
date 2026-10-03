-- SECTION A : SQL Recap

-- ===========================================
-- TASK A1: SQL Recap
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- (a) Department summary report with LEFT JOIN and correlated subquery showing department name, location, number of employees, total salary bill, average salary with a round(2 decimal places) and number of courses each department offers.
select d.department_name,d.location,
       count(e.employee_id) as num_employees,
       NVL(sum(e.salary), 0) as total_salary_bill,
       round(NVL(avg(e.salary), 0), 2) as average_salary,
       (select count(*) from courses c where c.department = d.department_name) AS num_courses
from departments d
left join employees e on d.department_name = e.department
group by d.department_name, d.location, d.budget
order by total_salary_bill desc;

-- (b) Departments where the total salary bill exceeds their budget showing department name, budget, total salary and the amount over budget.
select d.department_name,d.budget,
       sum(e.salary) as total_salary_bill,
       (sum(e.salary) - d.budget) as amount_over_budget
from departments d
join employees e on d.department_name = e.department
group by d.department_name, d.budget
having sum(e.salary) > d.budget;