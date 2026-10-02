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


-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_score    enrollments.score%type;
  v_stored   enrollments.grade%type;
  v_computed varchar2(20);
begin
  select score, grade into v_score, v_stored from enrollments where enrollment_id = 5;

  case
    when v_score is null then v_computed := 'Not yet graded';
    when v_score >= 90 then v_computed := 'A';
    when v_score >= 80 then v_computed := 'B';
    when v_score >= 70 then v_computed := 'C';
    when v_score >= 60 then v_computed := 'D';
    else v_computed := 'F';
  end case;

  dbms_output.put_line('Computed grade: ' || v_computed);

  if nvl(v_stored, 'Not yet graded') = v_computed then
    dbms_output.put_line('Grade match: YES');
  else
    dbms_output.put_line('Grade match: NO (stored ' || nvl(v_stored,'NULL') || ', computed ' || v_computed || ')');
  end if;
end;
/
-- Checked v_score is null first in the searched case since a null score compared with >= would just be null, not true or false, and it would silently skip every branch. Used nvl() again on the stored grade for the same reason as C1, so a null stored grade doesn't break the comparison.

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_dept     departments%rowtype;
  v_building varchar2(40);
begin
  select * into v_dept from departments where department_name = 'Computer Science';

  case v_dept.department_name
    when 'Computer Science' then v_building := 'BLD-CS | ICT Wing';
    when 'Mathematics'      then v_building := 'BLD-MT | Science Wing';
    when 'Business'         then v_building := 'BLD-BS | Commerce Wing';
    when 'Engineering'      then v_building := 'BLD-EN | Technical Wing';
    when 'Psychology'       then v_building := 'BLD-PS | Humanities Wing';
    else                         v_building := 'BLD-GN | General Wing';
  end case;

  dbms_output.put_line('Building: ' || v_building);
  dbms_output.put_line('Budget status: ' ||
    case
      when v_dept.budget > 600000 then 'Well Funded'
      when v_dept.budget >= 400000 then 'Adequately Funded'
      else 'Underfunded'
    end);
end;
/
-- Used a simple case on department_name since it's just matching one column against a fixed list of values, same as the standing column in A3 of assignment 1, and a second case expression dropped straight into the put_line for the budget status instead of a separate if block.

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_emp   employees%rowtype;
  v_rank  number;
  v_title varchar2(30);
begin
  select * into v_emp from employees where employee_id = 14;

  case
    when v_emp.job_title = 'Full Professor'      then v_rank := 1; v_title := 'Senior Academic';
    when v_emp.job_title = 'Associate Professor' then v_rank := 2; v_title := 'Mid Academic';
    when v_emp.job_title = 'Assistant Professor' then v_rank := 3; v_title := 'Junior Academic';
    when v_emp.job_title like '%Developer%' or v_emp.job_title like '%Engineer%'
                                                  then v_rank := 4; v_title := 'Technical Staff';
    when v_emp.job_title like '%Admin%' or v_emp.job_title like '%Coordinator%'
                                                  then v_rank := 5; v_title := 'Administrative Staff';
    else                                               v_rank := 6; v_title := 'General Staff';
  end case;

  dbms_output.put_line('Rank: ' || v_rank || ' (' || v_title || ')');
  dbms_output.put_line('Salary: ' || v_emp.salary);

  if v_rank <= 2 and v_emp.salary < 100000 then
    dbms_output.put_line('Promotion eligible');
  else
    dbms_output.put_line('Not eligible for promotion yet');
  end if;
end;
/
-- Used like with wildcards for the developer/engineer and admin/coordinator titles since those can appear as part of a longer job title, same pattern as the email domain check in A4 of assignment 1, and put the exact academic titles first so they don't accidentally get caught by a like pattern further down.


-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  c_fee_per_credit constant number := 150000;
  v_course_id      courses.course_id%type := 101;
  v_name           courses.course_name%type;
  v_credits        courses.credits%type;
  v_total_credits  number := 0;
  v_total_fee      number := 0;
begin
  loop
    select course_name, credits into v_name, v_credits from courses where course_id = v_course_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_fee     := v_total_credits * c_fee_per_credit;

    dbms_output.put_line('Added: ' || v_name || ' (' || v_credits || ') | Total: ' || v_total_credits || ' credits | RWF ' || v_total_fee);

    exit when v_total_credits >= 15;
    v_course_id := v_course_id + 1;
  end loop;

  dbms_output.put_line('Final total: ' || v_total_credits || ' credits | RWF ' || v_total_fee);
  dbms_output.put_line('Average cost per credit: RWF ' || round(v_total_fee / v_total_credits, 2));
end;
/
-- Used a basic loop with exit when since the number of courses needed isn't known up front, it depends on when the running total reaches 15 credits, which is exactly what exit when is for instead of a fixed-count for loop.

-- ===========================================
-- TASK E2: WHILE Loop - Computer Science Salary Report
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  cursor c_cs is
    select first_name, last_name, salary from employees where department = 'Computer Science' order by salary desc;

  v_first employees.first_name%type;
  v_last  employees.last_name%type;
  v_salary employees.salary%type;

  v_count    number := 0;
  v_total    number := 0;
  v_high     number := 0;
  v_low      number := 0;
  v_top_name varchar2(100);
  v_top_sal  number := -1;
begin
  open c_cs;
  fetch c_cs into v_first, v_last, v_salary;

  while c_cs%found loop
    v_count := v_count + 1;
    v_total := v_total + v_salary;

    if v_salary > 75000 then v_high := v_high + 1; end if;
    if v_salary < 65000 then v_low  := v_low + 1; end if;

    if v_salary > v_top_sal then
      v_top_sal  := v_salary;
      v_top_name := v_first || ' ' || v_last;
    end if;

    fetch c_cs into v_first, v_last, v_salary;
  end loop;
  close c_cs;

  dbms_output.put_line('===== Computer Science Salary Report =====');
  dbms_output.put_line('Total Employees: ' || v_count);
  dbms_output.put_line('Total Salary Bill: RWF ' || v_total);
  dbms_output.put_line('Average Salary: RWF ' || round(v_total / v_count, 2));
  dbms_output.put_line('High Earners (>75k): ' || v_high);
  dbms_output.put_line('Low Earners (<65k): ' || v_low);
  dbms_output.put_line('Highest Paid: ' || v_top_name || ' - RWF ' || v_top_sal);
  dbms_output.put_line('==========================================');
end;
/
-- Used an explicit cursor the same way I'd normally write the select, but with a priming fetch before the while loop and another fetch at the very end of the loop body, since forgetting either one either skips the first row or loops forever. The totals here should match the Computer Science row from A1(a).

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_name    varchar2(100);
  v_gpa     students.gpa%type;
  v_enr     number;
  v_label   varchar2(20);
  v_load    varchar2(20);
  v_printed number := 0;
begin
  for i in 1001..1010 loop
    select first_name || ' ' || last_name, gpa into v_name, v_gpa from students where student_id = i;
    select count(*) into v_enr from enrollments where student_id = i;

    v_label := case
                 when v_gpa >= 3.9 then 'Summa Cum Laude'
                 when v_gpa >= 3.7 then 'Magna Cum Laude'
                 when v_gpa >= 3.5 then 'Cum Laude'
                 when v_gpa >= 3.0 then 'Satisfactory'
                 else 'Probation'
               end;

    v_load := case
                when v_enr <= 1 then 'Under-enrolled'
                when v_enr <= 3 then 'Normal Load'
                else 'Full Load'
              end;

    v_printed := v_printed + 1;
    dbms_output.put_line('ID:' || i || ' | ' || v_name || ' | GPA:' || v_gpa || ' | ' || v_label || ' | ' || v_load);
  end loop;

  dbms_output.put_line('Students printed: ' || v_printed);
end;
/
-- Used a numeric for loop from 1001 to 1010 since the range of student ids is fixed and known up front, unlike E1 and E2 where the stopping point depends on the data. Reused the case-to-bucket-a-number pattern from the standing column in A3 of assignment 1, just twice, once for gpa and once for enrollment count.


-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
-- pay grade ranges I designed, in RWF:
-- grade 1: salary < 50000, grade 2: 50000-64999, grade 3: 65000-79999, grade 4: 80000-94999, grade 5: 95000+
declare
  v_emp        employees%rowtype;
  v_years      number;
  v_status     varchar2(20);
  v_grade      number;
  v_raise      varchar2(30);
  v_proposed   varchar2(30);
  v_colleagues number := 0;
  v_max_sal    number;
  v_earn_more  number := 0;
begin
  select * into v_emp from employees where employee_id = 5;
  v_years := months_between(sysdate, v_emp.hire_date) / 12;

  if v_years < 2 then
    v_status := 'Probationary';
  elsif v_years <= 5 then
    v_status := 'Confirmed';
  else
    v_status := 'Senior Staff';
  end if;

  v_grade := case
               when v_emp.salary < 50000 then 1
               when v_emp.salary < 65000 then 2
               when v_emp.salary < 80000 then 3
               when v_emp.salary < 95000 then 4
               else 5
             end;

  if v_years > 3 and v_emp.salary < 85000 then
    v_raise    := 'Raise recommended';
    v_proposed := 'RWF ' || round(v_emp.salary * 1.10, 2);
  else
    v_raise    := 'No raise due';
    v_proposed := 'N/A';
  end if;

  v_max_sal := v_emp.salary;
  for r in (select salary from employees where department = v_emp.department and employee_id <> v_emp.employee_id) loop
    v_colleagues := v_colleagues + 1;
    if r.salary > v_max_sal then v_max_sal := r.salary; end if;
    if r.salary > v_emp.salary then v_earn_more := v_earn_more + 1; end if;
  end loop;

  dbms_output.put_line('========================================');
  dbms_output.put_line('EMPLOYEE PROFILE REPORT');
  dbms_output.put_line('AUCA Staff Records System');
  dbms_output.put_line('========================================');
  dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
  dbms_output.put_line('Department: ' || v_emp.department);
  dbms_output.put_line('Job Title: ' || v_emp.job_title);
  dbms_output.put_line('Hire Date: ' || to_char(v_emp.hire_date,'DD-MON-YY') || ' | Years of Service: ' || round(v_years,1));
  dbms_output.put_line('Service Status: ' || v_status);
  dbms_output.put_line('----------------------------------------');
  dbms_output.put_line('Salary: RWF ' || v_emp.salary || ' | Pay Grade: ' || v_grade);
  dbms_output.put_line('Raise Status: ' || v_raise);
  dbms_output.put_line('Proposed Salary: ' || v_proposed);
  dbms_output.put_line('----------------------------------------');
  dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
  dbms_output.put_line('Dept. Highest Salary: RWF ' || v_max_sal);
  dbms_output.put_line('Colleagues Earning More: ' || v_earn_more);
  dbms_output.put_line('========================================');
end;
/
-- Combined everything from sections B to E in one block like the task asked: %rowtype plus if/elsif for the service status, a case for the pay grade, and a for loop over a cursor-style subquery for the department summary, excluding Tom himself with employee_id <> v_emp.employee_id so he doesn't count as his own colleague or push up his own "earning more" count.


-- ===========================================
-- TASK G1: SQL version of the E2 report
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select count(*) as total_employees,
sum(salary) as total_salary_bill,
round(avg(salary),2) as average_salary,
count(case when salary > 75000 then 1 end) as high_earners,
count(case when salary < 65000 then 1 end) as low_earners,
max(first_name || ' ' || last_name) keep (dense_rank first order by salary desc) as highest_paid_name,
max(salary) as highest_salary
from employees
where department = 'Computer Science';
-- Used count(case when ...) to get the high and low earner counts in the same pass instead of two separate queries, and keep (dense_rank first order by salary desc) to pull the top earner's name without a second subquery, same spirit as the single multi-aggregate query in B5 of assignment 1.

