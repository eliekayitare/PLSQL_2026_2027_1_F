-- ===============================
-- Names: Iribagiza Benitha Laura
-- Student Id: 29594
-- Assignment 2
-- PL/SQL
-- ===============================


-- ================================
-- Section A
-- A1:a. Department overview plus employee and course counts
-- Student:Benitha Laura Iribagiza  ID:29594
Select d.department_name, d.location, Count(distinct e.employee_id) as total_employee,
NVL(Sum(e.salary),0) as total_salary,
Round(NVL(AVG(e.salary),0),2) as average_salary,
(
    Select Count(*)
    from courses c
    where c.department=d.department_name
) as total_courses
From departments d
left join employees e 
on d.department_name=e.department
group by d.department_name,d.location
order by total_salary desc;


-- A1:b. Over budget departments
-- Student: Benitha Laura Iribagiza ID:29594
Select d.department_name, d.budget, Sum(e.salary) as total_salary,
(sum(e.salary) - d.budget) as over_budget
From departments d
join employees e 
on d.department_name=e.department 
Group by d.department_name, d.budget
Having sum(e.salary)>d.budget;