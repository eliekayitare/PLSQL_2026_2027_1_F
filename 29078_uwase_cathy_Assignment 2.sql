                                SECTION A
1a)===========================================
-- TASK A1(a): Department Summary
-- Student: [ uwase cathy] | ID: [29078]
-- ===========================================
--SELECT
--    d.department_name,
--    d.location,
--    COUNT(e.employee_id) AS number_of_employees,
--    NVL(SUM(e.salary), 0) AS total_salary_bill,
--    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
--    (
--        SELECT COUNT(*)
--        FROM courses c
--        WHERE c.department = d.department_name
--    ) AS number_of_courses
--FROM departments d
--LEFT JOIN employees e
--    ON e.department = d.department_name
--GROUP BY
--    d.department_name,
--    d.location
--ORDER BY
--    total_salary_bill DESC;

1b)-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: [uwase cathy] | ID: [29078]
-- ===========================================
--SELECT
--    d.department_name,
--    d.budget,
--    SUM(e.salary) AS total_salary_bill,
--    SUM(e.salary) - d.budget AS amount_over_budget
--FROM departments d
--JOIN employees e
--    ON e.department = d.department_name
--GROUP BY
--    d.department_name,
--    d.budget
--HAVING
--    SUM(e.salary) > d.budget
--ORDER BY
--    amount_over_budget DESC;

                                              SECTION B 

B1)
 ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: [uwase cathy] | ID: [29078]
-- ===========================================
--SET SERVEROUTPUT ON;
--DECLARE
--    v_course VARCHAR2(100) := 'Database Management Systems';
--    v_credits NUMBER(1) := 3;
--    v_date DATE := DATE '2024-09-01';
--    v_heavy BOOLEAN := v_credits >= 3;
--BEGIN
--    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course);
--    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
--    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_date, 'DD-MON-YY'));
--
--    IF v_heavy THEN
--        DBMS_OUTPUT.PUT_LINE('Heavy Course: TRUE');
--    ELSE
--        DBMS_OUTPUT.PUT_LINE('Heavy Course: FALSE');
--    END IF;
--END;
--/

B2)
 ===========================================
-- TASK B2: SELECT INTO and %TYPE
-- Student: [uwase cathy] | ID: [29078]
-- ===========================================
--SET SERVEROUTPUT ON;
--DECLARE
--    v_name courses.course_name%TYPE;
--    v_instructor courses.instructor%TYPE;
--    v_credits courses.credits%TYPE;
--    v_max courses.max_students%TYPE;
--BEGIN
--    SELECT course_name, instructor, credits, max_students
--    INTO v_name, v_instructor, v_credits, v_max
--    FROM courses
--    WHERE course_id = 110;
--
--    DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
--    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
--    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
--    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);
--
--    IF v_max <= 25 THEN
--        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
--    END IF;
--END;
--/

B3) 
- ===========================================
-- TASK B3: %ROWTYPE
-- Student: [uwase cathy] | ID: [29078]
-- ===========================================
--set serveroutput on;
--declare
--v_employee employees%rowtype;
--v_years_of_service  number;
--begin
--select *
--into v_employee
--from employees
--where employee_id = 22;
--v_years_of_service := trunc(months_between(sysdate, v_employee.hire_date) / 12);
--dbms_output.put_line('Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
--dbms_output.put_line('Department: ' || v_employee.department);
--dbms_output.put_line('Salary: ' || v_employee.salary);
--dbms_output.put_line('Hire Year: ' || extract(year from v_employee.hire_date));
--dbms_output.put_line('Years of Service: ' || v_years_of_service);
--end;
--/


                                         SECTION C
                                         
C1)
-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Uwase Cathy | ID: 29078
-- ===========================================
--set serveroutput on;
--declare
--v_employee employees%rowtype;
--v_total_potential  number;
--begin
--select *
--into v_employee
--from employees
--where employee_id = 1;
--v_total_potential := v_employee.salary + (v_employee.salary * nvl(v_employee.commission_pct, 0));
--dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name);
--if v_employee.commission_pct is not null and v_employee.salary > 80000 then
-- dbms_output.put_line('Status: High-value manager with commission');
--elsif v_employee.commission_pct is not null and v_employee.salary <= 80000 then
-- dbms_output.put_line('Status: Manager with commission, standard tier');
--elsif v_employee.commission_pct is null and v_employee.salary > 90000 then
-- dbms_output.put_line('Status: Senior employee, consider adding a commission incentive');
--else
-- dbms_output.put_line('Status: Standard employee profile');
--end if;
--dbms_output.put_line('Total Potential Earnings: ' || v_total_potential);
--end;
--/

 C2)
  ===========================================
-- TASK C2: Course Availability Check
-- Student: Uwase Cathy | ID: 29078
-- ==========================================
-- set serveroutput on;
--declare
--v_course    courses%rowtype;
--v_enrolled  number;
--begin
--select *
--into v_course
--from courses
--where  course_id = 103;
--select count(*)
--into   v_enrolled
--from   enrollments
--where  course_id = 103;
--dbms_output.put_line('Course: ' || v_course.course_name);
--dbms_output.put_line('Max Capacity: ' || v_course.max_students);
--dbms_output.put_line('Currently Enrolled: ' || v_enrolled);
--if v_enrolled < v_course.max_students * 0.5 then
-- dbms_output.put_line('Status: Open, plenty of seats available');
--elsif v_enrolled <= v_course.max_students * 0.8 then
-- dbms_output.put_line('Status: Filling up, limited seats');
--elsif v_enrolled < v_course.max_students then
-- dbms_output.put_line('Status: Almost full, enroll soon');
--else
-- dbms_output.put_line('Status: FULL, enrollment closed');
--end if;
--end;
--/

C3)
 ===========================================
-- TASK C3: Student Age Check
-- Student: Uwase Cathy | ID: 29078
-- ===========================================
--set serveroutput on;
--
--declare
--v_student students%rowtype;
--v_age number;
--v_year     number;
--
--begin
--
--
--select *
--into v_student
--from students
--where student_id = 1020;
--
--v_age := trunc(months_between(sysdate, v_student.date_of_birth) / 12);
--v_year := extract(year from v_student.enrollment_date);
--dbms_output.put_line('Student: ' || v_student.first_name || ' ' || v_student.last_name);
--dbms_output.put_line('Age: ' || v_age);
--if v_age < 18 then
-- dbms_output.put_line('Age Category: Minor student, parental consent required');
--elsif v_age <= 25 then
-- dbms_output.put_line('Age Category: Traditional student age');
--else
-- dbms_output.put_line('Age Category: Mature student, eligible for the evening program');
--end if;
--if v_year = 2023 then
-- dbms_output.put_line('Enrollment Note: First-year cohort (2023)');
--else
-- dbms_output.put_line('Enrollment Note: Joined in ' || v_year);
--end if;
--end;
--/



                                       SECTION D
                                       
                                       
 D1) 
  ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Uwase Cathy | ID: 29078
-- ===========================================
-- set serveroutput on;
--
--declare
--
--v_enrollment enrollments%rowtype;
--v_computed_grade  varchar2(20);
--
--begin
--
--select *
--into   v_enrollment
--from   enrollments
--where  enrollment_id = 5;
--
--v_computed_grade :=
--case
-- when v_enrollment.score is null then 'Not yet graded'
-- when v_enrollment.score >= 90 then 'A'
-- when v_enrollment.score >= 80 then 'B'
-- when v_enrollment.score >= 70 then 'C'
-- when v_enrollment.score >= 60 then 'D'
--else 'F'
--end;
--
--dbms_output.put_line('Enrollment ID: ' || v_enrollment.enrollment_id);
--dbms_output.put_line('Score: ' || nvl(to_char(v_enrollment.score), 'NULL'));
--dbms_output.put_line('Stored Grade: ' || nvl(v_enrollment.grade, 'NULL'));
--dbms_output.put_line('Computed Grade: ' || v_computed_grade);
--
--if v_computed_grade = v_enrollment.grade then
-- dbms_output.put_line('Grade match: YES');
--else
-- dbms_output.put_line('Grade match: NO (stored ' || nvl(v_enrollment.grade, 'NULL') ||
--                             ', computed ' || v_computed_grade || ')');
--end if;
--end;
--/



                                   
D2) 
===========================================
-- TASK D2: Department Building Codes
-- Student: uwase cathy | ID: 29078
-- ===========================================
--set serveroutput on;
--declare
--v_dept departments%rowtype;
--v_building_code  varchar2(50);
--v_budget_status  varchar2(30);
--begin
--select *
--into v_dept
--from departments
--where department_name = 'Mathematics';
--v_building_code :=
--case v_dept.department_name
-- when 'Computer Science' then 'BLD-CS | ICT Wing'
-- when 'Mathematics' then 'BLD-MT | Science Wing'
-- when 'Business' then 'BLD-BS | Commerce Wing'
-- when 'Engineering' then 'BLD-EN | Technical Wing'
-- when 'Psychology' then 'BLD-PS | Humanities Wing'
--else 'BLD-GN | General Wing'
--end;
--v_budget_status :=
--case
-- when v_dept.budget > 600000  then 'Well Funded'
-- when v_dept.budget >= 400000 then 'Adequately Funded'
-- else 'Underfunded'
--end;
--dbms_output.put_line('Department: ' || v_dept.department_name);
--dbms_output.put_line('Building: ' || v_building_code);
--dbms_output.put_line('Budget: ' || v_dept.budget);
--dbms_output.put_line('Budget Status: ' || v_budget_status);
--
--end;
--/

D3)
===========================================
-- TASK D3: Job Title Rank
-- Student: Uwase cathy| ID: 29078
-- ===========================================
--set serveroutput on;
--declare
--v_employee employees%rowtype;
--v_rank number;
--v_rank_title  varchar2(30);
--begin
--select *
--into   v_employee
--from   employees
--where  employee_id = 14;
--v_rank :=
--case
-- when v_employee.job_title = 'Full Professor' then 1
-- when v_employee.job_title = 'Associate Professor' then 2
-- when v_employee.job_title = 'Assistant Professor' then 3
-- when v_employee.job_title like '%Developer%' or v_employee.job_title like '%Engineer%'  then 4
-- when v_employee.job_title like '%Admin%' or v_employee.job_title like '%Coordinator%'   then 5
--else                                                                  6
--end;
--v_rank_title :=
--case v_rank
-- when 1 then 'Senior Academic'
-- when 2 then 'Mid Academic'
-- when 3 then 'Junior Academic'
-- when 4 then 'Technical Staff'
-- when 5 then 'Administrative Staff'
--else 'General Staff'
--end;
--dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name);
--dbms_output.put_line('Job Title: ' || v_employee.job_title);
--dbms_output.put_line('Rank: ' || v_rank);
--dbms_output.put_line('Rank Title: ' || v_rank_title);
--dbms_output.put_line('Salary: ' || v_employee.salary);
--if v_rank <= 2 and v_employee.salary < 100000 then
-- dbms_output.put_line('Promotion: Promotion eligible');
--else
-- dbms_output.put_line('Promotion: Not eligible for promotion yet');
--end if;
--end;
--/


                                               SECTION E
                                               
E1)
 ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Uwase cathy| ID: 29078
-- ===========================================
--set serveroutput on;
--declare
--v_course_name courses.course_name%type;
--v_credits courses.credits%type;
--v_course_id number := 101;
--v_total_credits number := 0;
--v_total_cost number := 0;
--v_cost_per_credit constant number := 150000;
--v_avg_cost number;
--begin
--loop
--exit when v_total_credits >= 15;
--select course_name, credits
--into v_course_name, v_credits
--from courses
--where course_id = v_course_id;
--v_total_credits := v_total_credits + v_credits;
--v_total_cost := v_total_cost + (v_credits * v_cost_per_credit);
--dbms_output.put_line(
-- 'Added: ' || v_course_name || ' (' || v_credits || ')' || ' | Total: ' || v_total_credits || ' credits' ||
-- ' | RWF ' || to_char(v_total_cost, '999,999,999')
--);
--v_course_id := v_course_id + 1;
--end loop;
--v_avg_cost := v_total_cost / v_total_credits;
--
--dbms_output.put_line('Final Total Credits: ' || v_total_credits);
--dbms_output.put_line('Final Total Cost: RWF ' || to_char(v_total_cost, '999,999,999'));
--dbms_output.put_line('Average Cost Per Credit: RWF ' || to_char(v_avg_cost, '999,999,999'));
--end;
--/

E2)
- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Uwase cathy | ID: 29078
-- ===========================================
--set serveroutput on;
--declare
--cursor c_emps is
--select first_name, last_name, salary
--from employees
--where department = 'Computer Science';
--v_emp c_emps%rowtype;
--v_total_salary number := 0;
--v_total_emps number := 0;
--v_high_count number := 0;
--v_low_count number := 0;
--v_top_salary number := 0;
--v_top_name varchar2(100);
--v_avg_salary    number;
--begin
--open c_emps;
--fetch c_emps into v_emp;
--while c_emps%found loop
-- v_total_emps := v_total_emps + 1;
-- v_total_salary := v_total_salary + v_emp.salary;
--  if v_emp.salary > 75000 then
--   v_high_count := v_high_count + 1;
--  end if;
--  if v_emp.salary < 65000 then
--   v_low_count := v_low_count + 1;
--  end if;
--
--  -- update t
--  if v_emp.salary > v_top_salary then
--   v_top_salary := v_emp.salary;
--   v_top_name   := v_emp.first_name || ' ' || v_emp.last_name;
--  end if;
-- fetch c_emps into v_emp;
-- end loop;
-- close c_emps;
--v_avg_salary := round(v_total_salary / v_total_emps, 2);
--dbms_output.put_line('Total Employees: ' || v_total_emps);
--dbms_output.put_line('Total Salary Bill: RWF ' || v_total_salary);
--dbms_output.put_line('Average Salary: RWF ' || v_avg_salary);
--dbms_output.put_line('High Earners (>75k): ' || v_high_count);
--dbms_output.put_line('Low Earners (<65k): ' || v_low_count);
--dbms_output.put_line('Highest Paid: ' || v_top_name || ' - RWF ' || v_top_salary);
--end;
--/

E3)
- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Uwase cathy | ID: 29078
-- ===========================================

--set serveroutput on;
--declare
--v_first_name students.first_name%type;
--v_last_name students.last_name%type;
--v_gpa students.gpa%type;
--v_enroll_count number;
--v_perf_label varchar2(30);
--v_load_label varchar2(20);
--v_total_printed number := 0;
--v_summa number := 0;
--v_magna number := 0;
--v_cum number := 0;
--v_satis number := 0;
--v_probat number := 0;
--begin
--for i in 1001 .. 1010 loop
--select first_name, last_name, gpa
--into v_first_name, v_last_name, v_gpa
--from students
--where student_id = i;
-- select count(*)
-- into v_enroll_count
-- from enrollments
-- where student_id = i;
-- v_perf_label :=
--  case
--   when v_gpa >= 3.9 then 'Summa Cum Laude'
--   when v_gpa >= 3.7 then 'Magna Cum Laude'
--   when v_gpa >= 3.5 then 'Cum Laude'
--   when v_gpa >= 3.0 then 'Satisfactory'
--  else 'Probation'
-- end;
--v_load_label :=
-- case
--  when v_enroll_count >= 4 then 'Full Load'
--  when v_enroll_count >= 2 then 'Normal Load'
--  else 'Under-enrolled'
--end;
--dbms_output.put_line( 'ID:' || i || ' | ' || v_first_name || ' ' || v_last_name || ' | GPA:' || v_gpa || ' | ' || v_perf_label || ' | ' || v_load_label );
--v_total_printed := v_total_printed + 1;
--case v_perf_label
-- when 'Summa Cum Laude' then v_summa  := v_summa  + 1;
-- when 'Magna Cum Laude' then v_magna  := v_magna  + 1;
-- when 'Cum Laude'       then v_cum    := v_cum    + 1;
-- when 'Satisfactory'    then v_satis  := v_satis  + 1;
-- when 'Probation'       then v_probat := v_probat + 1;
--end case;
--end loop;
--dbms_output.put_line('-----------------------------');
--dbms_output.put_line('Total Students Printed: ' || v_total_printed);
--dbms_output.put_line('Summa Cum Laude: ' || v_summa);
--dbms_output.put_line('Magna Cum Laude: ' || v_magna);
--dbms_output.put_line('Cum Laude: ' || v_cum);
--dbms_output.put_line('Satisfactory: ' || v_satis);
--dbms_output.put_line('Probation: ' || v_probat);
--end;
--/




                                 SECTION F
  F1)
   ===========================================
-- TASK F1: Employee Profile Report
-- Student: Uwase cathy| ID: 29078
-- =======================================
--  set serveroutput on ;
--declare
--v_employee employees%rowtype;
--v_years number;             
--v_years_disp number;       
--v_service varchar2(30);
--v_pay_grade number;
--v_raise_status varchar2(30);
--v_proposed number;
--v_colleagues number := 0;
--v_highest number := 0;
--v_higher_than number := 0;
--
--begin
-- select *
--into v_employee
--from employees
--where  employee_id = 5;
--v_years := trunc(months_between(sysdate, v_employee.hire_date) / 12);
--v_years_disp := round(months_between(sysdate, v_employee.hire_date) / 12, 1);
--if v_years < 2 then
-- v_service := 'Probationary';
--elsif v_years <= 5 then
-- v_service := 'Confirmed';
--else
-- v_service := 'Senior Staff';
--end if;
--v_pay_grade :=
-- case
--  when v_employee.salary < 50000 then 1
--  when v_employee.salary < 70000 then 2
--  when v_employee.salary < 90000 then 3
--  when v_employee.salary < 110000 then 4
--  else                                 5
-- end;
--
--if v_years > 3 and v_employee.salary < 85000 then
-- v_raise_status := 'Raise recommended';
-- v_proposed := v_employee.salary * 1.10;
--else
-- v_raise_status := 'No raise due';
-- v_proposed := v_employee.salary;
--end if;
--for emp in (
-- select employee_id, first_name, last_name, salary
-- from employees
-- where department = v_employee.department and employee_id != v_employee.employee_id
--) loop
--v_colleagues := v_colleagues + 1;
--if emp.salary > v_highest then
-- v_highest := emp.salary;
--end if;
--if emp.salary > v_employee.salary then
-- v_higher_than := v_higher_than + 1;
--end if;
--end loop;
--if v_employee.salary > v_highest then
--v_highest := v_employee.salary;
--end if;
--dbms_output.put_line('====================================');
--dbms_output.put_line(' EMPLOYEE PROFILE REPORT');
--dbms_output.put_line(' AUCA Staff Records System');
--dbms_output.put_line('====================================');
--dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name ||
--                         ' (ID: ' || v_employee.employee_id || ')');
--dbms_output.put_line('Department: ' || v_employee.department);
--dbms_output.put_line('Job Title: ' || v_employee.job_title);
--dbms_output.put_line('Hire Date: ' || to_char(v_employee.hire_date, 'DD-MON-YY') ||
--                         ' | Years of Service: ' || v_years_disp);
--dbms_output.put_line('Service Status: ' || v_service);
--dbms_output.put_line('----------------------------------------');
--dbms_output.put_line('Salary: RWF ' || to_char(v_employee.salary, '999,999') ||
--                         ' | Pay Grade: ' || v_pay_grade);
--dbms_output.put_line('Raise Status: ' || v_raise_status);
--dbms_output.put_line('Proposed Salary: RWF ' || to_char(v_proposed, '999,999'));
--dbms_output.put_line('----------------------------------------');
--dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
--dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_highest, '999,999'));
--dbms_output.put_line('Colleagues Earning More: ' || v_higher_than);
--dbms_output.put_line('========================================');
--end;
--/


                                                 SECTION G 

G1)

--select
--  (select count(*)
--   from employees
--   where department = 'Computer Science') as total_employees,
--
--  (select sum(salary)
--   from employees
--   where department = 'Computer Science') as total_salary_bill,
--
--  (select round(avg(salary), 2)
--   from employees
--   where department = 'Computer Science') as avg_salary,
--
--  (select sum(case when salary > 75000 then 1 else 0 end)
--   from employees
--   where department = 'Computer Science') as high_earners,
--
--  (select sum(case when salary < 65000 then 1 else 0 end)
--   from employees
--   where department = 'Computer Science') as low_earners,
--
--  (select first_name || ' ' || last_name
--   from employees
--   where department = 'Computer Science'
--   and salary = (select max(salary) from employees where department = 'Computer Science')
--   and rownum = 1) as highest_paid_name,
--
--  (select max(salary)
--   from employees
--   where department = 'Computer Science') as highest_paid_salary
--from dual;






    
    
    
    
    
    
    
    