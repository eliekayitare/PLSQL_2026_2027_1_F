-- TASK A1(a): Department summary with employees and course counts
-- Student: Musabwa Kagisha Jemuel | ID: 20251SEN172

SELECT 
    d.department_name,
    d.location,
    COUNT(DISTINCT e.employee_id) AS num_employees,
    NVL(SUM(DISTINCT e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(DISTINCT e.salary), 0), 2) AS avg_salary,
    (SELECT COUNT(*) 
     FROM courses c 
     WHERE c.department = d.department_name) AS num_courses
FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

--TASK A1(b): Over budget Departments
-- Student: Musabwa Kagisha Jemuel | ID: 20251SEN172

SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

--TASK B1: Variables and DBMS_OUTPUT
--Student:Musabwa Kagisha Jemuel | ID:20251SEN172


SET SERVEROUTPUT ON;

DECLARE
    v_course_name   VARCHAR2(100) := 'Database Management Systems';
    v_credits       NUMBER(1)     := 4;
    v_semester_start DATE         := DATE '2024-09-01';
    v_heavy_course  BOOLEAN;
    v_heavy_text    VARCHAR2(5);
BEGIN
    
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_course := FALSE;
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

--Task B2: SELECT INTO with %TYPE
--Student:Musabwa Kagisha Jemuel | ID:20251SEN172


SET SERVEROUTPUT ON;

DECLARE
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO   v_course_name, v_instructor, v_credits, v_max_students
    FROM   courses
    WHERE  course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- TASK B3: %ROWTYPE and Employee Details
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_emp       employees%ROWTYPE;
    v_full_name VARCHAR2(100);
    v_years     NUMBER;
BEGIN
    SELECT *
    INTO   v_emp
    FROM   employees
    WHERE  employee_id = 22;

    v_full_name := v_emp.first_name || ' ' || v_emp.last_name;

    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_full_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));

    v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Complete Years of Service: ' || v_years);
END;
/

-- TASK C1: Employee Commission Checker
-- Student: [Your Name] | ID: [Your ID]

SET SERVEROUTPUT ON;

DECLARE
    v_emp           employees%ROWTYPE;
    v_total_earn    NUMBER;
BEGIN
    SELECT *
    INTO   v_emp
    FROM   employees
    WHERE  employee_id = 1;

    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_total_earn := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_total_earn, '999,999.99'));
END;
/

-- TASK C2: Course Availability Check
-- Student: Musabwa Kagisha Jemuel | ID: 20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_course_name   courses.course_name%TYPE;
    v_max_students  courses.max_students%TYPE;
    v_enrolled      NUMBER;
BEGIN
    SELECT course_name, max_students
    INTO   v_course_name, v_max_students
    FROM   courses
    WHERE  course_id = 103;

    SELECT COUNT(*)
    INTO   v_enrolled
    FROM   enrollments
    WHERE  course_id = 103;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);

    IF v_enrolled < v_max_students * 0.5 THEN
        DBMS_OUTPUT.PUT_LINE('Status: Open, plenty of seats available');
    ELSIF v_enrolled BETWEEN v_max_students * 0.5 AND v_max_students * 0.8 THEN
        DBMS_OUTPUT.PUT_LINE('Status: Filling up, limited seats');
    ELSIF v_enrolled > v_max_students * 0.8 AND v_enrolled < v_max_students THEN
        DBMS_OUTPUT.PUT_LINE('Status: Almost full, enroll soon');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Status: FULL, enrollment closed');
    END IF;
END;
/

-- TASK C3: Student Age Check
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_student       students%ROWTYPE;
    v_age           NUMBER;
BEGIN
    SELECT *
    INTO   v_student
    FROM   students
    WHERE  student_id = 1020;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    IF EXTRACT(YEAR FROM v_student.enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_student.enrollment_date));
    END IF;
END;
/

-- TASK D1: Score to Grade Conversion
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_score         enrollments.score%TYPE;
    v_stored_grade  enrollments.grade%TYPE;
    v_computed      VARCHAR2(20);
BEGIN
    SELECT score, grade
    INTO   v_score, v_stored_grade
    FROM   enrollments
    WHERE  enrollment_id = 5;

    CASE
        WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
        WHEN v_score >= 90 THEN v_computed := 'A';
        WHEN v_score >= 80 THEN v_computed := 'B';
        WHEN v_score >= 70 THEN v_computed := 'C';
        WHEN v_score >= 60 THEN v_computed := 'D';
        ELSE v_computed := 'F';
    END CASE;

    IF v_computed = v_stored_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored_grade || 
                             ', computed ' || v_computed || ')');
    END IF;
END;
/

-- TASK D2: Department Building Codes
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_dept      departments%ROWTYPE;
    v_building  VARCHAR2(50);
    v_status    VARCHAR2(30);
BEGIN
    SELECT *
    INTO   v_dept
    FROM   departments
    WHERE  department_name = 'Computer Science';

    
    v_building := CASE v_dept.department_name
        WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
        WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
        WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
        WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
        WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
        ELSE 'BLD-GN | General Wing'
    END;

    
    v_status := CASE
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building: ' || v_building);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_status);
END;
/

-- TASK D3: Job Title Rank
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_emp       employees%ROWTYPE;
    v_rank      NUMBER;
    v_rank_title VARCHAR2(30);
BEGIN
    SELECT *
    INTO   v_emp
    FROM   employees
    WHERE  employee_id = 14;

    CASE
        WHEN v_emp.job_title = 'Full Professor' THEN
            v_rank := 1; v_rank_title := 'Senior Academic';
        WHEN v_emp.job_title = 'Associate Professor' THEN
            v_rank := 2; v_rank_title := 'Mid Academic';
        WHEN v_emp.job_title = 'Assistant Professor' THEN
            v_rank := 3; v_rank_title := 'Junior Academic';
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN
            v_rank := 4; v_rank_title := 'Technical Staff';
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
            v_rank := 5; v_rank_title := 'Administrative Staff';
        ELSE
            v_rank := 6; v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' - ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));

    IF v_rank <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/

-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_course_id     courses.course_id%TYPE := 101;
    v_course_name   courses.course_name%TYPE;
    v_credits       courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_cost    NUMBER := 0;
    v_cost_per_cred NUMBER := 150000;
    v_done          BOOLEAN := FALSE;
BEGIN
    LOOP
        BEGIN
            SELECT course_name, credits
            INTO   v_course_name, v_credits
            FROM   courses
            WHERE  course_id = v_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_done := TRUE;
        END;

        EXIT WHEN v_done OR v_total_credits >= 15;

        v_total_credits := v_total_credits + v_credits;
        v_total_cost := v_total_cost + (v_credits * v_cost_per_cred);

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || 
                             ') | Total: ' || v_total_credits || ' credits | RWF ' || 
                             TO_CHAR(v_credits * v_cost_per_cred, '999,999'));

        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('-----------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Total Cost: RWF ' || TO_CHAR(v_total_cost, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || 
                         TO_CHAR(v_total_cost / v_total_credits, '999,999.99'));
END;
/

-- TASK E2: WHILE Loop - Department Salary Report
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS
        SELECT * FROM employees
        WHERE department = 'Computer Science';

    v_emp           c_emp%ROWTYPE;
    v_total         NUMBER := 0;
    v_count         NUMBER := 0;
    v_high          NUMBER := 0;
    v_low           NUMBER := 0;
    v_max_salary    NUMBER := 0;
    v_max_name      VARCHAR2(100);
    v_avg           NUMBER;
BEGIN
    OPEN c_emp;
    FETCH c_emp INTO v_emp;

    WHILE c_emp%FOUND LOOP
        v_count := v_count + 1;
        v_total := v_total + v_emp.salary;

        IF v_emp.salary > 75000 THEN
            v_high := v_high + 1;
        ELSIF v_emp.salary < 65000 THEN
            v_low := v_low + 1;
        END IF;

        IF v_emp.salary > v_max_salary THEN
            v_max_salary := v_emp.salary;
            v_max_name := v_emp.first_name || ' ' || v_emp.last_name;
        END IF;

        FETCH c_emp INTO v_emp;
    END LOOP;
    CLOSE c_emp;

    v_avg := v_total / v_count;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_avg, '999,999.99'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || 
                         TO_CHAR(v_max_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- TASK E3: FOR Loop - Academic Performance Table
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_student_id    students.student_id%TYPE;
    v_name          VARCHAR2(100);
    v_gpa           students.gpa%TYPE;
    v_enroll_count  NUMBER;
    v_perf_label    VARCHAR2(30);
    v_load_label    VARCHAR2(20);
    v_total_printed NUMBER := 0;
    v_summa         NUMBER := 0;
    v_magna         NUMBER := 0;
    v_cum           NUMBER := 0;
    v_sat           NUMBER := 0;
    v_prob          NUMBER := 0;
BEGIN
    FOR i IN 1001..1010 LOOP
        BEGIN
            SELECT first_name || ' ' || last_name, gpa
            INTO   v_name, v_gpa
            FROM   students
            WHERE  student_id = i;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                CONTINUE;
        END;

        SELECT COUNT(*)
        INTO   v_enroll_count
        FROM   enrollments
        WHERE  student_id = i;

        
        v_perf_label := CASE
            WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
            WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
            WHEN v_gpa >= 3.5 THEN 'Cum Laude'
            WHEN v_gpa >= 3.0 THEN 'Satisfactory'
            ELSE 'Probation'
        END;

        
        v_load_label := CASE
            WHEN v_enroll_count <= 1 THEN 'Under-enrolled'
            WHEN v_enroll_count <= 3 THEN 'Normal Load'
            ELSE 'Full Load'
        END;

        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || 
                             v_gpa || ' | ' || v_perf_label || ' | ' || v_load_label);

        v_total_printed := v_total_printed + 1;
        CASE v_perf_label
            WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
            WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
            WHEN 'Cum Laude' THEN v_cum := v_cum + 1;
            WHEN 'Satisfactory' THEN v_sat := v_sat + 1;
            WHEN 'Probation' THEN v_prob := v_prob + 1;
        END CASE;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('-----------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students: ' || v_total_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_sat);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_prob);
END;
/

-- TASK F1: Employee Profile Report (Combined Challenge)
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SET SERVEROUTPUT ON;

DECLARE
    v_emp           employees%ROWTYPE;
    v_years         NUMBER;
    v_service_status VARCHAR2(20);
    v_pay_grade     NUMBER;
    v_raise_status  VARCHAR2(30);
    v_proposed      NUMBER;
    v_colleagues    NUMBER := 0;
    v_dept_max      NUMBER := 0;
    v_earning_more  NUMBER := 0;
    v_colleague     employees%ROWTYPE;
BEGIN
    -- Step 1: Profile
    SELECT *
    INTO   v_emp
    FROM   employees
    WHERE  employee_id = 5;

    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- Step 2: Salary Analysis
    -- Pay grades: 1: <40k, 2: 40k-60k, 3: 60k-80k, 4: 80k-100k, 5: >100k
    v_pay_grade := CASE
        WHEN v_emp.salary < 40000 THEN 1
        WHEN v_emp.salary < 60000 THEN 2
        WHEN v_emp.salary < 80000 THEN 3
        WHEN v_emp.salary < 100000 THEN 4
        ELSE 5
    END;

    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed := v_emp.salary;
    END IF;

    -- Step 3: Department Summary
    FOR c IN (SELECT * FROM employees 
              WHERE department = v_emp.department 
              AND employee_id != v_emp.employee_id) LOOP
        v_colleagues := v_colleagues + 1;
        IF c.salary > v_dept_max THEN
            v_dept_max := c.salary;
        END IF;
        IF c.salary > v_emp.salary THEN
            v_earning_more := v_earning_more + 1;
        END IF;
    END LOOP;

    -- Step 4: Report
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA STAFF Records System');
    DBMS_OUTPUT.PUT_LINE('--------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || 
                         ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || 
                         ' | Years of Service: ' || ROUND(v_years, 1));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') || 
                         ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more);
END;
/



-- TASK G1: Plain SQL equivalent of E2 report
-- Student:Musabwa Kagisha Jemuel | ID:20251SEN172

SELECT
    COUNT(*)                                        AS total_employees,
    SUM(salary)                                     AS total_salary_bill,
    ROUND(AVG(salary), 2)                           AS avg_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
    MAX(salary)                                     AS highest_paid_salary,
    MAX(first_name || ' ' || last_name)
        KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name
FROM employees
WHERE department = 'Computer Science';





