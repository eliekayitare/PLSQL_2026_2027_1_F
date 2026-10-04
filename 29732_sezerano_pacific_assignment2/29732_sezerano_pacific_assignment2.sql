/*
names: sezerano pacifc
id: 29732
database development with pl/sql assignment2
*/
--SECTION A
/*A1  For every department in DEPARTMENTS, show the department name, location,
number of employees, total salary bill, average salary (rounded to 2 decimal places) and the
number of courses the department offers. Match EMPLOYEES.department and
COURSES.department to DEPARTMENTS.department_name. Departments with no
employees or no courses must still appear, showing 0. Use a LEFT JOIN for the employees
and a correlated subquery for the course count, and order the result by total salary bill, highest
first*/
select d.department_name, d.location, count (e.employee_id) as number_of_employees,
nvl(sum(e.salary),0)as total_salary_bill, nvl(round(avg(salary),2),0) as average_salary,
(select count(*) from courses c where c.department=d.department_name) as number_of_courses
from departments d left join employees e on e.department=d.department_name
group by d.department_name,d.location
order by total_salary_bill desc;

/*Using GROUP BY and HAVING, list only the departments whose total salary bill
is greater than their budget, showing department name, budget, total salary bill and the amount
over budget*/
select d.department_name, d.budget, sum(e.salary)as total_salary_bill, SUM(e.salary) - d.budget AS amount_over_budget
from departments d inner join employees e on e.department = d.department_name group by d.department_name, d.budget
having sum(e.salary)>d.budget;

--Section B
/*Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT*/
/*B1*/
set verify off 
set serveroutput on
declare 
-- variable declaretion and initializing value
v_course varchar (50) :='Database Management System';
v_credits number := 4;
v_semester_start date := date '2024-09-01';
v_heavy_course boolean;
begin 
-- the course heavy or not condition
if v_credits >=3 then
v_heavy_course := true;
else
v_heavy_course := false;
end if;
--- printing the value
dbms_output.put_line('the course:' || v_course);
dbms_output.put_line('course credit:' || v_credits);
dbms_output.put_line('semester starting date:' || to_char(v_semester_start, 'dd-mm-yy'));
-- condition to print the heavy_courses
if v_heavy_course then
   dbms_output.put_line('The heavy course: TRUE');
else
   dbms_output.put_line('The heavy course: FALSE');
end if;
end;
/
-- B2 pl/sql program using %type
-- declare variable and initialize the datatype from the colmun in table
declare 
v_course_name courses.course_name%type;
v_instructor courses.instructor%type;
v_credits courses.credits%type;
v_max_student courses.max_students%type;
begin 
-- selecting query 
select course_name, instructor, credits,max_students into
v_course_name, v_instructor, v_credits, v_max_student from courses 
where course_id= 9;
-- print the selected value from courses table
dbms_output.put_line('the course name:' || v_course_name);
dbms_output.put_line('the instructor:' || v_instructor);
dbms_output.put_line('the credits:' || v_credits);
dbms_output.put_line('the max_student:' || v_max_student);
end;
/
-- B3 pl/sql program using %rowtype
declare 
v_employee employees%rowtype;
v_years_worked number;
begin 
--selecting and fetch employees
select * into v_employee from employees where employee_id=23;
-- colculate the year worked
v_years_worked := trunc (months_between (sysdate, v_employee.hire_date)/12);
-- printing the row from table employees 
dbms_output.put_line('full name:'|| v_employee.first_name ||' ' || v_employee.last_name );
dbms_output.put_line('department:'|| v_employee.department);
dbms_output.put_line('salary:'|| v_employee.salary);
dbms_output.put_line('hired_date:'||extract ( year from  v_employee.hire_date) );
dbms_output.put_line('complete year:'|| v_years_worked);
end;
/

-- Section C IF / ELSIF / ELSE Conditions
-- C1 Employee Commission Checker
declare 
--variable declaration using %rowtype
v_employee employees%rowtype;
v_total_earning number;
begin 
--fetch or selecting query 
select * into v_employee from employees where employee_id=1;
-- calculating total pontetial earning using condition 
v_total_earning := v_employee.salary + (v_employee.salary * nvl(v_employee.commission_pct,0));
if v_employee.commission_pct is not null and 
v_employee.salary >80000 then 
dbms_output.put_line ('High-value manager with commission');
elsif v_employee.commission_pct is not null and 
v_employee.salary <=80000 then 
dbms_output.put_line ('Manager with commission, standardtie');
elsif v_employee.commission_pct is null and 
v_employee.salary >90000 then 
dbms_output.put_line ('Senior employee, consider adding acommission incentive');
else 
dbms_output.put_line ('Standard employee profile');
end if;
--print tatal potential earns
dbms_output.put_line ('tatal potential earning:' || v_total_earning);
end;
/
