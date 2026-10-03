-- ===============================
-- Names: Iribagiza Benitha Laura
-- Student Id: 29594
-- Assignment 2
-- PL/SQL
-- ===============================


-- ================================
-- Section A
-- A1:a. Department overview plus employee and course counts
-- Student:Benitha Laura Iribagiza  ID:29594
Select d.department_name, d.location, Count(distinct e.employee_id) as total_employee,
NVL(Sum(e.salary),0) as total_salary,
Round(NVL(AVG(e.salary),0),2) as average_salary,
(
    Select Count(*)
    from courses c
    where c.department=d.department_name
) as total_courses
From departments d
left join employees e 
on d.department_name=e.department
group by d.department_name,d.location
order by total_salary desc;


-- A1:b. Over budget departments
-- Student: Benitha Laura Iribagiza ID:29594
Select d.department_name, d.budget, Sum(e.salary) as total_salary,
(sum(e.salary) - d.budget) as over_budget
From departments d
join employees e 
on d.department_name=e.department 
Group by d.department_name, d.budget
Having sum(e.salary)>d.budget;


--SECTION B: Variables, TYPE, ROWTYPE and DBMS_OUTPUT
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Iribagiza Benitha Laura ID: 29594

SET SERVEROUTPUT ON;
DECLARE
    v_coursename   VARCHAR2(100) := 'Data Structures';
    v_credits       NUMBER(1)     := 4;
    v_startdate    DATE          := DATE '2024-09-01';
    v_bool      BOOLEAN;
    v_text    VARCHAR2(5);
BEGIN
    v_bool := (v_credits >= 3);
    IF v_bool THEN
        v_text := 'TRUE';
    ELSE
        v_bool := FALSE;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_coursename);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_startdate, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_text);
END;
/



-- TASK B2: SELECT INTO and %TYPE
-- Student: Benitha Laura Iribagiza  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    c_coursename   COURSES.course_name%TYPE;
    c_instructor    COURSES.instructor%TYPE;
    c_credits       COURSES.credits%TYPE;
    c_maxstudents  COURSES.max_students%TYPE;
BEGIN
    
    SELECT course_name, instructor, credits, max_students
    INTO c_coursename, c_instructor, c_credits, c_maxstudents
    FROM COURSES
    WHERE course_id = 110;
    DBMS_OUTPUT.PUT_LINE('Course: ' || c_coursename);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || c_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || c_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || c_maxstudents);
    IF c_maxstudents <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


-- TASK B3: Using %ROWTYPE for Employee Records
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    e_emp EMPLOYEES%ROWTYPE;
    e_hireyear NUMBER;
    e_yearsworked NUMBER;
BEGIN
    
    SELECT *
    INTO e_emp
    FROM EMPLOYEES
    WHERE employee_id = 22;
    e_hireyear := EXTRACT(YEAR FROM e_emp.hire_date);
    e_yearsworked := TRUNC(MONTHS_BETWEEN(SYSDATE, e_emp.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Name: ' || e_emp.first_name || ' ' || e_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || e_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || e_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || e_hireyear);
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || e_yearsworked );
END;
/



-- SECTION C: IF / ELSIF / ELSE Conditions 
-- TASK C1: Employee Commission Checker
-- Student: IRIBAGIZA Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    e_empid        EMPLOYEES.employee_id%TYPE := 1;
    e_first_name    EMPLOYEES.first_name%TYPE;
    e_last_name     EMPLOYEES.last_name%TYPE;
    e_salary        EMPLOYEES.salary%TYPE;
    e_comm_pct      EMPLOYEES.commission_pct%TYPE;
    e_total   NUMBER;
BEGIN 
    SELECT first_name, last_name, salary, commission_pct
    INTO e_first_name, e_last_name, e_salary, e_comm_pct
    FROM EMPLOYEES
    WHERE employee_id = e_empid;
    e_total := e_salary + (e_salary * NVL(e_comm_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Employee: ' || e_first_name || ' ' || e_last_name);
    DBMS_OUTPUT.PUT_LINE('Salary:  ' || TO_CHAR(e_salary));
    DBMS_OUTPUT.PUT_LINE('Commission Pct: ' || NVL(TO_CHAR(e_comm_pct), 'None'));
    IF e_comm_pct IS NOT NULL AND e_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Status: High-value manager with commission');
    ELSIF e_comm_pct IS NOT NULL AND e_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Status: Manager with commission, standard tier');
    ELSIF e_comm_pct IS NULL AND e_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Status: Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Status: Standard employee profile');
    END IF;

    DBMS_OUTPUT.PUT_LINE('Total Earnings:  ' || TO_CHAR(e_total));
END;
/


-- TASK C2: Course Availability Check
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    c_courseid     COURSES.course_id%TYPE := 103;
    c_coursename   COURSES.course_name%TYPE;
    c_maxstudents  COURSES.max_students%TYPE;
    c_enrolled      NUMBER;
BEGIN
    
    SELECT course_name, max_students
    INTO c_coursename, c_maxstudents
    FROM COURSES
    WHERE course_id = c_courseid;
    SELECT COUNT(*)
    INTO c_enrolled
    FROM ENROLLMENTS
    WHERE course_id = c_courseid;

    DBMS_OUTPUT.PUT_LINE('Course: ' || c_coursename);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || c_maxstudents);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || c_enrolled);

    IF c_enrolled < (c_maxstudents * 0.5) THEN
        DBMS_OUTPUT.PUT_LINE('Status: Open, plenty of seats available');
    ELSIF c_enrolled BETWEEN (c_maxstudents * 0.5) AND (c_maxstudents * 0.8) THEN
        DBMS_OUTPUT.PUT_LINE('Status: Filling up, limited seats');
    ELSIF c_enrolled > (c_maxstudents * 0.8) AND c_enrolled < c_maxstudents THEN
        DBMS_OUTPUT.PUT_LINE('Status: Almost full, enroll soon');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Status: FULL, enrollment closed');
    END IF;
END;
/


-- TASK C3: Student Age Check
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    s_studentid    STUDENTS.student_id%TYPE := 1020;
    s_first_name    STUDENTS.first_name%TYPE;
    s_last_name     STUDENTS.last_name%TYPE;
    s_dob           STUDENTS.date_of_birth%TYPE;
    s_enr_date      STUDENTS.enrollment_date%TYPE;
    s_age           NUMBER;
    s_enr_year      NUMBER;
BEGIN
    
    SELECT first_name, last_name, date_of_birth, enrollment_date
    INTO s_first_name, s_last_name, s_dob, s_enr_date
    FROM STUDENTS
    WHERE student_id = s_studentid;
    s_age := TRUNC(MONTHS_BETWEEN(SYSDATE, s_dob) / 12);
    s_enr_year := EXTRACT(YEAR FROM s_enr_date);
    DBMS_OUTPUT.PUT_LINE('Student: ' || s_first_name || ' ' || s_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || s_age );
    IF s_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Category: Minor student, parental consent required');
    ELSIF s_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Category: Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Category: Mature student, eligible for the evening program');
    END IF;

    IF s_enr_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('Cohort Note: First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cohort Note: Joined in ' || s_enr_year);
    END IF;
END;
/




-- Section D
-- TASK D1: Score to Grade Conversion
-- Student: Iribagiza Benitha Laura  ID: 29594
-- Xgrade=stored grade Ygrade=computed grade

SET SERVEROUTPUT ON;
DECLARE
    e_score        ENROLLMENTS.score%TYPE;
    e_Xgrade ENROLLMENTS.grade%TYPE;
    e_Ygrade   VARCHAR2(5);
BEGIN
    SELECT score, grade
    INTO e_score, e_Xgrade
    FROM ENROLLMENTS
    WHERE enrollment_id = 5;
    CASE
        WHEN e_score IS NULL THEN e_Ygrade := 'Not yet graded';
        WHEN e_score >= 90 THEN e_Ygrade := 'A';
        WHEN e_score >= 80 THEN e_Ygrade := 'B';
        WHEN e_score >= 70 THEN e_Ygrade := 'C';
        WHEN e_score >= 60 THEN e_Ygrade := 'D';
        ELSE e_Ygrade := 'F';
    END CASE;
    DBMS_OUTPUT.PUT_LINE('Enrollment ID: 5');
    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(e_score), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || NVL(e_Xgrade, 'N/A'));
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || e_Ygrade);
    IF e_Xgrade = e_Ygrade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(e_Xgrade, 'NULL') || ', computed ' || e_Ygrade || ')');
    END IF;
END;
/



-- TASK D2: Department Building Codes
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    d_dept        DEPARTMENTS%ROWTYPE;
    d_bld_code    VARCHAR2(50);
    d_budget VARCHAR2(30);
BEGIN
    
    SELECT *
    INTO d_dept
    FROM DEPARTMENTS
    WHERE department_name = 'Computer Science';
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
    DBMS_OUTPUT.PUT_LINE('Department: ' || d_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || d_bld_code);
    DBMS_OUTPUT.PUT_LINE('Budget:  ' || d_dept.budget);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || d_budget);
END;
/


-- TASK D3: Job Title Rank
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    emp_id     EMPLOYEES.employee_id%TYPE := 14;
    fullname       VARCHAR2(100);
    jobtitle  EMPLOYEES.job_title%TYPE;
    e_salary     EMPLOYEES.salary%TYPE;
    e_rank   NUMBER;
    e_rank_title VARCHAR2(50);
BEGIN
    
    SELECT first_name || ' ' || last_name, job_title, salary
    INTO fullname, jobtitle, e_salary
    FROM EMPLOYEES
    WHERE employee_id = emp_id;

    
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
    DBMS_OUTPUT.PUT_LINE('Employee: ' || fullname);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || jobtitle);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || e_rank);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || e_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || e_salary);
    IF e_rank <= 2 AND e_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Not eligible for promotion yet');
    END IF;
END;
/



-- Section E:
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    c_courseid     COURSES.course_id%TYPE := 101;
    c_coursename   COURSES.course_name%TYPE;
    c_credits       COURSES.credits%TYPE;
    
    c_totalcredits NUMBER := 0;
    c_totaltuition NUMBER := 0;
    c_cost CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits
        INTO c_coursename, c_credits
        FROM COURSES
        WHERE course_id = c_courseid;

        c_totalcredits := c_totalcredits + c_credits;
        c_totaltuition := c_totaltuition + (c_credits * c_cost);

        DBMS_OUTPUT.PUT_LINE('Added: ' || c_coursename || ' (' || c_credits || ')' ||
                             ' | Total: ' || c_totalcredits || ' credits | RWF ' || 
                             TO_CHAR(c_totaltuition, 'FM999,999,999'));

        EXIT WHEN c_totalcredits >= 15;

        c_courseid := c_courseid + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || c_totalcredits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(c_totaltuition, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost Per Credit: RWF ' || 
                         TO_CHAR(ROUND(c_totaltuition / c_totalcredits, 2), 'FM999,999,999.00'));
END;
/



-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
   
    CURSOR c_cs_emp IS
        SELECT first_name || ' ' || last_name AS full_name, salary
        FROM EMPLOYEES
        WHERE department = 'Computer Science';

    c_emp_rec       c_cs_emp%ROWTYPE;
    c_totalemp     NUMBER := 0;
    c_totalsalary  NUMBER := 0;
    c_highearners  NUMBER := 0;
    c_lowearners   NUMBER := 0;
    c_maxsalary    NUMBER := 0;
    c_highestpaid  VARCHAR2(100) := '';
BEGIN
    OPEN c_cs_emp;
    FETCH c_cs_emp INTO c_emp_rec;

    WHILE c_cs_emp%FOUND LOOP
        c_totalemp    := c_totalemp + 1;
        c_totalsalary := c_totalsalary + c_emp_rec.salary;

        -- Count high/low earners
        IF c_emp_rec.salary > 75000 THEN
            c_highearners := c_highearners + 1;
        END IF;

        IF c_emp_rec.salary < 65000 THEN
            c_lowearners := c_lowearners + 1;
        END IF;
        
        IF c_emp_rec.salary > c_maxsalary THEN
            c_maxsalary   := c_emp_rec.salary;
            c_highestpaid := c_emp_rec.full_name;
        END IF;

        FETCH c_cs_emp INTO c_emp_rec;
    END LOOP;

    CLOSE c_cs_emp;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || c_totalemp);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(c_totalsalary, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(c_totalsalary / NULLIF(c_totalemp, 0), 2), 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || c_highearners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || c_lowearners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || c_highestpaid || ' RWF ' || TO_CHAR(c_maxsalary, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/



-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    s_name              VARCHAR2(100);
    s_gpa               STUDENTS.gpa%TYPE;
    s_enrollments     NUMBER;
    s_label        VARCHAR2(30);
    s_loadlabel        VARCHAR2(30);
    
    s_students_printed  NUMBER := 0;
    s_summa_count       NUMBER := 0;
    s_magna_count       NUMBER := 0;
    s_cum_count         NUMBER := 0;
    s_satis_count       NUMBER := 0;
    s_probation_count   NUMBER := 0;
BEGIN
    FOR i IN 1001..1010 LOOP
    
        SELECT first_name || ' ' || last_name, gpa
        INTO s_name, s_gpa
        FROM STUDENTS
        WHERE student_id = i;

        SELECT COUNT(*)
        INTO s_enrollments
        FROM ENROLLMENTS
        WHERE student_id = i;

        CASE 
            WHEN s_gpa >= 3.9 THEN 
                s_label := 'Summa Cum Laude'; s_summa_count := s_summa_count + 1;
            WHEN s_gpa >= 3.7 THEN 
                s_label := 'Magna Cum Laude'; s_magna_count := s_magna_count + 1;
            WHEN s_gpa >= 3.5 THEN 
                s_label := 'Cum Laude';       s_cum_count := s_cum_count + 1;
            WHEN s_gpa >= 3.0 THEN 
                s_label := 'Satisfactory';    s_satis_count := s_satis_count + 1;
            ELSE 
                s_label := 'Probation';       s_probation_count := s_probation_count + 1;
        END CASE;

        CASE 
            WHEN s_enrollments <= 1 THEN s_loadlabel := 'Under-enrolled';
            WHEN s_enrollments <= 3 THEN s_loadlabel := 'Normal Load';
            ELSE                         s_loadlabel := 'Full Load';
        END CASE;

        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || s_name || ' | GPA:' || TO_CHAR(s_gpa, '0.0') || 
                             ' | ' || s_label || ' | ' || s_loadlabel);

        s_students_printed := s_students_printed + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Processed: ' || s_students_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || s_summa_count);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || s_magna_count);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || s_cum_count);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || s_satis_count);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || s_probation_count);
END;
/



-- SECTION F: Combined Challenge
-- TASK F1: Employee Profile Report
-- Student: Iribagiza Benitha Laura  ID: 29594

SET SERVEROUTPUT ON;

DECLARE
    
    e_emp               EMPLOYEES%ROWTYPE;
    e_years_service     NUMBER;
    e_service_status    VARCHAR2(30);
    
    
    e_pay_grade         NUMBER;
    e_raise_status      VARCHAR2(30);
    e_proposed_salary   NUMBER;
    
    
    e_colleagues_count  NUMBER := 0;
    e_dept_max_salary   NUMBER := 0;
    e_earning_more      NUMBER := 0;
    
    -- Cursor to iterate over colleagues in Tom's department
    CURSOR c_dept_colleagues IS
        SELECT employee_id, salary
        FROM EMPLOYEES
        WHERE department = e_emp.department;

BEGIN
    -- STEP 1: Profile Retrieval & Service Calculation
    SELECT *
    INTO e_emp
    FROM EMPLOYEES
    WHERE employee_id = 5;

    e_years_service := MONTHS_BETWEEN(SYSDATE, e_emp.hire_date) / 12;

    IF e_years_service < 2 THEN
        e_service_status := 'Probationary';
    ELSIF e_years_service BETWEEN 2 AND 5 THEN
        e_service_status := 'Confirmed';
    ELSE
        e_service_status := 'Senior Staff';
    END IF;

    -- STEP 2: Salary Analysis & Pay Grade Classification
    e_pay_grade := CASE 
        WHEN e_emp.salary > 100000 THEN 1
        WHEN e_emp.salary >= 80000 THEN 2
        WHEN e_emp.salary >= 65000 THEN 3
        WHEN e_emp.salary >= 50000 THEN 4
        ELSE 5
    END;

    IF e_years_service > 3 AND e_emp.salary < 85000 THEN
        e_raise_status := 'Raise recommended';
        e_proposed_salary := e_emp.salary * 1.10;
    ELSE
        e_raise_status := 'No raise due';
        e_proposed_salary := e_emp.salary;
    END IF;

    -- STEP 3: Department Summary via FOR Loop
    FOR r IN c_dept_colleagues LOOP
        -- Exclude Tom from colleague count
        IF r.employee_id != e_emp.employee_id THEN
            e_colleagues_count := e_colleagues_count + 1;
            
            IF r.salary > e_emp.salary THEN
                e_earning_more := e_earning_more + 1;
            END IF;
        END IF;

        -- Track highest salary in the entire department
        IF r.salary > e_dept_max_salary THEN
            e_dept_max_salary := r.salary;
        END IF;
    END LOOP;

    -- STEP 4: Print Formatted Profile Report
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || e_emp.first_name || ' ' || e_emp.last_name || ' (ID: ' || e_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || e_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || e_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(e_emp.hire_date, 'DD-MON-YY') || ' Years of Service: ' || TO_CHAR(ROUND(e_years_service, 1), 'FM990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || e_service_status);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(e_emp.salary, 'FM999,999') || ' | Pay Grade: ' || e_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || e_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(e_proposed_salary, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || e_colleagues_count);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(e_dept_max_salary, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || e_earning_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/




--Section G: SQL
-- TASK G1: Plain SQL Department Salary Aggregation
-- Student: Iribagiza Benitha Laura  ID: 29594

SELECT 
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary,
    ROUND(AVG(salary), 2) AS average_salary,
    COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
    COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
    (
        SELECT first_name || ' ' || last_name || ' (RWF ' || TO_CHAR(salary, 'FM999,999,999') || ')'
        FROM EMPLOYEES
        WHERE department = 'Computer Science'
        ORDER BY salary DESC, employee_id ASC
        FETCH FIRST 1 ROW ONLY
    ) AS highest_paid_employee
FROM EMPLOYEES
WHERE department = 'Computer Science'
GROUP BY department;



