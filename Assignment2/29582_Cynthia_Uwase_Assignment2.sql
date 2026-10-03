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