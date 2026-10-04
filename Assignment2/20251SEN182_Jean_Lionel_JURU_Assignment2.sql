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


-- =============================================
-- TASK b1: Variables and DBMS_OUTUPUT
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- =============================================
-- declarint simple variables and printing a course summary using DBMS_OUTPUT.PUT_LINE
-- It shows basic pl/sql, concatenation, and boolean logic.alter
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

-- This section uses anchored data types and a single-row select into to read course values.alter
-- It validates the retrieved now and prints a short status message based on capacity.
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
-- This block fetches an entire employee record and calculates years of service from the hire date.
-- The approach combines ROWTYPE data access with date arithmetic and output formatting.

declare
v_employee employees%rowtype;
v_years_worked number;
begin
select * into v_employee from employees where employee_id=22;

dbms_output.put_line('Employee names: '|| v_employee.first_name || ' ' || v_employee.last_name);
dbms_output.put_line('Department: '|| v_employee.department);
dbms_output.put_line('Salary: '|| v_employee.salary);
dbms_output.put_line('Hire year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
v_years_worked := trunc(months_between(sysdate, v_employee.hire_date) / 12);
DBMS_OUTPUT.PUT_LINE('Years of Service: ' || v_years_worked);

end;
/