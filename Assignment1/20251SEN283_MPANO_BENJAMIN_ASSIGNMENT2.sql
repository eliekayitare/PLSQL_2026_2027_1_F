-- ===========================================
-- TASK A1: SQL Recap
-- Student: Mpano Benjamin | ID: 20251SEN283
-- ===========================================

SELECT 
    d.department_name, 
    d.location,
    COUUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary),0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary),2),0) AS average_salary,
    
    (SELECT COUNT(*)
    FROM courses c
    WHERE c.department=d.department_name) AS courses

FROM departments d
LEFT JOIN employees e ON e.department = d.department_name,
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

