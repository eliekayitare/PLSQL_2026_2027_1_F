-- SECTION A : SQL Recap.

--------------------------------------------------------------------------------
-- TASK A1: SQL Recap
-- Student: Marvin Sharangabo   ID: 29729
--------------------------------------------------------------------------------

-- (a) Department summary showing employees count, salary bill, avg salary, and courses
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS Number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS Average_salary,
    (
        SELECT COUNT(*) 
        FROM courses c 
        WHERE c.department = d.department_name
    ) AS num_courses
FROM departments d
LEFT JOIN employees e 
       ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- (b) Departments whose total salary bill exceeds their budget
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM departments d
JOIN employees e 
  ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;




-- Section B

--------------------------------------------------------------------------------
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Marvin Sharangabo   ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_course_name  VARCHAR2(100) := 'Database Management Systems';
    v_credits      NUMBER(1)     := 4;
    v_start_date   DATE          := DATE '2024-09-01';
    v_heavy     BOOLEAN;
    v_heavy_text    VARCHAR2(20);
BEGIN
    -- Determine what makes the boolean true.
    v_heavy := (v_credits >= 3);
    
    -- Convert BOOLEAN to text
    IF v_heavy THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;

    -- Print the output
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/


--------------------------------------------------------------------------------
-- TASK B2: Fetch Course Details with %TYPE
-- Student: Marvin Sharangabo    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


--------------------------------------------------------------------------------
-- TASK B3: Employee Record with %ROWTYPE
-- Student: Marvin Sharangabo   ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_emp employees%ROWTYPE;
    v_hire_year NUMBER;
    v_years_worked NUMBER;
BEGIN
    SELECT * INTO v_emp
    FROM employees
    WHERE employee_id = 22;

    v_hire_year := EXTRACT(YEAR FROM v_emp.hire_date);
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/



-- Section C IF/ELSIF/ELSE Conditions


--------------------------------------------------------------------------------
-- TASK C1: Employee Commission Checker
-- Student: Marvin SHarangabo  ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_salary          employees.salary%TYPE;
    v_commission_pct  employees.commission_pct%TYPE;
    v_total_earnings  NUMBER;
BEGIN
    SELECT salary, commission_pct
    INTO v_salary, v_commission_pct
    FROM employees
    WHERE employee_id = 1;

    IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_total_earnings, '999,999.00'));
END;
/


--------------------------------------------------------------------------------
-- TASK C2: Course Availability Check
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_course_name  courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled     NUMBER;
    v_status       VARCHAR2(50);
BEGIN
    SELECT c.course_name, c.max_students, COUNT(e.enrollment_id)
    INTO v_course_name, v_max_students, v_enrolled
    FROM courses c
    LEFT JOIN enrollments e ON c.course_id = e.course_id
    WHERE c.course_id = 103
    GROUP BY c.course_name, c.max_students;

    IF v_enrolled <= (v_max_students * 0.5) THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled > (v_max_students * 0.5) AND v_enrolled <= (v_max_students * 0.8) THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > (v_max_students * 0.8) AND v_enrolled <= v_max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status);
END;
/


--------------------------------------------------------------------------------
-- TASK C3: Student Age Check
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_dob             students.date_of_birth%TYPE;
    v_enroll_date     students.enrollment_date%TYPE;
    v_age             NUMBER;
    v_enroll_year     VARCHAR2(4);
BEGIN
    SELECT date_of_birth, enrollment_date
    INTO v_dob, v_enroll_date
    FROM students
    WHERE student_id = 1020;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
    v_enroll_year := TO_CHAR(v_enroll_date, 'YYYY');

    -- Age Calculation
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    -- Checking of Enrollment year
    IF v_enroll_year = '2023' THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enroll_year);
    END IF;
END;
/


-- Section D, CASE Statements and Expressions.

--------------------------------------------------------------------------------
-- TASK D1: Score to Grade Conversion
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_score          enrollments.score%TYPE;
    v_stored_grade   enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(10);
BEGIN
    -- Fetch the score and grade for enrollment_id 5
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;

    -- Searched CASE to map score to letter grade
    CASE
        WHEN v_score >= 90 THEN v_computed_grade := 'A';
        WHEN v_score >= 80 THEN v_computed_grade := 'B';
        WHEN v_score >= 70 THEN v_computed_grade := 'C';
        WHEN v_score >= 60 THEN v_computed_grade := 'D';
        WHEN v_score <  60 THEN v_computed_grade := 'F';
        ELSE v_computed_grade := 'Not yet graded';
    END CASE;

    -- Compare computed grade with stored grade
    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') || 
                             ', computed ' || v_computed_grade || ')');
    END IF;
END;
/

--------------------------------------------------------------------------------
-- TASK D2: Department Building Codes
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_dept           departments%ROWTYPE;
    v_building_code  VARCHAR2(50);
    v_budget_status  VARCHAR2(30);
BEGIN
    SELECT *
    INTO v_dept
    FROM departments
    WHERE department_name = 'Computer Science';

    -- Simple CASE statement
    CASE v_dept.department_name
        WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN v_building_code := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN v_building_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN v_building_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN v_building_code := 'BLD-PS | Humanities Wing';
        ELSE v_building_code := 'BLD-GN | General Wing';
    END CASE;

    -- Inline CASE expression for budget status
    v_budget_status := CASE
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

--------------------------------------------------------------------------------
-- TASK D3: Job Title Rank
-- Student: Marvin    ID: 29729
--------------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_emp         employees%ROWTYPE;
    v_rank_num    NUMBER;
    v_rank_title  VARCHAR2(30);
BEGIN
    SELECT *
    INTO v_emp
    FROM employees
    WHERE employee_id = 14;

    -- Searched CASE 
    CASE
        WHEN v_emp.job_title = 'Full Professor' THEN
            v_rank_num := 1;
            v_rank_title := 'Senior Academic';
        WHEN v_emp.job_title = 'Associate Professor' THEN
            v_rank_num := 2;
            v_rank_title := 'Mid Academic';
        WHEN v_emp.job_title = 'Assistant Professor' THEN
            v_rank_num := 3; 
            v_rank_title := 'Junior Academic';
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN
            v_rank_num := 4; 
            v_rank_title := 'Technical Staff';
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
            v_rank_num := 5; 
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank_num := 6; 
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_emp.salary, '999,999'));

    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Promotion Status: Not eligible for promotion yet');
    END IF;
END;
/