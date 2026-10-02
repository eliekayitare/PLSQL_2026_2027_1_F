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



