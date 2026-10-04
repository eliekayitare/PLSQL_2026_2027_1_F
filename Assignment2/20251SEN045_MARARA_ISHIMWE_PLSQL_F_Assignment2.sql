/* PL/SQL Fundamentals (Variables, Conditions and Loops)*/
/* Names: MARARA Ishimwe */
/* Student_id: 20251SEN045 */
/* Group F */
/* Assignment2 */


/*Section A: SQL Recap */
/* Student: MARARA Ishimwe 20251SEN045 */

/* A1) a) Using left join and correlated subquery we are showing departments theit total salary bill,average salary 
and number of courses they offer using a LEFT JOIN for the employees and correlated subquery for course count and we the order results 
from highest to lowest */

select d.department_name,d.location,count(e.employee_id) as number_of_employment,
nvl(sum(e.salary),0) as total_salary_bill,nvl(round(avg(e.salary),2),0) as average_salary,
(select count(*) from courses c where c.department=d.department_name)as course_count 
from departments d
left join employees e on e.department=d.department_name
left join courses c on  c.department=d.department_name
group by d.department_name,d.location
order by total_salary_bill DESC;

/*b) Showing department name, budget, total salary bill and the amount
over budget we list only the departments whose total salary bill
is greater than their budget,we use group by and having */

select d.department_name,d.budget,sum(e.salary) as total_salary_bill, sum(e.salary) - d.budget as amount_over_budget
from departments d
inner join employees e on e.department=d.department_name
group by d.department_name,d.budget
having sum(e.salary)>d.budget;

/*
 TASK B1: Variables and DBMS_OUTPUT
 Student: MARARA Ishimwe | ID: 20251SEN045
*/

/* declare four variables, initialize them and print them in a formatted way */
declare
/* varchar2 variable holding a course name */
v_course_name varchar2(100) := 'Database Management Systems';
/* number(1) variable holding credits between 1 and 5 */
v_credits number(1) := 4;
/* date variable initialized with an ansi date literal */
v_semester_start date := date '2024-09-01';
/* boolean variable, assigned in the begin section */
v_heavy boolean;

begin
/* a course is heavy when credits are 3 or more */
v_heavy := (v_credits >= 3);
dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_credits);
/* to_char formats the date as 01-SEP-24 */
dbms_output.put_line('Semester Start: ' || to_char(v_semester_start, 'DD-MON-YY'));
/* dbms_output cannot print a boolean, so a case expression converts it to text */
dbms_output.put_line('Heavy Course: ' || case when v_heavy then 'TRUE' else 'FALSE' end);
end;
/

/*
 TASK B2: SELECT INTO with %TYPE
 Student: MARARA Ishimwe | ID: 20251SEN045
*/

/* fetch course 110 into variables whose types are copied from the table columns */
declare
/* %type makes each variable take the datatype of its column */
v_name courses.course_name%type;
v_instr courses.instructor%type;
v_credits courses.credits%type;
v_max courses.max_students%type;
begin

/* select into must return exactly one row */
select course_name, instructor, credits, max_students
into v_name, v_instr, v_credits, v_max
from courses
where course_id = 110;
dbms_output.put_line('Course: ' || v_name);
dbms_output.put_line('Instructor: ' || v_instr);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Max Students: ' || v_max);

/* warn when the course has 25 or fewer seats */
if v_max <= 25 then
dbms_output.put_line('Limited seats available!');
end if;
end;
/

/*
 TASK B3: %ROWTYPE
 Student: MARARA Ishimwe | ID: 20251SEN045
*/

/* fetch the whole row of employee 22 into a record and print selected fields */
declare
/* %rowtype holds one full row of the employees table */
v_emp employees%rowtype;
v_years number;
begin
select * into v_emp from employees where employee_id = 22;
dbms_output.put_line('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Salary: RWF ' || to_char(v_emp.salary, 'fm999,999,999'));

/* extract pulls only the year out of the hire date */
dbms_output.put_line('Hire Year: ' || extract(year from v_emp.hire_date));

/* months_between / 12 gives years, trunc keeps only complete years */
v_years := trunc(months_between(sysdate, v_emp.hire_date) / 12);
dbms_output.put_line('Complete years at the university: ' || v_years);
end;
/

/*
 TASK C1: Employee Commission Checker
 Student: MARARA Ishimwe | ID: 20251SEN045
*/

/* classify employee 1 by commission and salary, then show potential earnings */
declare
v_emp employees%rowtype;
v_earnings number;
begin
select * into v_emp from employees where employee_id = 1;
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);

/* only one branch runs, so exactly one message is printed */

if v_emp.commission_pct is not null and v_emp.salary > 80000 then
dbms_output.put_line('High-value manager with commission');
elsif v_emp.commission_pct is not null and v_emp.salary <= 80000 then
dbms_output.put_line('Manager with commission, standard tier');
elsif v_emp.commission_pct is null and v_emp.salary > 90000 then
dbms_output.put_line('Senior employee, consider adding a commission incentive');
else
dbms_output.put_line('Standard employee profile');
end if;

/* nvl replaces a null commission with 0 so the arithmetic does not return null */

v_earnings := v_emp.salary + (v_emp.salary * nvl(v_emp.commission_pct, 0));
dbms_output.put_line('Total potential earnings: RWF ' || to_char(v_earnings, 'fm999,999,999.00'));
end;
/

/*
 TASK C2: Course Availability Check
 Student: MARARA Ishimwe | ID: 20251SEN045
*/

/* count enrollments for course 103 and decide how full the course is */

declare
v_name courses.course_name%type;
v_max courses.max_students%type;
v_enrolled number;
v_status varchar2(50);
begin
select course_name, max_students into v_name, v_max
from courses where course_id = 103;

/* count(*) returns the number of enrolled students */

select count(*) into v_enrolled
from enrollments where course_id = 103;

/* the most restrictive condition is tested first */

if v_enrolled >= v_max then
v_status := 'FULL, enrollment closed';
elsif v_enrolled > v_max * 0.8 then
v_status := 'Almost full, enroll soon';
elsif v_enrolled >= v_max * 0.5 then
v_status := 'Filling up, limited seats';
else
v_status := 'Open, plenty of seats available';
end if;
dbms_output.put_line('Course: ' || v_name);
dbms_output.put_line('Maximum capacity: ' || v_max);
dbms_output.put_line('Current enrollment: ' || v_enrolled);
dbms_output.put_line('Status: ' || v_status);
end;
/

/*
 TASK C3: Student Age Check
 Student: MARARA Ishimwe | ID: 20251SEN045
*/

/* calculate the age of student 1020 and print age and cohort messages */

declare
v_stu students%rowtype;
v_age number;
begin
select * into v_stu from students where student_id = 1020;

/* age in whole years */

v_age := trunc(months_between(sysdate, v_stu.date_of_birth) / 12);
dbms_output.put_line('Student: ' || v_stu.first_name || ' ' || v_stu.last_name);
dbms_output.put_line('Age: ' || v_age);
if v_age < 18 then
dbms_output.put_line('Minor student, parental consent required');
elsif v_age <= 25 then
dbms_output.put_line('Traditional student age');
else
dbms_output.put_line('Mature student, eligible for the evening program');
end if;

/* separate if for the enrollment year */

if extract(year from v_stu.enrollment_date) = 2023 then
dbms_output.put_line('First-year cohort (2023)');
else
dbms_output.put_line('Joined in ' || extract(year from v_stu.enrollment_date));
end if;
end;
/

/*
