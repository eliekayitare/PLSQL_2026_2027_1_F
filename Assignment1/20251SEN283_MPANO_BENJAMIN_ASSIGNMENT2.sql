set serveroutput on;
-- ===========================================
-- TASK A1a: SQL Recap
-- Student: Mpano Benjamin | ID: 20251SEN283
-- ===========================================

SELECT 
    d.department_name, 
    d.location,
    COUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary),0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary),2),0) AS average_salary,
    
    (SELECT COUNT(*)
    FROM courses c
    WHERE c.department=d.department_name) AS courses_num

FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1b: SQL Recap
-- Student: Mpano Benjamin | ID: 20251SEN283
-- ===========================================


SELECT 
d.department_name,
d.budget,
SUM(e.salary) AS monthly_total_bill,
SUM(e.salary) - d.budget AS over_budget
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Mpano Benjamin | ID: 20251SEN283
-- ===========================================

declare 

v_course_name varchar(50):= 'Data Structures';
v_credits number := 4;
v_semester_start date := DATE '2024-09-01';
v_heavy_course BOOLEAN;

begin

v_heavy_course := (v_credits >= 3);
dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Semester start: ' || to_char(v_semester_start, 'DD-MON-YY'));
dbms_output.put_line('Heavy course: ' || 
case when v_heavy_course then 'TRUE' else 'FALSE' end);


end;
/


declare 

v_course_name courses.course_name%TYPE;
v_instructor courses.instructor%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;

begin

select course_name, instructor, credits, max_students
into v_course_name, v_instructor, v_credits, v_max_students
from courses 
where course_id=110;

dbms_output.put_line('Course: '||  v_course_name);
dbms_output.put_line('Instructor: '||  v_instructor);
dbms_output.put_line('Credits: '||  v_credits);
dbms_output.put_line('Max students: '||  v_max_students);

if v_max_students <= 25 then
 dbms_output.put_line('Limited seats avilable!');
end if;

end;
/



declare 

v_employee employees%ROWTYPE;
v_years_worked number;

begin

select * into v_employee
from employees 
where employee_id = 22;

dbms_output.put_line('Employee names: ' || v_employee.first_name || ' ' ||  v_employee.last_name);
dbms_output.put_line('Department:  ' || v_employee.department);
dbms_output.put_line('Salary:  ' || v_employee.salary);
dbms_output.put_line('Hire year:  ' || EXTRACT(YEAR FROM v_employee.hire_date));

v_years_worked := trunc(months_between(sysdate, v_employee.hire_date) / 12);
DBMS_OUTPUT.PUT_LINE('Years of Service: ' || v_years_worked);



end;
/



