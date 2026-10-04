-- Assignment 2
-- NAMES: Carmel Niyokwizigirwa  
-- ID: 29559
-- ================================

-- Section A: SQL Recap 
-- ====================================
-- A1.
--names: Niyokwizigirwa Carmel 29559
-- a)Department Summary Query
-- --------------------------
select 
    d.department_name,
    d.location,
    count(distinct e.employee_id) as number_of_employees,
    NVL(SUM(e.salary), 0) as total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) as average_salary,
    (select COUNT(*)from COURSES c where c.department = d.department_name) as number_of_courses
from DEPARTMENTS d
left join EMPLOYEES e 
    on e.department = d.department_name
group by d.department_name, d.location
order by total_salary_bill DESC;

-- A1.
--names: Niyokwizigirwa Carmel 29559
-- b)Department over budget
-- --------------------------

select d.department_name,d.budget,SUM(e.salary) as total_Bill,
SUM(e.salary) - d.budget as amount_over_budget
from departments d
join employees e
    on e.department = d.department_name
group by d.department_name, d.budget
having SUM(e.salary) > d.budget
order by amount_over_budget DESC;

-- Section B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT
-- Names: Niyokwizigirwa Carmel 29559
-- ====================================
-- B1. Write an anonymous block that declares and initializes the following variables, then
--prints all four values in a formatted way alter.
-- ------------------------------

set serveroutput on;
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_heavy BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
    v_heavy := v_credits >= 3;
    IF v_heavy THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-RR')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/
-- ===========================================
-- B2: SELECT INTO with %TYPE
-- Student: Niyokwizigirwa Carmel | ID: 29559
-- ===========================================
set serveroutput on;
declare
    v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
begin
    select course_name, instructor, credits, max_students
      into v_course_name, v_instructor, v_credits, v_max_students
      from courses
     where course_id = 110;

    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Instructor: ' || v_instructor);
    dbms_output.put_line('Credits: ' || v_credits);
    dbms_output.put_line('Maximum Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        dbms_output.put_line('Limited seats available!');
    END IF;
end;
/
-- ===========================================
-- B3: Employee %ROWTYPE
-- Student: Niyokwizigirwa Carmel | ID: 29559
-- ------------------------------------------
set serveroutput on;
declare
    v_employee employees%ROWTYPE;
    v_years    NUMBER;
begin
    select *
      into v_employee
      from employees
     where employee_id = 22;

    v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);

    dbms_output.put_line('Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    dbms_output.put_line('Department: ' || v_employee.department);
    dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999'));
    dbms_output.put_line('Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
    dbms_output.put_line('Complete Years Worked: ' || v_years);
end;
/
-- Section C:  IF / ELSIF / ELSE Conditions
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ============================================
-- C1.  Employee Commission Checker
-- ------------------------------------------
set serveroutput on;
declare
    e_empid        EMPLOYEES.employee_id%TYPE := 1;
    e_first_name    EMPLOYEES.first_name%TYPE;
    e_last_name     EMPLOYEES.last_name%TYPE;
    e_salary        EMPLOYEES.salary%TYPE;
    e_comm_pct      EMPLOYEES.commission_pct%TYPE;
    e_total   NUMBER;
begin 
    select first_name, last_name, salary, commission_pct
    into e_first_name, e_last_name, e_salary, e_comm_pct
    from EMPLOYEES
    where employee_id = e_empid;
    e_total := e_salary + (e_salary * NVL(e_comm_pct, 0));
    dbms_output.put_line('Employee: ' || e_first_name || ' ' || e_last_name);
    dbms_output.put_line('Salary:  ' || TO_CHAR(e_salary));
    dbms_output.put_line('Commission Pct: ' || NVL(TO_CHAR(e_comm_pct), 'None'));
    IF e_comm_pct IS NOT NULL AND e_salary > 80000 THEN
        dbms_output.put_line('Status: High-value manager with commission');
    ELSIF e_comm_pct IS NOT NULL AND e_salary <= 80000 THEN
        dbms_output.put_line('Status: Manager with commission, standard tier');
    ELSIF e_comm_pct IS NULL AND e_salary > 90000 THEN
        dbms_output.put_line('Status: Senior employee, consider adding a commission incentive');
    ELSE
        dbms_output.put_line('Status: Standard employee profile');
    END IF;
    dbms_output.put_line('Total Earnings:  ' || TO_CHAR(e_total));
end;
/
-- ===========================================
-- C2: Course Availability Check
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ===========================================
set serveroutput on;
declare
    v_course_name courses.course_name%TYPE;
    v_max         courses.max_students%TYPE;
    v_enrolled    NUMBER;
    v_status      VARCHAR2(60);
begin
    select course_name, max_students
      into v_course_name, v_max
      from courses
     where course_id = 103;
    select count(*)
      into v_enrolled
      from enrollments
     where course_id = 103;
    IF v_enrolled < v_max * 0.5 THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled <= v_max * 0.8 THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled < v_max THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;
    dbms_output.put_line('Course: ' || v_course_name);
    dbms_output.put_line('Maximum Capacity: ' || v_max);
    dbms_output.put_line('Current Enrollment: ' || v_enrolled);
    dbms_output.put_line('Availability Status: ' || v_status);
end;
/
-- ===========================================
-- C3: Student Age Check
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ===========================================
set serveroutput on;
declare
    v_first_name            students.first_name%TYPE;
    v_last_name       students.last_name%TYPE;
    v_dob             students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age             NUMBER;
    v_join_year       NUMBER;
begin
    select first_name, last_name as full_name, date_of_birth, enrollment_date
      into v_first_name, v_last_name, v_dob, v_enrollment_date
      from students
     where student_id = 1020;
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
    v_join_year := EXTRACT(YEAR FROM v_enrollment_date);
    dbms_output.put_line('Student: ' || v_first_name || ' ' || v_last_name);
    dbms_output.put_line('Age: ' || v_age);
    IF v_age < 18 THEN
        dbms_output.put_line('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        dbms_output.put_line('Traditional student age');
    ELSE
        dbms_output.put_line('Mature student, eligible for the evening program');
    END IF;
    IF v_join_year = 2023 THEN
        dbms_output.put_line('First-year cohort (2023)');
    ELSE
        dbms_output.put_line('Joined in ' || v_join_year);
    END IF;
end;
/
-- Section D: CASE Statements and Expressions
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ============================================

-- D1: Score to Grade Conversion
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ------------------------------------------
set serveroutput on;
declare
    e_score        ENROLLMENTS.score%TYPE;
    e_Xgrade ENROLLMENTS.grade%TYPE;
    e_Ygrade   VARCHAR2(5);
begin
    select score, grade
    into e_score, e_Xgrade
    from ENROLLMENTS
    where enrollment_id = 5;
    CASE
        WHEN e_score IS NULL THEN e_Ygrade := 'Not yet graded';
        WHEN e_score >= 90 THEN e_Ygrade := 'A';
        WHEN e_score >= 80 THEN e_Ygrade := 'B';
        WHEN e_score >= 70 THEN e_Ygrade := 'C';
        WHEN e_score >= 60 THEN e_Ygrade := 'D';
        ELSE e_Ygrade := 'F';
    END CASE;
    dbms_output.put_line('Enrollment ID: 5');
    dbms_output.put_line('Score: ' || NVL(TO_CHAR(e_score), 'N/A'));
    dbms_output.put_line('Stored Grade: ' || NVL(e_Xgrade, 'N/A'));
    dbms_output.put_line('Computed Grade: ' || e_Ygrade);
    IF e_Xgrade = e_Ygrade THEN
        dbms_output.put_line('Grade match: YES');
    ELSE
        dbms_output.put_line('Grade match: NO (stored ' || NVL(e_Xgrade, 'NULL') || ', computed ' || e_Ygrade || ')');
    END IF;
end;
/
-- ===========================================
-- D2: Department Building Codes
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ===========================================
set serveroutput on;
declare
    d_dept        DEPARTMENTS%ROWTYPE;
    d_bld_code    VARCHAR2(50);
    d_budget VARCHAR2(30);
begin
    select *into d_dept from DEPARTMENTS
    where department_name = 'Computer Science';
    CASE d_dept.department_name
        WHEN 'Computer Science' THEN d_bld_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN d_bld_code := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN d_bld_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN d_bld_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN d_bld_code := 'BLD-PS | Humanities Wing';
        ELSE                         d_bld_code := 'BLD-GN | General Wing';
    END CASE;
    d_budget := CASE 
        WHEN d_dept.budget > 600000 THEN 'Well Funded'
        WHEN d_dept.budget >= 400000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;
    dbms_output.put_line('Department: ' || d_dept.department_name);
    dbms_output.put_line('Building Code: ' || d_bld_code);
    dbms_output.put_line('Budget:  ' || d_dept.budget);
    dbms_output.put_line('Budget Status: ' || d_budget);
END;
/
-- ===========================================
-- D3: Job Title Rank
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ===========================================
set serveroutput on;
declare
    emp_id     EMPLOYEES.employee_id%TYPE := 14;
    fullname       VARCHAR2(100);
    jobtitle  EMPLOYEES.job_title%TYPE;
    e_salary     EMPLOYEES.salary%TYPE;
    e_rank   NUMBER;
    e_rank_title VARCHAR2(50);
begin
    select first_name || ' ' || last_name, job_title, salary
    into fullname, jobtitle, e_salary
    from EMPLOYEES
    where employee_id = emp_id;
    CASE 
        WHEN jobtitle = 'Full Professor' THEN
            e_rank := 1; e_rank_title := 'Senior Academic';
        WHEN jobtitle = 'Associate Professor' THEN
            e_rank := 2; e_rank_title := 'Mid Academic';
        WHEN jobtitle = 'Assistant Professor' THEN
            e_rank := 3; e_rank_title := 'Junior Academic';
        WHEN jobtitle LIKE '%Developer%' OR jobtitle LIKE '%Engineer%' THEN
            e_rank := 4; e_rank_title := 'Technical Staff';
        WHEN jobtitle LIKE '%Admin%' OR jobtitle LIKE '%Coordinator%' THEN
            e_rank := 5; e_rank_title := 'Administrative Staff';
        ELSE
            e_rank := 6; e_rank_title := 'General Staff';
    END CASE;
    dbms_output.put_line('Employee: ' || fullname);
    dbms_output.put_line('Job Title: ' || jobtitle);
    dbms_output.put_line('Rank Number: ' || e_rank);
    dbms_output.put_line('Rank Title: ' || e_rank_title);
    dbms_output.put_line('Salary: RWF ' || e_salary);
    IF e_rank <= 2 AND e_salary < 100000 THEN
        dbms_output.put_line('Promotion Status: Promotion eligible');
    ELSE
        dbms_output.put_line('Promotion Status: Not eligible for promotion yet');
    END IF;
END;
/
-- Section E: Loops
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ============================================
-- E1: Basic LOOP - Tuition Fee Calculator
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ===========================================
set serveroutput on;
declare
    c_courseid     COURSES.course_id%TYPE := 101;
    c_coursename   COURSES.course_name%TYPE;
    c_credits       COURSES.credits%TYPE;
    c_totalcredits NUMBER := 0;
    c_totaltuition NUMBER := 0;
    c_cost CONSTANT NUMBER := 150000;
begin
    LOOP
        select course_name, credits
        into c_coursename, c_credits
        from COURSES
        where course_id = c_courseid;
        c_totalcredits := c_totalcredits + c_credits;
        c_totaltuition := c_totaltuition + (c_credits * c_cost);
        dbms_output.put_line('Added: ' || c_coursename || ' (' || c_credits || ')' ||
        ' | Total: ' || c_totalcredits || ' credits | RWF ' ||  TO_CHAR(c_totaltuition, 'FM999,999,999'));

        EXIT WHEN c_totalcredits >= 15;
        c_courseid := c_courseid + 1;
    END LOOP;
    dbms_output.put_line('================================================');
    dbms_output.put_line('Final Total Credits: ' || c_totalcredits);
    dbms_output.put_line('Final Total Tuition: RWF ' || TO_CHAR(c_totaltuition, 'FM999,999,999'));
    dbms_output.put_line('Average Cost Per Credit: RWF ' || TO_CHAR(ROUND(c_totaltuition / c_totalcredits, 2), 'FM999,999,999.00'));
end;
/
-- E2: WHILE Loop Department Salary Report
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ==================================
set serveroutput on;
declare
    CURSOR c_emp IS 
        select first_name, last_name, salary 
        from EMPLOYEES 
        where department = 'Computer Science';
    v_emp_rec      c_emp%ROWTYPE;
    v_total_emp    NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners  NUMBER := 0;
    v_max_salary   NUMBER := 0;
    v_highest_name VARCHAR2(100);
begin
    OPEN c_emp;
    FETCH c_emp INTO v_emp_rec;
    WHILE c_emp%FOUND LOOP
        v_total_emp := v_total_emp + 1;
        v_total_salary := v_total_salary + v_emp_rec.salary;
        IF v_emp_rec.salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;
        IF v_emp_rec.salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;
        IF v_emp_rec.salary > v_max_salary THEN
            v_max_salary := v_emp_rec.salary;
            v_highest_name := v_emp_rec.first_name || ' ' || v_emp_rec.last_name;
        END IF;
        FETCH c_emp INTO v_emp_rec;
    END LOOP;
    CLOSE c_emp;
    dbms_output.put_line('===== Computer Science Salary Report =====');
    dbms_output.put_line('Total Employees: ' || v_total_emp);
    dbms_output.put_line('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999,999'));
    dbms_output.put_line('Average Salary: RWF ' || TO_CHAR(ROUND(v_total_salary / NULLIF(v_total_emp, 0), 2), '999,999.00'));
    dbms_output.put_line('High Earners (>75k): ' || v_high_earners);
    dbms_output.put_line('Low Earners (<65k): ' || v_low_earners);
    dbms_output.put_line('Highest Paid: ' || v_highest_name || ' RWF ' || TO_CHAR(v_max_salary, '999,999'));
    dbms_output.put_line('=========================================');
end;
/


-- E3: FOR Loop Academic Performance Table
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ==================================
set serveroutput on;
declare
    v_name         VARCHAR2(100);
    v_gpa          STUDENTS.gpa%TYPE;
    v_enroll_cnt   NUMBER;
    v_perf_label   VARCHAR2(30);
    v_load_label   VARCHAR2(30);
    
    v_printed_cnt  NUMBER := 0;
    v_summa_cnt    NUMBER := 0;
    v_magna_cnt    NUMBER := 0;
    v_cum_cnt      NUMBER := 0;
    v_satis_cnt    NUMBER := 0;
    v_prob_cnt     NUMBER := 0;
begin
    FOR i IN 1001..1010 LOOP
        select first_name || ' ' || last_name, gpa 
        into v_name, v_gpa
        from STUDENTS 
        where student_id = i;
        select COUNT(*) into v_enroll_cnt
        from ENROLLMENTS
        where student_id = i;
        CASE 
            WHEN v_gpa >= 3.9 THEN v_perf_label := 'Summa Cum Laude'; v_summa_cnt := v_summa_cnt + 1;
            WHEN v_gpa >= 3.7 THEN v_perf_label := 'Magna Cum Laude'; v_magna_cnt := v_magna_cnt + 1;
            WHEN v_gpa >= 3.5 THEN v_perf_label := 'Cum Laude';       v_cum_cnt   := v_cum_cnt + 1;
            WHEN v_gpa >= 3.0 THEN v_perf_label := 'Satisfactory';    v_satis_cnt := v_satis_cnt + 1;
            ELSE                   v_perf_label := 'Probation';       v_prob_cnt  := v_prob_cnt + 1;
        END CASE;
        CASE 
            WHEN v_enroll_cnt <= 1 THEN v_load_label := 'Under-enrolled';
            WHEN v_enroll_cnt <= 3 THEN v_load_label := 'Normal Load';
            ELSE                        v_load_label := 'Full Load';
        END CASE;
        dbms_output.put_line('ID:' || i || ' | ' || RPAD(v_name, 18) || ' | GPA:' || TO_CHAR(v_gpa, '0.0') || ' | ' || RPAD(v_perf_label, 17) || ' | ' || v_load_label);
        v_printed_cnt := v_printed_cnt + 1;
    END LOOP;
    dbms_output.put_line('----------------------------------------------------------------------');
    dbms_output.put_line('Total Students Processed: ' || v_printed_cnt);
    dbms_output.put_line('Summa Cum Laude: ' || v_summa_cnt || ' | Magna Cum Laude: ' || v_magna_cnt || 
  ' | Cum Laude: ' || v_cum_cnt || ' | Satisfactory: ' || v_satis_cnt || ' | Probation: ' || v_prob_cnt);
end;
/
-- Section F: Combined Challenge
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ============================================
--F1: Employee Profile Report (Tom Engineer)
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ==============================================
set serveroutput on;
declare
    v_tom             EMPLOYEES%ROWTYPE;
    v_years_service   NUMBER;
    v_service_status  VARCHAR2(30);
    v_pay_grade       NUMBER;
    v_raise_status    VARCHAR2(30);
    v_proposed_salary NUMBER;
    v_colleagues_cnt  NUMBER := 0;
    v_highest_dept_sal NUMBER := 0;
    v_higher_earn_cnt NUMBER := 0;
begin
    select * into v_tom
    from EMPLOYEES
    where employee_id = 5;
    v_years_service := MONTHS_BETWEEN(SYSDATE, v_tom.hire_date) / 12;
    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service BETWEEN 2 AND 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;
    CASE 
        WHEN v_tom.salary >= 100000 THEN v_pay_grade := 1;
        WHEN v_tom.salary >= 85000  THEN v_pay_grade := 2;
        WHEN v_tom.salary >= 70000  THEN v_pay_grade := 3;
        WHEN v_tom.salary >= 55000  THEN v_pay_grade := 4;
        ELSE                             v_pay_grade := 5;
    END CASE;
    IF v_years_service > 3 AND v_tom.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_tom.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_tom.salary;
    END IF;
    FOR rec IN (SELECT employee_id, salary FROM EMPLOYEES WHERE department = v_tom.department) LOOP
        IF rec.salary > v_highest_dept_sal THEN
            v_highest_dept_sal := rec.salary;
        END IF;
        IF rec.employee_id <> v_tom.employee_id THEN
            v_colleagues_cnt := v_colleagues_cnt + 1;
            IF rec.salary > v_tom.salary THEN
                v_higher_earn_cnt := v_higher_earn_cnt + 1;
            END IF;
        END IF;
    END LOOP;
    dbms_output.put_line('========================================');
    dbms_output.put_line('EMPLOYEE PROFILE REPORT');
    dbms_output.put_line('AUCA Staff Records System');
    dbms_output.put_line('========================================');
    dbms_output.put_line('Employee: ' || v_tom.first_name || ' ' || v_tom.last_name || ' (ID: ' || v_tom.employee_id || ')');
    dbms_output.put_line('Department: ' || v_tom.department);
    dbms_output.put_line('Job Title: ' || v_tom.job_title);
    dbms_output.put_line('Hire Date: ' || TO_CHAR(v_tom.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years_service, '90.0'));
    dbms_output.put_line('Service Status: ' || v_service_status);
    dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_tom.salary, '999,999') || ' | Pay Grade: ' || v_pay_grade);
    dbms_output.put_line('Raise Status: ' || v_raise_status);
    dbms_output.put_line('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, '999,999'));
    dbms_output.put_line('Dept. Colleagues: ' || v_colleagues_cnt);
    dbms_output.put_line('Dept. Highest Salary: RWF ' || TO_CHAR(v_highest_dept_sal, '999,999'));
    dbms_output.put_line('Colleagues Earning More: ' || v_higher_earn_cnt);
    dbms_output.put_line('========================================');
end;
/

-- Section G: SQL
-- Names: Niyokwizigirwa Carmel | ID: 29559
-- ============================================
-- G1: SQL Validation of E2
--Names: Niyokwizigirwa Carmel | ID: 29559
-- ==============================================

select 
    COUNT(*) as total_employees,
    SUM(salary) as total_salary,
    ROUND(AVG(salary), 2) as average_salary,
    COUNT(CASE WHEN salary > 75000 THEN 1 END) as high_earners,
    COUNT(CASE WHEN salary < 65000 THEN 1 END) as low_earners,
    (
        select first_name || ' ' || last_name || ' (RWF ' || TO_CHAR(salary, 'FM999,999,999') || ')'
        from EMPLOYEES
        where department = 'Computer Science'
        order by salary DESC, employee_id ASC
        fetch first 1 row only
    ) as highest_paid_employee
from EMPLOYEES
where department = 'Computer Science'
group by department;