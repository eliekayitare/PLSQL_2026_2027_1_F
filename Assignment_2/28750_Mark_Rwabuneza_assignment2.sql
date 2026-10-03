-- by Mark Rwabuneza(28750)

--  ===========================================
-- TASK A: SQL recap 
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================ 


-- A1 (a)
select 
    d.department_name,
    d.location,
    count(e.employee_id) as number_of_employees,
    nvl(sum(e.salary), 0) as total_salary,
    nvl(round(avg(e.salary), 2), 0) as average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS course_count
from departments d
left join employees e on d.department_name = e.department
group by d.department_name, d.location
order by total_salary desc;


-- A1 (b)
select 
    d.department_name,
    d.budget,
    nvl(sum(e.salary), 0) as total_salary,
    nvl(sum(e.salary), 0) - nvl(d.budget, 0) as budget_over
from departments d
left join employees e on d.department_name = e.department
group by d.department_name, d.budget
having nvl(sum(e.salary), 0) > nvl(d.budget, 0);



--  ===========================================
-- TASK B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- B1
declare
    v_course_name varchar2(50) := 'Database Management Systems';
    v_credits number(1) := 4;
    v_semester_start_date date := date '2024-09-01';
    v_is_heavy boolean := (v_credits >= 3);
    v_heavy_text varchar2(5);
begin
    if v_is_heavy then
        v_heavy_text := 'TRUE';
    else
        v_heavy_text := 'FALSE';
    end if;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Semester Start: ' || v_semester_start_date);
    dbms_output.put_line('Is Heavy: ' || v_heavy_text);
end;
/


-- B2
declare
    v_course_name courses.course_name%type;
    v_instructor_name courses.instructor%type;
    v_credits courses.credits%type;
    v_max_students courses.max_students%type;
begin
    select
        course_name,
        instructor,
        credits,
        max_students
    into
        v_course_name,
        v_instructor_name,
        v_credits,
        v_max_students
    from courses
    where course_id = 110;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Instructor: ' || v_instructor_name);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Max students: ' || v_max_students);

    if v_max_students <= 25 then
        dbms_output.put_line('Limited seats available!');
    end if;
end;
/


-- B3
declare
    v_emp employees%rowtype;
    v_hire_year number;
    v_years_worked number;
begin
    select *
    into v_emp
    from employees
    where employee_id = 22;

    v_hire_year := extract(year from v_emp.hire_date);
    v_years_worked := trunc(months_between(sysdate, v_emp.hire_date) / 12);

    dbms_output.put_line('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    dbms_output.put_line('Department: ' || v_emp.department);
    dbms_output.put_line('Salary: ' || v_emp.salary);
    dbms_output.put_line('Hire Year: ' || v_hire_year);
    dbms_output.put_line('Completed Years Worked: ' || v_years_worked);
end;
/


--  ===========================================
-- TASK C: IF / ELSIF / ELSE Conditions
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- C1
declare
    v_salary employees.salary%type;
    v_commission_pct employees.commission_pct%type;
    v_status_message varchar2(100);
    v_total_earnings number;
begin
    select 
        salary,
        commission_pct
    into
        v_salary,
        v_commission_pct
    from employees
    where employee_id = 1;

    if v_commission_pct is not null and v_salary > 80000 then
        v_status_message := 'High-value manager with commission';
    elsif v_commission_pct is not null and v_salary <= 80000 then
        v_status_message := 'Manager with commission, standard tier';
    elsif v_commission_pct is not null and v_salary > 90000 then
        v_status_message := 'Senior employee, consider adding a commission incentive';
    else
        v_status_message := 'Standard employee profile';
    end if;

    v_total_earnings := v_salary + (v_salary * nvl(v_commission_pct, 0));

    dbms_output.put_line('Evaluation: ' || v_status_message);
    dbms_output.put_line('Salary: ' || v_salary);
    dbms_output.put_line('Commission: ' || nvl(to_char(v_commission_pct), 'None'));
    dbms_output.put_line('Total Potential Earnings: ' || v_total_earnings);
end;
/


-- C2
declare
    v_course_name courses.course_name%type;
    v_max_seats courses.max_students%type;
    v_enrolled number;
    v_status varchar2(50);
begin
    select
        course_name,
        max_students
    into
        v_course_name,
        v_max_seats
    from courses
    where course_id = 103;

    select count(*)
    into v_enrolled
    from enrollments
    where course_id = 103;

    if v_enrolled < (v_max_seats * 0.5) then
        v_status := 'Open, plenty of seats available';
    elsif v_enrolled >= (v_max_seats * 0.5) and v_enrolled < (v_max_seats * 0.8) then
        v_status := 'Filling up, limited seats';
    elsif v_enrolled >= (v_max_seats * 0.8) and v_enrolled < v_max_seats then
        v_status := 'Almost full, enroll soon';
    else
        v_status := 'FULL, enrollment closed';
    end if;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Maximum Capacity: ' || v_max_seats);
    dbms_output.put_line('Current Enrollment: ' || v_enrolled);
    dbms_output.put_line('Availability Status: ' || v_status);
end;
/


-- C3
declare
    v_first_name students.first_name%type;
    v_last_name students.last_name%type;
    v_dob students.date_of_birth%type;
    v_enrollment_date students.enrollment_date%type;
    v_age number;
    v_enrollment_year number;
    v_age_category varchar2(50);
    v_cohort_note varchar2(50);
begin
    select
        first_name,
        last_name,
        date_of_birth,
        enrollment_date
    into
        v_first_name,
        v_last_name,
        v_dob,
        v_enrollment_date
    from students
    where student_id = 1020;

    v_age := trunc(months_between(sysdate, v_dob) / 12);
    v_enrollment_year := extract(year from v_enrollment_date);

    if v_age < 18 then
        v_age_category := 'Minor student, parental consent required';
    elsif v_age >= 18 and v_age <= 25 then
        v_age_category := 'Traditional student age';
    else
        v_age_category := 'Mature student, eligible for the evening program';
    end if;

    if v_enrollment_year = 2023 then
        v_cohort_note := 'First-year cohort (2023)';
    else
        v_cohort_note := 'Joined in ' || v_enrollment_year;
    end if;

    dbms_output.put_line('Student: ' || v_first_name || ' ' || v_last_name);
    dbms_output.put_line('Calculated Age: ' || v_age || ' years');
    dbms_output.put_line('Age Status: ' || v_age_category);
    dbms_output.put_line('Cohort Note: ' || v_cohort_note);
end;
/


--  ===========================================
-- TASK D: CASE Statements and Expressions 
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- D1
declare
    v_score enrollments.score%type;
    v_grade enrollments.grade%type;
    v_letter_grade varchar2(20);
begin
    select score, grade
    into v_score, v_grade
    from enrollments
    where enrollment_id = 5;

    case 
        when v_score is null then
            v_letter_grade := 'Not yet graded';
        when v_score > 90 then
            v_letter_grade := 'A';
        when v_score >= 80 and v_score < 90 then
            v_letter_grade := 'B';
        when v_score >= 70 and v_score < 80 then
            v_letter_grade := 'C';
        when v_score >= 60 and v_score < 70 then
            v_letter_grade := 'D'; 
        else
            v_letter_grade := 'F';
    end case;

    dbms_output.put_line('Enrollment ID: 5');
    dbms_output.put_line('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
    dbms_output.put_line('Stored Grade: ' || NVL(v_grade, 'NULL'));
    dbms_output.put_line('Computed Grade: ' || v_letter_grade);

    if v_letter_grade = v_grade then
        dbms_output.put_line('Grade match: YES');
    else
        dbms_output.put_line('Grade match: NO (stored "' || nvl(v_grade, 'NULL') || '", computed "' || v_letter_grade || '")');
    end if;

end;
/


-- D2
declare
    v_CS_row departments%rowtype;
    v_building_code varchar2(30);
begin
    select *
    into v_CS_row
    from departments
    where department_name = 'Computer Science';

    case
        when v_CS_row.department_name = 'Computer Science' then
            v_building_code := 'BLD-CS | ICT Wing';
        when v_CS_row.department_name = 'Mathematics' then
            v_building_code := 'BLD-MT | Science Wing';
        when v_CS_row.department_name = 'Business' then
            v_building_code := 'BLD-BS | Commerce Wing';
        when v_CS_row.department_name = 'Engineering' then
            v_building_code := 'BLD-EN | Technical Wing';
        when v_CS_row.department_name = 'Psychology' then
            v_building_code := 'BLD-PS | Humanities Wing';
        else
            v_building_code := 'BLD-GN | General Wing';
    end case;

    dbms_output.put_line('Department: ' || v_CS_row.department_name);
    dbms_output.put_line('Building Code: ' || v_building_code);
    dbms_output.put_line('Budget: ' || to_char(v_CS_row.budget, '999,999,999.00'));

    dbms_output.put_line('Budget Status: ' || 
        case
            when v_CS_row.budget > 600000
                then 'Well Funded'
            when v_CS_row.budget >= 400000 and v_CS_row.budget <= 600000
                then 'Adequately Funded'
            else
                'Underfunded'
        end
    );
end;
/


-- D3
declare
    v_emp employees%rowtype;
    v_rank_number number;
    v_rank_title varchar2(30);
begin
    select *
    into v_emp
    from employees
    where employee_id = 14;

    case
        when v_emp.job_title = 'Full Professor' then
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';
        when v_emp.job_title = 'Associate Professor' then
            v_rank_number := 2;
            v_rank_title := 'Mild Academic';
        when v_emp.job_title = 'Assistant Professor' then
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';
        when v_emp.job_title like '%Developer%' or v_emp.job_title like '%Engineer%' then
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';
        when v_emp.job_title like '%Admin%' or v_emp.job_title like '%Coordinator%' then
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';
        else
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    end case;

    dbms_output.put_line('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    dbms_output.put_line('Job Title: ' || v_emp.job_title);
    dbms_output.put_line('Rank Number: '|| v_rank_number);
    dbms_output.put_line('Rank Title: ' || v_rank_title);
    dbms_output.put_line('Salary: ' || to_char(v_emp.salary, '999,999,999'));

    if v_rank_number <= 2 and v_emp.salary > 100000 then
        dbms_output.put_line('Promotion eligible');
    else
        dbms_output.put_line('Not eligible for promotion yet');
    end if;
end;
/


-- ===========================================
-- TASK E: Loops 
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- E1
declare
    v_id number := 101;
    v_course courses%rowtype;
    v_total_credits number := 0;
    v_tuition number := 0;
begin
    loop
        select *
        into v_course
        from courses
        where course_id = v_id;

        v_total_credits := v_total_credits + v_course.credits;
        v_tuition := v_tuition + (v_course.credits * 150000);

        dbms_output.put_line('Added: ' || v_course.course_name || 
        ' (' || v_course.credits || ') | Total: ' || v_course.credits ||
        ' credits | RWF ' || v_tuition);

        exit when v_total_credits >= 15;
        v_id := v_id + 1;
    end loop;

    dbms_output.put_line('----------------------------------------------------');
    dbms_output.put_line('Final Total Credits: ' || v_total_credits);
    dbms_output.put_line('Final Total Tuition: RWF ' || to_char(v_tuition, '999,999,999'));
    dbms_output.put_line('Average Cost Per Credit: RWF ' || to_char(v_tuition / v_total_credits, '999,999,999'));
end;
/


-- E2
declare
    cursor c_cs_emp is
        select first_name || ' ' || last_name as emp_name, salary
        from employees
        where department = 'Computer Science';

    v_rec c_cs_emp%rowtype;
    v_total_employees number := 0;
    v_total_salary number := 0;
    v_high_earners number := 0;
    v_low_earners number := 0;
    v_max_emp_name varchar2(100);
    v_max_salary number := 0;
begin
    open c_cs_emp;
    fetch c_cs_emp into v_rec;

    while c_cs_emp%found loop
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_rec.salary;

        if v_rec.salary > 75000 then
            v_high_earners := v_high_earners + 1;
        end if;

        if v_rec.salary < 65000 then
            v_low_earners := v_low_earners + 1;
        end if;

        if v_rec.salary > v_max_salary then
            v_max_emp_name := v_rec.emp_name;
            v_max_salary := v_rec.salary;
        end if;

        fetch c_cs_emp into v_rec;
    end loop;
    close c_cs_emp;

    dbms_output.put_line('===== Computer Science Salary Report =====');
    dbms_output.put_line('Total Employees: ' || v_total_employees);
    dbms_output.put_line('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999,999'));
    dbms_output.put_line('Average Salary: RWF ' || TO_CHAR(ROUND(v_total_salary / v_total_employees, 2), '999,999,999'));
    dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
    dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
    dbms_output.put_line('Highest Paid: ' || v_max_emp_name || ' RWF ' || TO_CHAR(v_max_salary, '999,999,999'));
    dbms_output.put_line('==========================================');
end;
/


-- E3
declare
    v_name varchar2(100);
    v_gpa number;
    v_enrollments number;
    v_perf_label varchar2(40);
    v_load_label varchar2(30);

    v_summa_cnt     number := 0;
    v_magna_cnt     number := 0;
    v_cum_cnt       number := 0;
    v_sat_cnt       number := 0;
    v_prob_cnt      number := 0;
begin
    for id in 1001..1010 loop
        select first_name || ' ' || last_name, gpa
        into v_name, v_gpa
        from students
        where student_id = id;

        select count(*)
        into v_enrollments
        from enrollments
        where student_id = id;

        case
            when v_gpa >= 3.9 then
                v_perf_label := 'Summa Cum Laude';
                v_summa_cnt  := v_summa_cnt + 1;
            when v_gpa >= 3.7 and v_gpa < 3.9 then
                v_perf_label := 'Magnam Cum Laude';
                v_magna_cnt  := v_magna_cnt + 1;
            when v_gpa >= 3.5 and v_gpa < 3.7 then
                v_perf_label := 'Cum Laude';
                v_cum_cnt    := v_cum_cnt + 1;
            when v_gpa >= 3.0 and v_gpa < 3.5 then
                v_perf_label := 'Satisfactory';
                v_sat_cnt    := v_sat_cnt + 1;
            else
                v_perf_label := 'Probatiion';
                v_prob_cnt   := v_prob_cnt + 1;
        end case;
        
        case 
            when v_enrollments >= 4 then
                v_load_label := 'Full Load';
            when v_enrollments >= 2 then
                v_load_label := 'Normal Load';
            else
                v_load_label := 'Under-enrolled';
        end case;

        dbms_output.put_line('ID: ' || id || ' | ' || rpad(v_name, 18) || ' | GPA: ' || 
                             to_char(v_gpa, '0.0') || ' | ' || rpad(v_perf_label, 16) || ' | ' || v_load_label);
    end loop;

    dbms_output.put_line('----------------------------------------------------------------------');
    dbms_output.put_line('Total Students Processed: 10' );
    dbms_output.put_line('Summa Cum Laude: ' || v_summa_cnt);
    dbms_output.put_line('Magna Cum Laude: ' || v_magna_cnt);
    dbms_output.put_line('Cum Laude:       ' || v_cum_cnt);
    dbms_output.put_line('Satisfactory:    ' || v_sat_cnt);
    dbms_output.put_line('Probation:       ' || v_prob_cnt);
end;
/


-- ===========================================
-- TASK F: Combined Challenge
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- F1
declare
    v_emp employees%rowtype;
    v_service_years number;
    v_service_class varchar2(30);
    v_salary_grade varchar(1);
    v_raise_status varchar(20);
    v_proposed_salary number;
    v_dept_max_salary number := 0;
    v_dept_count number := 0;
    v_earning_more number := 0;
begin
    select *
    into v_emp
    from employees
    where employee_id = 5;

    v_service_years := months_between(sysdate, v_emp.hire_date) / 12;

    if v_service_years < 2 then
        v_service_class := 'Probationary';
    elsif v_service_years >= 2 and v_service_years < 5  then
        v_service_class := 'Confirmed';
    else
        v_service_class := 'Senior Staff';
    end if;

    -- used salary grades
    -- 5 : greater or equal to 90,000
    -- 4 : between 90,000 and 75,000
    -- 3 : between 75,000 and 60,000
    -- 2 : between 60,000 and 50,000
    -- 1 : less than 50,000
    case
        when v_emp.salary >= 90000 then
            v_salary_grade := '5';
        when v_emp.salary < 90000 and v_emp.salary >= 75000 then
            v_salary_grade := '4';
        when v_emp.salary < 75000 and v_emp.salary >= 60000 then
            v_salary_grade := '3';
        when v_emp.salary < 60000 and v_emp.salary >= 50000 then
            v_salary_grade := '2';
        else
            v_salary_grade := '1';
    end case;

    if v_service_years > 3 and v_emp.salary < 85000 then
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_emp.salary * 1.10;
    else
        v_raise_status := 'No raise due';
        v_proposed_salary := v_emp.salary;
    end if;

    for rec in (
        select employee_id, salary
        from employees
        where department = v_emp.department
    ) loop
        if rec.salary > v_dept_max_salary then
            v_dept_max_salary := v_dept_max_salary + rec.salary;
        end if;

        if rec.employee_id != v_emp.employee_id then
            v_dept_count := v_dept_count + 1;
            if rec.salary > v_emp.salary then
                v_earning_more := v_earning_more + 1;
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
    dbms_output.put_line('Hire Date: ' || to_char(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || to_char(v_service_years, 'FM990.0'));
    dbms_output.put_line('Service Status: ' || v_service_class);
    dbms_output.put_line('Salary: RWF ' || to_char(v_emp.salary, '999,999,999') || ' | Pay Grade: ' || v_salary_grade);
    dbms_output.put_line('Raise Status: ' || v_raise_status);
    dbms_output.put_line('Proposed Salary: RWF ' || to_char(v_proposed_salary, '999,999,999'));
    dbms_output.put_line('Dept. Colleagues: ' || v_dept_count);
    dbms_output.put_line('Dept. Highest Salary: RWF ' || to_char(v_dept_max_salary, '999,999,999'));
    dbms_output.put_line('Colleagues Earning More: ' || v_earning_more);
    dbms_output.put_line('========================================');
end;
/



-- ===========================================
-- TASK G: SQL
-- Student: Mark Rwabuneza | ID: 28750 
-- ============================================

-- G1
select 
    count(*) as total_Employees,
    sum(salary) as total_Salary,
    round(avg(salary), 2) as average_Salary,
    count(case when salary > 75000 then 1 end) as high_earners,
    count(case when salary < 65000 then 1 end) as low_earners,
    MAX(first_name || ' ' || last_name)
        keep (dense_rank first order by salary desc) 
        as highest_paid_employee,
    max(salary) as highest_salary
from employees
where department = 'Computer Science';