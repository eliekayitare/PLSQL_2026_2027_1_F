
-- Student: Muyango Hirwa Herve | ID: 29276

set serveroutput on;

-- Section A: SQL Recap

-- =============================================
-- TASK A1(a): Department Summary
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

select d.department_name, d.location,
count(e.employee_id) as number_of_employees,
nvl(sum(e.salary), 0) as total_salary_bill,
nvl(round(avg(e.salary), 2), 0) as average_salary,

-- Correlated subquery counts courses belonging
-- to the current department.
(
select count(*) from courses c
where c.department = d.department_name ) as number_of_courses
from departments d

-- LEFT JOIN keeps departments that have no employees.
left join employees e
on e.department = d.department_name

group by d.department_name, d.location

order by total_salary_bill desc;
    
    
-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

select d.department_name, d.budget,
-- SUM adds all employee salaries belonging to the department.
sum(e.salary) as total_salary_bill,
sum(e.salary) - d.budget as amount_over_budget
from departments d
-- JOIN connects each department to its employees.
join employees e
on e.department = d.department_name
-- GROUP BY creates one result group for each department.
group by d.department_name, d.budget
-- HAVING filters the grouped results.
having sum(e.salary) > d.budget
order by amount_over_budget desc;

-- Section B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

-- create and initialize variables.
declare
v_course_name varchar2(100) := 'Database Management Systems';
v_credits number(1) := 4;
v_semester_date date := date '2024-09-01';
v_heavy_course boolean;

begin
-- A course with 3 or more credits is considered a heavy course.
if v_credits >= 3 then v_heavy_course := true;
 else
v_heavy_course := false;
 end if;

-- DBMS_OUTPUT.PUT_LINE displays text in SQL Developer.
dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Semester Start: ' || to_char(v_semester_date, 'DD-MON-RR'));
-- IF is used to convert BOOLEAN into the text TRUE or FALSE.
if v_heavy_course then
dbms_output.put_line('Heavy Course: TRUE');
 else
dbms_output.put_line('Heavy Course: FALSE');
 end if;

end;
/


-- ===========================================
-- TASK B2: SELECT INTO WITH %TYPE
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
-- %TYPE makes each variable use the same data type.
v_course_name courses.course_name%type;
v_instructor courses.instructor%type;
v_credits courses.credits%type;
v_max_students courses.max_students%type;

begin
-- SELECT INTO retrieves the values of one course and stores them in the PL/SQL variables.
select course_name, instructor, credits, max_students
into v_course_name, v_instructor, v_credits, v_max_students
from courses
where course_id = 110;

-- Display the values that were retrieved.
dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Instructor: ' || v_instructor);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Maximum Students: ' || v_max_students);

-- Check whether the course has 25 or fewer seats.
if v_max_students <= 25 then
dbms_output.put_line('Limited seats available!');
end if;

end;
/


-- ===========================================
-- TASK B3: Employee %ROWTYPE
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
-- %ROWTYPE creates a record containing all columns from the EMPLOYEES table.
v_employee employees%rowtype;
v_years_worked number;

begin
-- SELECT * retrieves the complete employee row.
select * into v_employee
from employees
where employee_id = 22;
-- MONTHS_BETWEEN calculates the number of months and Dividing by 12 converts months into years.
-- TRUNC removes incomplete years.
v_years_worked :=
trunc( months_between( sysdate, v_employee.hire_date ) / 12 );

dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name);
dbms_output.put_line('Department: ' || v_employee.department);
dbms_output.put_line('Salary: RWF ' || v_employee.salary);
-- EXTRACT gets only the year from the hire date.
dbms_output.put_line('Hire Year: ' || extract(year from v_employee.hire_date));
dbms_output.put_line('Complete Years Worked: ' || v_years_worked);

end;
/


-- Section C: IF / ELSIF / ELSE Conditions

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_salary employees.salary%type;
v_commission_pct employees.commission_pct%type;
v_total_earnings number;

begin
 -- Retrieve the salary and commission percentage of employee 1.
select salary, commission_pct into v_salary, v_commission_pct
from employees where employee_id = 1;
-- NVL changes a NULL commission to 0.
v_total_earnings := v_salary + (v_salary * nvl(v_commission_pct, 0));

if v_commission_pct is not null and v_salary > 80000 then
dbms_output.put_line('High-value manager with commission');
 elsif 
v_commission_pct is not null and v_salary <= 80000 then
dbms_output.put_line('Manager with commission, standard tier');
 elsif
 v_commission_pct is null and v_salary > 90000 then
dbms_output.put_line('Senior employee, consider adding a commission incentive');
 else
dbms_output.put_line('Standard employee profile');
end if;
-- Display salary plus the calculated commission amount.
dbms_output.put_line('Total Potential Earnings: RWF ' || v_total_earnings);

end;
/


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_course_name courses.course_name%type;
v_max_students courses.max_students%type;
v_enrolled number;
v_status varchar2(100);

begin
-- retrieve the course name and maximum capacity.
select course_name, max_students into v_course_name, v_max_students
from courses where course_id = 103;
-- Count how many students currently have an enrollment record for course 103.
select count(*) into v_enrolled
from enrollments where course_id = 103;

if v_enrolled < v_max_students * 0.5 then v_status := 'Open, plenty of seats available';
 elsif 
v_enrolled <= v_max_students * 0.8 then v_status := 'Filling up, limited seats';
 elsif 
v_enrolled < v_max_students then v_status := 'Almost full, enroll soon';
 else
v_status := 'FULL, enrollment closed';
end if;

dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Maximum Capacity: ' || v_max_students);
dbms_output.put_line('Current Enrollment: ' || v_enrolled);
dbms_output.put_line('Availability: ' || v_status);

end;
/


-- ===========================================
-- TASK C3: Student Age Check
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_first_name students.first_name%type;
v_last_name students.last_name%type;
v_date_of_birth students.date_of_birth%type;
v_enrollment_date students.enrollment_date%type;
v_age number;
v_join_year number;

begin
-- Retrieve the required student information.
select first_name, last_name, date_of_birth, enrollment_date
into v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
from students where student_id = 1020;
-- MONTHS_BETWEEN calculates the difference in months then Dividing by 12 converts the result to years.
-- TRUNC keeps only complete years.
v_age := trunc( months_between ( sysdate, v_date_of_birth ) / 12 );
-- EXTRACT gets the enrollment year from the date.
v_join_year := extract(year from v_enrollment_date);

dbms_output.put_line('Student: ' || v_first_name || ' ' || v_last_name);
dbms_output.put_line('Age: ' || v_age);
-- Classify the student according to age.
if v_age < 18 then
dbms_output.put_line('Minor student, parental consent required');
 elsif v_age <= 25 then
dbms_output.put_line('Traditional student age');
 else
dbms_output.put_line('Mature student, eligible for the evening program');
end if;
-- This is a separate IF.
if v_join_year = 2023 then
dbms_output.put_line('First-year cohort (2023)');
 else
dbms_output.put_line('Joined in ' || v_join_year);
end if;

end;
/

-- Section D: CASE Statements and Expressions

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_score enrollments.score%type;
v_stored_grade enrollments.grade%type;
v_computed_grade varchar2(20);

begin
-- Retrieve the score and the grade already stored for enrollment 5.
select score, grade into v_score, v_stored_grade
from enrollments where enrollment_id = 5;
-- CASE is used to choose what value to return based on a condition
v_computed_grade :=
case
when v_score is null then 'Not yet graded'
when v_score >= 90 then 'A'
when v_score >= 80 then 'B'
when v_score >= 70 then 'C'
when v_score >= 60 then 'D'
 else 'F'
end;

dbms_output.put_line('Score: ' || nvl(to_char(v_score), 'NULL'));
dbms_output.put_line('Stored Grade: ' || nvl(v_stored_grade, 'NULL'));
dbms_output.put_line('Computed Grade: ' || v_computed_grade);

-- Comparing the grade calculated by our CASE with the grade stored in the database.
if v_stored_grade = v_computed_grade then
dbms_output.put_line('Grade match: YES');
  else
dbms_output.put_line('Grade match: NO (stored ' || nvl(v_stored_grade, 'NULL') || ', computed ' || v_computed_grade || ')');
end if;

end;
/


-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_department_name departments.department_name%type;
v_budget departments.budget%type;
v_building_code varchar2(50);
v_budget_status varchar2(30);

begin
-- Retrieve the Computer Science department information.
select department_name, budget into v_department_name, v_budget
from departments where department_name = 'Computer Science';

v_building_code :=
case v_department_name
when 'Computer Science' then 'BLD-CS | ICT Wing'
when 'Mathematics' then 'BLD-MT | Science Wing'
when 'Business' then 'BLD-BS | Commerce Wing'
when 'Engineering' then 'BLD-EN | Technical Wing'
when 'Psychology' then 'BLD-PS | Humanities Wing'
  else 'BLD-GN | General Wing'
end;
-- This CASE is a searched CASE because it tests ranges of budget values.
v_budget_status :=
case
when v_budget > 600000 then 'Well Funded'
when v_budget >= 400000 then 'Adequately Funded'
 else 'Underfunded'
end;

dbms_output.put_line('Department: ' || v_department_name);
dbms_output.put_line('Building Code: ' || v_building_code);
dbms_output.put_line('Budget: RWF ' || v_budget);
dbms_output.put_line('Budget Status: ' || v_budget_status);

end;
/


-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_first_name employees.first_name%type;
v_last_name employees.last_name%type;
v_job_title employees.job_title%type;
v_salary employees.salary%type;
v_rank_number number;
v_rank_title varchar2(50);

begin
-- Retrieve the employee information needed for the ranking.
select first_name, last_name, job_title, salary
into v_first_name, v_last_name, v_job_title, v_salary
from employees where employee_id = 14;

-- A searched CASE is used because some conditions test whether the job title contains certain words.
case
when v_job_title = 'Full Professor' then v_rank_number := 1; v_rank_title := 'Senior Academic';
when v_job_title = 'Associate Professor' then v_rank_number := 2; v_rank_title := 'Mid Academic';
when v_job_title = 'Assistant Professor' then v_rank_number := 3; v_rank_title := 'Junior Academic';

-- UPPER makes the comparison case-insensitive.
when upper(v_job_title) like '%DEVELOPER%' or upper(v_job_title) like '%ENGINEER%' then v_rank_number := 4;
v_rank_title := 'Technical Staff';
when upper(v_job_title) like '%ADMIN%' or upper(v_job_title) like '%COORDINATOR%' then v_rank_number := 5;
v_rank_title := 'Administrative Staff';
  else
v_rank_number := 6; v_rank_title := 'General Staff';
end case;

dbms_output.put_line('Employee: ' || v_first_name || ' ' || v_last_name);
dbms_output.put_line('Job Title: ' || v_job_title);
dbms_output.put_line('Rank Number: ' || v_rank_number);
dbms_output.put_line('Rank Title: ' || v_rank_title);
dbms_output.put_line('Salary: RWF ' || v_salary);

-- The employee is promotion eligible only when both conditions are TRUE.
if v_rank_number <= 2 and v_salary < 100000 then
dbms_output.put_line('Promotion eligible');
  else
dbms_output.put_line('Not eligible for promotion yet');
 end if;

end;
/


-- Section E: Loops

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_course_id courses.course_id%type := 101;
v_course_name courses.course_name%type;
v_credits courses.credits%type;
-- These variables keep running totals.
v_total_credits number := 0;
v_total_tuition number := 0;
-- Tuition is fixed at RWF 150,000 per credit.
v_tuition_per_credit constant number := 150000;

begin
-- Basic LOOP repeats the statements until the EXIT WHEN condition becomes TRUE.
loop
-- Retrieve the current course.
select course_name, credits into v_course_name, v_credits
from courses where course_id = v_course_id;

-- Add the current course credits to the running total.
v_total_credits := v_total_credits + v_credits;

-- Calculate tuition for the current course and add it to the running tuition total.
v_total_tuition := v_total_tuition + (v_credits * v_tuition_per_credit);

-- Display the result.
dbms_output.put_line('Added: ' || v_course_name || ' (' || v_credits || ')' || ' | Total: ' || v_total_credits ||' credits | RWF ' || to_char
(v_total_tuition, '999,999,999'));

exit when v_total_credits >= 15;
-- Increase the course ID so the next iteration processes the next course.
v_course_id := v_course_id + 1;
end loop;

-- Display the final totals after the loop ends.
dbms_output.put_line('Final Total Credits: ' || v_total_credits);
dbms_output.put_line('Final Tuition: RWF ' || to_char( v_total_tuition, '999,999,999'));

-- Total tuition divided by total credits gives the average cost per credit.
dbms_output.put_line('Average Cost Per Credit: RWF ' || to_char( v_total_tuition / v_total_credits, '999,999'));

end;
/


-- ===========================================
-- TASK E2: WHILE LOOP - Department Salary Report
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
-- The cursor retrieves all employees from the Computer Science department.
cursor c_cs_employees is
select employee_id, first_name, last_name, salary
from employees where department = 'Computer Science'
order by employee_id;

v_employee_id employees.employee_id%type;
v_first_name employees.first_name%type;
v_last_name employees.last_name%type;
v_salary employees.salary%type;

-- These variables store the running calculations.
v_total_employees number := 0;
v_total_salary number := 0;
v_high_earners number := 0;
v_low_earners number := 0;

-- These variables track the highest-paid employee.
v_highest_salary number := 0;
v_highest_name varchar2(100);

begin
-- OPEN starts the cursor and makes its rows available.
open c_cs_employees;

-- FETCH retrieves the first employee from the cursor.
fetch c_cs_employees into v_employee_id, v_first_name, v_last_name, v_salary;

-- %FOUND is TRUE when the previous FETCH successfully retrieved a row.
while c_cs_employees%found loop

-- Count the current employee.
v_total_employees := v_total_employees + 1;

-- Add the employee salary to the running total.
v_total_salary := v_total_salary + v_salary;

-- Count employees earning more than 75,000.
if v_salary > 75000 then v_high_earners := v_high_earners + 1;
end if;

-- Count employees earning less than 65,000.
if v_salary < 65000 then v_low_earners := v_low_earners + 1;
end if;

-- Comparing the current salary with the highest salary found so far.
if v_salary > v_highest_salary then v_highest_salary := v_salary;
v_highest_name := v_first_name || ' ' || v_last_name;
end if;

-- Fetch the next employee before the WHILE condition is checked again.
fetch c_cs_employees into v_employee_id, v_first_name, v_last_name, v_salary;
end loop;

-- CLOSE releases the cursor after all rows are processed.
close c_cs_employees;

dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_total_employees);
dbms_output.put_line('Total Salary Bill: RWF ' || to_char( v_total_salary, '999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || to_char( v_total_salary / v_total_employees, '999,999.00'));
dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
dbms_output.put_line('Highest Paid: ' || v_highest_name || ' - RWF ' || to_char( v_highest_salary, '999,999'));
dbms_output.put_line('==========================================');

end;
/


-- ===========================================
-- TASK E3: FOR LOOP - Academic Performance Table
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
v_first_name students.first_name%type;
v_last_name students.last_name%type;
v_gpa students.gpa%type;
v_enrollments number;
v_performance varchar2(30);
v_course_load varchar2(30);

-- Stores the total number of students processed.
v_students_printed number := 0;

-- These variables count each performance category.
v_summa_count number := 0;
v_magna_count number := 0;
v_cum_count number := 0;
v_satisfactory_count number := 0;
v_probation_count number := 0;

begin
-- Numeric FOR automatically starts at 1001 and increases by one each time, and stops at 1010.
for v_id in 1001..1010 loop

-- Retrieve the student's name and GPA.
select first_name, last_name, gpa into v_first_name, v_last_name, v_gpa
from students where student_id = v_id;

-- Count how many enrollment records belong to the current student.
select count(*) into v_enrollments
from enrollments where student_id = v_id;

-- The first CASE converts GPA into a performance label.
v_performance :=
case
when v_gpa >= 3.9 then 'Summa Cum Laude'
when v_gpa >= 3.7 then 'Magna Cum Laude'
when v_gpa >= 3.5 then 'Cum Laude'
when v_gpa >= 3.0 then 'Satisfactory'
 else 'Probation'
end;

-- The second CASE converts the number of enrollments into a course-load category.
v_course_load :=
case
when v_enrollments <= 1 then 'Under-enrolled'
when v_enrollments <= 3 then 'Normal Load'
else 'Full Load'

end;

-- Print one formatted line for the current student.
dbms_output.put_line( 'ID:' || v_id || ' | ' || v_first_name || ' ' || v_last_name || ' | GPA:' || v_gpa || ' | ' || v_performance ||
' | ' || v_course_load);
v_students_printed := v_students_printed + 1;

-- Counting the performance category using the value produced by the first CASE.
case v_performance
when 'Summa Cum Laude' then v_summa_count := v_summa_count + 1;
when 'Magna Cum Laude' then v_magna_count := v_magna_count + 1;
when 'Cum Laude' then v_cum_count := v_cum_count + 1;
when 'Satisfactory' then v_satisfactory_count := v_satisfactory_count + 1;
when 'Probation' then v_probation_count := v_probation_count + 1;
end case;

end loop;

dbms_output.put_line('------------------------------------------');
dbms_output.put_line('Students Printed: ' || v_students_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa_count);
dbms_output.put_line('Magna Cum Laude: ' || v_magna_count);
dbms_output.put_line('Cum Laude: ' || v_cum_count);
dbms_output.put_line('Satisfactory: ' || v_satisfactory_count);
dbms_output.put_line('Probation: ' || v_probation_count);

end;
/


-- Section F: Combined Challenge

-- ===========================================
-- TASK F1: Combined Employee Profile Report
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

declare
-- %ROWTYPE stores the complete row of employee 5.
v_employee employees%rowtype;
v_years_service number;
v_service_status varchar2(30);
v_pay_grade number;
v_raise_status varchar2(30);
v_proposed_salary number;

-- Variables for the department summary.
v_colleagues number := 0;
v_highest_salary number := 0;
v_colleagues_more number := 0;

begin

-- =========================================
-- STEP 1: PROFILE
-- =========================================

-- Retrieve the complete employee record for employee 5.
select * into v_employee
from employees where employee_id = 5;

-- MONTHS_BETWEEN gives the number of months between today's date and the employee's hire date.
v_years_service := months_between( sysdate, v_employee.hire_date ) / 12;

-- Classify the employee according to years of service.
if v_years_service < 2 then v_service_status := 'Probationary';
elsif v_years_service <= 5 then v_service_status := 'Confirmed';
 else
v_service_status := 'Senior Staff';

end if;


-- =========================================
-- STEP 2: SALARY ANALYSIS
-- =========================================

-- CASE assigns a pay grade according to the salary range.
v_pay_grade :=
 case
when v_employee.salary >= 100000 then 1
when v_employee.salary >= 90000 then 2
when v_employee.salary >= 80000 then 3
when v_employee.salary >= 70000 then 4
else 5
end;

-- A raise is recommended only when BOTH conditions are satisfied.
if v_years_service > 3 and v_employee.salary < 85000 then
v_raise_status := 'Raise recommended';

-- Increase the current salary by 10%.
v_proposed_salary := v_employee.salary * 1.10;
else
v_raise_status := 'No raise due';

-- If no raise is recommended, keep the current salary.
v_proposed_salary := v_employee.salary;

end if;


-- =========================================
-- STEP 3: DEPARTMENT SUMMARY
-- =========================================

-- Initially assume Tom's salary is the highest.
v_highest_salary := v_employee.salary;

-- The FOR loop automatically processes every employee belonging to Tom's department.
for emp in ( select employee_id, first_name, last_name, salary
from employees
where department = v_employee.department) loop

-- Tom should not be counted as his own colleague.
if emp.employee_id <> v_employee.employee_id then v_colleagues := v_colleagues + 1;

-- Check whether this colleague earns more than Tom.
if emp.salary > v_employee.salary then v_colleagues_more := v_colleagues_more + 1;
end if;

end if;

-- Compare each department salary with the highest salary found so far.
if emp.salary > v_highest_salary then v_highest_salary := emp.salary;
end if;

end loop;


-- =========================================
-- STEP 4: REPORT
-- =========================================

dbms_output.put_line('========================================');
dbms_output.put_line('EMPLOYEE PROFILE REPORT');
dbms_output.put_line('AUCA Staff Records System');
dbms_output.put_line('========================================');
dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name || ' (ID: ' || v_employee.employee_id || ')');
dbms_output.put_line('Department: ' || v_employee.department);
dbms_output.put_line('Job Title: ' || v_employee.job_title);

-- TO_CHAR formats the hire date for display.
dbms_output.put_line('Hire Date: ' || to_char( v_employee.hire_date, 'DD-MON-RR' ) || ' | Years of Service: ' || to_char( v_years_service, '0.0'));
dbms_output.put_line('Service Status: ' || v_service_status);
dbms_output.put_line('----------------------------------------');

-- TO_CHAR with 999,999 adds thousands separators when displaying the salary.
dbms_output.put_line('Salary: RWF ' || to_char( v_employee.salary, '999,999' ) || ' | Pay Grade: ' || v_pay_grade);
dbms_output.put_line('Raise Status: ' || v_raise_status);
dbms_output.put_line('Proposed Salary: RWF ' || to_char( v_proposed_salary, '999,999'));
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char( v_highest_salary, '999,999'));
dbms_output.put_line('Colleagues Earning More: ' || v_colleagues_more);
dbms_output.put_line('========================================');

end;
/


-- Section G: SQL

-- ===========================================
-- TASK G1: Computer Science Salary Summary
-- Student: Muyango Hirwa Herve | ID: 29276
-- ===========================================

select
-- COUNT gives the total number of employees in the Computer Science department.
count(*) as total_employees,

-- SUM adds all salaries to produce the total salary bill.
sum(e.salary) as total_salary_bill,

-- AVG calculates the average salary.
-- ROUND keeps two decimal places.
round(avg(e.salary), 2) as average_salary,

-- CASE returns 1 for every high earner and 0 otherwise.
-- SUM then counts all employees earning above 75,000.
sum(
case
when e.salary > 75000 then 1
else 0
end
 ) as high_earners,

-- The same technique counts employees earning below 65,000.
sum(
case
when e.salary < 65000 then 1
else 0
end
 ) as low_earners,

-- The subquery finds the highest salary in Computer Science.
-- The CASE then returns the name of the employee whose salary equals that highest salary.
max(
case
when e.salary = (
select max(e2.salary)
from employees e2
where e2.department = 'Computer Science'
            )
then e.first_name || ' ' || e.last_name
end
 ) as highest_paid_employee,

-- MAX(e.salary) returns the highest salary in the department.
max(e.salary) as highest_salary
from employees e

-- Restrict the calculation to Computer Science employees.
where e.department = 'Computer Science';





