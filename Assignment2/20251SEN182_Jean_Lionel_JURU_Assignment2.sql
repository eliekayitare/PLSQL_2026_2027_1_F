-- ============================================
-- TASK A1a: SQL recap question
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ============================================
-- grouping employees by department and totaling their salary bill
-- anothe query counting how many courses belong to each department.

select
d.department_name,
d.location,
count(e.employee_id) as num_employees,
NVL(sum(e.salary), 0) as total_salary_bill,
NVL(ROUND(avg(e.salary), 2), 0) as averge_salary,

(select count(*) from courses c where c.department=d.department_name) as courses_num
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;

-- =============================================
-- TASK A1b: SQL recap question
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- =============================================
-- this filters departments whose total salary bill exceeds the budget
-- groups payroll cost by department and compares it with the planned budget.alter

SELECT 
d.department_name,
d.budget,
SUM(e.salary) AS monthly_total_bill,
SUM(e.salary) - d.budget AS over_budget
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;



