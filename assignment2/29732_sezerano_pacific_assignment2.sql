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

--- C2:  declare the variables
declare
v_course courses%rowtype;
v_enrollment number;
begin
--begin the statement
-- select all courses and fetch them query using the %rowtype
select * into v_course from courses where course_id = 3;
--counting all courses from enrollments table query
select count (*) into v_enrollment from enrollments where course_id = 3;
-- printing or outputing the query and program
dbms_output.put_line('the course name is:' || v_course.course_name);
dbms_output.put_line('the maxmum students is:' || v_course.max_students);
dbms_output.put_line('the enrolled student is:' || v_enrollment);
-- an if else condition to check the enrolled student
if v_enrollment < v_course.max_students * 0.5 then
dbms_output.put_line ('Open, plenty of seats available');
elsif v_enrollment <= v_course.max_students * 0.8 then
dbms_output.put_line ('Filling up, limited seats');
elsif v_enrollment < v_course.max_students then
dbms_output.put_line ('Almost full, enroll soon');
else
dbms_output.put_line ('FULL, enrollment closed');
end if;
end;
/

--C3

-- declare the variables
declare
v_student students%rowtype;
v_age number;
begin
-- selecting and truncate thr date
select * into v_student from students where student_id= 20;
v_age:= trunc(months_between (sysdate, v_student.date_of_birth) / 12);
-- printing the student information
dbms_output.put_line('student full_name:'|| v_student.first_name
||''||v_student.last_name);
dbms_output.put_line('student age:'|| v_age);
-- condition to check the student date_of_birth
if v_age > 18 then
dbms_output.put_line('Minor student, parental consent required');
elsif v_age <= 25 then
dbms_output.put_line('Traditional student age');
else
dbms_output.put_line('Mature student, eligible for the evening program');
end if;
-- if else condition to check the actract year
if extract(year from v_student.enrollment_date)=2023 then
dbms_output.put_line('First-year cohort (2023)');
else
dbms_output.put_line('joined in:'|| extract(year from v_student.enrollment_date));
end if;
end;
/

-- section D: 
-- D1

declare
-- declare variable and giving them the datatypes that same the datatypes from table enrollment

v_score enrollments.score%type;
v_grade enrollments.grade%type;
v_computed_grade varchar (30);
begin
-- selecting query to fetch the enrollment score and grade
select score,grade into v_score, v_grade from enrollments where enrollment_id= 45;
-- case that will check the student grade
v_computed_grade:=
case
when v_score is null then 'not yet graded'
when v_score >=90 then 'A'
when v_score = 80 and v_score <=89.99 then 'B'
when v_score =70 and v_score <=79.99 then 'C'
when v_score =60 and v_score <=69.99 then 'D'
else 'F'
end;
-- printing the grade,score and computed grede from case
dbms_output.put_line('the student score is: ' ||nvl(to_char(v_score),'null'));
dbms_output.put_line('the student grade is: ' ||v_grade);
dbms_output.put_line('the computed grade is: ' ||v_computed_grade);
-- the condition to compare if the grade and computed_score are march aor not
if v_grade = v_computed_grade then
dbms_output.put_line('Grade match: YES');
else
dbms_output.put_line('Grade match:no '|| v_grade || ' computed_grede ' ||
v_computed_grade);
end if;
end;
/

-- D2

declare
-- variable declaration
v_department departments%rowtype;
v_building varchar (50);
begin
-- selecting query from department where the department_name is computer science
select * into v_department from departments where department_name ='Computer Science';
v_building:=
-- simple case to excute the defferent building wing to every department
case v_department.department_name
when 'Computer Science' then 'BLD-CS | ICT Wing'
when 'Mathematics' then 'BLD-MT | Science Wing'
when 'Business' then 'BLD-BS | Commerce Wing'
when 'Engineering' then 'BLD-EN | Technical Wing'
when 'Psychology' then 'BLD-PS | Humanities Wing'
else 'BLD-GN | General Wing'
end;
--printing section
dbms_output.put_line('the department name '||v_department.department_name);
dbms_output.put_line('the building '||v_building);
dbms_output.put_line('the budget '||v_department.budget);
-- the expression case for budget status
dbms_output.put_line('the budget status '||
case
when v_department.budget > 600000 then 'well funded'
when v_department.budget >= 400000 then 'adequately funded'
else 'enderfunded'
end
);
end;
/


-- D3

declare
-- variable declaration
v_employee employees%rowtype;
v_rank_number number;
v_rank_title varchar (30);
begin
--select query which fetch row from employees table
select * into v_employee from employees where employee_id = 15;
-- case which will check the job_title and print them their rank number and rank tittle
case
when v_employee.job_title= 'full professor' then v_rank_number :=1; v_rank_title :='senior
academy';
when v_employee.job_title= 'associate professor' then v_rank_number :=2; v_rank_title :='mid
academic';
when v_employee.job_title= 'assistant professor' then v_rank_number :=3; v_rank_title
:='junior academ';
when v_employee.job_title like '%developer%' or v_employee.job_title like '%engineer%'
then v_rank_number :=4; v_rank_title :='technical staff';
when v_employee.job_title like '%admin%' or v_employee.job_title like '%coordinator%'
then v_rank_number :=5; v_rank_title :='administrative staff';
else v_rank_number := 6; v_rank_title :='general staff';
end case;
--printing section
dbms_output.put_line ('full name: '|| v_employee.first_name || ' ' ||v_employee.last_name);
dbms_output.put_line ('rank number: '|| v_rank_number);
dbms_output.put_line ('rank title: '||v_rank_title);
dbms_output.put_line ('salary: '||v_employee.salary);
-- if else condition that will check the salary
if v_rank_number <=2 and v_employee.salary <100000 then
dbms_output.put_line ('promotion eligible');
else dbms_output.put_line ('not eligible promotion yet');
end if;
end;
/

-- Section E Loops

--E1
declare
-- variable declaration
v_course_id courses.course_id%type := 5;
v_course_name courses.course_name%type;
v_credits courses.credits%type;
v_total_credits number := 0;
v_total_tuition number := 0;
v_tuition_per_credit constant number := 150000;
begin
loop
-- fetch coursename and credits
select course_name, credits into v_course_name, v_credits from courses where course_id =
v_course_id;
-- to add credits and tuition
v_total_credits := v_total_credits + v_credits;
v_total_tuition := v_total_tuition + (v_credits * v_tuition_per_credit);
--printing current iteration
dbms_output.put_line( 'Added: ' || v_course_name || ' (' || v_credits || ')' || ' | Total: ' ||
v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
-- to exit when the tatal_credit reach to 15 and move to the next course
exit when v_total_credits >= 15;
v_course_id := v_course_id + 1;
end loop;
-- print the final result
dbms_output.put_line('Final Total Credits: ' || v_total_credits);
dbms_output.put_line('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition,
'FM999,999,999'));
dbms_output.put_line('Average Cost per Credit: RWF ' || TO_CHAR(v_total_tuition /
v_total_credits, 'FM999,999,999'));
end;
/

--E3

declare
--variable declaration and cursor and selecting query
cursor c_employees is
select first_name, last_name, salary from employees where department = 'Computer Science'
order by employee_id;
v_first_name employees.first_name%type;
v_last_name employees.last_name%type;
v_salary employees.salary%type;
v_total_employees number := 0;
v_total_salary number := 0;
v_high_earners number := 0;
v_low_earners number := 0;
v_highest_salary number := 0;
v_highest_name varchar(200);
v_average_salary number;
begin
-- cursor open and fetching row
open c_employees;
fetch c_employees into v_first_name, v_last_name, v_salary;
while c_employees%FOUND loop
v_total_employees := v_total_employees + 1;
v_total_salary := v_total_salary + v_salary;
if v_salary > 75000 then
v_high_earners := v_high_earners + 1;
end if;
if v_salary < 65000 then
v_low_earners := v_low_earners + 1;
end if;
if v_salary > v_highest_salary then
v_highest_salary := v_salary;
v_highest_name := v_first_name || ' ' || v_last_name;
end if;
fetch c_employees into v_first_name, v_last_name, v_salary;
end loop;
-- closing the cursor
close c_employees;
if v_total_employees > 0 then
v_average_salary := v_total_salary / v_total_employees;
else v_average_salary := 0;
end if;
-- printing the row
dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_total_employees);
dbms_output.put_line('Total Salary Bill: RWF ' ||TO_CHAR(v_total_salary, 'FM999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || TO_CHAR(v_average_salary,
'FM999,999,999.00'));
dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
dbms_output.put_line('Highest Paid: ' || v_highest_name || ' - RWF ' ||
TO_CHAR(v_highest_salary, 'FM999,999,999'));
dbms_output.put_line('==========================================');
end;
/

--E2

declare
-- variable declaration
v_first_name students.first_name%type;
v_last_name students.last_name%type;
v_gpa students.gpa%type;
v_enrollments number;
v_performance varchar2(30);
v_course_load varchar2(30);
v_students_printed number :=0;
v_summa number :=0;
v_magna number :=0;
v_cum_laude number :=0;
v_satisfactory number :=0;
v_probation number :=0;
begin
-- execute using for roop in selecting query
for i in 1..10 loop
select first_name, last_name, gpa into v_first_name, v_last_name, v_gpa from students where
student_id = i;
select count(*) into v_enrollments from enrollments where student_id = i;
v_performance :=
-- case to check the gpa of student
case
when v_gpa >= 3.9 then 'Summa Cum Laude'
when v_gpa >= 3.7 then 'Magna Cum Laude'
when v_gpa >= 3.5 then 'Cum Laude'
when v_gpa >= 3.0 then 'Satisfactory'
else 'Probation'
end;
v_course_load :=
-- case to check the enrollment
case
when v_enrollments <= 1 then 'Under-enrolled'
when v_enrollments <= 3 then 'Normal Load'
else 'Full Load'
end;
-- print the student
dbms_output.put_line('ID:' || i || ' | ' || v_first_name || ' ' || v_last_name || ' | GPA:' ||
TO_CHAR(v_gpa, 'FM0.0') ||
' | ' || v_performance ||' | ' || v_course_load );
-- encrement 1 to variable student_printed
v_students_printed := v_students_printed + 1;
-- case to check student perfomance
case
v_performance
when 'Summa Cum Laude' then
v_summa := v_summa + 1;
when 'Magna Cum Laude' then
v_magna := v_magna + 1;
when 'Cum Laude' then
v_cum_laude := v_cum_laude + 1;
when 'Satisfactory' then
v_satisfactory := v_satisfactory + 1;
when 'Probation' then
v_probation := v_probation + 1;
end case;
end loop;
--print the summary
dbms_output.put_line('');
dbms_output.put_line('===== Academic Performance Summary =====');
dbms_output.put_line('Students Printed: ' || v_students_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa);
dbms_output.put_line('Magna Cum Laude: ' || v_magna);
dbms_output.put_line('Cum Laude: ' || v_cum_laude);
dbms_output.put_line('Satisfactory: ' || v_satisfactory);
dbms_output.put_line('Probation: ' || v_probation);
dbms_output.put_line('========================================');
end;
/

--Section F Combined Challenge
--F1

--F1. Employee Profile Report: combines employee profile, salary analysis,
-- and department salary comparison into one anonymous PL/SQL block.
declare
v_employee employees%rowtype;
v_years_service number;
v_service_status varchar2(30);
v_pay_grade number;
v_raise_status varchar2(50);
v_proposed_salary number;
v_colleagues number :=0;
v_highest_salary number :=0;
v_earning_more number :=0;
begin
-- STEP 1: profile
SELECT * INTO v_employee FROM employees WHERE employee_id = 5;
v_years_service := MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12;
if v_years_service < 2 then
v_service_status := 'Probationary';
elsif v_years_service <= 5 then
v_service_status := 'Confirmed';
else
v_service_status := 'Senior Staff';
end if;
-- STEP 2:salary analysis
v_pay_grade :=
case
when v_employee.salary < 60000 then 1
when v_employee.salary < 75000 then 2
when v_employee.salary < 90000 then 3
when v_employee.salary < 110000 then 4
else 5
end;
if v_years_service > 3
and v_employee.salary < 85000 then
v_raise_status := 'Raise recommended';
v_proposed_salary := v_employee.salary * 1.10;
else
v_raise_status := 'No raise due';
v_proposed_salary := v_employee.salary;
end if;
-- STEP 3: department sammary
for emp in (select employee_id, salary from employees where department =
v_employee.department) loop
if emp.employee_id <> v_employee.employee_id then
v_colleagues := v_colleagues + 1;
if emp.salary > v_employee.salary then
v_earning_more := v_earning_more + 1;
end if;
end if;
if emp.salary > v_highest_salary then
v_highest_salary := emp.salary;
end if;
end loop;
-- STEP 4:final report
dbms_output.put_line('========================================');
dbms_output.put_line(' EMPLOYEE PROFILE REPORT');
dbms_output.put_line(' AUCA Staff Records System');
dbms_output.put_line('========================================');
dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name
|| '
(ID: ' || v_employee.employee_id || ')');
dbms_output.put_line('Department: ' || v_employee.department);
dbms_output.put_line('Job Title: ' || v_employee.job_title);
dbms_output.put_line('Hire Date: ' || TO_CHAR(v_employee.hire_date, 'DD-MON-YY') ||' |
Years of Service: ' ||
to_char(v_years_service, 'FM0.0'));
dbms_output.put_line('Service Status: ' || v_service_status);
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_employee.salary, 'FM999,999') || ' | Pay
Grade: ' || v_pay_grade);
dbms_output.put_line('Raise Status: ' || v_raise_status);
dbms_output.put_line('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, 'FM999,999'));
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || TO_CHAR(v_highest_salary, 'FM999,999')
);
dbms_output.put_line('Colleagues Earning More: ' || v_earning_more);
dbms_output.put_line('========================================');
end;
/

--Section G : sql
--G1. Returns the Computer Science salary statistics and the highest-paid employee with simple sql not pl/sql

with Stats as (
select
count(*) as total_employees,
sum(salary) as total_salary_bill,
round(avg(salary), 2) as average_salary,
sum(case when salary > 75000 then 1 else 0 end) as high_earners,
sum(case when salary < 65000 then 1 else 0 end) as low_earners,
max(salary) as highest_paid_salary
from employees
where department = 'Computer Science'
),
TopEmployee as(
select first_name || ' ' || last_name as highest_paid_employee
from employees
where department = 'Computer Science'
order by salary desc
fetch first 1 row only
)
select
s.total_employees,
s.total_salary_bill,
s.average_salary,
s.high_earners,
s.low_earners,
e.highest_paid_employee,
s.highest_paid_salary
from Stats s
cross join TopEmployee e;
