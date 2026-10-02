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

    -- Calculate age in whole years
    s_age := TRUNC(MONTHS_BETWEEN(SYSDATE, s_dob) / 12);
    s_enr_year := EXTRACT(YEAR FROM s_enr_date);

    DBMS_OUTPUT.PUT_LINE('Student: ' || s_first_name || ' ' || s_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || s_age );

    -- Age category classification
    IF s_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Category: Minor student, parental consent required');
    ELSIF s_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Category: Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Category: Mature student, eligible for the evening program');
    END IF;

    -- Secondary cohort check
    IF s_enr_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('Cohort Note: First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cohort Note: Joined in ' || s_enr_year);
    END IF;
END;
/




