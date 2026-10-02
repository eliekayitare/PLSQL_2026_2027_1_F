/* ===========================================
     TASK A1: Department Summary Query
     Student: Umulisa Rugira Cynthia | ID: 29581
    ===========================================
    Techniques:
    ¬ To ensure that departments without employees (like English) still appear in the results, 
      I utilized an LEFT JOIN from DEPARTMENTS to EMPLOYEES.
    ¬ Instead of directly joining COURSES, I utilized a correlated scalar subquery for course counts.
      For departments that have both, adding COURSES on top of EMPLOYEES would result in a Cartesian product
       that would distort both COUNT and SUM computations by multiplying the employee rows by the course rows.
    ¬ Using NVL, NULL counts and salary sums were converted to 0, and the total salary bill was arranged in 
      descending order.
    ============================================================================= */   

    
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
      Techniques:
       ¬ Categorized by department name and budget after joining DEPARTMENTS with EMPLOYEES.
       ¬To identify departments that spend more on wages than their budgeted amount, groups were filtered 
       using HAVING SUM(e.salary) > dp.budget.
       ¬SUM(e.salary)-dp.budget was used to calculate the difference.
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
      Techniques:
       ¬ Declared variables for a boolean, the course name, credits, and the start date of the semester.
       ¬ The boolean expression (v_credits >= 3) was tested.
       ¬ Since native BOOLEAN types are not directly supported by DBMS_OUTPUT.PUT_LINE, I converted TRUE/FALSE 
       into a string for printing using a fast conditional expression.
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
   Techniques:
   ¬ Created variable types to the columns of the COURSES table using %TYPE.
   ¬ Queried course_id 110 into the variables using SELECT INTO.
   ¬ Added an IF condition to display 'Limited seats available!' if max_students <= 25.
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
       Techniques:
       ¬ Declared a single record variable v_emp using employees%ROWTYPE.
       ¬ Retrieved the full row for employee_id 22.
       ¬ Extracted hire year using EXTRACT(YEAR FROM v_emp.hire_date).
       ¬ Calculated completed years of service using TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12).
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
       Techniques:
       ¬ Fetched salary and commission_pct for employee_id 1.
       ¬ Structured the IF/ELSIF ladder to strictly respect order and priority of conditions.
       ¬ Computed total earnings safely with NVL(commission_pct, 0) to prevent NULL arithmetic issues.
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
   Techniques:
   ¬ To obtain course_name and max_students, using query course_id 103.
   ¬ Queried the ENROLLMENTS table to count how many students are enrolled.
   ¬ Evaluated capacity percentage tiers using an IF/ELSIF block.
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
        Techniques:
        - Fetched date_of_birth and enrollment_date for student_id 1020.
        - Calculated age in full years using TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12).
        - Evaluated student age bracket using IF/ELSIF/ELSE.
        - Evaluated the enrollment cohort year in an independent IF statement.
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


