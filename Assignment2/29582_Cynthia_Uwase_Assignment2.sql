-- TASK A1(a): Department Statistics
-- Student: Cynthia Uwase  ID: 29582

SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (SELECT COUNT(*) FROM COURSES c WHERE c.department = d.department_name) AS num_courses
FROM 
    DEPARTMENTS d
LEFT JOIN 
    EMPLOYEES e ON e.department = d.department_name
GROUP BY 
    d.department_name, 
    d.location
ORDER BY 
    total_salary_bill DESC;

    -- TASK A1(b): Budget vs Salary Bill Check
-- Student: Cynthia Uwase  ID: 29582

SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM 
    DEPARTMENTS d
JOIN 
    EMPLOYEES e ON e.department = d.department_name
GROUP BY 
    d.department_name,
    d.budget
HAVING 
    SUM(e.salary) > d.budget;