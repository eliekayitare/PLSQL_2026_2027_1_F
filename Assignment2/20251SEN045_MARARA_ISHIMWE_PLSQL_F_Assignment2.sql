/* PL/SQL Fundamentals (Variables, Conditions and Loops)*/
/* Names: MARARA Ishimwe */
/* Student_id: 20251SEN045 */
/* Group F */
/* Assignment2 */


/*Section A: SQL Recap */
/* Student: MARARA Ishimwe 20251SEN045 */

/* A1) a) Using left join and correlated subquery we are showing departments theit total salary bill,average salary 
and number of courses they offer using a LEFT JOIN for the employees and correlated subquery for course count and we the order results 
from highest to lowest */

select d.department_name,d.location,count(e.employee_id) as number_of_employment,
nvl(sum(e.salary),0) as total_salary_bill,nvl(round(avg(e.salary),2),0) as average_salary,
(select count(*) from courses c where c.department=d.department_name)as course_count 
from departments d
left join employees e on e.department=d.department_name
left join courses c on  c.department=d.department_name
group by d.department_name,d.location
order by total_salary_bill DESC;

/* A1) b) Showing department name, budget, total salary bill and the amount
over budget we list only the departments whose total salary bill
is greater than their budget,we use group by and having */

select d.department_name,d.budget,sum(e.salary) as total_salary_bill, sum(e.salary) - d.budget as amount_over_budget
from departments d
inner join employees e on e.department=d.department_name
group by d.department_name,d.budget
having sum(e.salary)>d.budget;





