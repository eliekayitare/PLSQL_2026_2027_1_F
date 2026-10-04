/* ===========================================
     TASK A1: Department Summary Query
     Student: Umulisa Rugira Cynthia | ID: 29581
    ===========================================

*/  
    
select d.department_name,
    d.location,
    count(e.employee_id) as nber_of_employees,
    nvl(sum(e.salary),0) as total_salary_bill,
    nvl(round(avg(e.salary),2),0) as average_salary,
    (
        select count(*)
        from courses c 
        where c.department = d.department_name
    ) as nber_of_courses
from departments d
left join employees e 
    on d.department_name = e.department
group by d.department_name, d.location
order by nvl(sum(e.salary),0) desc;

/*
    =============================================================================
       TASK A1 (b): Excessive Spending by Departments Query
         Student: Umulisa Rugira Cynthia | ID: 29581
   =============================================================================
*/

select dp.department_name,
dp.budget,
sum(e.salary) as total_salary_bill,
(sum(e.salary)-dp.budget) as over_budget_amount
from departments dp
left join employees e
on dp.department_name = e.department
group by dp.department_name, dp.budget
having sum(e.salary) > dp.budget;

/* ========================== SECTION B =========================================*/

/* =============================================================================
       TASK B1: Variables and DBMS_OUTPUT
       Student: Umulisa Rugira Cynthia | ID: 29581
   ============================================================================= 
*/
       
set serveroutput on;
declare
    v_course_name varchar2(100);
    v_course_credits number;
    v_semester DATE;
    v_heavy_course varchar(20);
    
begin
    v_course_name := 'Database Management System';
    v_course_credits := 4;
    v_semester := TO_DATE ('01-SEP-24','DD-MON-RR');
    
    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Credits: ' || v_course_credits);
    dbms_output.put_line('Semester Start: ' || v_semester);
    
    case
        when v_course_credits >= 3
            then v_heavy_course := 'TRUE';
        else 
            v_heavy_course := 'FALSE';
    end case;
    
end;
/

/* =============================================================================
   TASK B2: SELECT INTO with %TYPE
   Student:Umulisa Rugira Cynthia | ID: 29581
   ============================================================================= 
*/
set serveroutput on;
declare
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
begin

    select course_name, instructor, credits, max_students
    into v_course_name, v_instructor, v_credits, v_max_students
    from courses
    where course_id = 110;
    
    dbms_output.put_line('Course Name: ' || v_course_name);
    dbms_output.put_line('Course Instructor: ' || v_instructor);
    dbms_output.put_line('Course Credits: ' || v_max_students);
    
    if v_max_students<=25 
        then dbms_output.put_line('Limited seats available!');
    end if;
end;
/

/* =============================================================================
       TASK B3: Full Record Fetch with %ROWTYPE
       Student:Umulisa Rugira Cynthia | ID: 29581
   ============================================================================= 
*/

set serveroutput on;
declare
    v_emp employees%ROWTYPE;
begin
    select * into v_emp
    from employees
    where employee_id = 22;
    
    dbms_output.put_line('Employee ID: '|| v_emp.employee_id);
    dbms_output.put_line('Full Name: '|| v_emp.first_name || ' ' || v_emp.last_name);
    dbms_output.put_line('Email: '|| v_emp.email);
    dbms_output.put_line('Phone: '|| v_emp.phone);
    dbms_output.put_line('Hire Year: '|| extract(year from v_emp.hire_date));
    dbms_output.put_line('Job Title: '|| v_emp.job_title);    
    dbms_output.put_line('Years Worked at the University: '|| (extract(year from sysdate) - extract(year from  v_emp.hire_date)));
end;
/

/* ==================================== SECTION C: IF/ ELSEIF/ ELSE ================================= */

/*
    =============================================================================
       TASK C1: Employee Commission Checker (IF/ELSIF/ELSE)
       Student: Umulisa Rugira Cynthia | ID: 29581
    ============================================================================= 
*/

set serveroutput on;
declare
    v_commission_pct employees.commission_pct%TYPE;
    v_salary employees.salary%TYPE;
begin
    select commission_pct, salary 
    into v_commission_pct, v_salary
    from employees
    where employee_id = 1;
    
    if v_commission_pct is not null and v_salary>80000 
        then dbms_output.put_line('High-value manager with commission ' || '| ' ||'Potential Earning: ' ||(v_salary + (v_salary * NVL(v_commission_pct,0))));
    elsif v_commission_pct is not null and v_salary <= 80000
        then dbms_output.put_line('Manager with commission, standard tier ' || '| ' || 'Potential Earning: ' ||(v_salary + (v_salary * NVL(v_commission_pct,0))));
    elsif v_commission_pct is null and v_salary > 90000
        then dbms_output.put_line('Senior employee, consider adding a commission incentive ' || '| ' || 'Potential Earning: ' ||(v_salary + (v_salary * NVL(v_commission_pct,0))));
    else
         dbms_output.put_line('Standard employee profile');
    end if;
end;
/

/* =============================================================================
   TASK C2: Course Availability Check
   Student: Umulisa Rugira Cynthia | ID: 29581
   ============================================================================= */

set serveroutput on;

declare

    v_course_name courses.course_name%TYPE;
    v_current_enrollments number;
    v_max_students number;
    v_status varchar2(100);

begin
    select c.course_name, count(e.student_id) as current_enrollments, c.MAX_STUDENTS as maximum_capacity, e.STATUS into v_course_name, v_current_enrollments, v_max_students, v_status
    from ENROLLMENTS e
    left join COURSES c
    on e.COURSE_ID = c.COURSE_ID
    where e.COURSE_ID = 103
    group by c.course_name, c.MAX_STUDENTS, e.STATUS;

    if(v_current_enrollments < v_max_students*0.5)
        then v_status := 'Open, plenty of seats available';
    elsif (v_current_enrollments <= v_max_students*0.8 and v_current_enrollments >= v_max_students*0.5)
        then v_status := 'Filling up, limited seats';
    elsif (v_current_enrollments > v_max_students * 0.8 and v_current_enrollments< v_max_students)
        then v_status := 'Almost full, enroll soon';
    elsif (v_current_enrollments >= v_max_students)
        then v_status := 'FULL, enrollment closed';
    end if;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_current_enrollments);
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_status);
end;
/


/*
    =============================================================================
        TASK C3: Student Age Check
        Student: Umulisa Rugira Cynthia | ID: 29581
    ============================================================================= 
*/


declare

    v_enrollment_year number;
    v_month number;
    v_status varchar2(100); 

begin

    select  extract(year from e.enrollment_date), trunc(MONTHS_BETWEEN(sysdate ,s.DATE_OF_BIRTH)/12) into  v_enrollment_year, v_month
    from ENROLLMENTS e
    inner join STUDENTS s
    on e.STUDENT_ID = s.STUDENT_ID
    where s.STUDENT_ID = 1020;


    if(v_month<18)
        then v_status := 'Minor student, parental consent required';
    elsif (v_month >= 18 and v_month <= 25)
        then v_status := 'Traditional student age';
    elsif (v_month > 25)
        then v_status := 'Mature student';
    end if;

    DBMS_OUTPUT.PUT_LINE('Calculated age: ' || v_month);
    DBMS_OUTPUT.PUT_LINE(v_status);

    if(v_enrollment_year = 2023)
        then DBMS_OUTPUT.PUT_LINE('First-year cohort ('|| v_enrollment_year || ')');
    else
        DBMS_OUTPUT.PUT_LINE('Joined in ['|| v_enrollment_year ||']');
    end if;
end;    
/

/* ================= SECTION D: CASE STATEMENTS AND EXPRESSIONS ===================== */
/* 
    =============================================================================
        TASK D1: Score to Grade Conversion (Searched CASE)
        Student:Umulisa Rugira Cynthia | ID: 29581
    =============================================================================
*/


declare
    v_score enrollments.score%type;
    v_grade enrollments.grade%type;
    v_letter varchar2(50);
begin
    select score, grade into v_score, v_grade
    from ENROLLMENTS
    where ENROLLMENT_ID = 5;

    case
        when v_score>= 90
            then v_letter := 'A';
        when v_score>=80 and v_score<90
            then v_letter := 'B';
        when v_score>=70 and v_score<80
            then v_letter := 'C';
        when v_score>=60 and v_score<70
            then v_letter := 'D';
        when v_score<60
            then v_letter := 'F';
        when v_score is null
            then v_letter := 'Not yet graded';
    end case;

    DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_letter);

    if(v_letter = v_grade)
        then DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    else
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_grade, 'NULL') || ', computed ' || v_letter || ')');
    end if;
end;
/

/* =============================================================================
   TASK D2: Simple CASE & Searched CASE Expression
   Student:Umulisa Rugira Cynthia | ID: 29581
   ============================================================================= 
*/

set serveroutput on;
declare
    v_computer_science departments%ROWTYPE;
    v_status varchar2(100);
begin
    select * into v_computer_science
    from DEPARTMENTS
    where department_name = 'Computer Science';

    case
        when v_computer_science.department_name = 'Computer Science'
            then v_status := 'BLD-CS | ICT Wing';
        when v_computer_science.department_name = 'Mathematics'
            then v_status := 'BLD-MT | Science Wing';
        when v_computer_science.department_name = 'Business'
            then v_status := 'BLD-BS | Commerce Wing';
        when v_computer_science.department_name = 'Engineering'
            then v_status := 'BLD-EN | Technical Wing';
        when v_computer_science.department_name = 'Psychology'
            then v_status := 'BLD-PS | Humanities Wing';
        else
            v_status := 'BLD-GN | General Wing';
    end case;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_computer_science.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_status);

    case
        when v_computer_science.budget > 600000
            then DBMS_OUTPUT.PUT_LINE('Well Funded');
        when v_computer_science.budget >= 400000 and v_computer_science.budget <= 600000
            then DBMS_OUTPUT.PUT_LINE('Adequately Funded');
        when v_computer_science.budget < 400000
            then DBMS_OUTPUT.PUT_LINE('Underfunded');
    end case;

end;
/

/* =============================================================================
   TASK D3: Job Title Rank
   Student:Umulisa Rugira Cynthia | ID: 29581
   ============================================================================= 
*/


declare
    v_row employees%ROWTYPE;
    v_category varchar2(50);
    v_rank number;
begin
    select * into v_row
    from EMPLOYEES
    where employee_id = 14;

    case
        when v_row.job_title = 'Full Professor'
            then v_rank := 1; v_category := 'Senior Academic';
        when v_row.job_title = 'Associate Professor'
            then v_rank := 2; v_category := 'Mid Academic';
        when v_row.job_title = 'Assistant Professor'
            then v_rank := 3; v_category := 'Junior Academic';
        when v_row.job_title like '%Developer%' or v_row.job_title like '%Engineer%'
            then v_rank := 4; v_category := 'Technical Staff';
        when v_row.job_title like '%Admin%' or v_row.job_title like '%Coordinator%'
            then v_rank := 5; v_category := 'Administrative Staff';
        else
            v_rank := 6; v_category := 'General Stuff';
    end case; 

    dbms_output.put_line('Employee name: '|| v_row.first_name || ' ' || v_row.last_name);
    dbms_output.put_line('Job Title: '|| v_row.job_title);
    dbms_output.put_line('Rank Number: '|| v_rank);
    dbms_output.put_line('Rank Title: '|| v_category);
    dbms_output.put_line('Salary: '|| v_row.salary);


    if v_rank >= 2 and v_row.salary > 100000
        then DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    else
        dbms_output.put_line('Not eligible for promotion yet');
    end if;
end;
/

-- ===========================================
-- TASK E1: Basic LOOP: Tuition Fee Calculator. 
-- Student: Umulisa Rugira Cynthia | ID: 29581 
-- ============================================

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

-- ===========================================
-- TASK E2: WHILE Loop/Department Salary Report.
-- Student: Umulisa Rugira Cynthia | ID: 29581 
-- ============================================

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
 -- ===========================================
-- TASK E3: Academic Performance Table/For Loop
-- Student: Umulisa Rugira Cynthia | ID: 29581 
-- ============================================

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
-- Student: Umulisa Rugira Cynthia | ID: 29581
-- ============================================

declare
    v_emp employees%rowtype;
    v_service_years number;
    v_service_class varchar2(30);
    v_salary_grade varchar2(1);
    v_raise_status varchar2(20);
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

    /*
    -- used salary grades
    0 - 20,000       : Grade 1
    20,001 - 40,000  : Grade 2
    40,001 - 60,000  : Grade 3
    60,001 - 85,000  : Grade 4
    Above 85,000     : Grade 5
*/

CASE
    WHEN v_emp.salary <= 20000 THEN
        v_salary_grade := '1';
    WHEN v_emp.salary > 20000 AND v_emp.salary <= 40000 THEN
        v_salary_grade := '2';
    WHEN v_emp.salary > 40000 AND v_emp.salary <= 60000 THEN
        v_salary_grade := '3';
    WHEN v_emp.salary > 60000 AND v_emp.salary <= 85000 THEN
        v_salary_grade := '4';
    ELSE
        v_salary_grade := '5';
END CASE;
   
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
-- Student: Umulisa Rugira Cynthia | ID: 29581
-- ============================================

select 
    total_employees,
    total_salary_bill,
    average_salary,
    high_earners,
    low_earners,
    (select first_name ||' '||last_name from employees where department='Computer Science' and
     salary = highest_paid) as highest_paid_employee, highest_paid
    from (
        select 
            count(employee_id) as total_employees,
            sum(salary) as total_salary_bill,
            round(avg(salary),2) as average_salary,
            sum(
                case
                when salary>75000 then 1
                else 0
                end
                ) as high_earners,
            sum(
                case
                when salary <65000 then 1
                else 0
            end) as low_earners,
            max(salary) as highest_paid
        from employees
        where department = 'Computer Science'
);

