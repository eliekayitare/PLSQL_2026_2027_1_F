--Section A:
--==================================
--Task A1(a): Department summary
--Student:Nurssah Ufitinema | 29584
--====================================
--this query shows the number of employees, total salary, average salary, and number of courses for each department.
select departments.department_name,departments.location,
--the number of employees in each department
count(employees.employee_id) as number_of_employees,
-- I used NVL to show 0 when there is no salary value
nvl(sum(employees.salary),0) as total_salary_bill,
--average salary, rounded to 2 decimal places
nvl(round(avg(employees.salary),2),0) as Average_salary,
--number of courses offered by each department
(select count(*) from courses where courses.department=departments.department_name)
as number_of_courses from departments
--it also includes departments with no employees. I used left join 
left join employees on employees.department=departments.department_name
-- I used group by in order to group the rows by department name and location from  the departments table
group by departments.department_name,departments.location 
-- the results are ordered by total salary from highest to lowest
order by total_salary_bill desc;

--==================================
--Task A1(b): Department budget check  
--Student:Nurssah Ufitinema | 29584
--====================================
--this query compares the department budget with the total salary of its employees
select departments.department_name,departments.budget, sum(employees.salary) as total_salary_bill,
--I used sum to add all the salaries of department from the employees table and amount of over budget also calculated
sum(employees.salary)-( departments.budget) as Amount_over_budget from departments
--I used inner join to show only departments that have employees
inner join employees on departments.department_name=employees.department 
--I used group by in order to give one row for each department
group by departments.department_name, departments.budget 
-- it shows only departments where the salary bill is higher than department budget,
--I used having  to filter the departments after the salaries are added
having sum(employees.salary) > departments.budget;

--Section B:
--==================================
--Task B1: Variables and DBMS_OUTPUT 
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
-- This block declares variables for courses table,it stores the course name,credits and semester start.
declare
v_courses varchar2(100):='Database Management Systems';
v_credits number(1):=4;
v_date DATE:=DATE '2024-09-01';
-- this v_bool its variable that checks if the course has 3 or more credits.
v_bool BOOLEAN:=(v_credits>=3);
v_boolcovert VARCHAR2(50);
begin
--DBMS_OUTPUT.PUT_LINE cannot print a boolean ,so I change it to text first
IF v_bool then
v_boolcovert:='TRUE';
ELSE
v_boolcovert:='FALSE';
end if;
--DBMS_OUTPUT.PUT_LINE is used to display the results
dbms_output.put_line('Course: '||v_courses);
dbms_output.put_line('Credits: '||v_credits);
dbms_output.put_line('Semester Start: '||v_date);
dbms_output.put_line('Heavy Course: '||v_boolcovert);
end;
/
--==================================
--Task B2: Select into with %type
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
--I use %type to give each variable the name datatype as its column
v_coursename courses.course_name%type;
v_instructor courses.instructor%type;
v_credit courses.credits%type;
v_maxstudent courses.max_students%type;
BEGIN
--this block gets information about course that have course id =110
select course_name,instructor,credits,max_students INTO 
v_coursename,v_instructor,v_credit,v_maxstudent from courses WHERE course_id=110;
-- it display the course name, instructor, credits, and maximum number of students.
dbms_output.put_line('Course Name:'||v_coursename);
dbms_output.put_line('Instructor Name:'||v_instructor);
dbms_output.put_line('Credits:'||v_credit);
dbms_output.put_line('Max Students:'||v_maxstudent);
-- it also checks if the course has 25 or fewer seats.
IF v_maxstudent<=25 THEN
dbms_output.put_line('Limited seats available!');
end if;
end;
/

--==================================
--Task B3: %rowtype
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
-- I use %rowtype in order to hold a whole row of the employees table in one variable 
v_emp employees%rowtype;
v_hireyear number;
v_workedyear number;
BEGIN
-- this block get infromation about employee who have employee id is 22.
select * INTO v_emp from employees where employee_id=22;
--it also finds the year the employee was hired and the number of years they have worked .
v_hireyear:= EXTRACT(year from v_emp.hire_date);
--months_between counts the months since the hire date/12  changes them to years and
--trunc removes the decimal part  so only complete years are left
v_workedyear:=trunc(months_between(sysdate,v_emp.hire_date)/12);
--it display the employee's name , department, and salary.
dbms_output.put_line('Full Name:'||v_emp.first_name||' '||v_emp.last_name);
dbms_output.put_line('Department:'||v_emp.department);
dbms_output.put_line('Salary:'||v_emp.salary);
dbms_output.put_line('Hired Year:'||v_hireyear);
dbms_output.put_line('Woked Monthss:'||v_workedyear);
end;
/
--SECTION C:
--=====================================
--Task C1: Employee commission checker
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
--I use %type to give each variable the same datatype as its column.
--stores the employee's commission percentage.
v_commission employees.commission_pct%type;
-- this variable store the employees salary
v_salary employees.salary%type;
-- this variable store the earnings salary plus commission
v_potential VARCHAR2(100);
begin
--this block checks the employee's salary and commission
select salary,commission_pct into v_salary,v_commission from employees WHERE employee_id=1;
--I use IF conditions to give employee a category 
IF v_commission is not null and v_salary>80000 then
dbms_output.put_line('High-value manager with commission');
ELSIF 
v_commission is not null and v_salary<= 80000 then
dbms_output.put_line('Manager with commission, standard tier');
ELSIF 
v_commission is null and v_salary> 90000 then
dbms_output.put_line('Senior employee, consider adding a commission incentive');
ELSE
dbms_output.put_line('Standard employee profile');
end if;
--it also calculate the employee's potential total earnings.
--NVL uses 0 when  the commission is empty , so the calculation does not give null.
v_potential:=v_salary + (v_salary * NVL(v_commission, 0));
dbms_output.put_line('Employees total potential earnings: '||v_potential);
end;
/
--=====================================
--Task C2: Course availability check
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
-- I use %type to gives each variable the same datatype as its column stores the course name.
-- stores the number of students enrolled in the course 
v_enrolled number;
--stores the maximum number of students
v_maxstudent courses.max_students%type;
--stores availability message
v_status VARCHAR2(70);
--stores the course name
v_coursename courses.course_name%type;
begin
--This block checks the enrollment of course 103. it gets the maximum capacity and current enrollment
select course_name,max_students into v_coursename,v_maxstudent from courses where course_id=103;
--it count the students enrolled in in course 103.
select count(*) into v_enrolled from enrollments where course_id=103;
--it uses conditions to show the availability status. the status depends on how full the course is.less than half full.
IF v_enrolled<(v_maxstudent*0.5) then
v_status:='Open, plenty of seats available';
--between half full and 80% full
ELSIF
v_enrolled between (v_maxstudent * 0.5) and (v_maxstudent * 0.8) then
v_status:='Filling up, limited seats';
--more than 80%full, but still not full
ELSIF
v_enrolled>(v_maxstudent * 0.8) and v_enrolled < v_maxstudent then
v_status:='Almost full, enroll soon';
--no seats left
ELSIF
v_enrolled >= v_maxstudent then
v_status:='FULL, enrollment closed';
end if;
-- it display the course name, maximum capacity,  current enrollment and  availability status
dbms_output.put_line('Course Name:'||v_coursename);
dbms_output.put_line('Maximum Capacity:'|| v_maxstudent);
dbms_output.put_line('Current Enrollment:'||v_enrolled);
dbms_output.put_line('Availability Status:'||v_status);
end;
/
--=====================================
--Task C3: Student age check
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
--I use %type to give each variable the same datatype as its column stores the date of birth of the student
v_dateofbirth students.date_of_birth%type;
--it stores the date of the student enrolled
v_enrolledate students.enrollment_date%type;
--it stores the age of the student in  whole years
v_age number;
--It stores the year of the student enrolled
v_storeenrolled NUMBER;
begin
-- This block gets the date of birth and enrollment date of  student 1020. 
select date_of_birth,enrollment_date into v_dateofbirth,v_enrolledate from students where student_id=1020;
--It calculates the student's age and enrollment year and
--I use trunc to removes the decimal, so only complete years are counted 
v_age:=TRUNC(MONTHS_BETWEEN(SYSDATE, v_dateofbirth) / 12);
v_storeenrolled:=EXTRACT(year from v_enrolledate);
--It uses conditions to show the student's age category under 18
IF v_age<18 then
dbms_output.put_line( 'Minor student, parental consent required' );
-- it shows the age of students from 18 to 25
ELSIF
v_age between 18 and 25 then
dbms_output.put_line('Traditional student age');
--it shows students age over 25
ELSE
-- it only run if the age is not under 18 and not between 18 and 25, the student is over 25
dbms_output.put_line('Mature student, eligible for the evening program');
end if;
-- and whether the students joined in 2023 or enrolled in 2023
IF
v_storeenrolled=2023 then 
dbms_output.put_line('First-year cohort (2023)');
-- it shows the  students who enrolled in another year.
ELSE
--if the students did not enroll in 2023, it display the year he joined.
dbms_output.put_line('Joined in '||v_storeenrolled);
end if;
end;
/

--Section D: 
--=====================================
--Task D1: Score to Grade Conversion
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
--I use %type to give each variable the same datatype as its column 
--it stores the grade saved in  the enrollments table
v_grade enrollments.grade%type;
-- it stores the score saved in the enrollmentstable
v_score enrollments.score%type;
--it stores the grade calculated from the score
v_compare varchar2(30);
begin
--this block gets the grade and the score for enrollment 5.
select grade,score into v_grade,v_score from enrollments where enrollment_id=5;
--it calculates the grade from the score.
--seaarched case checks each condition in order and stops at the first one that is true.
v_compare:=CASE
-- it shows 90 above
WHEN
v_score>=90 THEN 'A'
--it shows 80 to 89.99
when
v_score>=80  then 'B'
--it shows 70 to 79.99
when
v_score>=70 THEN 'C'
--it shows 60 to 69.99
WHEN
v_score>=60 then 'D'
--it shows no score yet
 when 
 v_score is null then 'Not yet graded'
 --it shows below 60
 ELSE 'F'
end;
--it the compare the calculated grade with the stored grade
--the result shows whether the two grades match.
if
v_grade = v_compare THEN
    dbms_output.put_line('Grade match: YES');
  else
    dbms_output.put_line('Grade match: NO (stored ' || NVL(v_grade, 'NULL') ||', computed ' || v_compare || ')');
end if;
end;
/
--=====================================
--Task D2: Department Building Codes
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
--I use %type to give each avriable the same datatype  as its column 
--it stores the department name.
v_department departments.department_name%type;
--it stores the department budget
v_budget departments.budget%type;
--it stores building code
v_buildingcode varchar2(100);
--it stores the funding status
v_buggetstatus VARCHAR2(100);
begin
--this block gets the department name and budget.
select department_name,budget into v_department,v_budget from departments where department_name='Computer Science';
-- it uses case to assign a building code to the dapartment.
-- a simple case compares the department name with when.
v_buildingcode:=CASE v_department 
WHEN
'Computer Science' THEN  'BLD-CS | ICT Wing'
WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
WHEN 'Business' THEN 'BLD-BS | Commerce Wing' 
WHEN 'Engineering' THEN  'BLD-EN | Technical Wing'
WHEN 'Psychology' THEN  'BLD-PS | Humanities Wing'
--any other department gets the general code
ELSE 'BLD-GN | General Wing'
end;
--it also checks the budget and gives a funding status.
-- a case expression checks the budget range 
v_buggetstatus:=CASE
--it shows above 600000
WHEN v_budget> 600000 THEN  'Well Funded'
--it shows  400000 to 600000
WHEN v_budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
--it shows below 400000  
ELSE 'Underfunded'
end;
-- finally, it displays the department information include department name,building code and budget status.
dbms_output.put_line('Department Name: '||v_department);
dbms_output.put_line('Building Code: '||v_buildingcode);
dbms_output.put_line('Budget Status: '||v_buggetstatus );
end;
/
--=====================================
--Task D3: Job Title Rank
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
-- I uses %%type to give each a variable the same datatype  as its column 
--it stores the employee first name
v_first_name employees.first_name%type;
--it stores the employee last name
v_last_name employees.last_name%type;
--it stores the employee job title
v_job_title employees.job_title%type;
--it stores the employee salary
v_salary employees.salary%type;
--it stores the employee rank number
v_ranknumber number;
-- it stores the employee rank title
v_ranktitle VARCHAR2(30);
begin
-- this block gets the employee's name,job title,and salary
select first_name,last_name,job_title,salary into v_first_name ,v_last_name,v_job_title ,v_salary from employees where employee_id=14;
-- it uses case to assign a rank number and rank title.
-- a searched case checks each conditions in order and stops at the first one that is true.
CASE
WHEN v_job_title='Full Professor' then v_ranknumber:=1; v_ranktitle:='Senior Academic';
WHEN v_job_title='Associate Professor' then v_ranknumber:=2; v_ranktitle:='Mid Academic';
WHEN v_job_title='Assistant Professor' then v_ranknumber:=3; v_ranktitle:='Junior Academic';
WHEN v_job_title like'%Developer%'or v_job_title like '%Engineer%' then v_ranknumber:=4; v_ranktitle:='Technical Staff';
WHEN v_job_title like'%Admin%'or v_job_title like '%Coordinator%' then v_ranknumber:=5; v_ranktitle:='Administrative Staff';
--any other job title
ELSE v_ranknumber:=6; v_ranktitle:='General Staff';
end case;
--it displays the employee information and rank.
dbms_output.put_line('Employee Names: '||v_first_name||' '||v_last_name);
dbms_output.put_line('Job Title: '||v_job_title);
dbms_output.put_line('Rank Number: '||v_ranknumber);
dbms_output.put_line('Rank Title: '||v_ranktitle);
dbms_output.put_line('Salary: '||v_salary);
--it also checks if the employee is eligible for promotion.
--rank 2 or better means rank 1 or 2, and the salary must be below 100000.
 IF v_ranknumber<=2 and v_salary < 100000 THEN
 dbms_output.put_line('Promotion eligible');
 ELSE
 dbms_output.put_line('Not eligible for promotion yet');
 end if;
end;
/

--sectionE
--=====================================
--Task E1: Basic Loop Tuition Fee Calcilator
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
--I uses %type to give each variable the same datatype as its column.
--it stores the course id and it starts with course 101.
v_courseid courses.course_id%type:=101;
--it sotres course name in the course table 
v_cousesname courses.course_name%type;
--it stores credits in the course table 
v_credit courses.credits%type;
--it stores the total credids added so far
v_totalcredits number:=0;
--it stores the total tuition added so far
v_totaltuition number:=0;
--it stores the tuition for one credit  
v_money number:=150000;
begin
-- this block stsrts with course 101 and adds course credits.
--a basic loop repeats the lines inside it until exit when is true 
loop
--it uses to get the name and credits of the current course
select course_name,credits into v_cousesname ,v_credit from courses where course_id=v_courseid;
--it also calculates the tuition cost for the courses.
v_totalcredits:=v_totalcredits+v_credit;
v_totaltuition:=v_totaltuition+(v_credit*v_money);
dbms_output.put_line('Added: '||v_cousesname||' ('||v_credit||') | Total: ' ||v_totalcredits|| ' credits | RWF '||to_char(v_totaltuition,'FM999,999,999'));
--it continues until the total credits reach 15 r more
exit WHEN v_totalcredits>=15;
--it move to the next course
v_courseid:=v_courseid+1;
end loop;
-- finally, it displays the total credits , total tution, and average cost per credit
dbms_output.put_line('Final Total Credit: '||v_totalcredits);
dbms_output.put_line('Final Total tution: RWF '||to_char(v_totaltuition,'FM999,999,999'));
dbms_output.put_line('Average cost per credit: RWF  '||to_char(v_totaltuition/v_totalcredits,'FM999,999,999'));
end;
/

--=====================================
--Task E2: While Loop Department Salary report 
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
--this block uses acursor to read Computer Science employees.
CURSOR v_cursoremployee is select first_name,last_name,salary from employees where department='Computer Science';
--this variable holds one row fetched from the cursor
v_cursorrecord v_cursoremployee%rowtype;
--it stores the number of employees
v_countrow number:=0;
-- it stores the total number of  all salary 
v_totalsalary number:=0;
--it stores the number of salaries above 75000
v_highearners number:=0;
--it stores the number of salaries below 65000
v_lowearners number:=0;
--it stores the biggest salary found so far
v_max_salary number:=-1;
--it stores the name of the highest paid employee
v_highestpaid varchar2(80);

begin

open v_cursoremployee;
--it first fetch before the loop , so the loop knows if there is  arow  
fetch v_cursoremployee into v_cursorrecord;
-- the loop run while a row was found
while v_cursoremployee%found loop
--it counts the employees and adds their salaries 
v_countrow:=v_countrow+1;
v_totalsalary:=v_totalsalary+v_cursorrecord.salary;
--it count high and low earners based on their salaries .
--high earners: salary above 75000 
IF v_cursorrecord.salary>75000 then v_highearners:=v_highearners+1;
end if;
--it also finds the employees with the highest salary.
-- it keep the biggest salary and the name of its owner 
if v_cursorrecord.salary<65000 then v_lowearners:=v_lowearners+1;
end if;
if v_cursorrecord.salary>v_max_salary then v_max_salary:=v_cursorrecord.salary;
v_highestpaid:=v_cursorrecord.first_name||' '||v_cursorrecord.last_name;
end if;
--it fetch the next row 
fetch v_cursoremployee into v_cursorrecord;
end loop;
close v_cursoremployee;
--finally ,it displays the salary report
DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
DBMS_OUTPUT.PUT_LINE('Total Employees: '||v_countrow);
DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF '||to_char(v_totalsalary,'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '||to_char(round(v_totalsalary/v_countrow,2),'FM999,999,99'));
DBMS_OUTPUT.PUT_LINE('High Earners (>75k): '||v_highearners);
DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '||v_lowearners);
DBMS_OUTPUT.PUT_LINE('Highest Paid: '||v_highestpaid||' -RWF '||to_char(v_max_salary,'FM999,999,999') );
DBMS_OUTPUT.PUT_LINE('==================================================');
end;
/
--=====================================
--Task E3: For Loop Academic Perfomance Table
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
-- variable used to store the full name of each student
v_name varchar2(100);
--it stores the student's gpa from the students table
v_gpa students.gpa%type;
--it stores the number of courses each student has enrolled i
v_enrollment number;
--these variable are used to count students in eacg gpa category
v_case_gpa varchar2(40);
v_case_enroll varchar2(40);
v_Summa number:=0;
v_Magna number:=0;
v_Cum  number:=0;
v_satif number:=0;
v_proba number:=0;
-- this variable counts the total number of students displayed
v_print number:=0;
begin
-- this loop goes through student ids from 1001 to1010
for v_loo in 1001..1010 loop
-- get the first name,last name and gpa of current student
--the full name is created by joining the first name and last name
select first_name||' '|| last_name,gpa into v_name,v_gpa from students where student_id=v_loo;
-- count the number of courses the current student has enrolled in. the result is store in the enrollment variable
 SELECT COUNT(*)
        INTO v_enrollment
        FROM enrollments
        WHERE student_id =v_loo;
--checks the student's gpa and assign the correct performance category
--each gpa range has its own performance label
v_case_gpa := case
when v_gpa>=3.9 then 'Summa Cum Laude'
when v_gpa>=3.7 then 'Magna Cum Laude'
when v_gpa>=3.5 then 'Cum Laude'
when v_gpa>=3.0 then 'Satisfactory'
else 'Probation'
end;
--count the student belongs to a category, its counter increases by one
  case v_case_gpa 
when 'Summa Cum Laude' then v_Summa :=v_Summa +1;
when 'Magna Cum Laude' then v_Magna:=v_Magna +1;
when 'Cum Laude' then v_Cum:=v_Cum  +1;
when 'Satisfactory' then v_satif:=v_satif +1;
else v_proba:=v_proba +1;
end case;
--check the number of enrollments and assign the correct course load
-- students with 0 or 1 enrollments are under enrolled
--students with 2 or 3 enrollments have normal load
--students with 4 or more enrollments have a full load
v_case_enroll:= case
when v_enrollment<=1 then 'Under-enrolled'
when v_enrollment<=3 then 'Normal Load'
else 'Full Load'
end;
--increase the total number of students printed by one
v_print:=v_print +1;
-- display the students's id,name,gpa,performance and course load
dbms_output.put_line('ID:'||v_loo||' | '||v_name||' | GPA:'||v_gpa||' | '||v_case_gpa||' | '||v_case_enroll);
--end the loop and continue with the next student id
end loop;
-- display the total number of students processed by the loop
dbms_output.put_line('Number of Students:'||v_print);
--display the total number of students in each performance category
dbms_output.put_line('Total Summa Cum Laude:'||v_Summa );
dbms_output.put_line('Total Magna Cum Laude:'||v_Magna);
dbms_output.put_line('Total Cum Laude:'||v_Cum );
dbms_output.put_line('Total Satisfactory:'||v_satif);
dbms_output.put_line('Total Probation:'||v_proba);
-- end of the pl/sql block
end;
/
--Section F
--=====================================
--Task F1: Employee Profile
--Student:Nurssah Ufitinema | 29584
--====================================
SET SERVEROUTPUT ON
DECLARE
-- this variable it store the complete row of an employees table beacuse l use %rowtype
v_emp employees%rowtype;
--it stores the year the employee has worked 
v_service number;
--it stores the employee's service status
v_service_status varchar2(80);
--it stores the  employee's pay grade
v_grade varchar2(30);
-- it stores the raise status
v_store_raise varchar2(30);
--intialization the salary loop variable to 0
v_salary_loop number:=0;
--it stores the number of colleagues who earn more than the employee
v_more_highest_salary number:=0;
----intialization the counter variable to 0
v_count number:=0;
--it stores the proposed salary 
v_proposed number;
begin
--displays the employee record with id 5 and stores the complete row in v_mp
 select * into v_emp from employees where employee_id=5;
 --calculates the employee's years of service from the hire date until today
 v_service:=MONTHS_BETWEEN(SYSDATE,  v_emp.hire_date) / 12;
 -- checks the employees years of service 
 IF
 v_service<2 then v_service_status:='Probationary';
 --checks if service are between 2 and 5 years
elsif v_service between 2 and 5 then v_service_status:='Confirmed';
--it uses when service is more than 5 years
else v_service_status:='Senior Staff';
-- end if statement
end if;
--pay grade
-- Pay grade:
-- 1 = 1,000,000 and above
-- 2 = 900,000 to 999,999
-- 3 = 700,000 to 899,999
-- 4 = 500,000 to 699,999
-- 5 = below 500,000
v_grade := case
when v_emp.salary>=100000 then 1
when v_emp.salary>=85000 then 2
when v_emp.salary>=70000 then 3
when v_emp.salary>=55000 then 4
else 5
end;
--checks if the employee should get a raise
IF
v_emp.salary<85000 and v_service >3 then v_store_raise:='Raise recommended';
--Add 10% to the current salary
v_proposed:=v_emp.salary*1.10;
--used when the employee does not qualify for a raise 
else v_store_raise:='No raise due';
--no raise , so salary stays the same
v_proposed:=v_emp.salary;
end if;
--Goes through employees in the same department
for v_i in (select employee_id,salary from employees where department=v_emp.department) loop
-- check if college earns more than employee 5
if  v_i.salary>v_emp.salary then v_more_highest_salary:=v_more_highest_salary+1;
end if;
--checks the salary of each employee
if v_i.salary>v_salary_loop then v_salary_loop:= v_i.salary;
end if;
-- count employee other than employee 5
if v_i.employee_id != v_emp.employee_id then v_count:=v_count+1;
end if;
end loop;
-- display a line
DBMS_OUTPUT.PUT_LINE('====================================================');
-- display the report title
    DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
    -- display the system name
    DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
    -- display a line
   DBMS_OUTPUT.PUT_LINE('========================================');
    --prints the employee's name and id
  DBMS_OUTPUT.PUT_LINE('Employee: '||v_emp.first_name||' '||v_emp.last_name||' (ID: '||v_emp.employee_id||')');
    -- displays the department
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    --display the job title
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    --printss the hire date and years of service 
   DBMS_OUTPUT.PUT_LINE('Hire Date: '||TO_CHAR(v_emp.hire_date,'DD-MON-YY')||' | Years of Service: '||TO_CHAR(ROUND(v_service,1),'FM990.0'));
    --prints the service status
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    --prints the line
   DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    --prints the salary and pay grade
   DBMS_OUTPUT.PUT_LINE('Salary: RWF '||TO_CHAR(v_emp.salary,'FM999,999,999')||' | Pay Grade: '||v_grade);
    --prints the raise status
    DBMS_OUTPUT.PUT_LINE('Raise Status: '||v_store_raise );
    --prints the proposed salary
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF '||TO_CHAR(v_proposed,'FM999,999,999'));
    --prints a line
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    --prints the number of college
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: '||v_count);
    --prints the Highest Salary
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF '||TO_CHAR(v_salary_loop,'FM999,999,999'));
    ----prints the number of college earning more 
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: '||v_more_highest_salary);
   DBMS_OUTPUT.PUT_LINE('========================================');
end;
/
--Section G
----=====================================
--Task G1 :Plain SQL version of the E2 report
--Student:Nurssah Ufitinema | 29584
--====================================
--gets the total number of employees and salary information
-- the outer  select shows the results of the two subqueries is in one row 
select total_employees,total_salary,average_salary,high_earners,low_earners,highest_paid_name,highest_salary from
(select count(*) as total_employees, sum(employees.salary) as total_salary,
--first sub query:the totals for Computer Science , one row 
round(avg(employees.salary),2) as average_salary,
-- average salary ,rounded to decimal places 
--count employees earning more than 75000
sum(case when employees.salary>75000 then 1 else 0 end) as high_earners,
--counts employees earning less than 65000
sum(case when employees.salary<65000 then 1 else 0 end) as low_earners
--uses the employee table and selects only employees from Computer Science
from employees
where employees.department='Computer Science'),
--gets the name and salary of the highest paid employee
--second subquery:one row ,joined  to the first name with comma(no join condition used )
(select employees.first_name||' '||employees.last_name as highest_paid_name,
employees.salary as highest_salary
from employees
where employees.department='Computer Science'
--finds the employee with the highesr salary in Computer Science 
and employees.salary=(select max(employees.salary)
 from employees
where employees.department='Computer Science'));




