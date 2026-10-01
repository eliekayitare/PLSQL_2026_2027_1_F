--Section A:SQL RECAP--

-- Task A1(a): List some details and use left join and some subqueries
-- Student:Ineza Ange Promise ID:29803
SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS total_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,
    (
        SELECT COUNT(*)
        FROM COURSES c
        WHERE c.department = d.department_name
    ) AS total_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- Task A1(b):List details using group by and having
-- Student: Ineza Ange Promise ID:29803
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM DEPARTMENTS d
JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


--Section B:Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT --

--Task B1:Declare and initialize variables 
-- Student:Ineza Ange Promise ID:29803
SET SERVEROUTPUT ON;
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_is_heavy BOOLEAN;
    v_heavy_str VARCHAR2(10);
BEGIN
    v_is_heavy := (v_credits >= 3);
    IF v_is_heavy THEN
    v_heavy_str := 'TRUE';
    ELSE
    v_heavy_str := 'FALSE';
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_str);
END;
/

--Task B2:Fetch details using %TYPE
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_instructor  COURSES.instructor%TYPE;
    v_credits     COURSES.credits%TYPE;
    v_max_stud    COURSES.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_stud
    FROM COURSES
    WHERE course_id = 110;
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_stud);
    IF v_max_stud <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/
--Task B3; List details using %ROWTYPE
--Student;Ineza Ange Promise ID:29803
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_hire_year NUMBER;
    v_years_worked NUMBER;
BEGIN
    SELECT * INTO v_emp
    FROM EMPLOYEES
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


--Section C: Conditional Statements --
-- TASK C1: Employee Commission Checker
-- Student: Ineza ange Promise ID:29803
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_potential_earnings NUMBER;
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 1;
    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;
    v_potential_earnings := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_potential_earnings, '999,999.00'));
END;
/

-- TASK C2: Course Availability Check
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_course COURSES%ROWTYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(100);
BEGIN
    SELECT * INTO v_course FROM COURSES WHERE course_id = 103;
    SELECT COUNT(*) INTO v_enrolled 
    FROM ENROLLMENTS 
    WHERE course_id = v_course.course_id;
    IF v_enrolled < (v_course.max_students * 0.5) THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled BETWEEN (v_course.max_students * 0.5) AND (v_course.max_students * 0.8) THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > (v_course.max_students * 0.8) AND v_enrolled < v_course.max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_course.max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/

-- TASK C3: Student Age Check
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_student STUDENTS%ROWTYPE;
    v_age NUMBER;
    v_enroll_year NUMBER;
BEGIN
    SELECT * INTO v_student FROM STUDENTS WHERE student_id = 1020;
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);
    v_enroll_year := EXTRACT(YEAR FROM v_student.enrollment_date);
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;
    IF v_enroll_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enroll_year);
    END IF;
END;
/


--Section D: Case statements and Expressions

-- TASK D1: Score to Grade Conversion
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_score ENROLLMENTS.score%TYPE;
    v_stored_grade ENROLLMENTS.grade%TYPE;
    v_computed_grade VARCHAR2(2);
BEGIN
    SELECT score, grade INTO v_score, v_stored_grade
    FROM ENROLLMENTS
    WHERE enrollment_id = 5;
    v_computed_grade := CASE 
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        WHEN v_score < 60  THEN 'F'
        ELSE 'Not yet graded'
    END;
    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'N/A') || ', computed ' || v_computed_grade || ')');
    END IF;
END;
/

-- TASK D2: Department Building Codes
-- Student:Ineza Ange Promise ID:29803
DECLARE
    v_dept DEPARTMENTS%ROWTYPE;
    v_bld_code VARCHAR2(50);
    v_budget_status VARCHAR2(50);
BEGIN
    SELECT * INTO v_dept FROM DEPARTMENTS WHERE department_name = 'Computer Science';
    CASE v_dept.department_name
        WHEN 'Computer Science' THEN v_bld_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics'      THEN v_bld_code := 'BLD-MT | Science Wing';
        WHEN 'Business'         THEN v_bld_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering'      THEN v_bld_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology'       THEN v_bld_code := 'BLD-PS | Humanities Wing';
        ELSE v_bld_code := 'BLD-GN | General Wing';
    END CASE;
    v_budget_status := CASE 
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_bld_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, '999,999') || ' (' || v_budget_status || ')');
END;
/

-- TASK D3: Job Title Rank
-- Student:Ineza Ange Promise ID: 29803
DECLARE
    v_emp EMPLOYEES%ROWTYPE;
    v_rank_num NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 14;
    CASE 
        WHEN v_emp.job_title = 'Full Professor' THEN 
            v_rank_num := 1; v_rank_title := 'Senior Academic';
        WHEN v_emp.job_title = 'Associate Professor' THEN 
            v_rank_num := 2; v_rank_title := 'Mid Academic';
        WHEN v_emp.job_title = 'Assistant Professor' THEN 
            v_rank_num := 3; v_rank_title := 'Junior Academic';
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 
            v_rank_num := 4; v_rank_title := 'Technical Staff';
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 
            v_rank_num := 5; v_rank_title := 'Administrative Staff';
        ELSE 
            v_rank_num := 6; v_rank_title := 'General Staff';
    END CASE;
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank_num || ' (' || v_rank_title || ')');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/




