-- ===========================================
-- TASK A1(a): Department Summary
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

-- LEFT JOIN keeps departments that have no employees.
-- The course count is a subquery so it doesn't multiply the employee rows
select d.department_name, d.location,
       count(e.employee_id) as number_of_employees,
       nvl(sum(e.salary), 0) as total_salary_bill,
       round(nvl(avg(e.salary), 0), 2) as average_salary,
       (select count(*) from courses c
         where c.department = d.department_name) as number_of_courses
from departments d
left join employees e on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill desc;


-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

-- Add up salaries per department, then HAVING keeps only the ones above budget
select d.department_name, d.budget,
       sum(e.salary) as total_salary_bill,
       sum(e.salary) - d.budget as amount_over_budget
from departments d
join employees e on e.department = d.department_name
group by d.department_name, d.budget
having sum(e.salary) > d.budget;


-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_course_name varchar2(100) := 'Database Management Systems';
    v_credits number(1) := 4;
    v_semester_start date := date '2024-09-01';
    v_heavy_course boolean;
    v_heavy_text varchar2(5);
begin
    if v_credits >= 3 then
        v_heavy_course := true;
    else
        v_heavy_course := false;
    end if;

    if v_heavy_course then
        v_heavy_text := 'TRUE';
    else
        v_heavy_text := 'FALSE';
    end if;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Semester Start: ' || to_char(v_semester_start, 'DD-MON-YY'));
    dbms_output.put_line('Heavy Course: ' || v_heavy_text);
end;
/


-- ===========================================
-- TASK B2: %TYPE and SELECT INTO
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    -- %type copies the column's data type so I don't have to guess it
    v_course_name courses.course_name%type;
    v_instructor courses.instructor%type;
    v_credits courses.credits%type;
    v_max_students courses.max_students%type;
begin
    -- get everything about course 110 in one query
    select course_name, instructor, credits, max_students
    into v_course_name, v_instructor, v_credits, v_max_students
    from courses
    where course_id = 110;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Instructor: ' || v_instructor);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Maximum Students: ' || v_max_students);

    -- warn when the class is small
    if v_max_students <= 25 then
        dbms_output.put_line('Limited seats available!');
    end if;
end;
/


-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    -- one variable that holds the whole employee row
    v_employee employees%rowtype;
    v_years_worked number;
begin
    select * into v_employee
    from employees
    where employee_id = 22;

    dbms_output.put_line('Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    dbms_output.put_line('Department: ' || v_employee.department);
    dbms_output.put_line('Salary: RWF ' || to_char(v_employee.salary, 'FM999,999'));
    dbms_output.put_line('Hire Year: ' || extract(year from v_employee.hire_date));

    -- months worked divided by 12, then cut off the decimals to get full years
    v_years_worked := trunc(months_between(sysdate, v_employee.hire_date) / 12);
    dbms_output.put_line('Complete Years Worked: ' || v_years_worked);
end;
/


-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_salary employees.salary%type;
    v_commission employees.commission_pct%type;
    v_total_earnings number;
begin
    select salary, commission_pct
    into v_salary, v_commission
    from employees
    where employee_id = 1;

    -- only one of these messages will print
    if v_commission is not null and v_salary > 80000 then
        dbms_output.put_line('High-value manager with commission');
    elsif v_commission is not null and v_salary <= 80000 then
        dbms_output.put_line('Manager with commission, standard tier');
    elsif v_commission is null and v_salary > 90000 then
        dbms_output.put_line('Senior employee, consider adding a commission incentive');
    else
        dbms_output.put_line('Standard employee profile');
    end if;

    -- nvl turns a missing commission into 0 so the maths still works
    v_total_earnings := v_salary + (v_salary * nvl(v_commission, 0));
    dbms_output.put_line('Total Potential Earnings: RWF ' || to_char(v_total_earnings, 'FM999,990.00'));
end;
/


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_course_name courses.course_name%type;
    v_max_students courses.max_students%type;
    v_enrolled number;
    v_status varchar2(100);
begin
    select course_name, max_students
    into v_course_name, v_max_students
    from courses
    where course_id = 103;

    -- count how many students signed up for this course
    select count(*) into v_enrolled
    from enrollments
    where course_id = 103;

    -- check from the emptiest case to the fullest
    if v_enrolled < v_max_students * 0.5 then
        v_status := 'Open, plenty of seats available';
    elsif v_enrolled <= v_max_students * 0.8 then
        v_status := 'Filling up, limited seats';
    elsif v_enrolled < v_max_students then
        v_status := 'Almost full, enroll soon';
    else
        v_status := 'FULL, enrollment closed';
    end if;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Maximum Capacity: ' || v_max_students);
    dbms_output.put_line('Current Enrollment: ' || v_enrolled);
    dbms_output.put_line('Availability: ' || v_status);
end;
/


-- ===========================================
-- TASK C3: Student Age Check
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_first_name students.first_name%type;
    v_last_name students.last_name%type;
    v_date_of_birth students.date_of_birth%type;
    v_enrollment_date students.enrollment_date%type;
    v_age number;
    v_enrollment_year number;
begin
    select first_name, last_name, date_of_birth, enrollment_date
    into v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
    from students
    where student_id = 1020;

    -- age in whole years
    v_age := trunc(months_between(sysdate, v_date_of_birth) / 12);

    dbms_output.put_line('Student: ' || v_first_name || ' ' || v_last_name);
    dbms_output.put_line('Age: ' || v_age);

    if v_age < 18 then
        dbms_output.put_line('Minor student, parental consent required');
    elsif v_age <= 25 then
        dbms_output.put_line('Traditional student age');
    else
        dbms_output.put_line('Mature student, eligible for the evening program');
    end if;

    -- separate check on the year he joined
    v_enrollment_year := extract(year from v_enrollment_date);

    if v_enrollment_year = 2023 then
        dbms_output.put_line('First-year cohort (2023)');
    else
        dbms_output.put_line('Joined in ' || v_enrollment_year);
    end if;
end;
/

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_score enrollments.score%type;
    v_stored_grade enrollments.grade%type;
    v_computed_grade varchar2(20);
begin
    select score, grade
    into v_score, v_stored_grade
    from enrollments
    where enrollment_id = 5;

    -- searched CASE statement: the first condition that is true wins,
    -- so the NULL check goes first
    case
        when v_score is null then v_computed_grade := 'Not yet graded';
        when v_score >= 90   then v_computed_grade := 'A';
        when v_score >= 80   then v_computed_grade := 'B';
        when v_score >= 70   then v_computed_grade := 'C';
        when v_score >= 60   then v_computed_grade := 'D';
        else v_computed_grade := 'F';
    end case;

    dbms_output.put_line('Score: ' || nvl(to_char(v_score), 'NULL'));
    dbms_output.put_line('Stored Grade: ' || nvl(v_stored_grade, 'NULL'));
    dbms_output.put_line('Computed Grade: ' || v_computed_grade);

    -- nvl so two NULLs still compare as equal
    if nvl(v_stored_grade, 'X') = nvl(v_computed_grade, 'X') then
        dbms_output.put_line('Grade match: YES');
    else
        dbms_output.put_line('Grade match: NO (stored ' || nvl(v_stored_grade, 'NULL') ||
                             ', computed ' || v_computed_grade || ')');
    end if;
end;
/


-- ===========================================
-- TASK D2: Department Building Codes
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_department departments%rowtype;
    v_building_code varchar2(50);
    v_budget_status varchar2(30);
begin
    select * into v_department
    from departments
    where department_name = 'Computer Science';


    v_building_code := 
    case v_department.department_name
        when 'Computer Science' then 'BLD-CS | ICT Wing'
        when 'Mathematics'      then 'BLD-MT | Science Wing'
        when 'Business'         then 'BLD-BS | Commerce Wing'
        when 'Engineering'      then 'BLD-EN | Technical Wing'
        when 'Psychology'       then 'BLD-PS | Humanities Wing'
        else 'BLD-GN | General Wing'
    end;


    v_budget_status := 
    case
        when v_department.budget > 600000  then 'Well Funded'
        when v_department.budget >= 400000 then 'Adequately Funded'
        else 'Underfunded'
    end;

    dbms_output.put_line('Department: ' || v_department.department_name);
    dbms_output.put_line('Building: ' || v_building_code);
    dbms_output.put_line('Budget Status: ' || v_budget_status);
end;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_first_name employees.first_name%type;
    v_last_name employees.last_name%type;
    v_job_title employees.job_title%type;
    v_salary employees.salary%type;
    v_rank number;
    v_rank_title varchar2(50);
begin
    select first_name, last_name, job_title, salary
    into v_first_name, v_last_name, v_job_title, v_salary
    from employees
    where employee_id = 14;


    case
        when v_job_title = 'Full Professor' then
            v_rank := 1;
            v_rank_title := 'Senior Academic';
        when v_job_title = 'Associate Professor' then
            v_rank := 2;
            v_rank_title := 'Mid Academic';
        when v_job_title = 'Assistant Professor' then
            v_rank := 3;
            v_rank_title := 'Junior Academic';
        when v_job_title like '%Developer%' or v_job_title like '%Engineer%' then
            v_rank := 4;
            v_rank_title := 'Technical Staff';
        when v_job_title like '%Admin%' or v_job_title like '%Coordinator%' then
            v_rank := 5;
            v_rank_title := 'Administrative Staff';
        else
            v_rank := 6;
            v_rank_title := 'General Staff';
    end case;

    dbms_output.put_line('Employee: ' || v_first_name || ' ' || v_last_name);
    dbms_output.put_line('Job Title: ' || v_job_title);
    dbms_output.put_line('Rank: ' || v_rank);
    dbms_output.put_line('Rank Title: ' || v_rank_title);
    dbms_output.put_line('Salary: RWF ' || to_char(v_salary, 'FM999,999'));

    if v_rank <= 2 and v_salary < 100000 then
        dbms_output.put_line('Promotion eligible');
    else
        dbms_output.put_line('Not eligible for promotion yet');
    end if;
end;
/


-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_course_id number := 101;
    v_course_name courses.course_name%type;
    v_credits courses.credits%type;
    v_total_credits number := 0;
    v_total_tuition number := 0;
    c_tuition_per_credit constant number := 150000;

begin
    loop
        select course_name, credits
        into v_course_name, v_credits
        from courses
        where course_id = v_course_id;


        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_tuition_per_credit);

        dbms_output.put_line('Added: ' || v_course_name || ' (' || v_credits || ') | Total: ' || v_total_credits || ' credits | RWF ' || to_char(v_total_tuition, 'FM9,999,999'));


        exit when v_total_credits >= 15;

        v_course_id := v_course_id + 1;
    end loop;

    dbms_output.put_line('Final Total: ' || v_total_credits || ' credits');
    dbms_output.put_line('Final Tuition: RWF ' || to_char(v_total_tuition, 'FM9,999,999'));
    dbms_output.put_line('Average Cost Per Credit: RWF ' || to_char(v_total_tuition / v_total_credits, 'FM999,999'));
end;
/




-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    -- explicit cursor with all the Computer Science employees
    cursor c_cs_employees is
        select employee_id, first_name, last_name, salary
        from employees
        where department = 'Computer Science'
        order by employee_id;

    v_employee c_cs_employees%rowtype;
    v_total_employees number := 0;
    v_total_salary number := 0;
    v_high_earners number := 0;
    v_low_earners number := 0;
    v_highest_salary number := 0;
    v_highest_name varchar2(100);
    v_average_salary number;
begin
    open c_cs_employees;
    fetch c_cs_employees into v_employee;


    while c_cs_employees%found loop
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_employee.salary;

        if v_employee.salary > 75000 then
            v_high_earners := v_high_earners + 1;
        end if;

        if v_employee.salary < 65000 then
            v_low_earners := v_low_earners + 1;
        end if;


        if v_employee.salary > v_highest_salary then
            v_highest_salary := v_employee.salary;
            v_highest_name := v_employee.first_name || ' ' || v_employee.last_name;
        end if;

        fetch c_cs_employees into v_employee;
    end loop;

    close c_cs_employees;

    v_average_salary := v_total_salary / v_total_employees;

    dbms_output.put_line('===== Computer Science Salary Report =====');
    dbms_output.put_line('Total Employees: ' || v_total_employees);
    dbms_output.put_line('Total Salary Bill: RWF ' || to_char(v_total_salary, 'FM9,999,999'));
    dbms_output.put_line('Average Salary: RWF ' || to_char(v_average_salary, 'FM999,990.00'));
    dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
    dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
    dbms_output.put_line('Highest Paid: ' || v_highest_name || ' - RWF ' || to_char(v_highest_salary, 'FM999,999'));
    dbms_output.put_line('==========================================');
end;
/


-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_first_name students.first_name%type;
    v_last_name students.last_name%type;
    v_gpa students.gpa%type;
    v_enrollment_count number;
    v_performance varchar2(30);
    v_course_load varchar2(20);

    -- one counter for each performance label
    v_summa number := 0;
    v_magna number := 0;
    v_cum_laude number := 0;
    v_satisfactory number := 0;
    v_probation number := 0;
    v_students_printed number := 0;
begin
    for v_student_id in 1001..1010 loop
        select first_name, last_name, gpa
        into v_first_name, v_last_name, v_gpa
        from students
        where student_id = v_student_id;


        select count(*) into v_enrollment_count
        from enrollments
        where student_id = v_student_id;


        v_performance := 
        case
            when v_gpa >= 3.9 then 'Summa Cum Laude'
            when v_gpa >= 3.7 then 'Magna Cum Laude'
            when v_gpa >= 3.5 then 'Cum Laude'
            when v_gpa >= 3.0 then 'Satisfactory'
            else 'Probation'
        end;


        v_course_load := 
        case
            when v_enrollment_count <= 1 then 'Under-enrolled'
            when v_enrollment_count <= 3 then 'Normal Load'
            else 'Full Load'
        end;

        dbms_output.put_line('ID:' || v_student_id || ' | ' || rpad(v_first_name || ' ' || v_last_name, 20) || ' | GPA:' || to_char(v_gpa, 'FM0.0') || ' | ' || rpad(v_performance, 18) || ' | ' || v_course_load);

        v_students_printed := v_students_printed + 1;

        -- add one to the matching label's counter
        case v_performance
            when 'Summa Cum Laude' then v_summa := v_summa + 1;
            when 'Magna Cum Laude' then v_magna := v_magna + 1;
            when 'Cum Laude'       then v_cum_laude := v_cum_laude + 1;
            when 'Satisfactory'    then v_satisfactory := v_satisfactory + 1;
            when 'Probation'       then v_probation := v_probation + 1;
        end case;
    end loop;

    dbms_output.put_line('Students Printed: ' || v_students_printed);
    dbms_output.put_line('Summa Cum Laude: ' || v_summa);
    dbms_output.put_line('Magna Cum Laude: ' || v_magna);
    dbms_output.put_line('Cum Laude: ' || v_cum_laude);
    dbms_output.put_line('Satisfactory: ' || v_satisfactory);
    dbms_output.put_line('Probation: ' || v_probation);
end;
/


-- ===========================================
-- TASK F1: Combined Employee Profile Report
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

declare
    v_employee employees%rowtype;
    v_years_service number;
    v_service_status varchar2(30);
    v_pay_grade number;
    v_raise_status varchar2(50);
    v_proposed_salary number;
    v_colleagues number := 0;
    v_highest_salary number := 0;
    v_colleagues_more number := 0;
begin
    select * into v_employee
    from employees
    where employee_id = 5;

    v_years_service := months_between(sysdate, v_employee.hire_date) / 12;

    if v_years_service < 2 then
        v_service_status := 'Probationary';
    elsif v_years_service <= 5 then
        v_service_status := 'Confirmed';
    else
        v_service_status := 'Senior Staff';
    end if;


    -- Pay grade ranges: 1 >= 120,000 | 2 >= 100,000 | 3 >= 85,000 | 4 >= 65,000 | 5 below 65,000
    v_pay_grade := 
    case
        when v_employee.salary >= 120000 then 1
        when v_employee.salary >= 100000 then 2
        when v_employee.salary >= 85000  then 3
        when v_employee.salary >= 65000  then 4
        else 5
    end;


    if v_years_service > 3 and v_employee.salary < 85000 then
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_employee.salary * 1.10;
    else
        v_raise_status := 'No raise due';
        v_proposed_salary := v_employee.salary;
    end if;


    for v_dept_employee in (select employee_id, salary
                            from employees
                            where department = v_employee.department) loop

        -- skip Tom himself
        if v_dept_employee.employee_id <> v_employee.employee_id then
            v_colleagues := v_colleagues + 1;

            if v_dept_employee.salary > v_highest_salary then
                v_highest_salary := v_dept_employee.salary;
            end if;

            if v_dept_employee.salary > v_employee.salary then
                v_colleagues_more := v_colleagues_more + 1;
            end if;
        end if;
    end loop;

    -- Tom was skipped above, so check if his own salary is the highest
    if v_employee.salary > v_highest_salary then
        v_highest_salary := v_employee.salary;
    end if;


    dbms_output.put_line('========================================');
    dbms_output.put_line(' EMPLOYEE PROFILE REPORT');
    dbms_output.put_line(' AUCA Staff Records System');
    dbms_output.put_line('========================================');
    dbms_output.put_line('Employee: ' || v_employee.first_name || ' ' || v_employee.last_name ||
                         ' (ID: ' || v_employee.employee_id || ')');
    dbms_output.put_line('Department: ' || v_employee.department);
    dbms_output.put_line('Job Title: ' || v_employee.job_title);
    dbms_output.put_line('Hire Date: ' || to_char(v_employee.hire_date, 'DD-MON-YY') ||
                         ' | Years of Service: ' || to_char(v_years_service, 'FM0.0'));
    dbms_output.put_line('Service Status: ' || v_service_status);
    dbms_output.put_line('----------------------------------------');
    dbms_output.put_line('Salary: RWF ' || to_char(v_employee.salary, 'FM999,999') ||
                         ' | Pay Grade: ' || v_pay_grade);
    dbms_output.put_line('Raise Status: ' || v_raise_status);
    dbms_output.put_line('Proposed Salary: RWF ' || to_char(v_proposed_salary, 'FM999,999'));
    dbms_output.put_line('----------------------------------------');
    dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
    dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_highest_salary, 'FM999,999'));
    dbms_output.put_line('Colleagues Earning More: ' || v_colleagues_more);
    dbms_output.put_line('========================================');
end;
/

-- ===========================================
-- TASK G1: Computer Science Salary Summary
-- Student: isingizwe hugue christopher | ID: 28541
-- ===========================================

-- same numbers as the E2 report, but in one plain query
-- SUM(CASE ...) counts the high and low earners
select count(*) as total_employees,
       sum(salary) as total_salary_bill,
       round(avg(salary), 2) as average_salary,
       sum(case when salary > 75000 then 1 else 0 end) as high_earners,
       sum(case when salary < 65000 then 1 else 0 end) as low_earners,
       -- KEEP (DENSE_RANK LAST ...) picks the name from the row with the highest salary
       max(first_name || ' ' || last_name)
           keep (dense_rank last order by salary) as highest_paid_name,
       max(salary) as highest_paid_salary
from employees
where department = 'Computer Science';