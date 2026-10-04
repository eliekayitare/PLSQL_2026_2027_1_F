SET SERVEROUTPUT ON;


SECTION A ; SQL RECAP
 A1(A) ; DEPARTMENT REPORT 
 
 SELECT  d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS number_of_courses
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.location
ORDER BY
    total_salary_bill DESC;
 
 
 TASK A1(b): Departments Over Budget

SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;


-- TASK B1: Variables and DBMS_OUTPUT
-- Student: KAMIKAZI ANNE Dorcas | ID: 29568

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_course := FALSE;
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- TASK B2: SELECT INTO and %TYPE
-- ===========================================
-- TASK B2: SELECT INTO and %TYPE
-- Student: KAMIKAZI ANNE Dorcas | ID: 29568
-- ===========================================

declare
v_name courses.course_name%type;
v_instr courses.instructor%type;
v_credits courses.credits%type;
v_max courses.max_students%type;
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






 TASK B3: %ROWTYPE


declare
v_emp employees%rowtype;
v_years number;
begin
select * into v_emp from employees where employee_id = 22;
dbms_output.put_line('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Salary: RWF ' || to_char(v_emp.salary, 'fm999,999,999'));
dbms_output.put_line('Hire Year: ' || extract(year from v_emp.hire_date));
v_years := trunc(months_between(sysdate, v_emp.hire_date) / 12);
dbms_output.put_line('Complete years at the university: ' || v_years);
end;
/


    SECTION C;IF/ELSEIF/ELSE 

 TASK C1: Employee Commission Checker

DECLARE
    v_salary employees.salary%TYPE;
    v_commission employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission
    FROM employees
    WHERE employee_id = 1;

    IF v_commission IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');

    ELSIF v_commission IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');

    ELSIF v_commission IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive'
        );

    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings :=
        v_salary + (v_salary * NVL(v_commission, 0));

    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: RWF ' || v_total_earnings
    );
END;
/


 TASK C2: Course Availability Check
declare
v_name courses.course_name%type;
v_max courses.max_students%type;
v_enrolled number;
v_status varchar2(50);
begin
select course_name, max_students into v_name, v_max
from courses where course_id = 103;
select count(*) into v_enrolled
from enrollments where course_id = 103;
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




 TASK C3: Student Age Check
DECLARE
    v_date_of_birth students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age NUMBER;
    v_year NUMBER;
BEGIN
    SELECT date_of_birth, enrollment_date
    INTO v_date_of_birth, v_enrollment_date
    FROM students
    WHERE student_id = 1020;

    v_age :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Minor student, parental consent required'
        );

    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');

    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Mature student, eligible for the evening program'
        );
    END IF;

    v_year := EXTRACT(YEAR FROM v_enrollment_date);

    IF v_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
    END IF;
END;
/


     SECTION D; CASE 
TASK D1: Score to Grade Conversion

Declare
v_score enrollments.score%type;
v_stored enrollments.grade%type;
v_computed varchar2(20);
begin
select score, grade into v_score, v_stored
from enrollments where enrollment_id = 5;
case
when v_score is null then v_computed := 'Not yet graded';
when v_score >= 90 then v_computed := 'A';
when v_score >= 80 then v_computed := 'B';
when v_score >= 70 then v_computed := 'C';
when v_score >= 60 then v_computed := 'D';
else v_computed := 'F';
end case;
dbms_output.put_line('Score: ' || nvl(to_char(v_score), 'NULL'));
dbms_output.put_line('Computed grade: ' || v_computed);
if nvl(v_stored, 'none') = v_computed then
dbms_output.put_line('Grade match: YES');
else
dbms_output.put_line('Grade match: NO (stored ' || nvl(v_stored, 'NULL') || ', computed ' || v_computed || ')');
end if;
end;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- ===========================================

DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget departments.budget%TYPE;
    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(30);
BEGIN
    SELECT department_name, budget
    INTO v_department_name, v_budget
    FROM departments
    WHERE department_name = 'Computer Science';

    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;

    v_budget_status :=
        CASE
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || v_budget);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

D3 — Job Title Rank

-- ===========================================
-- TASK D3: Job Title Rank
-- ===========================================

declare
v_emp employees%rowtype;
v_rank number;
v_rank_title varchar2(30);
begin
select * into v_emp from employees where employee_id = 14;
case
when v_emp.job_title = 'Full Professor' then
v_rank := 1; v_rank_title := 'Senior Academic';
when v_emp.job_title = 'Associate Professor' then
v_rank := 2; v_rank_title := 'Mid Academic';
when v_emp.job_title = 'Assistant Professor' then
v_rank := 3; v_rank_title := 'Junior Academic';
when v_emp.job_title like '%Developer%' or v_emp.job_title like '%Engineer%' then
v_rank := 4; v_rank_title := 'Technical Staff';
when v_emp.job_title like '%Admin%' or v_emp.job_title like '%Coordinator%' then
v_rank := 5; v_rank_title := 'Administrative Staff';
else
v_rank := 6; v_rank_title := 'General Staff';
end case;
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Rank: ' || v_rank || ' - ' || v_rank_title);
dbms_output.put_line('Salary: RWF ' || to_char(v_emp.salary, 'fm999,999,999'));
if v_rank <= 2 and v_emp.salary < 100000 then
dbms_output.put_line('Promotion eligible');
else
dbms_output.put_line('Not eligible for promotion yet');
end if;
end;
/


SECTION E — LOOPS
E1 — Basic LOOP: Tuition Calculator
-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- ===========================================

DECLARE
    v_course_id courses.course_id%TYPE := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
    v_tuition_per_credit NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM courses
        WHERE course_id = v_course_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition :=
            v_total_tuition + (v_credits * v_tuition_per_credit);

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name ||
            ' (' || v_credits || ')' ||
            ' | Total: ' || v_total_credits ||
            ' credits | RWF ' || v_total_tuition
        );

        EXIT WHEN v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Final Total Credits: ' || v_total_credits
    );

    DBMS_OUTPUT.PUT_LINE(
        'Final Tuition: RWF ' || v_total_tuition
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Cost Per Credit: RWF ' ||
        ROUND(v_total_tuition / v_total_credits, 2)
    );
END;
/

E2 — WHILE Loop: Department Salary Report
-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- ===========================================
declare
cursor c_cs is
select first_name, last_name, salary
from employees
where department = 'Computer Science';
v_rec c_cs%rowtype;
v_count number := 0;
v_total number := 0;
v_high number := 0;
v_low number := 0;
v_top_name varchar2(100);
v_top_salary number := 0;
begin
open c_cs;
fetch c_cs into v_rec;
while c_cs%found loop
v_count := v_count + 1;
v_total := v_total + v_rec.salary;
if v_rec.salary > 75000 then v_high := v_high + 1; end if;
if v_rec.salary < 65000 then v_low := v_low + 1; end if;
if v_rec.salary > v_top_salary then
v_top_salary := v_rec.salary;
v_top_name := v_rec.first_name || ' ' || v_rec.last_name;
end if;
fetch c_cs into v_rec;
end loop;
close c_cs;
dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_count);
dbms_output.put_line('Total Salary Bill: RWF ' || to_char(v_total, 'fm999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || to_char(round(v_total / v_count, 2), 'fm999,999,999.00'));
dbms_output.put_line('High Earners (>75k): ' || v_high);
dbms_output.put_line('Low Earners (<65k): ' || v_low);
dbms_output.put_line('Highest Paid: ' || v_top_name || ' - RWF ' || to_char(v_top_salary, 'fm999,999,999'));
dbms_output.put_line('==========================================');
end;
/


E3 — FOR Loop: Academic Performance
-- ===========================================
-- TASK E3: FOR Loop - Academic Performance
-- ===========================================
declare
v_name varchar2(100);
v_gpa students.gpa%type;
v_enrolls number;
v_label varchar2(30);
v_load varchar2(20);
v_printed number := 0;
v_summa number := 0;
v_magna number := 0;
v_cum number := 0;
v_satis number := 0;
v_probation number := 0;
begin
for i in 1001 .. 1010 loop
begin
select first_name || ' ' || last_name, gpa
into v_name, v_gpa
from students where student_id = i;
select count(*) into v_enrolls
from enrollments where student_id = i;
v_label := case
when v_gpa >= 3.9 then 'Summa Cum Laude'
when v_gpa >= 3.7 then 'Magna Cum Laude'
when v_gpa >= 3.5 then 'Cum Laude'
when v_gpa >= 3.0 then 'Satisfactory'
else 'Probation'
end;
v_load := case
when v_enrolls <= 1 then 'Under-enrolled'
when v_enrolls <= 3 then 'Normal Load'
else 'Full Load'
end;
case v_label
when 'Summa Cum Laude' then v_summa := v_summa + 1;
when 'Magna Cum Laude' then v_magna := v_magna + 1;
when 'Cum Laude' then v_cum := v_cum + 1;
when 'Satisfactory' then v_satis := v_satis + 1;
else v_probation := v_probation + 1;
end case;
v_printed := v_printed + 1;
dbms_output.put_line('ID:' || i || ' | ' || rpad(v_name, 16) || '| GPA:' ||
to_char(v_gpa, 'fm0.0') || ' | ' || rpad(v_label, 18) || '| ' || v_load);
exception
when no_data_found then
dbms_output.put_line('ID:' || i || ' | student not found');
end;
end loop;
dbms_output.put_line('Students printed: ' || v_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa);
dbms_output.put_line('Magna Cum Laude: ' || v_magna);
dbms_output.put_line('Cum Laude: ' || v_cum);
dbms_output.put_line('Satisfactory: ' || v_satis);
dbms_output.put_line('Probation: ' || v_probation);
end;
/

Section F: Combined Challenge
declare
v_emp employees%rowtype;
v_years number;
v_service varchar2(20);
v_grade number;
v_raise_status varchar2(30);
v_proposed number;
v_colleagues number := 0;
v_max_salary number := 0;
v_earn_more number := 0;
begin
select * into v_emp from employees where employee_id = 5;
v_years := months_between(sysdate, v_emp.hire_date) / 12;
if v_years < 2 then
v_service := 'Probationary';
elsif v_years <= 5 then
v_service := 'Confirmed';
else
v_service := 'Senior Staff';
end if;
v_grade := case
when v_emp.salary < 50000 then 1
when v_emp.salary < 65000 then 2
when v_emp.salary < 80000 then 3
when v_emp.salary < 95000 then 4
else 5
end;
if v_years > 3 and v_emp.salary < 85000 then
v_raise_status := 'Raise recommended';
v_proposed := v_emp.salary * 1.10;
else
v_raise_status := 'No raise due';
v_proposed := v_emp.salary;
end if;
for r in (select employee_id, salary from employees where department = v_emp.department) loop
if r.employee_id <> v_emp.employee_id then
v_colleagues := v_colleagues + 1;
if r.salary > v_emp.salary then
v_earn_more := v_earn_more + 1;
end if;
end if;
if r.salary > v_max_salary then
v_max_salary := r.salary;
end if;
end loop;
dbms_output.put_line('========================================');
dbms_output.put_line(' EMPLOYEE PROFILE REPORT');
dbms_output.put_line(' AUCA Staff Records System');
dbms_output.put_line('========================================');
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Hire Date: ' || upper(to_char(v_emp.hire_date, 'dd-mon-yy')) || ' | Years of Service: ' || to_char(v_years, 'fm990.0'));
dbms_output.put_line('Service Status: ' || v_service);
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Salary: RWF ' || to_char(v_emp.salary, 'fm999,999') || ' | Pay Grade: ' || v_grade);
dbms_output.put_line('Raise Status: ' || v_raise_status);
dbms_output.put_line('Proposed Salary: RWF ' || to_char(v_proposed, 'fm999,999'));
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_max_salary, 'fm999,999'));
dbms_output.put_line('Colleagues Earning More: ' || v_earn_more);
dbms_output.put_line('========================================');
end;
/

Section G: SQL Comparison

G1 – Plain SQL version of the E2 report
-- ===========================================
-- TASK G1: Computer Science Salary Summary
-- ===========================================
select count(*) as total_employees,
sum(salary) as total_salary_bill,
round(avg(salary), 2) as average_salary,
sum(case when salary > 75000 then 1 else 0 end) as high_earners,
sum(case when salary < 65000 then 1 else 0 end) as low_earners,
(select first_name || ' ' || last_name
from employees
where department = 'Computer Science'
order by salary desc
fetch first 1 row only) as highest_paid_name,
max(salary) as highest_paid_salary
from employees
where department = 'Computer Science';




