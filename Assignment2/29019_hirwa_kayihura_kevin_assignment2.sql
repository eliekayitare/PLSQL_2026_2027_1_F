-- ==========================================================================================
-- Course       : INSY 8311 - Database Development with PL/SQL
-- Assignment2  : PL/SQL Fundamentals (Variables, Conditions and Loops)
-- Database     : Oracle Database 21c XE (XEPDB1)
-- Tool         : Oracle SQL Developer (VS Code Extension)
-- ==========================================================================================


-- ===========================================
-- SECTION A:           SQL Recap
-- ===========================================


-- ===========================================
-- TASK A1(a): Department Summary (LEFT JOIN + Correlated Subquery)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

select departments.department_name, 
        departments.LOCATION, 
        count(employees.employee_id) as num_employee, 
        NVL(sum(employees.salary),0) as total_salary_bill,
        NVL(round(avg(employees.salary),2),0) as avg_salary,
        (select count(*) from courses where courses.department = departments.department_name) as num_courses

from DEPARTMENTS 
left join EMPLOYEES on employees.department = departments.department_name
group by departments.department_name, departments.location
order by total_salary_bill desc;

-- Approach: lists every department with its location, headcount, total salary bill, average salary
-- and number of courses offered. The LEFT JOIN from DEPARTMENTS to EMPLOYEES keeps departments that 
-- have no employees, and NVL turns their NULL totals into 0 ofc when it's null.The course count is 
-- a correlated subquery, so it is calculated separately for each department and is not multiplied
--  by the number of employees. The result is ordered by total salary bill, descending order as per the instructions.



-- ===========================================
-- TASK A1(b): Departments Over Budget (GROUP BY + HAVING)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

select  departments.department_name,
        departments.budget,
        sum(employees.salary) as total_salary_bill,
        sum(employees.salary) - departments.budget as amount_over_budget 
from departments 
inner join employees on employees.department = departments.department_name
group by departments.department_name, departments.budget
having sum(employees.salary) > departments.budget;

-- we select only the departments whose total salary bill is higher than their budget.
-- group by builds one row per department, and having filters on the summed salary, which where
-- cannot do because where runs before the aggregation. an inner join is enough here, because 
-- a department with no employees has no salary bill that could exceed its budget.


-- ===========================================
-- SECTION B:           VARIABLES
-- ===========================================

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

set serveroutput on
declare 
v_course_name courses.course_name%type;
v_num_credits courses.credits%type;
v_date date:= date '2024-09-01';
v_bool boolean;

begin
select course_name, credits into v_course_name, v_num_credits from courses where course_id = 102;
if v_num_credits >=3 then  
    v_bool:= TRUE;
else   
    v_bool:=FALSE;
end if;

dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_num_credits);
dbms_output.put_line('Semester Start: ' || TO_CHAR(v_date, 'DD-MON-YY'));
if v_bool then
    dbms_output.put_line('Heavy Course: TRUE' );
else
    dbms_output.put_line('Heavy Course: FALSE');
end if;

end;
/

-- here we fetchee one course into variables and prints four formatted values.
-- set serveroutput on enables dbms_output so the results are displayed.
-- v_course_name and v_num_credits are declared with %type, so they follow the data types of the
-- courses columns. v_date is initialised with a date literal. v_bool is set after the 
-- select into, because the credits are only known once the row is fetched;
-- it is true when the course has 3 or more credits.


-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================
declare 
v_course_name courses.COURSE_NAME%TYPE;
v_instructor courses.INSTRUCTOR%TYPE;
v_credits courses.CREDITS%TYPE;
v_max courses.MAX_STUDENTS%TYPE;

begin
select course_name, instructor, credits,max_students into v_course_name, v_instructor,v_credits,v_max from courses where course_id = 110;
dbms_output.put_line('Course Name: ' || v_course_name);
dbms_output.put_line('Instructor: ' || v_instructor);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Maximum students: ' || v_max);

if v_max <=  25 then
    dbms_output.put_line('Limited seats available!');
end if;
end;
/

-- each variable takes its data type from the matching courses column through %type.
-- select into fetches the name, instructor, credits and max_students of course 110
-- in one statement; it needs exactly one matching row.
-- the if prints 'limited seats available!' only when max_students is 25 or fewer.



-- ===========================================
-- TASK B3: %ROWTYPE and Years of Service
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

declare
v_employee employees%rowtype;
begin 
select * into v_employee from employees where employee_id = 22;

dbms_output.put_line('Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
dbms_output.put_line('Department: ' || v_employee.department);
dbms_output.put_line('Salary: ' || v_employee.salary);
dbms_output.put_line('Hire Year: ' || extract(year from v_employee.hire_date));
dbms_output.put_line('Completed Years: ' || trunc(months_between(sysdate, v_employee.hire_date)/12));
end;
/
-- v_employee is declared with %rowtype, so it holds a complete row of employees, and
-- select * into fills it for employee 22. each field is read like this record.column .
-- extract(year from hire_date) returns the hire year.
-- months_between(sysdate, hire_date) / 12 gives the years of service, and trunc keeps only the
-- complete years.


-- ======================================================================
-- SECTION C:           IF/ ELSIF/   ELSE Condition
-- =======================================================================

-- ===========================================
-- TASK C1: Employee Commission Checker (IF / ELSIF / ELSE)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================


declare
v_employee employees%rowtype;

begin
select * into v_employee from employees where employee_id =1 ;
if v_employee.commission_pct is not null and v_employee.salary > 80000 then
    dbms_output.put_line('High-value manager with commission');

elsif v_employee.commission_pct is not null and v_employee.salary <= 80000 then
    dbms_output.put_line('Manager with commission, standard tier');

elsif v_employee.commission_pct is null and v_employee.salary > 90000 then
    dbms_output.put_line('Senior employee, consider adding a commission incentive');

else
    dbms_output.put_line('Standard employee profile');

end if;
dbms_output.put_line('Total potential earnings: ' || (v_employee.salary + (v_employee.salary * NVL(v_employee.commission_pct,0))));
end;
/

-- employee 1 is fetched into a %rowtype record, and an if / elsif / else prints
-- exactly one message. the branches are checked respectively and the default message for everything else.
-- nvl treats a missing commission as 0, so the result is never null.



-- ===========================================
-- TASK C2: Course Availability Check
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

declare
v_course_id number := 103; 
v_enrolled number;
v_max courses.max_students%TYPE;
v_course_name courses.COURSE_NAME%TYPE;

begin
select count(student_id) into v_enrolled from enrollments where v_course_id = enrollments.course_id;
select course_name, max_students into v_course_name,v_max from courses where courses.course_id = v_course_id;

dbms_output.put_line('Course Name: ' || v_course_name);
dbms_output.put_line('Maximum Capacity: ' || v_max);
dbms_output.put_line('Current enrollment: ' || v_enrolled );

if v_enrolled < v_max * 0.5 then
    dbms_output.put_line('Availability status: Open, plenty of seats available');

elsif v_enrolled between v_max * 0.5 and v_max * 0.8 then   
    dbms_output.put_line('Availability status: Filling up, limited seats');
elsif v_enrolled > v_max * 0.8 and v_enrolled < v_max then
    dbms_output.put_line('Availability status: Almost full, enroll soon');
elsif v_enrolled >= v_max then
    dbms_output.put_line('Availability status: FULL, enrollment closed');
else
    dbms_output.put_line('Availability status: No clue');
end if;

end;
/

-- the course id is stored in a variable and used by both queries.
-- the first select counts the rows of enrollments for the course to get the current enrollment;
-- the second fetches the course name and maximum capacity.
-- the if / elsif compares the enrollment accordingly



-- ===========================================
-- TASK C3: Student Age Check
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

declare
v_stU STUDENTS%ROWTYPE;
v_year number ;
begin
select * into v_stu from students where student_id = 1020;
v_year:= trunc(MONTHS_BETWEEN(sysdate,v_stu.date_of_birth) / 12);

dbms_output.put_line('Student Name: ' || v_stu.first_name || ' ' || v_stu.last_name);
dbms_output.put_line('Age: ' || v_year);

if v_year < 18 then
    dbms_output.put_line('Minor student, parental consent required');
elsif v_year >= 18 and v_year <=25 then
    dbms_output.put_line('Traditional student age');
elsif v_year>25 then
    dbms_output.put_line('Mature student, eligible for the evening program');
end if;

if extract(year from v_stu.enrollment_date) = 2023 then
    dbms_output.put_line( 'First-year cohort (2023)');
else
    dbms_output.put_line('Joined in '||extract(year from v_stu.enrollment_date));
end if;
end;
/

-- student 1020 is fetched into a students%rowtype record.
-- the age in whole years is trunc(months_between(sysdate, date_of_birth) / 12).
-- the first if / elsif classifies the age group: under 18 is a minor, 18 to 25 is traditional age,
-- and over 25 is a mature student.
-- a separate second if compares the year of enrollment_date with 2023 and prints the year

-- ======================================================================
-- SECTION D:           CASE Statements and Expressions
-- =======================================================================

-- ===========================================
-- TASK D1: Score to Grade Conversion (Searched CASE)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

declare 
v_enroll enrollments%rowtype;
v_grade varchar2(20);
begin

select * into v_enroll from enrollments where enrollment_id = 5;
case 
    when v_enroll.score >= 90 then
        v_grade := 'A';
    when v_enroll.score >= 80  then
        v_grade := 'B';
    when v_enroll.score >= 70  then
        v_grade := 'C';
    when v_enroll.score >= 60  then
        v_grade := 'D';
    when v_enroll.score < 60 then
        v_grade := 'F';
    when v_enroll.score is null then
        v_grade := 'Not yet graded';
    end case;

    if v_enroll.grade = v_grade then
        dbms_output.put_line('Grade match: YES');
    else
        dbms_output.put_line('Grade match: NO (stored ' || v_enroll.grade || ', computed ' || v_grade ||')');
    end if;
end;
/
-- enrollment 5 is fetched into an enrollments%rowtype record, which gives access to both
-- the score and the stored grade.
-- a searched case converts the numeric score to a letter grade: 90 and above is a, 80 and above is b,
-- 70 and above is c, 60 and above is d, below 60 is f, and a null score means 'not yet graded'.
-- the computed grade is then compared with the stored grade and the result is printed, showing both
-- values when they differ.


-- ===========================================
-- TASK D2: Department Building Codes (Simple CASE)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================


declare
v_depar departments%rowtype;
v_building_code varchar2(100);
begin 
select * into v_depar from departments where department_name = 'Computer Science';
    case v_depar.department_name 
        when 'Computer Science' then
            v_building_code := 'BLD-CS | ICT Wing';
        when 'Mathematics' then
            v_building_code := 'BLD-MT | Science Wing';
        when 'Business' then
            v_building_code := 'BLD-BS | Commerce Wing';
        when 'Engineering' then
            v_building_code := 'BLD-EN | Technical Wing';
        when 'Psychology' then
            v_building_code := 'BLD-PS | Humanities Wing';
        else 
            v_building_code := 'BLD-GN | General Wing';
    
    end case;
        dbms_output.put_line('Department: ' || v_depar.department_name);
        dbms_output.put_line('Building Code: ' || v_building_code);


    dbms_output.put_line('Budget is: ' ||
        case
            when v_depar.budget > 600000 then 'Well Funded'
            when v_depar.budget >= 400000 then 'Adequately Funded'
            else 'Underfunded'
        end);
end;
/

-- the computer science row of departments is fetched into a %rowtype record.
-- a simple case compares department_name with fixed values to assign the building code, and the
-- else branch gives the general wing code to any other department. and then we have the budget status


-- ===========================================
-- TASK D3: Job Title Rank (Searched CASE)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================
declare
v_emp employees%rowtype;
v_rank_num number;
v_rank_title varchar2(100);

begin

select * into v_emp from employees where employee_id = 14;
case  
    when v_emp.job_title='Full Professor' then
        v_rank_num:= 1;
        v_rank_title := 'Senior Academic';

    when v_emp.job_title= 'Associate Professor' then
        v_rank_num := 2;
        v_rank_title := 'Mid Academic';

    when v_emp.job_title= 'Assistant Professor' then
        v_rank_num := 3;
        v_rank_title := 'Junior Academic';
    
    when v_emp.job_title like '%Developer%' or v_emp.job_title like '%Engineer%' then
        v_rank_num := 4;
        v_rank_title := 'Technical Staff';

    when v_emp.job_title like '%Admin%' or  v_emp.job_title like'%Coordinator%' then
        v_rank_num := 5;
        v_rank_title := 'Administrative Staff';
    else
        v_rank_num:= 6;
        v_rank_title := 'General Staff';

end case;
    dbms_output.put_line('Employee Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    dbms_output.put_line('Job Title: ' || v_emp.job_title);
    dbms_output.put_line('Rank Number: ' || v_rank_num);
    dbms_output.put_line('Rank Title: ' || v_rank_title);
    dbms_output.put_line('Salary: ' || to_char(v_emp.salary,'999,999'));
    if v_rank_num > 2 and v_emp.salary < 100000 then
        dbms_output.put_line('Promotion eligible');
    else
        dbms_output.put_line('Not eligible for promotion yet');
    end if;
end;
/
-- employee 14 is fetched into a %rowtype record.
-- a searched case on job_title assigns the rank number and rank title: the three professor titles are
-- matched exactly titles arematched with like patterns, and the else branch gives rank 6, general staff.
-- the final if decides the promotion message from the rank number and a salary limit of 100000


-- ================================================================
-- SECTION E:           Loops
-- ===============================================================

-- ===========================================
-- TASK E1: Tuition Fee Calculator (Basic LOOP)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================
declare
v_credit_cost number := 150000;
v_course courses%rowtype;
v_credit_num number :=0;
v_start_id number := 101;
v_total number := 0;
begin
loop
    select * into v_course from courses where course_id = v_start_id;
    v_credit_num := v_credit_num + v_course.credits;
    v_total := v_total + (v_course.credits * v_credit_cost);
    dbms_output.put_line('Added: ' || v_course.course_name || ' (' || v_course.credits  || ') | Total: ' || v_credit_num || ' credits | RWF ' || to_char(v_total,'999,999,999'));
exit when v_credit_num >= 15;
    v_start_id := v_start_id +1;
end loop;
    dbms_output.put_line('Total cost: RWF' || to_char(v_total,'999,999,999'));
    dbms_output.put_line('Average cost per credit: RWF' || to_char(v_credit_cost,'999,999,999'));

end;
/
-- a basic loop ... exit when ... end loop adds one course per iteration, starting at course 101.
-- v_credit_cost holds the tuition rate of rwf 150000 per credit.
-- each iteration fetches the current course into a courses%rowtype record, adds its credits to the
-- running total, recalculates the tuition (total credits * rate) and prints a line.
-- exit when stops the loop as soon as the total reaches 15 credits or more; otherwise the course id
-- is increased by one and the loop continues. after the loop, the final tuition and the cost per credit are printed.



-- ===========================================
-- TASK E2: Department Salary Report (WHILE Loop)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

declare

    cursor emp_cursor is
        select employee_id, first_name, last_name, salary from employees
            where department = 'Computer Science';
    v_employee_id employees.employee_id%type;
    v_first_name employees.first_name%type;
    v_last_name employees.last_name%type;
    v_salary employees.salary%type;



    v_total_employees number:=0;
    v_total_salary number:=0;
    v_high_earners number:=0;
    v_low_earners number:=0;

    v_highest_salary number:=0;
    v_highest_name varchar2(100);

begin
    open emp_cursor;
    fetch emp_cursor into v_employee_id, v_first_name, v_last_name,v_salary;

    while emp_cursor%found loop
        v_total_employees := v_total_employees + 1;

        v_total_salary := v_total_salary + v_salary;

        if v_salary > 75000 then
            v_high_earners:= v_high_earners + 1;
        end if;

        if v_salary < 65000 then
            v_low_earners := v_low_earners + 1;
        end if;

        if v_salary > v_highest_salary then
            v_highest_salary := v_salary;
            v_highest_name := v_first_name || ' ' || v_last_name;
        end if;

        fetch emp_cursor into v_employee_id, v_first_name, v_last_name, v_salary;
    end loop;

    close emp_cursor;

dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_total_employees);
dbms_output.put_line('Total Salary Bill: RWF ' || to_char(v_total_salary,'999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || v_total_salary / v_total_employees);
dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
dbms_output.put_line('Highest Paid: ' || v_highest_name ||  ' - RWF ' || to_char(v_highest_salary,'999,999,999'));
dbms_output.put_line('==========================================');

end;
/
-- an explicit cursor selects all computer science employees, and a while loop on
-- emp_cursor%found processes them one by one.
-- the first fetch happens before the loop; the second fetch at the end of the loop body moves the
-- cursor forward, and without it the loop would never end.
-- for each employee the loop adds to the total salary, counts high earners above 75000 and low
-- earners below 65000, and keeps the name and salary of the highest-paid employee.
-- after the loop the cursor is closed and the report is printed; the average is total salary divided
-- by the number of employees.
-- the totals should agree with the computer science row of a1(a).


-- ===========================================
-- TASK E3: Academic Performance Table (FOR Loop)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================


declare
v_stu students%rowtype;
v_count number:=0;
v_class varchar2(50);
v_enroll varchar2(50);
v_students_printed NUMBER := 0;
v_summa_count NUMBER := 0;
v_magna_count NUMBER := 0;
v_cum_count NUMBER := 0;
v_satisfactory_count NUMBER := 0;
v_probation_count NUMBER := 0;


begin 
for i in 1001..1010  loop
    select * into v_stu from students where student_id = i;
    select count(*) into v_count from enrollments where student_id = i;

case 
    when v_stu.gpa >= 3.9 then
        v_class:='Summa Cum Laude';
        v_summa_count := v_summa_count +1;

    when v_stu.gpa >=3.7 and v_stu.gpa <3.9 then
        v_class:='Magna Cum Laude';
        v_magna_count := v_magna_count +1;


    when v_stu.gpa >=3.5 and v_stu.gpa <3.7 then
        v_class:='Cum Laude';
        v_cum_count := v_cum_count +1;


    when v_stu.gpa >=3.0 and v_stu.gpa <3.5 then
        v_class:='Satisfactory';
        v_satisfactory_count := v_satisfactory_count +1;

    else
        v_class:='Probation';
        v_probation_count := v_probation_count +1;

end case;
    v_students_printed := v_students_printed +1 ;

case 
    when v_count>=0 and v_count <=1 then
        v_enroll:='Under-enrolled';
    when v_Count>=2 and v_count<=3 then
        v_enroll:='Normal Load';
    else
        v_enroll:='Full Load';
end case;

dbms_output.put_line('ID:' || v_stu.student_id|| ' | ' || v_stu.first_name || ' ' || v_stu.last_name || ' | GPA: ' || v_stu.gpa|| ' | ' ||v_class || ' | ' || v_enroll);
v_count:=0;

end loop;

dbms_output.put_line('Students Printed: ' || v_students_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa_count);
dbms_output.put_line('Magna Cum Laude: ' || v_magna_count);
dbms_output.put_line('Cum Laude: ' || v_cum_count);
dbms_output.put_line('Satisfactory: ' || v_satisfactory_count);
dbms_output.put_line('Probation: ' || v_probation_count);
end;
/
-- a numeric for loop runs i from 1001 to 1010, so no manual counter or exit condition is needed.
-- each iteration fetches the student row name and gpa and counts the student's enrollments.
-- the first searched case assigns the performance label from the gpa and increases the counter of
-- that label; the second case assigns the course load from the number of enrollments
-- one formatted row is printed per student; after the loop the block prints the number of students
-- processed and the count for each performance label.

-- ================================================================
-- SECTION F:           Combined Challenge
-- ===============================================================

-- ===========================================
-- TASK F1: Employee Profile Report (Combined Challenge)
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================

declare
v_emp_tom employees%rowtype;
v_time_service number:=0;
v_service_status varchar2(50);
v_grade number:=0;
v_proposed_salary number:=0;
v_raise_status varchar2(100);
v_highest_salary number:=0;
v_count_more number:=0;
v_count_col number:=0;


begin
    select * into v_emp_tom from employees where employee_id = 5;
    -- =================================
    --         STEP 1
    -- =================================
    v_time_service := round(months_between(sysdate, v_emp_tom.hire_date) / 12,1);

    if v_time_service < 2 then
        v_service_status := 'Probationary';
    elsif v_time_service >=2 and v_time_service <=5 then
        v_service_status := 'Confirmed';
    else
        v_service_status := 'Senior Staff';
    end if;

    -- =================================
    --         STEP 2
    -- =================================

    CASE 
        WHEN v_emp_tom.salary < 50000 THEN 
            v_grade :=1;          
        WHEN v_emp_tom.salary < 65000 THEN 
            v_grade :=2;
        WHEN v_emp_tom.salary < 80000 THEN 
            v_grade := 3;
        WHEN v_emp_tom.salary < 95000 THEN 
            v_grade := 4;
        ELSE 
            v_grade := 5; 
    END case;

    if v_time_service > 3 and v_emp_tom.salary<85000 then
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_emp_tom.salary * 1.10;
    else
        v_raise_status := 'No raise due';
        v_proposed_salary := v_emp_tom.salary;

    end if;

    -- =================================
    --         STEP 3
    -- =================================
    v_highest_salary:= v_emp_tom.salary;
    for emp in (select * from employees where department = v_emp_tom.department and employee_id <> v_emp_tom.employee_id) loop
        v_count_col := v_count_col + 1;

        if emp.salary > v_emp_tom.salary then
            v_count_more := v_count_more + 1;
        end if;

        if v_highest_salary < emp.salary then
            v_highest_salary := emp.salary;
        end if;
    end loop;

    -- =================================
    --         STEP 4
    -- =================================

    dbms_output.put_line('===============================================');
    dbms_output.put_line('        EMPLOYEE PROFILE REPORT         ');
    dbms_output.put_line('       AUCA Staff Records System        ');
    dbms_output.put_line('===============================================');
    dbms_output.put_line('Employee: ' || v_emp_tom.first_name || ' ' || v_emp_tom.last_name || ' (ID: ' || v_emp_tom.employee_id || ')');
    dbms_output.put_line('Department: ' || v_emp_tom.department);
    dbms_output.put_line('Job Title: ' || v_emp_tom.job_title);
    dbms_output.put_line('Hire Date: ' || v_emp_tom.hire_date || ' | Years of Service: ' || v_time_service );
    dbms_output.put_line('Service Status: ' || v_service_status);
    dbms_output.put_line('-----------------------------------------------');
    dbms_output.put_line('Salary: RWF' || to_char(v_emp_tom.salary, '999,999') || ' Pay Grade: ' || v_grade);
    dbms_output.put_line('Raise Status: ' || v_raise_status);
    dbms_output.put_line('Proposed Salary: RWF ' || to_char(v_proposed_salary, '999,999'));
    dbms_output.put_line('-----------------------------------------------');
    dbms_output.put_line('Dept. Colleagues: '|| v_count_col);
    dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_highest_salary, '999,999'));
    dbms_output.put_line('Colleagues Earning More: ' || v_count_more);
    dbms_output.put_line('===============================================');

end;
/
-- one anonymous block for employee 5  combines %rowtype, if / elsif / else, case and a for loop.
-- step 1 : the full row is fetched into a %rowtype record; years of service are
-- months_between(sysdate, hire_date) / 12, classified as under 2 years probationary, 2 to 5 years
-- confirmed, and over 5 years senior staff.
-- step 2 : a case on salary assigns the pay grade. ranges: grade 1 below 50,000;
-- grade 2 from 50,000 to 64,999; grade 3 from 65,000 to 79,999; grade 4 from 80,000 to 94,999;
-- grade 5 from 95,000. if the service is over 3 years and the salary is below 85,000, the proposed
-- salary is the current salary * 1.10; otherwise the salary stays unchanged.
-- step 3 : a for loop over the colleagues in tom's department (excluding tom)
-- counts them, tracks the highest salary (starting from tom's own) and counts those earning more than tom.
-- last step : the results are printed and to_char adds thousands separators to the salaries.



-- ================================================================
-- SECTION G:           SQL
-- ===============================================================

-- ===========================================
-- TASK G1: Plain SQL Equivalent of the E2 Report
-- Student: HIRWA KAYIHURA Kevin | ID: 29019
-- ===========================================


select count(*) as total_employees, sum(salary) as total_salary_bill, avg(salary) as avg_salary, 
        count(case when salary > 75000 then 1 end) as num_high_earners, 
        count(case when salary < 65000 then 1 end) as num_low_earners,max(first_name || ' ' || last_name) keep (dense_rank first order by salary desc) as highest_paid,
        
         max(salary) as high_salary from employees where department = 'Computer Science';

--          one plain sql query returns the figures of the e2 report for computer science.
-- count(*) gives the total employees, sum the salary bill and avg the average salary.
-- count over a case counts only the rows that meet the condition, which gives the high earners
-- 75000 and the low earners (below 65,000).
-- max() keep (dense_rank first order by salary desc) returns the name of the highest-paid employee,
-- and max(salary) returns that salary.