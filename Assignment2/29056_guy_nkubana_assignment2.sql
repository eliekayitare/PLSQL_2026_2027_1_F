-- ===========================================
-- TASK A1(a): Department overview
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select d.department_name, d.location,
count(e.employee_id) as num_employees,
nvl(sum(e.salary),0) as total_salary_bill,
nvl(round(avg(e.salary),2),0) as avg_salary,
(select count(*) from courses c where c.department = d.department_name) as num_courses
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;
-- Used a left join from departments to employees so departments with no staff still show up with 0 instead of being dropped, and a correlated subquery to count courses separately so joining both tables together wouldn't multiply the rows and inflate the sums.

-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select d.department_name, d.budget, sum(e.salary) as total_salary_bill, sum(e.salary) - d.budget as amount_over_budget
from departments d
join employees e on e.department = d.department_name
group by d.department_name, d.budget
having sum(e.salary) > d.budget
order by amount_over_budget desc;
-- Used having instead of where since the filter is on the summed salary bill, not a raw column, same idea as B3 in assignment 1.

-- why joining employees and courses straight to departments in one query gives wrong counts:
-- departments has one row per department, but employees has many rows per department and so does courses.
-- joining both at once produces one row per (employee, course) combination, so a department with 10 employees
-- and 4 courses would return 40 rows instead of 1, and sum(salary)/count(employee_id) would count each
-- employee's salary 4 times over. keeping the course count as a separate correlated subquery avoids this.

