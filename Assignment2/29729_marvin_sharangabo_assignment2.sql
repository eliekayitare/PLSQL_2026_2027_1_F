-- SECTION A : SQL Recap.

--------------------------------------------------------------------------------
-- TASK A1: SQL Recap
-- Student: Marvin Sharangabo   ID: 29729
--------------------------------------------------------------------------------

-- (a) Department summary showing employees count, salary bill, avg salary, and courses
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS Number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS Average_salary,
    (
        SELECT COUNT(*) 
        FROM courses c 
        WHERE c.department = d.department_name
    ) AS num_courses
FROM departments d
LEFT JOIN employees e 
       ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- (b) Departments whose total salary bill exceeds their budget
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM departments d
JOIN employees e 
  ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;