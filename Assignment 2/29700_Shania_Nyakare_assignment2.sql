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


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- enrolled students are counted from enrollments. the ranges go from empty to
-- full, each elsif only runs when the one above it was false.

declare
  v_name courses.course_name%type;
  v_max courses.max_students%type;
  v_enrolled number;
  v_status varchar2(50);
begin
  select course_name, max_students into v_name, v_max from courses where course_id = 103;
  select count(*) into v_enrolled from enrollments where course_id = 103;
  if v_enrolled < v_max * 0.5 then
    v_status := 'Open, plenty of seats available';
  elsif v_enrolled <= v_max * 0.8 then
    v_status := 'Filling up, limited seats';
  elsif v_enrolled < v_max then
    v_status := 'Almost full, enroll soon';
  else
    v_status := 'FULL, enrollment closed';
  end if;
  dbms_output.put_line('Course: ' || v_name);
  dbms_output.put_line('Maximum capacity: ' || v_max);
  dbms_output.put_line('Current enrollment: ' || v_enrolled);
  dbms_output.put_line('Status: ' || v_status);
end;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- age in whole years from date of birth. the cohort note is a separate if,
-- not part of the age chain, as the task asks.

declare
  r_stu students%rowtype;
  v_age number;
  v_year number;
begin
  select * into r_stu from students where student_id = 1020;
  v_age := trunc(months_between(sysdate, r_stu.date_of_birth) / 12);
  dbms_output.put_line(r_stu.first_name || ' ' || r_stu.last_name || ', age ' || v_age);
  if v_age < 18 then
    dbms_output.put_line('Minor student, parental consent required');
  elsif v_age <= 25 then
    dbms_output.put_line('Traditional student age');
  else
    dbms_output.put_line('Mature student, eligible for the evening program');
  end if;
  v_year := extract(year from r_stu.enrollment_date);
  if v_year = 2023 then
    dbms_output.put_line('First-year cohort (2023)');
  else
    dbms_output.put_line('Joined in ' || v_year);
  end if;
end;
/

-- ===========================================
-- TASK D1: Score to Grade (searched CASE)
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- searched case, each when has its own condition. the null check is first because
-- a null compared with >= is never true. nvl on the stored grade avoids a null compare.

declare
  v_score enrollments.score%type;
  v_stored enrollments.grade%type;
  v_computed varchar2(20);
begin
  select score, grade into v_score, v_stored from enrollments where enrollment_id = 5;
  v_computed := case
    when v_score is null then 'Not yet graded'
    when v_score >= 90 then 'A'
    when v_score >= 80 then 'B'
    when v_score >= 70 then 'C'
    when v_score >= 60 then 'D'
    else 'F'
  end;
  if nvl(v_stored, '-') = v_computed then
    dbms_output.put_line('Grade match: YES');
  else
    dbms_output.put_line('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')');
  end if;
end;
/

-- ===========================================
-- TASK D2: Department Building Codes (simple CASE)
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- simple case compares one value (department_name) against each when.
-- the budget status is a case expression written directly inside put_line.

declare
  r_dept departments%rowtype;
  v_code varchar2(40);
begin
  select * into r_dept from departments where department_name = 'Computer Science';
  v_code := case r_dept.department_name
    when 'Computer Science' then 'BLD-CS | ICT Wing'
    when 'Mathematics' then 'BLD-MT | Science Wing'
    when 'Business' then 'BLD-BS | Commerce Wing'
    when 'Engineering' then 'BLD-EN | Technical Wing'
    when 'Psychology' then 'BLD-PS | Humanities Wing'
    else 'BLD-GN | General Wing'
  end;
  dbms_output.put_line('Department: ' || r_dept.department_name);
  dbms_output.put_line('Building code: ' || v_code);
  dbms_output.put_line('Budget status: ' ||
    case when r_dept.budget > 600000 then 'Well Funded'
         when r_dept.budget >= 400000 then 'Adequately Funded'
         else 'Underfunded' end);
end;
/

-- ===========================================
-- TASK D3: Job Title Rank (searched CASE)
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- case statement (not expression) so each branch sets both rank and title.
-- like '%word%' matches titles that only contain Developer, Engineer, Admin or Coordinator.
-- rank 2 or better means the rank number is 2 or lower.

declare
  r_emp employees%rowtype;
  v_rank number;
  v_title varchar2(30);
begin
  select * into r_emp from employees where employee_id = 14;
  case
    when r_emp.job_title = 'Full Professor' then v_rank := 1; v_title := 'Senior Academic';
    when r_emp.job_title = 'Associate Professor' then v_rank := 2; v_title := 'Mid Academic';
    when r_emp.job_title = 'Assistant Professor' then v_rank := 3; v_title := 'Junior Academic';
    when r_emp.job_title like '%Developer%' or r_emp.job_title like '%Engineer%' then v_rank := 4; v_title := 'Technical Staff';
    when r_emp.job_title like '%Admin%' or r_emp.job_title like '%Coordinator%' then v_rank := 5; v_title := 'Administrative Staff';
    else v_rank := 6; v_title := 'General Staff';
  end case;
  dbms_output.put_line('Employee: ' || r_emp.first_name || ' ' || r_emp.last_name);
  dbms_output.put_line('Job title: ' || r_emp.job_title);
  dbms_output.put_line('Rank: ' || v_rank || ' (' || v_title || ')');
  dbms_output.put_line('Salary: RWF ' || to_char(r_emp.salary, '999,999'));
  if v_rank <= 2 and r_emp.salary < 100000 then
    dbms_output.put_line('Promotion eligible');
  else
    dbms_output.put_line('Not eligible for promotion yet');
  end if;
end;
/

-- ===========================================
-- TASK E1: Basic LOOP, Tuition Fee Calculator
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- each pass reads one course starting at 101, adds its credits to the running total
-- and recalculates the fee. exit when 15 credits or more is reached.

declare
  c_rate constant number := 150000;
  v_id courses.course_id%type := 101;
  v_name courses.course_name%type;
  v_credits courses.credits%type;
  v_total_credits number := 0;
  v_total_fee number := 0;
begin
  loop
    select course_name, credits into v_name, v_credits from courses where course_id = v_id;
    v_total_credits := v_total_credits + v_credits;
    v_total_fee := v_total_credits * c_rate;
    dbms_output.put_line('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
      v_total_credits || ' credits | RWF ' || to_char(v_total_fee, 'FM999,999,999'));
    exit when v_total_credits >= 15;
    v_id := v_id + 1;
  end loop;
  dbms_output.put_line('Final total: ' || v_total_credits || ' credits | RWF ' || to_char(v_total_fee, 'FM999,999,999'));
  dbms_output.put_line('Average cost per credit: RWF ' || to_char(v_total_fee / v_total_credits, 'FM999,999,999'));
end;
/

-- ===========================================
-- TASK E2: WHILE Loop, Department Salary Report
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- explicit cursor over Computer Science employees. first fetch is before the loop
-- so %found is set, the next fetch is at the end of the loop body.
-- nullif avoids division by zero in the average.

declare
  cursor c_cs is select first_name, last_name, salary from employees where department = 'Computer Science';
  r_emp c_cs%rowtype;
  v_count number := 0;
  v_total number := 0;
  v_high number := 0;
  v_low number := 0;
  v_max_sal employees.salary%type := 0;
  v_max_name varchar2(100);
begin
  open c_cs;
  fetch c_cs into r_emp;
  while c_cs%found loop
    v_count := v_count + 1;
    v_total := v_total + r_emp.salary;
    if r_emp.salary > 75000 then v_high := v_high + 1; end if;
    if r_emp.salary < 65000 then v_low := v_low + 1; end if;
    if r_emp.salary > v_max_sal then
      v_max_sal := r_emp.salary;
      v_max_name := r_emp.first_name || ' ' || r_emp.last_name;
    end if;
    fetch c_cs into r_emp;
  end loop;
  close c_cs;
  dbms_output.put_line('===== Computer Science Salary Report =====');
  dbms_output.put_line('Total Employees: ' || v_count);
  dbms_output.put_line('Total Salary Bill: RWF ' || to_char(v_total, 'FM999,999,999'));
  dbms_output.put_line('Average Salary: RWF ' || to_char(round(v_total / nullif(v_count, 0), 2), 'FM999,999,990.00'));
  dbms_output.put_line('High Earners (>75k): ' || v_high);
  dbms_output.put_line('Low Earners (<65k): ' || v_low);
  dbms_output.put_line('Highest Paid: ' || v_max_name || ' - RWF ' || to_char(v_max_sal, 'FM999,999,999'));
  dbms_output.put_line('==========================================');
end;
/

-- ===========================================
-- TASK E3: FOR Loop, Academic Performance Table
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- numeric for loop over ids 1001 to 1010. inner begin/exception block skips ids that
-- do not exist. two case expressions give the label and the load, rpad lines up
-- the columns, counters track how many students got each label.

declare
  v_name varchar2(100);
  v_gpa students.gpa%type;
  v_enr number;
  v_label varchar2(20);
  v_load varchar2(20);
  v_printed number := 0;
  v_summa number := 0;
  v_magna number := 0;
  v_cum number := 0;
  v_sat number := 0;
  v_prob number := 0;
begin
  for i in 1001 .. 1010 loop
    begin
      select first_name || ' ' || last_name, gpa into v_name, v_gpa from students where student_id = i;
      select count(*) into v_enr from enrollments where student_id = i;
      v_label := case when v_gpa >= 3.9 then 'Summa Cum Laude'
                      when v_gpa >= 3.7 then 'Magna Cum Laude'
                      when v_gpa >= 3.5 then 'Cum Laude'
                      when v_gpa >= 3.0 then 'Satisfactory'
                      else 'Probation' end;
      v_load := case when v_enr <= 1 then 'Under-enrolled'
                     when v_enr <= 3 then 'Normal Load'
                     else 'Full Load' end;
      dbms_output.put_line('ID:' || i || ' | ' || rpad(v_name, 16) || ' | GPA:' || v_gpa ||
        ' | ' || rpad(v_label, 18) || ' | ' || v_load);
      v_printed := v_printed + 1;
      case v_label
        when 'Summa Cum Laude' then v_summa := v_summa + 1;
        when 'Magna Cum Laude' then v_magna := v_magna + 1;
        when 'Cum Laude' then v_cum := v_cum + 1;
        when 'Satisfactory' then v_sat := v_sat + 1;
        else v_prob := v_prob + 1;
      end case;
    exception
      when no_data_found then null;
    end;
  end loop;
  dbms_output.put_line('Students printed: ' || v_printed);
  dbms_output.put_line('Summa: ' || v_summa || ' | Magna: ' || v_magna || ' | Cum Laude: ' || v_cum ||
    ' | Satisfactory: ' || v_sat || ' | Probation: ' || v_prob);
end;
/

-- ===========================================
-- TASK F1: Employee Profile Report 
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- step 1 profile and service status, step 2 pay grade and raise check,
-- step 3 department summary with a for loop, step 4 formatted report.
-- pay grade ranges (RWF): below 40,000 = 1, 40,000-59,999 = 2, 60,000-79,999 = 3,
-- 80,000-99,999 = 4, 100,000 and above = 5.
-- the highest salary starts at Tom's own salary so he is counted in the maximum.

declare
  r_emp employees%rowtype;
  v_years number;
  v_status varchar2(20);
  v_grade number;
  v_raise varchar2(30);
  v_proposed varchar2(20);
  v_colleagues number := 0;
  v_max_sal employees.salary%type;
  v_higher number := 0;
begin
  select * into r_emp from employees where employee_id = 5;
  v_years := months_between(sysdate, r_emp.hire_date) / 12;
  if v_years < 2 then
    v_status := 'Probationary';
  elsif v_years <= 5 then
    v_status := 'Confirmed';
  else
    v_status := 'Senior Staff';
  end if;

  v_grade := case when r_emp.salary < 40000 then 1
                  when r_emp.salary < 60000 then 2
                  when r_emp.salary < 80000 then 3
                  when r_emp.salary < 100000 then 4
                  else 5 end;
  if v_years > 3 and r_emp.salary < 85000 then
    v_raise := 'Raise recommended';
    v_proposed := to_char(r_emp.salary * 1.10, 'FM999,999');
  else
    v_raise := 'No raise due';
    v_proposed := 'N/A';
  end if;

  v_max_sal := r_emp.salary;
  for c in (select employee_id, salary from employees
            where department = r_emp.department and employee_id <> r_emp.employee_id) loop
    v_colleagues := v_colleagues + 1;
    if c.salary > v_max_sal then v_max_sal := c.salary; end if;
    if c.salary > r_emp.salary then v_higher := v_higher + 1; end if;
  end loop;

  dbms_output.put_line('========================================');
  dbms_output.put_line('   EMPLOYEE PROFILE REPORT');
  dbms_output.put_line('   AUCA Staff Records System');
  dbms_output.put_line('========================================');
  dbms_output.put_line('Employee: ' || r_emp.first_name || ' ' || r_emp.last_name || ' (ID: ' || r_emp.employee_id || ')');
  dbms_output.put_line('Department: ' || r_emp.department);
  dbms_output.put_line('Job Title: ' || r_emp.job_title);
  dbms_output.put_line('Hire Date: ' || to_char(r_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || to_char(v_years, 'FM990.0'));
  dbms_output.put_line('Service Status: ' || v_status);
  dbms_output.put_line('----------------------------------------');
  dbms_output.put_line('Salary: RWF ' || to_char(r_emp.salary, 'FM999,999') || ' | Pay Grade: ' || v_grade);
  dbms_output.put_line('Raise Status: ' || v_raise);
  dbms_output.put_line('Proposed Salary: RWF ' || v_proposed);
  dbms_output.put_line('----------------------------------------');
  dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
  dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_max_sal, 'FM999,999'));
  dbms_output.put_line('Colleagues Earning More: ' || v_higher);
  dbms_output.put_line('========================================');
end;
/

-- ===========================================
-- TASK G1: Plain SQL version of the E2 report
-- Student: Nyakare Shania | ID: 29700
-- ===========================================
-- sum(case ...) counts rows matching a condition. keep (dense_rank last order by salary)
-- returns the name of the highest paid row, so no loop is needed.

select count(*) as total_employees, sum(salary) as total_salary_bill,
round(avg(salary), 2) as avg_salary,
sum(case when salary > 75000 then 1 else 0 end) as high_earners,
sum(case when salary < 65000 then 1 else 0 end) as low_earners,
max(first_name || ' ' || last_name) keep (dense_rank last order by salary) as highest_paid,
max(salary) as highest_salary
from employees where department = 'Computer Science';