-- ===========================================
-- TASK A1(a): Department overview
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select d.department_name, d.location,
count(e.employee_id) as num_employees,
nvl(sum(e.salary),0) as total_salary_bill,
nvl(round(avg(e.salary),2),0) as avg_salary,
(select count(*) from courses c where c.department = d.department_name) as num_courses
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;
-- Used a left join from departments to employees so departments with no staff still show up with 0 instead of being dropped, and a correlated subquery to count courses separately so joining both tables together wouldn't multiply the rows and inflate the sums.

-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select d.department_name, d.budget, sum(e.salary) as total_salary_bill, sum(e.salary) - d.budget as amount_over_budget
from departments d
join employees e on e.department = d.department_name
group by d.department_name, d.budget
having sum(e.salary) > d.budget
order by amount_over_budget desc;
-- Used having instead of where since the filter is on the summed salary bill, not a raw column, same idea as B3 in assignment 1.

-- why joining employees and courses straight to departments in one query gives wrong counts:
-- departments has one row per department, but employees has many rows per department and so does courses.
-- joining both at once produces one row per (employee, course) combination, so a department with 10 employees
-- and 4 courses would return 40 rows instead of 1, and sum(salary)/count(employee_id) would count each
-- employee's salary 4 times over. keeping the course count as a separate correlated subquery avoids this.

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_course_name varchar2(100);
  v_credits     number(1) := 4;
  v_sem_start   date := date '2024-09-01';
  v_heavy       boolean;
begin
  select course_name into v_course_name from courses where course_id = 101;

  v_heavy := (v_credits >= 3);

  dbms_output.put_line('Course: ' || v_course_name);
  dbms_output.put_line('Credits: ' || v_credits);
  dbms_output.put_line('Semester Start: ' || to_char(v_sem_start, 'DD-MON-YY'));
  dbms_output.put_line('Heavy Course: ' || case when v_heavy then 'TRUE' else 'FALSE' end);
end;
/
-- dbms_output can't print a boolean directly so I used a case expression to turn it into the text TRUE/FALSE before printing it, same trick as using nvl() in assignment 1 to turn a null into a readable value.


-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_name    courses.course_name%type;
  v_instr   courses.instructor%type;
  v_credits courses.credits%type;
  v_max     courses.max_students%type;
begin
  select course_name, instructor, credits, max_students
  into v_name, v_instr, v_credits, v_max
  from courses
  where course_id = 110;

  dbms_output.put_line('Course: ' || v_name);
  dbms_output.put_line('Instructor: ' || v_instr);
  dbms_output.put_line('Credits: ' || v_credits);
  dbms_output.put_line('Max Students: ' || v_max);

  if v_max <= 25 then
    dbms_output.put_line('Limited seats available!');
  end if;
end;
/
-- Used %type on every variable instead of guessing the data type, so they stay in sync with the actual course_name, instructor, credits and max_students columns.

-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_emp   employees%rowtype;
  v_years number;
begin
  select * into v_emp from employees where employee_id = 22;

  v_years := trunc(months_between(sysdate, v_emp.hire_date) / 12);

  dbms_output.put_line('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  dbms_output.put_line('Department: ' || v_emp.department);
  dbms_output.put_line('Salary: ' || v_emp.salary);
  dbms_output.put_line('Hire Year: ' || extract(year from v_emp.hire_date));
  dbms_output.put_line('Complete years worked: ' || v_years);
end;
/
-- Used employees%rowtype to pull the whole row in one select instead of listing every column, then trunc(months_between(...)/12) to get whole years, same idea as the gpa rounding in assignment 1 but trunc instead of round since a partial year shouldn't count yet.



