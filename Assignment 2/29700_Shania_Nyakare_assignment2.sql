SET SERVEROUTPUT ON;

-- ===========================================
--SECTION A: SQL RECAP
-- TASK A1(a): Department summary with LEFT JOIN
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- left join keeps departments with no employees, nvl turns nulls into 0.
-- course count is a correlated subquery so it is not mixed with the employee join.

select d.department_name, d.location, count(e.employee_id) as num_employees,
nvl(sum(e.salary), 0) as total_salary_bill,
nvl(round(avg(e.salary), 2), 0) as avg_salary,
(select count(*) from courses c where c.department = d.department_name) as num_courses
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;

-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- group by gives one row per department, having filters on the sum
-- (where cannot be used because sum is an aggregate). inner join is fine here
-- since a department with no employees can never be over budget.
select d.department_name, d.budget, sum(e.salary) as total_salary_bill,
sum(e.salary) - d.budget as amount_over_budget
from departments d
join employees e on e.department = d.department_name
group by d.department_name, d.budget
having sum(e.salary) > d.budget;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- four variables printed in a formatted way. put_line cannot print a boolean,
-- so a case converts it to the text TRUE or FALSE.

declare
  v_course varchar2(100) := 'Database Management Systems';
  v_credits number(1) := 4;
  v_start date := date '2024-09-01';
  v_heavy boolean := (v_credits >= 3);
begin
  dbms_output.put_line('Course: ' || v_course);
  dbms_output.put_line('Credits: ' || v_credits);
  dbms_output.put_line('Semester Start: ' || to_char(v_start, 'DD-MON-YY'));
  dbms_output.put_line('Heavy Course: ' || case when v_heavy then 'TRUE' else 'FALSE' end);
end;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- %type copies each column's data type. select into loads the one row of
-- course 110 into the variables. warning prints only if seats are 25 or fewer.

declare
  v_name courses.course_name%type;
  v_instructor courses.instructor%type;
  v_credits courses.credits%type;
  v_max courses.max_students%type;
begin
  select course_name, instructor, credits, max_students
  into v_name, v_instructor, v_credits, v_max
  from courses where course_id = 110;
  dbms_output.put_line('Course: ' || v_name);
  dbms_output.put_line('Instructor: ' || v_instructor);
  dbms_output.put_line('Credits: ' || v_credits);
  dbms_output.put_line('Max students: ' || v_max);
  if v_max <= 25 then
    dbms_output.put_line('Limited seats available!');
  end if;
end;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- r_emp holds the whole employee row. complete years = months between hire date
-- and today divided by 12, trunc drops the decimals.

declare
  r_emp employees%rowtype;
  v_years number;
begin
  select * into r_emp from employees where employee_id = 22;
  v_years := trunc(months_between(sysdate, r_emp.hire_date) / 12);
  dbms_output.put_line('Name: ' || r_emp.first_name || ' ' || r_emp.last_name);
  dbms_output.put_line('Department: ' || r_emp.department);
  dbms_output.put_line('Salary: RWF ' || to_char(r_emp.salary, '999,999'));
  dbms_output.put_line('Hire year: ' || extract(year from r_emp.hire_date));
  dbms_output.put_line('Years worked: ' || v_years);
end;
/

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- if/elsif/else prints exactly one message, conditions are checked top to bottom.
-- nvl makes a null commission count as 0 so the total earnings are never null.

declare
  r_emp employees%rowtype;
  v_total number;
begin
  select * into r_emp from employees where employee_id = 1;
  if r_emp.commission_pct is not null and r_emp.salary > 80000 then
    dbms_output.put_line('High-value manager with commission');
  elsif r_emp.commission_pct is not null then
    dbms_output.put_line('Manager with commission, standard tier');
  elsif r_emp.salary > 90000 then
    dbms_output.put_line('Senior employee, consider adding a commission incentive');
  else
    dbms_output.put_line('Standard employee profile');
  end if;
  v_total := r_emp.salary + (r_emp.salary * nvl(r_emp.commission_pct, 0));
  dbms_output.put_line('Total potential earnings: RWF ' || to_char(v_total, '999,999,999'));
end;
/