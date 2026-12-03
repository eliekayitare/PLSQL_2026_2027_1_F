-- =====================================================================
-- INSY 8311 - Database Development with PL/SQL
-- Assignment 2: PL/SQL Fundamentals (Variables, Conditions and Loops)
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================
set serveroutput on
set linesize 200
set pagesize 100


-- ===========================================
-- TASK A1 (a): Department summary
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
-- left join keeps departments with no employees (count = 0, nvl turns
-- the null sum / average into 0). the course count is a correlated
-- subquery, so it is counted per department and is not multiplied by
-- the employee rows of the join.
select d.department_name,
d.location,
count(e.employee_id) as num_employees,
nvl(sum(e.salary), 0) as total_salary_bill,
nvl(round(avg(e.salary), 2), 0) as avg_salary,
(select count(*)
from courses c
where c.department = d.department_name) as num_courses
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;


-- ===========================================
-- TASK A1 (b): Departments over budget
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
-- group by department, then having keeps only the groups whose total
-- salary bill is greater than the budget.
select d.department_name,
d.budget,
sum(e.salary) as total_salary_bill,
sum(e.salary) - d.budget as amount_over_budget
from departments d
join employees e on e.department = d.department_name
group by d.department_name, d.budget
having sum(e.salary) > d.budget
order by amount_over_budget desc;


-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_course_name varchar2(100);               -- name of a course from courses
v_credits number(1) := 4;                  -- credits between 1 and 5
v_semester_start date := date '2024-09-01';
v_heavy_course boolean;                    -- true when credits >= 3
begin
-- take the first course of the table (the lowest course_id)
select course_name into v_course_name
from courses
where course_id = (select min(course_id) from courses);

-- a boolean can be set directly from a condition
v_heavy_course := v_credits >= 3;

dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Semester Start: ' || to_char(v_semester_start, 'DD-MON-YY'));
-- dbms_output cannot print a boolean, so it is turned into text with case
dbms_output.put_line('Heavy Course: ' || case when v_heavy_course then 'TRUE' else 'FALSE' end);
end;
/


-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
-- %type gives each variable the data type of its column
v_course_name courses.course_name%type;
v_instructor courses.instructor%type;
v_credits courses.credits%type;
v_max_students courses.max_students%type;
begin
select course_name, instructor, credits, max_students
into v_course_name, v_instructor, v_credits, v_max_students
from courses
where course_id = 110;

dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Instructor: ' || v_instructor);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Max Students: ' || v_max_students);

-- extra message for small courses
if v_max_students <= 25 then
dbms_output.put_line('Limited seats available!');
end if;
end;
/


-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_emp employees%rowtype;              -- one variable for the whole row
v_years_worked number;
begin
select * into v_emp
from employees
where employee_id = 22;

-- complete years = whole years between the hire date and today
v_years_worked := trunc(months_between(sysdate, v_emp.hire_date) / 12);

dbms_output.put_line('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Salary: RWF ' || to_char(v_emp.salary, 'FM999,999,999'));
dbms_output.put_line('Hire Year: ' || extract(year from v_emp.hire_date));
dbms_output.put_line('Complete Years Worked: ' || v_years_worked);
end;
/


-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_first_name employees.first_name%type;
v_last_name employees.last_name%type;
v_salary employees.salary%type;
v_commission employees.commission_pct%type;
v_total_earnings number;
begin
select first_name, last_name, salary, commission_pct
into v_first_name, v_last_name, v_salary, v_commission
from employees
where employee_id = 1;

dbms_output.put_line('Employee: ' || v_first_name || ' ' || v_last_name);

-- the conditions are checked from top to bottom; only one message prints
if v_commission is not null and v_salary > 80000 then
dbms_output.put_line('High-value manager with commission');
elsif v_commission is not null and v_salary <= 80000 then
dbms_output.put_line('Manager with commission, standard tier');
elsif v_commission is null and v_salary > 90000 then
dbms_output.put_line('Senior employee, consider adding a commission incentive');
else
dbms_output.put_line('Standard employee profile');
end if;

-- nvl turns a missing commission into 0
v_total_earnings := v_salary + (v_salary * nvl(v_commission, 0));
dbms_output.put_line('Total Potential Earnings: RWF ' || to_char(v_total_earnings, 'FM999,999,990.00'));
end;
/


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_course_name courses.course_name%type;
v_max_students courses.max_students%type;
v_enrolled number;
v_status varchar2(50);
begin
select course_name, max_students
into v_course_name, v_max_students
from courses
where course_id = 103;

-- current enrollment = number of rows for the course in enrollments
select count(*) into v_enrolled
from enrollments
where course_id = 103;

-- checked from the lowest band up, so each band only needs its upper limit
if v_enrolled < v_max_students * 0.5 then
v_status := 'Open, plenty of seats available';
elsif v_enrolled <= v_max_students * 0.8 then
v_status := 'Filling up, limited seats';
elsif v_enrolled < v_max_students then
v_status := 'Almost full, enroll soon';
else
v_status := 'FULL, enrollment closed';
end if;

dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Maximum Capacity: ' || v_max_students);
dbms_output.put_line('Current Enrollment: ' || v_enrolled);
dbms_output.put_line('Status: ' || v_status);
end;
/


-- ===========================================
-- TASK C3: Student Age Check
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_first_name students.first_name%type;
v_last_name students.last_name%type;
v_dob students.date_of_birth%type;
v_enrollment_date students.enrollment_date%type;
v_age number;
begin
select first_name, last_name, date_of_birth, enrollment_date
into v_first_name, v_last_name, v_dob, v_enrollment_date
from students
where student_id = 1020;

-- age in whole years
v_age := trunc(months_between(sysdate, v_dob) / 12);

dbms_output.put_line('Student: ' || v_first_name || ' ' || v_last_name);
dbms_output.put_line('Age: ' || v_age);

-- first if: age group
if v_age < 18 then
dbms_output.put_line('Minor student, parental consent required');
elsif v_age <= 25 then
dbms_output.put_line('Traditional student age');
else
dbms_output.put_line('Mature student, eligible for the evening program');
end if;

-- second, separate if: enrollment year
if extract(year from v_enrollment_date) = 2023 then
dbms_output.put_line('First-year cohort (2023)');
else
dbms_output.put_line('Joined in ' || extract(year from v_enrollment_date));
end if;
end;
/


-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_score enrollments.score%type;
v_stored_grade enrollments.grade%type;
v_computed_grade varchar2(20);
begin
select score, grade into v_score, v_stored_grade
from enrollments
where enrollment_id = 5;

-- searched case statement: each when has its own condition
case
when v_score is null then v_computed_grade := 'Not yet graded';
when v_score >= 90 then v_computed_grade := 'A';
when v_score >= 80 then v_computed_grade := 'B';
when v_score >= 70 then v_computed_grade := 'C';
when v_score >= 60 then v_computed_grade := 'D';
else v_computed_grade := 'F';
end case;

dbms_output.put_line('Score: ' || nvl(to_char(v_score), 'NULL'));
dbms_output.put_line('Computed Grade: ' || v_computed_grade);

-- nvl makes a null stored grade comparable
if nvl(v_stored_grade, '-') = v_computed_grade then
dbms_output.put_line('Grade match: YES');
else
dbms_output.put_line('Grade match: NO (stored ' || nvl(v_stored_grade, 'NULL')
|| ', computed ' || v_computed_grade || ')');
end if;
end;
/


-- ===========================================
-- TASK D2: Department Building Codes
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_dept departments%rowtype;
v_building varchar2(50);
begin
select * into v_dept
from departments
where department_name = 'Computer Science';

-- simple case: one selector (department_name) compared with each value
case v_dept.department_name
when 'Computer Science' then v_building := 'BLD-CS | ICT Wing';
when 'Mathematics' then v_building := 'BLD-MT | Science Wing';
when 'Business' then v_building := 'BLD-BS | Commerce Wing';
when 'Engineering' then v_building := 'BLD-EN | Technical Wing';
when 'Psychology' then v_building := 'BLD-PS | Humanities Wing';
else v_building := 'BLD-GN | General Wing';
end case;

dbms_output.put_line('Department: ' || v_dept.department_name);
dbms_output.put_line('Building: ' || v_building);
dbms_output.put_line('Budget: RWF ' || to_char(v_dept.budget, 'FM999,999,999'));
-- case expression inside put_line for the budget status
dbms_output.put_line('Budget Status: ' ||
case
when v_dept.budget > 600000 then 'Well Funded'
when v_dept.budget >= 400000 then 'Adequately Funded'
else 'Underfunded'
end);
end;
/


-- ===========================================
-- TASK D3: Job Title Rank
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_first_name employees.first_name%type;
v_last_name employees.last_name%type;
v_job_title employees.job_title%type;
v_salary employees.salary%type;
v_rank_no number(1);
v_rank_title varchar2(30);
begin
select first_name, last_name, job_title, salary
into v_first_name, v_last_name, v_job_title, v_salary
from employees
where employee_id = 14;

-- searched case: exact titles first, then like for titles that contain a word
case
when v_job_title = 'Full Professor' then
v_rank_no := 1; v_rank_title := 'Senior Academic';
when v_job_title = 'Associate Professor' then
v_rank_no := 2; v_rank_title := 'Mid Academic';
when v_job_title = 'Assistant Professor' then
v_rank_no := 3; v_rank_title := 'Junior Academic';
when v_job_title like '%Developer%' or v_job_title like '%Engineer%' then
v_rank_no := 4; v_rank_title := 'Technical Staff';
when v_job_title like '%Admin%' or v_job_title like '%Coordinator%' then
v_rank_no := 5; v_rank_title := 'Administrative Staff';
else
v_rank_no := 6; v_rank_title := 'General Staff';
end case;

dbms_output.put_line('Employee: ' || v_first_name || ' ' || v_last_name);
dbms_output.put_line('Job Title: ' || v_job_title);
dbms_output.put_line('Rank: ' || v_rank_no || ' - ' || v_rank_title);
dbms_output.put_line('Salary: RWF ' || to_char(v_salary, 'FM999,999,999'));

-- rank 2 or better means rank number 1 or 2
if v_rank_no <= 2 and v_salary < 100000 then
dbms_output.put_line('Promotion eligible');
else
dbms_output.put_line('Not eligible for promotion yet');
end if;
end;
/


-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
c_fee_per_credit constant number := 150000;   -- rwf per credit
v_course_id courses.course_id%type := 101;    -- first course
v_course_name courses.course_name%type;
v_credits courses.credits%type;
v_total_credits number := 0;
v_total_tuition number := 0;
begin
loop
-- read the current course
select course_name, credits into v_course_name, v_credits
from courses
where course_id = v_course_id;

-- running totals
v_total_credits := v_total_credits + v_credits;
v_total_tuition := v_total_credits * c_fee_per_credit;

dbms_output.put_line('Added: ' || v_course_name || ' (' || v_credits || ')'
|| ' | Total: ' || v_total_credits || ' credits'
|| ' | RWF ' || to_char(v_total_tuition, 'FM999,999,999'));

-- stop when 15 credits or more are reached
exit when v_total_credits >= 15;

-- next course in course_id order (null when there is none left)
select min(course_id) into v_course_id
from courses
where course_id > v_course_id;
exit when v_course_id is null;
end loop;

dbms_output.put_line('Final Total: ' || v_total_credits || ' credits | RWF '
|| to_char(v_total_tuition, 'FM999,999,999'));
dbms_output.put_line('Average Cost per Credit: RWF '
|| to_char(v_total_tuition / v_total_credits, 'FM999,999,999'));
end;
/


-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
-- explicit cursor over the computer science employees
cursor c_emp is
select first_name, last_name, salary
from employees
where department = 'Computer Science';

r_emp c_emp%rowtype;
v_count number := 0;
v_total_salary number := 0;
v_high number := 0;
v_low number := 0;
v_top_name varchar2(100);
v_top_salary employees.salary%type := 0;
begin
open c_emp;
fetch c_emp into r_emp;              -- first row before the loop

-- the while loop runs as long as the last fetch found a row
while c_emp%found loop
v_count := v_count + 1;
v_total_salary := v_total_salary + r_emp.salary;

if r_emp.salary > 75000 then
v_high := v_high + 1;
elsif r_emp.salary < 65000 then
v_low := v_low + 1;
end if;

-- keep the highest-paid employee seen so far
if r_emp.salary > v_top_salary then
v_top_salary := r_emp.salary;
v_top_name := r_emp.first_name || ' ' || r_emp.last_name;
end if;

fetch c_emp into r_emp;          -- next row
end loop;
close c_emp;

dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_count);
dbms_output.put_line('Total Salary Bill: RWF ' || to_char(v_total_salary, 'FM999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || to_char(round(v_total_salary / v_count, 2), 'FM999,999,990.00'));
dbms_output.put_line('High Earners (>75k): ' || v_high);
dbms_output.put_line('Low Earners (<65k): ' || v_low);
dbms_output.put_line('Highest Paid: ' || v_top_name || ' - RWF ' || to_char(v_top_salary, 'FM999,999,999'));
dbms_output.put_line('==========================================');
end;
/


-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_name varchar2(100);
v_gpa students.gpa%type;
v_enrollments number;
v_label varchar2(20);
v_load varchar2(20);
v_printed number := 0;
v_summa number := 0;
v_magna number := 0;
v_cum number := 0;
v_satisfactory number := 0;
v_probation number := 0;
begin
-- numeric for loop: i takes the values 1001 to 1010
for i in 1001 .. 1010 loop
begin
select first_name || ' ' || last_name, gpa
into v_name, v_gpa
from students
where student_id = i;

select count(*) into v_enrollments
from enrollments
where student_id = i;

-- first case: performance label from the gpa
v_label := case
when v_gpa >= 3.9 then 'Summa Cum Laude'
when v_gpa >= 3.7 then 'Magna Cum Laude'
when v_gpa >= 3.5 then 'Cum Laude'
when v_gpa >= 3.0 then 'Satisfactory'
else 'Probation'
end;

-- second case: course load from the number of enrollments
v_load := case
when v_enrollments <= 1 then 'Under-enrolled'
when v_enrollments <= 3 then 'Normal Load'
else 'Full Load'
end;

-- count per label
case v_label
when 'Summa Cum Laude' then v_summa := v_summa + 1;
when 'Magna Cum Laude' then v_magna := v_magna + 1;
when 'Cum Laude' then v_cum := v_cum + 1;
when 'Satisfactory' then v_satisfactory := v_satisfactory + 1;
else v_probation := v_probation + 1;
end case;

dbms_output.put_line('ID:' || i || ' | ' || rpad(v_name, 16)
|| '| GPA:' || rpad(to_char(v_gpa), 4) || ' | ' || rpad(v_label, 18)
|| ' | ' || v_load);
v_printed := v_printed + 1;
exception
when no_data_found then
null;                     -- an id that does not exist is skipped
end;
end loop;

dbms_output.put_line('Students printed: ' || v_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa);
dbms_output.put_line('Magna Cum Laude: ' || v_magna);
dbms_output.put_line('Cum Laude: ' || v_cum);
dbms_output.put_line('Satisfactory: ' || v_satisfactory);
dbms_output.put_line('Probation: ' || v_probation);
end;
/


-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
declare
v_emp employees%rowtype;
v_years number;
v_service_status varchar2(20);
v_pay_grade number(1);
v_raise_status varchar2(30);
v_proposed_salary number;
v_colleagues number := 0;
v_dept_highest employees.salary%type := 0;
v_earn_more number := 0;
begin
-- step 1: profile
select * into v_emp
from employees
where employee_id = 5;

v_years := months_between(sysdate, v_emp.hire_date) / 12;

if v_years < 2 then
v_service_status := 'Probationary';
elsif v_years <= 5 then
v_service_status := 'Confirmed';
else
v_service_status := 'Senior Staff';
end if;

-- step 2: salary analysis
-- pay grade ranges (my design):
-- grade 1: 120,000 and above
-- grade 2: 100,000 to 119,999
-- grade 3:  85,000 to  99,999
-- grade 4:  70,000 to  84,999
-- grade 5:  below 70,000
v_pay_grade := case
when v_emp.salary >= 120000 then 1
when v_emp.salary >= 100000 then 2
when v_emp.salary >= 85000 then 3
when v_emp.salary >= 70000 then 4
else 5
end;

if v_years > 3 and v_emp.salary < 85000 then
v_raise_status := 'Raise recommended';
v_proposed_salary := v_emp.salary * 1.10;
else
v_raise_status := 'No raise due';
v_proposed_salary := v_emp.salary;   -- unchanged
end if;

-- step 3: department summary with a for loop over the department
for r in (select employee_id, salary
from employees
where department = v_emp.department)
loop
-- highest salary of the whole department
if r.salary > v_dept_highest then
v_dept_highest := r.salary;
end if;

-- colleagues = everyone except tom
if r.employee_id <> v_emp.employee_id then
v_colleagues := v_colleagues + 1;
if r.salary > v_emp.salary then
v_earn_more := v_earn_more + 1;
end if;
end if;
end loop;

-- step 4: report
dbms_output.put_line('========================================');
dbms_output.put_line('EMPLOYEE PROFILE REPORT');
dbms_output.put_line('AUCA Staff Records System');
dbms_output.put_line('========================================');
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name
|| ' (ID: ' || v_emp.employee_id || ')');
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Hire Date: ' || to_char(v_emp.hire_date, 'DD-MON-YY')
|| ' | Years of Service: ' || to_char(v_years, 'FM990.0'));
dbms_output.put_line('Service Status: ' || v_service_status);
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Salary: RWF ' || to_char(v_emp.salary, 'FM999,999')
|| ' | Pay Grade: ' || v_pay_grade);
dbms_output.put_line('Raise Status: ' || v_raise_status);
dbms_output.put_line('Proposed Salary: RWF ' || to_char(v_proposed_salary, 'FM999,999'));
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_dept_highest, 'FM999,999'));
dbms_output.put_line('Colleagues Earning More: ' || v_earn_more);
dbms_output.put_line('========================================');
end;
/


-- ===========================================
-- TASK G1: SQL version of the E2 report
-- Student: MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
-- one query with aggregate functions; the highest-paid name comes from a
-- scalar subquery that takes the top salary of the department.
select count(*) as total_employees,
sum(salary) as total_salary_bill,
round(avg(salary), 2) as average_salary,
sum(case when salary > 75000 then 1 else 0 end) as high_earners,
sum(case when salary < 65000 then 1 else 0 end) as low_earners,
(select first_name || ' ' || last_name
from employees
where department = 'Computer Science'
order by salary desc
fetch first 1 row only) as highest_paid,
max(salary) as highest_salary
from employees
where department = 'Computer Science';