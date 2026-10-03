===========================================
-- TASK A1(a): Department overview (SQL only)
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- LEFT JOIN employees so departments with no employees still appear (counts become 0).
-- Courses are counted in a correlated subquery so they do NOT multiply the employee rows.
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id) AS num_employees,
       NVL(SUM(e.salary), 0)  AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0)  AS avg_salary,
       (SELECT COUNT(*)
          FROM courses c
         WHERE c.department = d.department_name)AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, d.location
ORDER BY total_salary_bill DESC;