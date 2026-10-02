--Section A
--A1(a).Matching table departments,courses and employees showing the dept name location total and average salary
select d.department_name,d.location,COUNT(e.employee_id) AS number_of_employees ,
NVL(SUM(e.salary),0) AS total_salary ,NVL(ROUND(AVG(e.salary),2),0) AS average_salary ,
(select count(*) from courses c where c.department = d.department_name) AS num_courses
from departments d left join employees e on e.department = d.department_name 
GROUP BY d.department_name ,d.location
ORDER BY total_salary DESC;
--A1(b).list only the departments whose total salary bill is greater than their budget
select d.department_name,d.budget, SUM(e.salary) AS total_salary, 
SUM(e.salary)-d.budget AS amount_over_budget
from departments d JOIN employees e on e.department = d.department_name
GROUP BY d.department_name,d.budget HAVING SUM(e.salary) > d.budget;
