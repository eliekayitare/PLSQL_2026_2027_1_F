--Section A:SQL RECAP--

-- TASK A1(a): List some details and use left join and some subqueries
-- Student:Ineza Ange Promise ID:29803
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS total_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,
    (
        SELECT COUNT(*)
        FROM COURSES c
        WHERE c.department = d.department_name
    ) AS total_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- TASK A1(b):List details using group by and having
-- Student: Ineza Ange Promise ID:29803
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;



