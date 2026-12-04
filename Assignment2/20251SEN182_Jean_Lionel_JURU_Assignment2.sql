-- ============================================
-- TASK A1a: SQL recap question
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ============================================
-- grouping employees by department and totaling their salary bill
-- anothe query counting how many courses belong to each department.

select
d.department_name,
d.location,
count(e.employee_id) as num_employees,
NVL(sum(e.salary), 0) as total_salary_bill,
NVL(ROUND(avg(e.salary), 2), 0) as averge_salary,

(select count(*) from courses c where c.department=d.department_name) as courses_num
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;

-- =============================================
-- TASK A1b: SQL recap question
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- =============================================
-- this filters departments whose total salary bill exceeds the budget
-- groups payroll cost by department and compares it with the planned budget.alter

SELECT 
d.department_name,
d.budget,
SUM(e.salary) AS monthly_total_bill,
SUM(e.salary) - d.budget AS over_budget
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


-- =============================================
-- TASK b1: Variables and DBMS_OUTUPUT
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- =============================================
-- declarint simple variables and printing a course summary using DBMS_OUTPUT.PUT_LINE
-- It shows basic pl/sql, concatenation, and boolean logic.alter
declare 

v_course_name varchar(50):= 'Data Structures';
v_credits number := 4;
v_semester_start date := DATE '2024-09-01';
v_heavy_course BOOLEAN;

begin

v_heavy_course := (v_credits >= 3);
dbms_output.put_line('Course: ' || v_course_name);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Semester start: ' || to_char(v_semester_start, 'DD-MON-YY'));
dbms_output.put_line('Heavy course: ' || 
case when v_heavy_course then 'TRUE' else 'FALSE' end);


end;
/
-- ===========================================
-- TASK B2: Anchored Data Types and Single-row SELECT INTO
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This section uses anchored data types and a single-row select into to read course values.alter
-- It validates the retrieved now and prints a short status message based on capacity.
declare

v_course_name courses.course_name%TYPE;
v_instructor courses.instructor%TYPE;
v_credits courses.credits%TYPE;
v_max_students courses.max_students%TYPE;

begin

select course_name, instructor, credits, max_students
into v_course_name, v_instructor, v_credits, v_max_students
from courses 
where course_id=110;

dbms_output.put_line('Course: '||  v_course_name);
dbms_output.put_line('Instructor: '||  v_instructor);
dbms_output.put_line('Credits: '||  v_credits);
dbms_output.put_line('Max students: '||  v_max_students);

if v_max_students <= 25 then
 dbms_output.put_line('Limited seats avilable!');
end if;

end;
/
-- ===========================================
-- Task B3: using %ROWTYPE and date arithmetic
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================
-- This block fetches an entire employee record and calculates years of service from the hire date.
-- The approach combines ROWTYPE data access with date arithmetic and output formatting.

declare
v_employee employees%rowtype;
v_years_worked number;
begin
select * into v_employee from employees where employee_id=22;

dbms_output.put_line('Employee names: '|| v_employee.first_name || ' ' || v_employee.last_name);
dbms_output.put_line('Department: '|| v_employee.department);
dbms_output.put_line('Salary: '|| v_employee.salary);
dbms_output.put_line('Hire year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
v_years_worked := trunc(months_between(sysdate, v_employee.hire_date) / 12);
DBMS_OUTPUT.PUT_LINE('Years of Service: ' || v_years_worked);

end;
/
-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This decision block checks commission status and salary level before computing total earnings.
-- The IF/ELSIF chain classifies the employee profile and prints a matching message.

declare 

 v_employee employees%ROWTYPE;
 v_total_earnings NUMBER;
 
 begin
 
 select * into v_employee from employees where employee_id=1;
 
 if v_employee.commission_pct is not null and v_employee.salary > 80000 then
 dbms_output.put_line('High-value manager with comission');
 elsif v_employee.commission_pct is not null and v_employee.salary <= 80000 then
 dbms_output.put_line('Manager with comission, standard tier');
 elsif v_employee.commission_pct is null and v_employee.salary > 90000 then
 dbms_output.put_line('Senior employee consider adding a comission incentive');
 else
 dbms_output.put_line('standard employee profile');
  end if;
 v_total_earnings := v_employee.salary + (v_employee.salary * nvl(v_employee.commission_pct, 0));
 dbms_output.put_line('Total potential earnings: ' || v_total_earnings);

 

 end;
 /


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This block compares current enrollment against capacity thresholds to classify room availability.
-- The ELSIF structure models several operational states from open to full.

declare 

v_course courses%ROWTYPE;
v_enrolled number;

begin

select * into v_course from courses where course_id= 103;

select count(*) into v_enrolled from enrollments where course_id = 103;

dbms_output.put_line('Course: ' || v_course.course_name);
dbms_output.put_line('Max Capacity: ' || v_course.max_students);
dbms_output.put_line('Current enrollment: ' || v_course.max_students);

if v_enrolled < v_course.max_students * 0.5 then
dbms_output.put_line('Open, plenty of seats available');
elsif v_enrolled >= v_course.max_students * 0.5 and v_enrolled < v_course.max_students * 0.8 then
dbms_output.put_line('Filling up, limited seats');
elsif v_enrolled >= v_course.max_students * 0.8 and v_enrolled < v_course.max_students then
dbms_output.put_line('Almost full, enroll soon');
elsif v_enrolled >= v_course.max_students then
dbms_output.put_line('FULL, enrollment closed');
end if;

end;
/



-- ===========================================
-- TASK C3: Student Age Check
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This section calculates age from the birth date and then categorizes the student by age group.
-- A second conditional checks whether the student belongs to the 2023 intake cohort.

declare

v_student students%rowtype;
v_age number;

begin

select * into v_student from students where student_id= 1020;

v_age := trunc(months_between(sysdate, v_student.date_of_birth) /12);
dbms_output.put_line('Name : ' || v_student.first_name || ' ' || v_student.last_name);
dbms_output.put_line('Age: ' || v_age);


if v_age < 18 then
dbms_output.put_line('Minor student, parental consent required');
elsif v_age <= 25 then
dbms_output.put_line('Traditional student age');
else
dbms_output.put_line('Mature student, eligible for the evening program');
end if;

if extract(year from v_student.enrollment_date) = 2023 then
dbms_output.put_line('First year cohort(2023)');
else
dbms_output.put_line('Joined on ' || extract(year from v_student.enrollment_date));
end if;

end;
/


-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This block derives an academic grade from a score and compares it with the stored grade.
-- CASE logic is used to evaluate score ranges and confirm whether the values match.

declare

v_score enrollments.score%type;
v_stored_grade enrollments.grade%type;
v_computed_grade varchar(50);

begin

select score, grade into v_score, v_stored_grade
from enrollments
where enrollment_id = 5;


case 
when v_score is null then v_computed_grade := 'Not yet graded';
when v_score >= 90 then v_computed_grade := 'A';
when v_score >= 80 and v_score < 90 then v_computed_grade := 'B';
when v_score >= 70 and v_score < 80 then v_computed_grade := 'C';
when v_score >= 60 and v_score < 70 then v_computed_grade := 'D';
else v_computed_grade := 'F';
end case;

dbms_output.put_line('score: ' || nvl(to_char(v_score), 'null'));
dbms_output.put_line('stored grade: ' || v_stored_grade);
dbms_output.put_line('computed grade: ' || v_computed_grade);

if v_computed_grade = v_stored_grade then
dbms_output.put_line('Grade match: YES');
else
dbms_output.put_line('Grade match: NO ( stored: ' || v_stored_grade || ' computed: ' || v_computed_grade || ' )');
end if;




end;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This block maps a department to a building code and budget status using CASE expressions.
-- It demonstrates lookup-style logic and a concise way to classify organizational data.

declare

v_dept departments%rowtype;
v_building_code varchar(50);
v_budget_status varchar(50);

begin

select * into v_dept
from departments 
where department_name = 'Computer Science';

v_building_code := 
case v_dept.department_name
when 'Computer Science' then 'BLD-CS | ICT Wing'
when 'Mathematics' then 'BLS-MT | Science Wing'
when 'Business' then 'BLD-BS | Commerce Wing'
when 'Engineering' then 'BLD-EN | Technical Wing'
when 'Psychology' then 'BLD-PS | Humanities Wing'
else 'BLD-GN | General Wing'
end;

v_budget_status := 
case
when v_dept.budget > 600000 then 'well funded'
when v_dept.budget > 400000 then 'Adequately funded'
else 'Underfunded'
end;

dbms_output.put_line('Department: ' || v_dept.department_name);
dbms_output.put_line('Building code: ' || v_building_code);
dbms_output.put_line('Budget: ' || v_dept.budget);
dbms_output.put_line('Budget status: ' || v_budget_status);
end;
/


-- ===========================================
-- TASK D3: Job Title Rank
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This block assigns a rank and title based on the employee's job role and salary level.
-- A final conditional checks whether the employee qualifies for promotion.

declare 
v_emp employees%rowtype;
v_rank_num number;
v_rank_title varchar(50);

begin

select * into v_emp
from employees
where employee_id =14;

case 
when v_emp.job_title = 'Full Professor' then 
v_rank_num := 1; v_rank_title := 'Senior Academic';
when v_emp.job_title = 'Assocoiate Professor' then
v_rank_num := 2; v_rank_title := 'Mid Academic';
when v_emp.job_title = 'Assistant Professor' then
v_rank_num := 3; v_rank_title := 'Junior Academic';
when v_emp.job_title like '%Developer%' or v_emp.job_title like '%Engineer%' then
v_rank_num := 4; v_rank_title := 'Technical Staff';
when v_emp.job_title like '%Admin%' or v_emp.job_title like '%Coordinator%' then
v_rank_num := 5; v_rank_title := 'Administrative Staff';
else
v_rank_num := 6; v_rank_title := 'General Staff';
end case;

dbms_output.put_line('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Rank: ' || v_rank_num || ' - ' || v_rank_title);
dbms_output.put_line('Salary: ' || v_emp.salary);

if v_rank_num <= 2 and v_emp.salary < 100000 then
dbms_output.put_line('Promotion eligible');
else
dbms_output.put_line('Not eligible for promotion yet');
end if;



end;
/


-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This loop accumulates course credits and tuition until the total reaches the target threshold.
-- It shows how a simple EXIT condition can control repeated database lookups.

declare

v_course_id number := 101;
v_course_name courses.course_name%type;
v_credits courses.credits%type;
v_total_credits number := 0;
v_total_tuition number := 0;
c_tution_per_credit constant number := 150000;

begin

loop
select course_name, credits
into v_course_name, v_credits
from courses
where course_id = v_course_id;

v_total_credits := v_total_credits + v_credits;
v_total_tuition := v_total_tuition + (v_credits * c_tution_per_credit);

dbms_output.put_line('Added: ' || v_course_name || ' (' || v_credits || ' ) | Total: ' || v_total_credits || ' credits | RWF ' || to_char(v_total_tuition, '999,999,999'));

exit when v_total_credits >=15;

v_course_id := v_course_id + 1;

end loop;

dbms_output.put_line('Final Total: ' || v_total_credits || ' credits | RWF' || to_char(v_total_tuition, '999,999,999'));
dbms_output.put_line('Average Cost per Credit: RWF ' || round(v_total_tuition / v_total_credits, 2));



end;
/


-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This cursor loop processes each Computer Science employee and accumulates summary statistics.
-- The WHILE condition keeps fetching rows until the cursor is exhausted.

declare 

cursor c_cs_employees is
select first_name, last_name, salary
from employees
where department = 'Computer Science';

v_first_name employees.first_name%type;
v_last_name employees.last_name%type;
v_salary employees.salary%type;

v_total_employees number := 0;
v_total_salary number :=0;
v_high_earners number :=0;
v_low_earners number :=0;
v_highest_salary number :=0;
v_highest_name varchar2(50) :=0;

begin

open c_cs_employees;

fetch c_cs_employees into v_first_name, v_last_name, v_salary;

while c_cs_employees%found loop
 v_total_employees := v_total_employees + 1;
 v_total_salary := v_total_salary + v_salary;
 
 if v_salary > 75000 then
 v_high_earners := v_high_earners + 1;
 elsif v_salary < 65000 then
 v_low_earners := v_low_earners + 1;
 end if;
 
 if v_salary > v_highest_salary then
 v_highest_salary := v_salary;
 v_highest_name := v_first_name || ' ' || v_last_name;
 end if;
 
 fetch c_cs_employees into v_first_name, v_last_name, v_salary;
 
 end loop;
 
 close c_cs_employees;
 
dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_total_employees);
dbms_output.put_line('Total Salary Bill: RWF ' || to_char(v_total_salary, '999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || to_char(round(v_total_salary / v_total_employees, 2), '999,999,999.99'));
dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
dbms_output.put_line('Highest Paid: ' || v_highest_name || ' - RWF ' || to_char(v_highest_salary, '999,999,999'));
dbms_output.put_line('==========================================');
 


end;
/


-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This FOR loop iterates through student IDs and calculates a GPA-based performance label.
-- It also counts how many students fall into each academic category.

declare 
v_student_name varchar(50);
v_gpa students.gpa%type;
v_enrollment_count number;
v_performance_label varchar(50);
v_course_load_label varchar(30);
v_students_printed number := 0;


v_count_summa number := 0;
v_count_magna number := 0;
v_count_cum number := 0;
v_count_satisfactory number := 0;
v_count_probation number := 0;

begin

for v_student_id in 1001..1010 loop
select first_name || ' ' || last_name, gpa
into v_student_name, v_gpa
from students
where student_id = v_student_id;

select count(*) into v_enrollment_count
from enrollments
where student_id = v_student_id;

v_performance_label :=
case 
when v_gpa >= 3.9 then 'Summa Cum Laude'
when v_gpa >= 3.7 then 'Magna Cum Laude'
when v_gpa >= 3.5 then 'Cum Laude'
when v_gpa >= 3.0 then 'Satisfactory'
else 'Probation'
end;

v_course_load_label :=
case
when v_enrollment_count <= 1 then 'Under-enrolled'
when v_enrollment_count <= 3 then 'Normal Load'
else 'Full Load'
end;

dbms_output.put_line('ID:' || v_student_id || ' | ' || v_student_name || ' | GPA:' || v_gpa || ' | ' || v_performance_label || ' | ' || v_course_load_label);

v_students_printed := v_students_printed + 1;

case v_performance_label
when 'Summa Cum Laude' then v_count_summa := v_count_summa + 1;
when 'Magna Cum Laude' then v_count_magna := v_count_magna + 1;
when 'Cum Laude'       then v_count_cum := v_count_cum + 1;
when 'Satisfactory'    then v_count_satisfactory := v_count_satisfactory + 1;
when 'Probation'       then v_count_probation := v_count_probation + 1;
end case;

end loop;

dbms_output.put_line('Students Printed: ' || v_students_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_count_summa);
dbms_output.put_line('Magna Cum Laude: ' || v_count_magna);
dbms_output.put_line('Cum Laude: ' || v_count_cum);
dbms_output.put_line('Satisfactory: ' || v_count_satisfactory);
dbms_output.put_line('Probation: ' || v_count_probation);

end;
/

-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This report combines time-in-service, pay-grade logic, and department comparisons in one workflow.
-- The block calculates summary values and prints a staff profile with recommended actions.

declare

v_emp employees%rowtype;
v_years_of_service number;
v_service_status varchar(50);
v_pay_grade number;
v_raise_status varchar(50);
v_proposed_salary number;
v_dept_colleagues number :=0;
v_dept_highest_salary    NUMBER := 0;
v_colleagues_earning_more NUMBER := 0;
begin

select * into v_emp from employees where employee_id = 5;

v_years_of_service := months_between(sysdate, v_emp.hire_date) / 12;

if v_years_of_service < 2 then
v_service_status := 'Probationary';
elsif v_years_of_service <= 5 and v_years_of_service > 2 then
v_service_status := 'Comfirmed';
else
v_service_status := 'Senior staff';
end if;

-- Grade 1: below 55,000 | Grade 2: 55,000-64,999 | Grade 3: 65,000-79,999
-- Grade 4: 80,000-94,999 | Grade 5: 95,000 and above

v_pay_grade :=
case
when v_emp.salary < 55000 then 1
when v_emp.salary < 65000 and v_emp.salary >= 55000 then 2
when v_emp.salary < 80000 and v_emp.salary >= 65000 then 3
when v_emp.salary < 95000 and v_emp.salary >= 80000 then 4
end;

if v_years_of_service > 3 and v_emp.salary < 85000 then
v_raise_status := 'Raise reecommended';
v_proposed_salary := v_emp.salary * 1.10;
else
v_raise_status := 'No raise due';
v_proposed_salary := null;
end if;

for dept_emp in(
select employee_id, salary
from employees
where department = v_emp.department
) loop
if dept_emp.salary > v_dept_highest_salary then
v_dept_highest_salary := dept_emp.salary;
end if;

if dept_emp.employee_id != v_emp.employee_id then
v_dept_colleagues := v_dept_colleagues + 1;
if dept_emp.salary > v_emp.salary then
v_colleagues_earning_more := v_colleagues_earning_more + 1;
end if;
end if;
end loop;


dbms_output.put_line('========================================');
dbms_output.put_line('EMPLOYEE PROFILE REPORT');
dbms_output.put_line('AUCA Staff Records System');
dbms_output.put_line('========================================');
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || ROUND(v_years_of_service, 1));
dbms_output.put_line('Service Status: ' || v_service_status);
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') || ' | Pay Grade: ' || v_pay_grade);
dbms_output.put_line('Raise Status: ' || v_raise_status);
if v_proposed_salary is not null then
dbms_output.put_line('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, '999,999'));
else
dbms_output.put_line('Proposed Salary: N/A');
end if;
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_dept_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_highest_salary, '999,999'));
dbms_output.put_line('Colleagues Earning More: ' || v_colleagues_earning_more);
dbms_output.put_line('========================================');



end;
/

-- ===========================================
-- TASK G1: Plain SQL vs PL/SQL Comparison
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- ===========================================

-- This query uses SQL aggregate functions to compare staff totals and identify the highest earner.
-- It shows the same summary logic without requiring procedural PL/SQL control flow.

select 
department,
count(*) as total_employees,
sum(salary) as total_salary_bill,
round(avg(salary),2) as average_salary,
sum(case when salary > 75000 then 1 else 0 end) as high_earners,
sum(case when salary < 65000 then 1 else 0 end) as low_earners,
max(salary) as highest_paid_salary,
max(first_name || ' ' || last_name) keep (dense_rank first order by salary desc) as highest_paid_name
from employees
where department = 'Computer Science'
group by department;