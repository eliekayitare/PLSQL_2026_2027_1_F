-- SECTION A : SQL Recap

-- ===========================================
-- TASK A1: SQL Recap
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- (a) Department summary report with LEFT JOIN and correlated subquery showing department name, location, number of employees, total salary bill, average salary with a round(2 decimal places) and number of courses each department offers.
select d.department_name,d.location,
       count(e.employee_id) as num_employees,
       NVL(sum(e.salary), 0) as total_salary_bill,
       round(NVL(avg(e.salary), 0), 2) as average_salary,
       (select count(*) from courses c where c.department = d.department_name) AS num_courses
from departments d
left join employees e on d.department_name = e.department
group by d.department_name, d.location, d.budget
order by total_salary_bill desc;

-- (b) Departments where the total salary bill exceeds their budget showing department name, budget, total salary and the amount over budget.
select d.department_name,d.budget,
       sum(e.salary) as total_salary_bill,
       (sum(e.salary) - d.budget) as amount_over_budget
from departments d
join employees e on d.department_name = e.department
group by d.department_name, d.budget
having sum(e.salary) > d.budget;





-- SECTION B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT

-- ===========================================
-- TASK B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- B1: Variables, initialization, conditional logic, and text conversion for BOOLEAN
set serveroutput on;

declare
    v_course_name  varchar2(100) := 'Database Management Systems';
    v_credits      number(1) := 4;
    v_start_date   date := DATE '2024-09-01';
    v_is_heavy     boolean;
    v_heavy_text   varchar2(5);
begin
    -- Determine if it's a heavy course (3 or more credits)

    if v_credits >= 3 then v_is_heavy := TRUE;
    else v_is_heavy := FALSE;
    end if;

    -- Convert BOOLEAN to text for DBMS_OUTPUT

    if v_is_heavy then v_heavy_text := 'TRUE';
    else v_heavy_text := 'FALSE';
    end if;

    -- Print results matching the format required
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
end;
/


-- B2: SELECT INTO and %TYPE variables for course_id 110
set serveroutput on;

declare
    v_cname       courses.course_name%TYPE;
    v_instructor  courses.instructor%TYPE;
    v_credits     courses.credits%TYPE;
    v_max_seats   courses.max_students%TYPE;
begin
    -- Fetch details for course_id 110 (Machine Learning)
    select course_name, instructor, credits, max_students
    into v_cname, v_instructor, v_credits, v_max_seats
    from courses
    where course_id = 110;

    -- Print course details
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_cname);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_seats);

    -- Check if seats are limited (25 or fewer)
    if v_max_seats <= 25 then
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    end if;
end;
/


-- B3: employees%ROWTYPE for employee_id 22 (Amy)
set serveroutput on;

declare
    v_emp employees%rowtype;
    v_hire_year  number;
    v_years_worked number;
begin
    -- Fetch the full row for employee_id 22
    select * into v_emp
    from employees
    where employee_id = 22;

    -- Extract hire year and calculate complete years worked
    v_hire_year := extract(year from v_emp.hire_date);
    v_years_worked := trunc(months_between(sysdate, v_emp.hire_date) / 12);

    -- Print employee record details
    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || v_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
end;
/



-- SECTION C : IF/ELSIF/ELSE Conditions


-- ===========================================
-- SECTION C: IF/ELSIF/ELSE Conditions 
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- C1 : Employee Commission Checker
set serveroutput on;

declare
    v_emp_name  varchar2(100);
    v_salary  employees.salary%type;
    v_comm  employees.commission_pct%type;
    v_total_earnings  number;
begin
    -- Fetch details for employee_id 1 (John Manager)
    select first_name || ' ' || last_name, salary, commission_pct
    into v_emp_name, v_salary, v_comm
    from employees
    where employee_id = 1;

    -- Calculate total potential earnings
    v_total_earnings := v_salary + (v_salary * NVL(v_comm, 0));

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp_name);
    
    -- IF/ELSIF/ELSE evaluation
    IF v_comm is not null and v_salary > 80000 then
        DBMS_OUTPUT.PUT_LINE('Message: High-value manager with commission');
    ELSIF v_comm is not null and v_salary <= 80000 then
        DBMS_OUTPUT.PUT_LINE('Message: Manager with commission, standard tier');
    ELSIF v_comm is null and v_salary > 90000 then
        DBMS_OUTPUT.PUT_LINE('Message: Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Message: Standard employee profile');
    END IF;

    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_total_earnings, '999,999'));
end;
/


-- C2 : Course Availability Check
set serveroutput on;

declare
    v_cname       courses.course_name%type;
    v_max_seats   courses.max_students%type;
    v_enrolled    number;
begin
    -- Fetch course name and maximum capacity for course_id 103 (PL/SQL Programming)
    select course_name, max_students
    into v_cname, v_max_seats
    from courses
    where course_id = 103;

    -- Count students currently enrolled
    select count(*) into v_enrolled
    from enrollments
    where course_id = 103;

    -- Print course details
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_cname);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_seats);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);

    -- Check availability thresholds using IF/ELSIF
    IF v_enrolled < v_max_seats * 0.5 then
        DBMS_OUTPUT.PUT_LINE('Status: Open, plenty of seats available');
    ELSIF v_enrolled between v_max_seats * 0.5 and v_max_seats * 0.8 then
        DBMS_OUTPUT.PUT_LINE('Status: Filling up, limited seats');
    ELSIF v_enrolled > v_max_seats * 0.8 and v_enrolled < v_max_seats then
        DBMS_OUTPUT.PUT_LINE('Status: Almost full, enroll soon');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Status: FULL, enrollment closed');
    END IF;
end;
/


-- C3 : Student Age Check
set serveroutput on;

declare
    v_fname students.first_name%type;
    v_lname students.last_name%type;
    v_dob students.date_of_birth%type;
    v_enroll_date students.enrollment_date%type;
    v_age NUMBER;
    v_enroll_year VARCHAR2(10);
begin
    -- Fetch details for student_id 1020 (Tom Clark)
    select first_name, last_name, date_of_birth, enrollment_date
    into v_fname, v_lname, v_dob, v_enroll_date
    from students
    where student_id = 1020;

    -- Calculate age and enrollment year
    v_age := trunc(months_between(sysdate, v_dob) / 12);
    v_enroll_year := TO_CHAR(v_enroll_date, 'YYYY');

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_fname || ' ' || v_lname);
    DBMS_OUTPUT.PUT_LINE('Calculated Age: ' || v_age || ' years');

    -- Age category check
    IF v_age < 18 then
        DBMS_OUTPUT.PUT_LINE('Age Category: Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 then
        DBMS_OUTPUT.PUT_LINE('Age Category: Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Age Category: Mature student, eligible for the evening program');
    END IF;

    -- Separate IF statement for cohort year check
    IF v_enroll_year = '2023' then
        DBMS_OUTPUT.PUT_LINE('Cohort Note: First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cohort Note: Joined in ' || v_enroll_year);
    END IF;
end;
/