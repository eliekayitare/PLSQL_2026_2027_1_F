-- ==========================================================================================
-- Course    : INSY 8311 - Database Development with PL/SQL
-- Assignment2: PL/SQL Fundamentals (Variables, Conditions and Loops)
-- Database  : Oracle Database 21c XE (XEPDB1)
-- Tool      : Oracle SQL Developer (VS Code Extension)
-- ==========================================================================================


-- ===========================================
-- SECTION A:           SQL Recap
-- ===========================================


-- TASK A1
-- ================================================




select departments.department_name, 
        departments.LOCATION, 
        count(employees.department) as num_employee, 
        NVL(sum(employees.salary),0) as total_salary_bill,
        NVL(round(avg(employees.salary),2),0) as avg_salary,
        (select count(*) from courses where courses.department = departments.department_name) as num_courses

from DEPARTMENTS 
left join EMPLOYEES on employees.department = departments.department_name
group by departments.department_name, departments.location
order by total_salary_bill desc;

-- =====================================
-- A1) B
-- =====================================

select  departments.department_name,
        departments.budget,
        sum(employees.salary) as total_salary_bill,
        sum(employees.salary) - departments.budget as amount_over_budget 
from departments 
 join employees on employees.department = departments.department_name
group by departments.department_name, departments.budget
having sum(employees.salary) > departments.budget;


-- ===========================================
-- SECTION B:           VARIABLES
-- ===========================================

-- =====================================
-- B1) 
-- =====================================

set serveroutput on;
declare 
v_course_name varchar2(200);
v_num_credits number;
v_date date:= date '2024-09-01';
v_bool boolean := false;

begin
select course_name, credits into v_course_name, v_num_credits from courses where course_id = 103;


dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_num_credits);
dbms_output.put_line('Semester Start: ' || TO_CHAR(v_date, 'DD-MON-YY'));
if v_num_credits >= 3 then
    dbms_output.put_line('Heavy Course: TRUE' );
else
    dbms_output.put_line('Heavy Course: FALSE');
end if;

end;
/



-- =====================================
-- B2) 
-- =====================================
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

-- =====================================
-- B3) 
-- =====================================

declare
v_employee employees%rowtype;
begin 
select * into v_employee from employees where employee_id = 22;

dbms_output.put_line('Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
dbms_output.put_line('Department: ' || v_employee.department);
dbms_output.put_line('Salary: ' || v_employee.salary);
dbms_output.put_line('Hire Date: ' || extract(year from v_employee.hire_date));
dbms_output.put_line('Completed Years: ' || (extract(year from sysdate) - extract(year from v_employee.hire_date)));
end;
/



-- ======================================================================
-- SECTION C:           IF/ ELSIF/   ELSE Condition
-- =======================================================================

-- =====================================
-- C1) 
-- =====================================


declare
v_employee employees%rowtype;

begin
select * into v_employee from employees where employee_id =1 ;
if v_employee.commission_pct is not null and v_employee.salary > 80000 then
    dbms_output.put_line('High-value manager with commission');
elsif v_employee.commission_pct is not null and v_employee.salary <= 80000 then
    dbms_output.put_line('Manager with commission, standard tier');
elsif v_employee.commission_pct is null and v_employee.salary > 90000 then
    dbms_output.put_line('Senior employee, consider adding a commission incentiver');
else
    dbms_output.put_line('Standard employee profile');

end if;
dbms_output.put_line('Total potential earnings: ' || (v_employee.salary + (v_employee.salary * NVL(v_employee.commission_pct,0))));
end;
/




-- =====================================
-- C2) 
-- =====================================

declare
v_course_id number := 103; 
v_enrolled number;
v_max number;
v_course_name courses.COURSE_NAME%TYPE;

begin
select count(student_id) into v_enrolled from enrollments where v_course_id = enrollments.course_id;
select course_name, max_students into v_course_name,v_max from courses where courses.course_id = v_course_id;

dbms_output.put_line('Course Name: ' || v_course_name);
dbms_output.put_line('Maximum capacity: ' || v_max);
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

-- =====================================
-- C3) 
-- =====================================




declare
v_stU STUDENTS%ROWTYPE;
v_year number ;
begin
select * into v_stu from students where student_id = 1020;
v_year:= trunc(MONTHS_BETWEEN(sysdate,v_stu.date_of_birth) / 12);

dbms_output.put_line('Names: ' || v_stu.first_name || ' ' || v_stu.last_name);
dbms_output.put_line('Age: ' || v_year);

if v_year < 18 then
    dbms_output.put_line('Minor student, parental consent required');
elsif v_year >= 18 or v_year <=25 then
    dbms_output.put_line('Traditional student age');
elsif v_year>25 then
    dbms_output.put_line('Mature student, eligible for the evening program');
end if;

if extract(year from v_stu.enrollment_date) = 2023 then
    dbms_output.put_line( 'First-year cohort (2023)');
else
    dbms_output.put_line('Joined in ['||extract(year from v_stu.enrollment_date) ||']');
end if;


end;
/

-- ======================================================================
-- SECTION D:           CASE Statements and Expressions
-- =======================================================================




-- =====================================
-- D1) 
-- =====================================

declare 
v_enroll enrollments%rowtype;
v_grade varchar2(20);
begin

select * into v_enroll from enrollments where enrollment_id = 5;
case 
    when v_enroll.score >= 90 then
        v_grade := 'A';
    when v_enroll.score >= 80 and v_enroll.score <= 89.99 then
        v_grade := 'B';
    when v_enroll.score >= 70 and v_enroll.score <= 79.99 then
        v_grade := 'C';
    when v_enroll.score >= 60 and v_enroll.score <= 69.99 then
        v_grade := 'D';
    when v_enroll.score < 60 then
        v_grade := 'F';
    when v_enroll.score is null then
        v_grade := 'Not yet graded';
    end case;

    if v_enroll.grade = v_grade then
        dbms_output.put_line('Grade math: Yes');
    else
        dbms_output.put_line('Grade match no (stored ' || v_enroll.grade || ', computed ' || v_grade ||')');
    end if;
end;
/


-- =====================================
-- D2) 
-- =====================================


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

    
    case 
        when v_depar.budget>600000 then
            dbms_output.put_line('Budget is Well Funded');
        when v_depar.budget between 400000 and 600000 then
            dbms_output.put_line('Budget is Adequately Funded');
        else 
            dbms_output.put_line('Budget is Underfunded');
    end case;
    

end;
/

-- =====================================
-- D3) 
-- =====================================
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
    dbms_output.put_line('Salary: ' || v_emp.salary);
    if v_rank_num > 2 or v_emp.salary < 100000 then
        dbms_output.put_line('Promotion eligible');
    else
        dbms_output.put_line('Not eligible for promotion yet');
    end if;
end;
/



-- ================================================================
-- SECTION E:           Loops
-- ===============================================================


-- =====================================
-- E1) 
-- =====================================
select * from courses;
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
    v_total := v_credit_num * v_credit_cost;
    dbms_output.put_line('Added: ' || v_course.course_name || '(' || v_course.credits  || ') | Total: ' || v_credit_num || ' credits | RWF ' || v_total);
exit when v_credit_num >= 15;
    v_start_id := v_start_id +1;
end loop;
    dbms_output.put_line('Total cost: ' || v_total);
    dbms_output.put_line('Average cost per credit: ' || v_credit_cost);

end;
/


-- =====================================
-- E2) 
-- =====================================
select * from employees;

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
dbms_output.put_line('Total Salary Bill: RWF ' || v_total_salary);
dbms_output.put_line('Average Salary: RWF ' || v_total_salary / v_total_employees);
dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
dbms_output.put_line('Highest Paid: ' || v_highest_name ||  '- RWF ' || v_highest_salary);
-- 
dbms_output.put_line('==========================================');

end;
/

-- =====================================
-- E3) 
-- =====================================


declare
v_stu students%rowtype;
v_count number:=0;
v_class varchar(50);
v_enroll varchar(50);

begin 
for i in 1001..1010  loop
    select * into v_stu from students where student_id = i;
    select count(*) into v_count from enrollments where student_id = i;

case 
    when v_stu.gpa >= 3.9 then
        v_class:='Summa Cum Laude';

    when v_stu.gpa >=3.7 and v_stu.gpa <=3.89 then
        v_class:='Magna Cum Laude';

    when v_stu.gpa >=3.5 and v_stu.gpa <=3.69 then
        v_class:='Cum Laude';

    when v_stu.gpa >=3.0 and v_stu.gpa <=3.49 then
        v_class:='Satisfactory';
    else
        v_class:='Probation';
end case;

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
end;
/

-- ================================================================
-- SECTION F:           Combined Challenge
-- ===============================================================

-- =====================================
-- F1) 
-- =====================================


select * from employees;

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
        v_raise_status := 'Raise confirmed';
        v_proposed_salary := v_emp_tom.salary * 1.10;
    else
        v_raise_status := 'Raise confirmed';
        v_proposed_salary := v_emp_tom.salary;

    end if;

    -- =================================
    --         STEP 3
    -- =================================

    for emp in (select * from employees where department = v_emp_tom.department and employee_id <> v_emp_tom.employee_id) loop
        v_count_col := v_count_col + 1;

        if emp.salary > v_emp_tom.salary then
            v_count_more := v_count_more + 1;
        end if;

        if v_highest_salary < emp.salary then
            v_highest_salary := emp.salary;
        end if;
    end loop;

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
    dbms_output.put_line('Salary: RWF' || to_char(v_emp_tom.salary, '999,999'));
    dbms_output.put_line('Raise Status: ' || v_raise_status);
    dbms_output.put_line('Proposed Salary: RWF ' || to_char(v_proposed_salary, '999,999'));
    dbms_output.put_line('-----------------------------------------------');
    dbms_output.put_line('Dept. Colleagues: '|| v_count_col);
    dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_highest_salary, '999,999'));
    dbms_output.put_line('Colleagues Earning More: ' || v_count_more);
    dbms_output.put_line('===============================================');





end;
/


-- Write a single anonymous block that produces an employee profile report for
-- employee_id 5 (Tom Engineer). The block must combine the concepts 
-- from Sections B to E as follows:
-- • Step 1, Profile (5 pts): fetch the full row with %ROWTYPE, calculate years of service with
-- MONTHS_BETWEEN(SYSDATE, hire_date) / 12, and use IF/ELSIF/ELSE to classify the
-- service: under 2 years 'Probationary', 2 to 5 years 'Confirmed', over 5 years 'Senior Staff'.
-- • Step 2, Salary Analysis (5 pts): use a CASE to assign a pay grade from 1 to 5 using salary
-- ranges you design (state them in a comment). If the service is over 3 years and the salary is
-- below 85,000, print 'Raise recommended' and a proposed salary of current salary * 1.10;
-- otherwise print 'No raise due'.
-- • Step 3, Department Summary (6 pts): use a FOR loop over all employees in Tom's
-- department to count his colleagues (excluding Tom), find the highest salary in the department,
-- and count how many colleagues earn more than Tom.
-- • Step 4, Report (4 pts): print the report in the layout below, with salaries formatted with
-- thousands separators (e.g. TO_CHAR(salary, '999,999')).
-- ========================================
--  EMPLOYEE PROFILE REPORT
--  AUCA Staff Records System
-- ========================================
-- Employee: Tom Engineer (ID: 5)
-- Department: Computer Science
-- Job Title: Software Engineer
-- Hire Date: 15-SEP-19 | Years of Service: X.X
-- Service Status: X
-- ----------------------------------------
-- Salary: RWF 80,000 | Pay Grade: X
-- Raise Status: X
-- Proposed Salary: RWF X
-- ----------------------------------------
-- Dept. Colleagues: X
-- Dept. Highest Salary: RWF X
-- Colleagues Earning More: X
-- ========================================

