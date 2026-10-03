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





-- SECTION D : CASE statements and Expressions

-- ===========================================
-- SECTION D: CASE Statements and Expressions 
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- D1 : Score to Grade Conversion
set serveroutput on;

declare
    v_score  enrollments.score%type;
    v_stored_grade  enrollments.grade%type;
    v_computed_grade varchar2(20);
begin
    -- Fetch score and stored grade for enrollment_id 5
    select score, grade
    into v_score, v_stored_grade
    from enrollments
    where enrollment_id = 5;

    -- Use searched CASE statement to convert score to a letter grade
    v_computed_grade := CASE
        when v_score IS NULL then 'Not yet graded'
        when v_score >= 90 then 'A'
        when v_score >= 80 then 'B'
        when v_score >= 70 then 'C'
        when v_score >= 60 then 'D'
        ELSE 'F'
    end;

    -- Print fetched and computed details
    DBMS_OUTPUT.PUT_LINE('Enrollment ID: 5');
    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || NVL(v_stored_grade, 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);

    -- Compare computed grade with stored grade
    IF NVL(v_stored_grade, 'X') = NVL(v_computed_grade, 'Y') then
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') || ', computed ' || v_computed_grade || ')');
    END IF;
end;
/


-- D2 : Department Building Codes
set serveroutput on;

declare
    v_dept_name departments.department_name%type;
    v_budget departments.budget%type;
    v_building varchar2(100);
    v_budget_status varchar2(50);
begin
    -- Fetch the Computer Science row from departments
    select department_name, budget
    into v_dept_name, v_budget
    from departments
    where department_name = 'Computer Science';

    -- Simple CASE on department_name to assign a building code
    v_building := CASE v_dept_name
        when 'Computer Science' then 'BLD-CS | ICT Wing'
        when 'Mathematics' then 'BLD-MT | Science Wing'
        when 'Business' then 'BLD-BS | Commerce Wing'
        when 'Engineering' then 'BLD-EN | Technical Wing'
        when 'Psychology' then 'BLD-PS | Humanities Wing'
        ELSE 'BLD-GN | General Wing'
    end;

    -- CASE expression to evaluate budget status
    v_budget_status := CASE
        when v_budget > 600000 then 'Well Funded'
        when v_budget between 400000 and 600000 then 'Adequately Funded'
        ELSE 'Underfunded'
    end;

    -- Print department report details
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_budget, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
end;
/


-- D3 : Job Title Rank
set serveroutput on;

declare
    v_emp_name varchar2(100);
    v_job_title  employees.job_title%type;
    v_salary employees.salary%type;
    v_rank_num number;
    v_rank_title varchar2(50);
begin
    -- Fetch details for employee_id 14 (Nina, Assistant Professor)
    select first_name || ' ' || last_name, job_title, salary
    into v_emp_name, v_job_title, v_salary
    from employees
    where employee_id = 14;

    -- Searched CASE on job_title to assign rank number and rank title
    CASE
        when v_job_title = 'Full Professor' then
            v_rank_num := 1; v_rank_title := 'Senior Academic';
        when v_job_title = 'Associate Professor' then
            v_rank_num := 2; v_rank_title := 'Mid Academic';
        when v_job_title = 'Assistant Professor' then
            v_rank_num := 3; v_rank_title := 'Junior Academic';
        when v_job_title LIKE '%Developer%' OR v_job_title LIKE '%Engineer%' then
            v_rank_num := 4; v_rank_title := 'Technical Staff';
        when v_job_title LIKE '%Admin%' OR v_job_title LIKE '%Coordinator%' then
            v_rank_num := 5; v_rank_title := 'Administrative Staff';
        ELSE
            v_rank_num := 6; v_rank_title := 'General Staff';
    END CASE;

    -- Print employee information
    DBMS_OUTPUT.PUT_LINE('Employee Name: ' || v_emp_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_salary, '999,999'));

    -- Check promotion eligibility (Rank 2 or better means rank <= 2, and salary < 100,000)
    IF v_rank_num <= 2 AND v_salary < 100000 then
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Not eligible for promotion yet');
    END IF;
END;
/




-- SECTION E : LOOPS

-- ===========================================
-- SECTION E: Loops 
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- E1 : Basic LOOP: Tuition Fee Calculator
set serveroutput on;

declare
    v_course_id number := 101;
    v_cname courses.course_name%type;
    v_credits courses.credits%type;
    v_total_credits number := 0;
    v_total_tuition number := 0;
    v_fee_per_cred  number := 150000;
begin
    DBMS_OUTPUT.PUT_LINE('--- Tuition Fee Calculation (Basic LOOP) ---');
    LOOP
        EXIT WHEN v_total_credits >= 15 OR v_course_id > 115;
        
begin
    select course_name, credits
    into v_cname, v_credits
     from courses
     where course_id = v_course_id;
exception
    when NO_DATA_FOUND then
     v_course_id := v_course_id + 1;
    CONTINUE;
        end;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_credits * v_fee_per_cred;

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_cname || ' (' || v_credits || ')  Total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, '999,999'));

        v_course_id := v_course_id + 1;
        EXIT WHEN v_total_credits >= 15;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999'));
    IF v_total_credits > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(v_total_tuition / v_total_credits, '999,999'));
    END IF;
END;
/


-- E2 : WHILE Loop: Department Salary Report
set serveroutput on;

declare
    cursor c_cs_emps IS
        select first_name || ' ' || last_name AS emp_name, salary
        from employees
        where department = 'Computer Science';
    
    v_emp_rec c_cs_emps%rowtype;
    v_total_emp number := 0;
    v_total_salary number := 0;
    v_high_earners number := 0;
    v_low_earners number := 0;
    v_highest_salary number := -1;
    v_highest_name varchar2(100) := '';
    v_avg_salary number := 0;
begin
    OPEN c_cs_emps;
    LOOP
        FETCH c_cs_emps INTO v_emp_rec;
        EXIT WHEN c_cs_emps%NOTFOUND;

        v_total_emp := v_total_emp + 1;
        v_total_salary := v_total_salary + v_emp_rec.salary;

        IF v_emp_rec.salary > 75000 then
            v_high_earners := v_high_earners + 1;
        END IF;

        IF v_emp_rec.salary < 65000 then
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_emp_rec.salary > v_highest_salary then
            v_highest_salary := v_emp_rec.salary;
            v_highest_name := v_emp_rec.emp_name;
        END IF;
    END LOOP;
    CLOSE c_cs_emps;

    IF v_total_emp > 0 then
        v_avg_salary := v_total_salary / v_total_emp;
    END IF;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_emp);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_avg_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' RWF ' || TO_CHAR(v_highest_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
end;
/


-- E3 : FOR Loop: Academic Performance Table
set serveroutput on;

declare
    v_name varchar2(100);
    v_gpa  students.gpa%type;
    v_enroll_count number;
    v_perf_label varchar2(30);
    v_load_label varchar2(30);
    v_printed_count number := 0;
    v_cnt_summa number := 0;
    v_cnt_magna number := 0;
    v_cnt_cum number := 0;
    v_cnt_sat number := 0;
    v_cnt_prob number := 0;
begin
    FOR v_id IN 1001..1010 LOOP
        begin
            select first_name || ' ' || last_name, NVL(gpa, 0)
            into v_name, v_gpa
            from students
            where student_id = v_id;

            select COUNT(*)
            into v_enroll_count
            from enrollments
            where student_id = v_id;

            v_perf_label := CASE
                when v_gpa >= 3.9 then 'Summa Cum Laude'
                when v_gpa >= 3.7 then 'Magna Cum Laude'
                when v_gpa >= 3.5 then 'Cum Laude'
                when v_gpa >= 3.0 then 'Satisfactory'
                ELSE 'Probation'
            end;

            IF v_gpa >= 3.9 then v_cnt_summa := v_cnt_summa + 1;
            ELSIF v_gpa >= 3.7 then v_cnt_magna := v_cnt_magna + 1;
            ELSIF v_gpa >= 3.5 then v_cnt_cum := v_cnt_cum + 1;
            ELSIF v_gpa >= 3.0 then v_cnt_sat := v_cnt_sat + 1;
            ELSE v_cnt_prob := v_cnt_prob + 1;
            END IF;

            v_load_label := CASE
                when v_enroll_count <= 1 then 'Under-enrolled'
                when v_enroll_count <= 3 then 'Normal Load'
                ELSE 'Full Load'
            end;

            v_printed_count := v_printed_count + 1;

            DBMS_OUTPUT.PUT_LINE('ID:' || v_id || ' | ' || v_name || ' | GPA:' || v_gpa || ' | ' || v_perf_label || ' | ' || v_load_label);
        EXCEPTION
            when NO_DATA_FOUND then
                NULL;
        end;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Printed: ' || v_printed_count);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_cnt_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_cnt_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cnt_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_cnt_sat);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_cnt_prob);
end;
/




-- SECTION F : Combined challenge

-- ===========================================
-- SECTION F: Combined Challenge 
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- F1 : Employee Profile Report for employee_id 5 (Tom Engineer)
set serveroutput on;

declare
    v_emp             employees%rowtype;
    v_years_service number;
    v_service_status varchar2(30);
    v_pay_grade number;
    v_raise_status varchar2(50);
    v_proposed_salary number;
    v_colleague_count number := 0;
    v_dept_highest number := 0;
    v_earning_more number := 0;
begin
    select * into v_emp
    from employees
    where employee_id = 5;

    v_years_service := trunc(months_between(sysdate, v_emp.hire_date) / 12, 1);

    IF v_years_service < 2 then
        v_service_status := 'Probationary';
    ELSIF v_years_service <= 5 then
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- Pay grade ranges: Grade 1: >90k, Grade 2: 75k-90k, Grade 3: 60k-74999, Grade 4: 45k-59999, Grade 5: <45k
    v_pay_grade := CASE
        when v_emp.salary > 90000 then 1
        when v_emp.salary between 75000 and 90000 then 2
        when v_emp.salary between 60000 and 74999 then 3
        when v_emp.salary between 45000 and 59999 then 4
        ELSE 5
    end;

    IF v_years_service > 3 and v_emp.salary < 85000 then
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_emp.salary;
    END IF;

    FOR r_colleague IN (select employee_id, salary from employees where department = v_emp.department) 
    LOOP
        IF r_colleague.employee_id != v_emp.employee_id then
            v_colleague_count := v_colleague_count + 1;
            IF r_colleague.salary > v_emp.salary then
                v_earning_more := v_earning_more + 1;
            END IF;
        END IF;
        
        IF r_colleague.salary > v_dept_highest then
            v_dept_highest := r_colleague.salary;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' Years of Service: ' || v_years_service);
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') || ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleague_count);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_highest, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
end;
/



-- SECTION G : SQL 

-- ===========================================
-- SECTION G: SQL 
-- Student: Elissa Tuyumvire | ID: 29736
-- ===========================================

-- G1 : Plain SQL query matching E2 report for Computer Science
select 
    count(*) as total_employees,
    sum(salary) as total_salary_bill,
    round(AVG(salary), 2) as average_salary,
    sum(CASE WHEN salary > 75000 then 1 ELSE 0 end) as high_earners_gt_75k,
    sum(CASE WHEN salary < 65000 then 1 ELSE 0 end) as low_earners_lt_65k,
    max(salary) as highest_salary
from employees
where department = 'Computer Science';