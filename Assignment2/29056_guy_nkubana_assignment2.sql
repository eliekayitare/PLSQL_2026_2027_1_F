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


-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_emp      employees%rowtype;
  v_message  varchar2(100);
  v_earnings number;
begin
  select * into v_emp from employees where employee_id = 1;

  if v_emp.commission_pct is not null and v_emp.salary > 80000 then
    v_message := 'High-value manager with commission';
  elsif v_emp.commission_pct is not null and v_emp.salary <= 80000 then
    v_message := 'Manager with commission, standard tier';
  elsif v_emp.commission_pct is null and v_emp.salary > 90000 then
    v_message := 'Senior employee, consider adding a commission incentive';
  else
    v_message := 'Standard employee profile';
  end if;

  v_earnings := v_emp.salary + (v_emp.salary * nvl(v_emp.commission_pct, 0));

  dbms_output.put_line(v_message);
  dbms_output.put_line('Total potential earnings: ' || v_earnings);
end;
/
-- Put the commission_pct is not null checks first since comparing a null to anything is never true, and used nvl() on commission_pct the same way I used it on manager_name in C3 of assignment 1, so a null commission doesn't wipe out the whole earnings calculation.

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_name     courses.course_name%type;
  v_max      courses.max_students%type;
  v_enrolled number;
  v_status   varchar2(60);
begin
  select course_name, max_students into v_name, v_max from courses where course_id = 103;

  select count(*) into v_enrolled from enrollments where course_id = 103;

  if v_enrolled >= v_max then
    v_status := 'FULL, enrollment closed';
  elsif v_enrolled < v_max * 0.5 then
    v_status := 'Open, plenty of seats available';
  elsif v_enrolled <= v_max * 0.8 then
    v_status := 'Filling up, limited seats';
  else
    v_status := 'Almost full, enroll soon';
  end if;

  dbms_output.put_line('Course: ' || v_name);
  dbms_output.put_line('Maximum capacity: ' || v_max);
  dbms_output.put_line('Current enrollment: ' || v_enrolled);
  dbms_output.put_line('Status: ' || v_status);
end;
/
-- Counted the enrollments with select count(*) instead of hardcoding a number, same as counting enrollments in B2/B3 of assignment 1. Checked the full condition first so the boundary where enrolled equals max_students doesn't fall through to "almost full" by mistake.

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_stu students%rowtype;
  v_age number;
begin
  select * into v_stu from students where student_id = 1020;

  v_age := trunc(months_between(sysdate, v_stu.date_of_birth) / 12);

  if v_age < 18 then
    dbms_output.put_line('Minor student, parental consent required');
  elsif v_age <= 25 then
    dbms_output.put_line('Traditional student age');
  else
    dbms_output.put_line('Mature student, eligible for the evening program');
  end if;

  if extract(year from v_stu.enrollment_date) = 2023 then
    dbms_output.put_line('First-year cohort (2023)');
  else
    dbms_output.put_line('Joined in ' || extract(year from v_stu.enrollment_date));
  end if;
end;
/
-- Kept the age check and the cohort note as two separate if blocks like the task asked, instead of folding the cohort note into the same elsif chain, so the two pieces of logic don't interfere with each other.



