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
    where course_id = 101;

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
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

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
    v_status_message varchar(100);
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

    if v_commission_pct != null and v_salary > 80000 then
        v_status_message := 'High-value manager with commission';
    elsif v_commission_pct != null and v_salary <= 80000 then
        v_status_message := 'Manager with commission, standard tier';
    elsif v_commission_pct != null and v_salary > 90000 then
        v_status_message := 'Senior employee, consider adding a commission incentive';
    else
        v_status_message := 'Standard employee profile';
    end if;

    v_total_earnings := v_salary + (v_salary * nvl(v_commission_pct, 0));

    dbms_output.put_line('Evaluation: ' || v_status_message);
    dbms_output.put_line('Salary: ' || v_salary);
    dbms_output.put_line('Commission: ' || NVL(TO_CHAR(v_commission_pct), 'None'));
    dbms_output.put_line('Total Potential Earnings: ' || v_total_earnings);
end;
/


-- C2
declare
    v_course_name courses.course_name%type;
    v_max_seats courses.max_students%type;
    v_enrolled number;
    v_status varchar(50);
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
    elsif v_enrolled between (v_max_seats * 0.5) and (v_max_seats * 0.8) then
        v_status := 'Filling up, limited seats';
    elsif v_enrolled > (v_max_seats * 0.8) and v_enrolled < v_max_seats then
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
    v_age_category varchar(50);
    v_cohort_note varchar(50);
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

    if v_age > 18 then
        v_age_category := 'Minor student, parental consent required';
    elsif v_age between 18 and 25 then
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
    v_letter_grade varchar(20);
begin
    select score, grade
    into v_score, v_grade
    from enrollments
    where enrollment_id = 5;

    case 
        when v_score > 90 then
            v_letter_grade := 'A';
        when v_score between 80 and 90 then
            v_letter_grade := 'B';
        when v_score between 70 and 80 then
            v_letter_grade := 'C';
        when v_score between 60 and 70 then
            v_letter_grade := 'D'; 
        when v_score is null then
            v_letter_grade := 'Not yet graded';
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
    v_building_code varchar(30);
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
            when v_CS_row.budget between 400000 and 600000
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
    v_rank_title varchar(30);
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


--  ===========================================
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
-- declare
-- begin
-- end;
-- /


-- E3
-- declare
--     v_name varchar(100);
--     v_gpa number;
-- begin

-- end;
-- /