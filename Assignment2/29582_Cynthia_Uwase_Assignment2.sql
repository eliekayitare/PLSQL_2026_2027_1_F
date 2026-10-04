-- TASK A1(a): Department Statistics
-- Student: Cynthia Uwase  ID: 29582

SELECT 
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (SELECT COUNT(*) FROM COURSES c WHERE c.department = d.department_name) AS num_courses
FROM 
    DEPARTMENTS d
LEFT JOIN 
    EMPLOYEES e ON e.department = d.department_name
GROUP BY 
    d.department_name, 
    d.location
ORDER BY 
    total_salary_bill DESC;

    -- TASK A1(b): Budget vs Salary Bill Check
-- Student: Cynthia Uwase  ID: 29582

SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS amount_over_budget
FROM 
    DEPARTMENTS d
JOIN 
    EMPLOYEES e ON e.department = d.department_name
GROUP BY 
    d.department_name,
    d.budget
HAVING 
    SUM(e.salary) > d.budget;

    -- TASK B1: Variables and DBMS_OUTPUT
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_course_name COURSES.course_name%TYPE := 'Database Management Systems';
    v_credits     NUMBER(1) := 4;
    v_start_date  DATE := DATE '2024-09-01';
    v_heavy       BOOLEAN := (v_credits >= 3);
    v_heavy_text  VARCHAR2(10);
BEGIN
    IF v_heavy THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- TASK B2: Course Seat Availability Check
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_instructor  COURSES.instructor%TYPE;
    v_credits     COURSES.credits%TYPE;
    v_max_seats   COURSES.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_seats
    FROM COURSES
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_seats);

    IF v_max_seats <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- TASK B3: Employee Service Record
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_emp          EMPLOYEES%ROWTYPE;
    v_hire_year    NUMBER;
    v_years_worked NUMBER;
BEGIN
    SELECT *
    INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 22;

    v_hire_year    := EXTRACT(YEAR FROM v_emp.hire_date);
    v_years_worked := FLOOR(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || v_years_worked || ' complete years');
END;
/

-- TASK C1: Employee Commission Checker
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_emp             EMPLOYEES%ROWTYPE;
    v_total_potential NUMBER;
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

    v_total_potential := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_total_potential, '999,999.00'));
END;
/

-- TASK C2: Course Availability Check
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_course_name  COURSES.course_name%TYPE;
    v_max_students COURSES.max_students%TYPE;
    v_enrolled     NUMBER;
BEGIN
    SELECT course_name, max_students 
    INTO v_course_name, v_max_students 
    FROM COURSES 
    WHERE course_id = 103;

    SELECT COUNT(*) 
    INTO v_enrolled 
    FROM ENROLLMENTS 
    WHERE course_id = 103;

    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);

    IF v_enrolled < v_max_students * 0.5 THEN
        DBMS_OUTPUT.PUT_LINE('Status: Open, plenty of seats available');
    ELSIF v_enrolled >= v_max_students * 0.5 AND v_enrolled <= v_max_students * 0.8 THEN
        DBMS_OUTPUT.PUT_LINE('Status: Filling up, limited seats');
    ELSIF v_enrolled > v_max_students * 0.8 AND v_enrolled < v_max_students THEN
        DBMS_OUTPUT.PUT_LINE('Status: Almost full, enroll soon');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Status: FULL, enrollment closed');
    END IF;
END;
/

-- TASK C3: Student Age and Cohort Check
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_student_name VARCHAR2(100);
    v_dob          DATE;
    v_enroll_date  DATE;
    v_age          NUMBER;
    v_enroll_year  VARCHAR2(4);
BEGIN
    SELECT first_name || ' ' || last_name, date_of_birth, enrollment_date
    INTO v_student_name, v_dob, v_enroll_date
    FROM STUDENTS
    WHERE student_id = 1020;

    v_age         := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
    v_enroll_year := TO_CHAR(v_enroll_date, 'YYYY');

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_student_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    IF v_enroll_year = '2023' THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enroll_year);
    END IF;
END;
/

-- TASK D1: Score to Grade Conversion
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_score          ENROLLMENTS.score%TYPE;
    v_stored_grade   ENROLLMENTS.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    SELECT score, grade 
    INTO v_score, v_stored_grade 
    FROM ENROLLMENTS 
    WHERE enrollment_id = 5;

    v_computed_grade := CASE
        WHEN v_score IS NULL THEN 'Not yet graded'
        WHEN v_score >= 90 THEN 'A'
        WHEN v_score >= 80 THEN 'B'
        WHEN v_score >= 70 THEN 'C'
        WHEN v_score >= 60 THEN 'D'
        ELSE 'F'
    END;

    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || NVL(v_stored_grade, 'N/A'));

    IF NVL(v_stored_grade, 'X') = NVL(v_computed_grade, 'Y') THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'None') || ', computed ' || v_computed_grade || ')');
    END IF;
END;
/

-- TASK D2: Department Building Codes & Budget Status
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_dept_name   DEPARTMENTS.department_name%TYPE;
    v_budget      DEPARTMENTS.budget%TYPE;
    v_building    VARCHAR2(100);
    v_budget_stat VARCHAR2(50);
BEGIN
    SELECT department_name, budget 
    INTO v_dept_name, v_budget 
    FROM DEPARTMENTS 
    WHERE department_name = 'Computer Science';

    v_building := CASE v_dept_name
        WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
        WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
        WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
        WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
        WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
        ELSE 'BLD-GN | General Wing'
    END;

    v_budget_stat := CASE
        WHEN v_budget > 600000 THEN 'Well Funded'
        WHEN v_budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_budget, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_stat);
END;
/

-- TASK D3: Job Title Rank & Promotion Check
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_emp        EMPLOYEES%ROWTYPE;
    v_rank_num   NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 14;

    v_rank_title := CASE
        WHEN v_emp.job_title = 'Full Professor' THEN 'Senior Academic'
        WHEN v_emp.job_title = 'Associate Professor' THEN 'Mid Academic'
        WHEN v_emp.job_title = 'Assistant Professor' THEN 'Junior Academic'
        WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN 'Technical Staff'
        WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN 'Administrative Staff'
        ELSE 'General Staff'
    END;

    v_rank_num := CASE v_rank_title
        WHEN 'Senior Academic' THEN 1
        WHEN 'Mid Academic' THEN 2
        WHEN 'Junior Academic' THEN 3
        WHEN 'Technical Staff' THEN 4
        WHEN 'Administrative Staff' THEN 5
        ELSE 6
    END;

    DBMS_OUTPUT.PUT_LINE('Employee Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));

    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/

-- TASK E1: Tuition Fee Calculator (Basic LOOP)
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_course_id   NUMBER := 101;
    v_name        COURSES.course_name%TYPE;
    v_credits     COURSES.credits%TYPE;
    v_tot_credits NUMBER := 0;
    v_tot_tuition NUMBER := 0;
    CONST_COST    NUMBER := 150000;
BEGIN
    LOOP
        SELECT course_name, credits 
        INTO v_name, v_credits 
        FROM COURSES 
        WHERE course_id = v_course_id;

        v_tot_credits := v_tot_credits + v_credits;
        v_tot_tuition := v_tot_tuition + (v_credits * CONST_COST);

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') Total: ' || v_tot_credits || ' credits | RWF ' || TO_CHAR(v_tot_tuition, '999,999'));

        EXIT WHEN v_tot_credits >= 15;
        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_tot_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_tot_tuition, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(v_tot_tuition / v_tot_credits, '999,999.00'));
END;
/

-- TASK E2: Department Salary Report (WHILE Loop)
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS 
        SELECT first_name, last_name, salary 
        FROM EMPLOYEES 
        WHERE department = 'Computer Science';
    
    v_count        NUMBER := 0;
    v_tot_salary   NUMBER := 0;
    v_high_earn    NUMBER := 0;
    v_low_earn     NUMBER := 0;
    v_max_salary   NUMBER := -1;
    v_max_name     VARCHAR2(100);
    v_emp_rec      c_emp%ROWTYPE;
BEGIN
    OPEN c_emp;
    LOOP
        FETCH c_emp INTO v_emp_rec;
        EXIT WHEN c_emp%NOTFOUND;

        v_count      := v_count + 1;
        v_tot_salary := v_tot_salary + v_emp_rec.salary;

        IF v_emp_rec.salary > 75000 THEN
            v_high_earn := v_high_earn + 1;
        ELSIF v_emp_rec.salary < 65000 THEN
            v_low_earn := v_low_earn + 1;
        END IF;

        IF v_emp_rec.salary > v_max_salary THEN
            v_max_salary := v_emp_rec.salary;
            v_max_name   := v_emp_rec.first_name || ' ' || v_emp_rec.last_name;
        END IF;
    END LOOP;
    CLOSE c_emp;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_tot_salary, '999,999'));
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_tot_salary / v_count, '999,999.00'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF 0');
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earn);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earn);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' RWF ' || TO_CHAR(v_max_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- TASK E3: Academic Performance Table (FOR Loop)
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_name         VARCHAR2(100);
    v_gpa          NUMBER(3,2);
    v_enroll_count NUMBER;
    v_perf_label   VARCHAR2(30);
    v_load_label   VARCHAR2(30);
    v_printed      NUMBER := 0;
    
    v_summa        NUMBER := 0;
    v_magna        NUMBER := 0;
    v_cum          NUMBER := 0;
    v_satisfactory NUMBER := 0;
    v_probation    NUMBER := 0;
BEGIN
    FOR i IN 1001..1010 LOOP
        BEGIN
            SELECT first_name || ' ' || last_name, gpa 
            INTO v_name, v_gpa 
            FROM STUDENTS 
            WHERE student_id = i;

            SELECT COUNT(*) 
            INTO v_enroll_count 
            FROM ENROLLMENTS 
            WHERE student_id = i;

            v_perf_label := CASE
                WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                ELSE 'Probation'
            END;

            IF v_perf_label = 'Summa Cum Laude' THEN v_summa := v_summa + 1;
            ELSIF v_perf_label = 'Magna Cum Laude' THEN v_magna := v_magna + 1;
            ELSIF v_perf_label = 'Cum Laude' THEN v_cum := v_cum + 1;
            ELSIF v_perf_label = 'Satisfactory' THEN v_satisfactory := v_satisfactory + 1;
            ELSE v_probation := v_probation + 1;
            END IF;

            v_load_label := CASE
                WHEN v_enroll_count <= 1 THEN 'Under-enrolled'
                WHEN v_enroll_count <= 3 THEN 'Normal Load'
                ELSE 'Full Load'
            END;

            DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || v_gpa || ' | ' || v_perf_label || ' | ' || v_load_label);
            v_printed := v_printed + 1;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/

-- TASK F1: Combined Challenge Employee Profile Report
-- Student: Cynthia Uwase  ID: 29582

SET SERVEROUTPUT ON;

DECLARE
    v_emp            EMPLOYEES%ROWTYPE;
    v_service_years  NUMBER;
    v_service_status VARCHAR2(30);
    v_pay_grade      NUMBER;
    v_raise_status   VARCHAR2(50);
    v_prop_salary    NUMBER;
    
    v_colleagues     NUMBER := 0;
    v_dept_max_sal   NUMBER := 0;
    v_earn_more      NUMBER := 0;
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 5;
    v_service_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_service_years < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_service_years <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- Pay Grades: Grade 1 (<50k), Grade 2 (50k-69.9k), Grade 3 (70k-89.9k), Grade 4 (90k-109.9k), Grade 5 (>=110k)
    v_pay_grade := CASE
        WHEN v_emp.salary < 50000 THEN 1
        WHEN v_emp.salary BETWEEN 50000 AND 69999 THEN 2
        WHEN v_emp.salary BETWEEN 70000 AND 89999 THEN 3
        WHEN v_emp.salary BETWEEN 90000 AND 109999 THEN 4
        ELSE 5
    END;

    IF v_service_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_prop_salary  := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_prop_salary  := v_emp.salary;
    END IF;

    FOR col_rec IN (SELECT employee_id, salary FROM EMPLOYEES WHERE department = v_emp.department) LOOP
        IF col_rec.salary > v_dept_max_sal THEN
            v_dept_max_sal := col_rec.salary;
        END IF;

        IF col_rec.employee_id <> v_emp.employee_id THEN
            v_colleagues := v_colleagues + 1;
            IF col_rec.salary > v_emp.salary THEN
                v_earn_more := v_earn_more + 1;
            END IF;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' Years of Service: ' || ROUND(v_service_years, 1));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') || ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_prop_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max_sal, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- TASK G1: Plain SQL Summary for Computer Science
-- Student: Cynthia Uwase  ID: 29582

SELECT 
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
    MAX(salary) AS highest_salary
FROM 
    EMPLOYEES
WHERE 
    department = 'Computer Science';