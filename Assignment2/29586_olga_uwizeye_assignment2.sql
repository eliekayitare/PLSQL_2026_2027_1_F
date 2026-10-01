SET SERVEROUTPUT ON;
SELECT COUNT (*) FROM students;
SELECT COUNT(*) FROM courses;
SELECT COUNT (*) FROM enrollments;
SELECT COUNT (*) FROM employees;
SELECT COUNT (*) FROM departments
SELECT * FROM courses WHERE course_id IN (101,103,110);
SELECT * FROM employees WHERE employee_id IN (1,5,14,22);
SELECT * FROM students WHERE student_id IN (1001,1020);
SELECT * FROM enrollments WHERE enrollment_id = 5;
-- TASK A1(a): Department Report
-- Student: Olga Uwizeye | ID: 29586
-- Shows each department with employee counts, salary stats, and course counts.
-- Uses LEFT JOIN for employees and a correlated subquery for courses so that
-- departments with no employees or no courses still appear with 0.

SELECT d.department_name, 
       d.location,
       COUNT(e.employee_id) AS num_employees,
       NVL(SUM(e.salary), 0) AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,
       (SELECT COUNT(*) 
        FROM COURSES c 
        WHERE c.department = d.department_name) AS num_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;
-- TASK A1(b): Departments whose salary bill exceeds budget
-- Student: [Uwizeye Olga] | ID: [29586]
-- GROUP BY + HAVING filters on the aggregate.

SELECT d.department_name,
       d.bugdet,
       SUM(e.salary) AS total_salary_bill,
       SUM(e.salary) - d.bugdet AS over_bugdet
FROM departments d
JOIN employees e
  ON e.department = d.department_name
GROUP BY d.department_name, d.bugdet
HAVING SUM(e.salary) > d.bugdet
ORDER BY over_bugdet DESC;
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: [Uwizeye Olga] | ID: [29586]
-- Declares 4 variables with %TYPE / explicit types, converts BOOLEAN to text.

SET SERVEROUTPUT ON;

DECLARE
    v_course_name   courses.course_name%TYPE;   -- from COURSES
    v_credits       NUMBER(1) := 4;             -- 1..5
    v_sem_start     DATE := DATE '2024-09-01';
    v_heavy         BOOLEAN;
    v_heavy_text    VARCHAR2(5);
BEGIN
    -- Pick any course from COURSES
    SELECT course_name
      INTO v_course_name
      FROM courses
     WHERE ROWNUM = 1;

    -- BOOLEAN cannot be printed directly
    IF v_credits >= 3 THEN
        v_heavy := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy := FALSE;
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: '         || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: '        || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_sem_start, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: '   || v_heavy_text);
END;
/

-- TASK B2: SELECT INTO with %TYPE for course_id 110
-- Student: [Uwizeye olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_name      courses.course_name%TYPE;
    v_instr     courses.instructor%TYPE;
    v_credits   courses.credits%TYPE;
    v_max       courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
      INTO v_name, v_instr, v_credits, v_max
      FROM courses
     WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: '     || v_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instr);
    DBMS_OUTPUT.PUT_LINE('Credits: '    || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Seats: '  || v_max);

    IF v_max <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Course 110 not found.');
END;
/
-- TASK B3: %ROWTYPE for employee_id 22 (Amy)
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_emp   employees%ROWTYPE;
    v_years NUMBER;
BEGIN
    SELECT *
      INTO v_emp
      FROM employees
     WHERE employee_id = 22;

    v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    DBMS_OUTPUT.PUT_LINE('Name: '        || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: '  || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: '      || v_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: '   || EXTRACT(YEAR FROM v_emp.hire_date));
    DBMS_OUTPUT.PUT_LINE('Years Worked: '|| v_years);
END;
/
-- TASK C1: IF/ELSIF/ELSE commission checker for employee_id 1
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_emp        employees%ROWTYPE;
    v_earnings   NUMBER;
BEGIN
    SELECT *
      INTO v_emp
      FROM employees
     WHERE employee_id = 1;

    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    v_earnings := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: ' || v_earnings);
END;
/
-- TASK C2: Course availability for course_id 103
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_name      courses.course_name%TYPE;
    v_max       courses.max_students%TYPE;
    v_enrolled  NUMBER;
BEGIN
    SELECT course_name, max_students
      INTO v_name, v_max
      FROM courses
     WHERE course_id = 103;

    SELECT COUNT(*)
      INTO v_enrolled
      FROM enrollments
     WHERE course_id = 103;

    DBMS_OUTPUT.PUT_LINE('Course: '      || v_name);
    DBMS_OUTPUT.PUT_LINE('Capacity: '    || v_max);
    DBMS_OUTPUT.PUT_LINE('Enrolled: '    || v_enrolled);

    IF v_enrolled < v_max * 0.5 THEN
        DBMS_OUTPUT.PUT_LINE('Open, plenty of seats available');
    ELSIF v_enrolled <= v_max * 0.8 THEN
        DBMS_OUTPUT.PUT_LINE('Filling up, limited seats');
    ELSIF v_enrolled < v_max THEN
        DBMS_OUTPUT.PUT_LINE('Almost full, enroll soon');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FULL, enrollment closed');
    END IF;
END;
/
-- TASK C3: Age check for student_id 1020 (Tom Clark)
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_stu    students%ROWTYPE;
    v_age    NUMBER;
BEGIN
    SELECT *
      INTO v_stu
      FROM students
     WHERE student_id = 1020;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stu.date_of_birth) / 12);

    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    -- Separate IF for enrollment year
    IF EXTRACT(YEAR FROM v_stu.enrollement_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollement_date));
    END IF;
END;
/
-- TASK D1: Searched CASE for enrollment_id 5
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_score     enrollments.score%TYPE;
    v_stored    enrollments.grade%TYPE;
    v_computed  VARCHAR2(20);
BEGIN
    SELECT score, grade
      INTO v_score, v_stored
      FROM enrollments
     WHERE enrollment_id = 5;

    -- Searched CASE (handles NULL and ranges)
    v_computed := CASE
        WHEN v_score IS NULL       THEN 'Not yet graded'
        WHEN v_score >= 90         THEN 'A'
        WHEN v_score >= 80         THEN 'B'
        WHEN v_score >= 70         THEN 'C'
        WHEN v_score >= 60         THEN 'D'
        ELSE                            'F'
    END;

    DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);
    DBMS_OUTPUT.PUT_LINE('Stored Grade: '   || v_stored);
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed);

    IF v_stored = v_computed THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored ||
                             ', computed ' || v_computed || ')');
    END IF;
END;
/
-- TASK D2: Simple CASE on department_name for Computer Science
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_dept      departments%ROWTYPE;
    v_building  VARCHAR2(50);
    v_status    VARCHAR2(30);
BEGIN
    SELECT *
      INTO v_dept
      FROM departments
     WHERE department_name = 'Computer Science';

    -- Simple CASE
    v_building := CASE v_dept.department_name
        WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
        WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
        WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
        WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
        WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
        ELSE                         'BLD-GN | General Wing'
    END;

    -- CASE expression for budget status
    v_status := CASE
        WHEN v_dept.bugdet > 600000 THEN 'Well Funded'
        WHEN v_dept.bugdet >= 400000 THEN 'Adequately Funded'
        ELSE                             'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: '   || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building: '     || v_building);
    DBMS_OUTPUT.PUT_LINE('Bugdet: '       || v_dept.bugdet);
    DBMS_OUTPUT.PUT_LINE('Bugdet Status: '|| v_status);
END;
/
-- TASK D3: Searched CASE for employee_id 14 (Nina)
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_emp    employees%ROWTYPE;
    v_rank   NUMBER;
    v_title  VARCHAR2(50);
BEGIN
    SELECT *
      INTO v_emp
      FROM employees
     WHERE employee_id = 14;

    -- Searched CASE — LIKE patterns handled with UPPER/INSTR
    IF v_emp.job_title = 'Full Professor' THEN
        v_rank := 1; v_title := 'Senior Academic';
    ELSIF v_emp.job_title = 'Associate Professor' THEN
        v_rank := 2; v_title := 'Mid Academic';
    ELSIF v_emp.job_title = 'Assistant Professor' THEN
        v_rank := 3; v_title := 'Junior Academic';
    ELSIF INSTR(UPPER(v_emp.job_title), 'DEVELOPER') > 0
       OR INSTR(UPPER(v_emp.job_title), 'ENGINEER')  > 0 THEN
        v_rank := 4; v_title := 'Technical Staff';
    ELSIF INSTR(UPPER(v_emp.job_title), 'ADMIN')      > 0
       OR INSTR(UPPER(v_emp.job_title), 'COORDINATOR')> 0 THEN
        v_rank := 5; v_title := 'Administrative Staff';
    ELSE
        v_rank := 6; v_title := 'General Staff';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: '  || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: '       || v_rank);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_title);
    DBMS_OUTPUT.PUT_LINE('Salary: '     || v_emp.salary);

    IF v_rank <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/
-- TASK E1: Basic LOOP over courses from 101, tuition RWF 150,000/credit
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_course_id   courses.course_id%TYPE := 101;
    v_name        courses.course_name%TYPE;
    v_credits     courses.credits%TYPE;
    v_total_cred  NUMBER := 0;
    v_total_cost  NUMBER := 0;
    v_tuition     CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        BEGIN
            SELECT course_name, credits
              INTO v_name, v_credits
              FROM courses
             WHERE course_id = v_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                EXIT;   -- no more courses
        END;

        v_total_cred := v_total_cred + v_credits;
        v_total_cost := v_total_cost + (v_credits * v_tuition);

        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || RPAD(v_name, 35, ' ') ||
            ' (' || v_credits || ') | Total: ' || v_total_cred ||
            ' credits | RWF ' || TO_CHAR(v_total_cost, '999,999,999'));

        EXIT WHEN v_total_cred >= 15;
        v_course_id := v_course_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_cred);
    DBMS_OUTPUT.PUT_LINE('Total Cost: RWF ' || TO_CHAR(v_total_cost, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' ||
                         TO_CHAR(ROUND(v_total_cost / v_total_cred, 2), '999,999.99'));
END;
/
-- TASK E2: WHILE loop over Computer Science employees
-- Student: [Uwizeye Olga] | ID: [29586]
-- Must match A1(a) totals for CS.

SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS
        SELECT * FROM employees
         WHERE department = 'Computer Science'
         ORDER BY employee_id;

    v_emp              c_emp%ROWTYPE;
    v_open             BOOLEAN;
    v_total_emp        NUMBER := 0;
    v_total_salary     NUMBER := 0;
    v_high             NUMBER := 0;
    v_low              NUMBER := 0;
    v_high_name        VARCHAR2(100);
    v_high_sal         NUMBER := 0;
    v_avg              NUMBER;
BEGIN
    OPEN c_emp;
    LOOP
        FETCH c_emp INTO v_emp;
        EXIT WHEN c_emp%NOTFOUND;

        v_total_emp    := v_total_emp + 1;
        v_total_salary := v_total_salary + v_emp.salary;

        IF v_emp.salary > 75000 THEN
            v_high := v_high + 1;
        ELSIF v_emp.salary < 65000 THEN
            v_low := v_low + 1;
        END IF;

        IF v_emp.salary > v_high_sal THEN
            v_high_sal  := v_emp.salary;
            v_high_name := v_emp.first_name || ' ' || v_emp.last_name;
        END IF;
    END LOOP;
    CLOSE c_emp;

    v_avg := ROUND(v_total_salary / v_total_emp, 2);

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_emp);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '    || TO_CHAR(v_avg, '999,999.99'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): '   || v_high);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '    || v_low);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_high_name || ' - RWF ' ||
                         TO_CHAR(v_high_sal, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/
-- TASK E3: FOR loop over student IDs 1001..1010
-- Student: [Uwizeye Olga] | ID: [29586]

SET SERVEROUTPUT ON;

DECLARE
    v_stu           students%ROWTYPE;
    v_enroll_count  NUMBER;
    v_perf          VARCHAR2(30);
    v_load          VARCHAR2(20);
    v_printed       NUMBER := 0;
    v_cum_laude     NUMBER := 0;
    v_magna         NUMBER := 0;
    v_summa         NUMBER := 0;
    v_satisf        NUMBER := 0;
    v_probation     NUMBER := 0;
BEGIN
    FOR i IN 1001 .. 1010 LOOP
        BEGIN
            SELECT *
              INTO v_stu
              FROM students
             WHERE student_id = i;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                CONTINUE;   -- skip missing IDs
        END;

        SELECT COUNT(*)
          INTO v_enroll_count
          FROM enrollments
         WHERE student_id = i;

        -- Performance label
        v_perf := CASE
            WHEN v_stu.gpa >= 3.9 THEN 'Summa Cum Laude'
            WHEN v_stu.gpa >= 3.7 THEN 'Magna Cum Laude'
            WHEN v_stu.gpa >= 3.5 THEN 'Cum Laude'
            WHEN v_stu.gpa >= 3.0 THEN 'Satisfactory'
            ELSE                       'Probation'
        END;

        -- Course load label
        v_load := CASE
            WHEN v_enroll_count <= 1 THEN 'Under-enrolled'
            WHEN v_enroll_count <= 3 THEN 'Normal Load'
            ELSE                          'Full Load'
        END;

        DBMS_OUTPUT.PUT_LINE(
            'ID:' || v_stu.student_id ||
            ' | ' || RPAD(v_stu.first_name || ' ' || v_stu.last_name, 20, ' ') ||
            ' | GPA:' || v_stu.gpa ||
            ' | ' || v_perf ||
            ' | ' || v_load);

        v_printed := v_printed + 1;

        -- Count per label
        IF    v_perf = 'Summa Cum Laude' THEN v_summa    := v_summa    + 1;
        ELSIF v_perf = 'Magna Cum Laude' THEN v_magna    := v_magna    + 1;
        ELSIF v_perf = 'Cum Laude'       THEN v_cum_laude:= v_cum_laude+ 1;
        ELSIF v_perf = 'Satisfactory'    THEN v_satisf   := v_satisf   + 1;
        ELSE                                  v_probation:= v_probation+ 1;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Students Printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: '  || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: '  || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: '        || v_cum_laude);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: '     || v_satisf);
    DBMS_OUTPUT.PUT_LINE('Probation: '        || v_probation);
END;
/
-- TASK F1: Employee profile report for employee_id 5 (Tom Engineer)
-- Student: [Uwizeye Olga] | ID: [29586]
-- Steps: %ROWTYPE profile, service classification, salary analysis (CASE),
--        FOR loop over department colleagues, formatted report.

SET SERVEROUTPUT ON;

DECLARE
    v_emp            employees%ROWTYPE;
    v_years          NUMBER;
    v_service        VARCHAR2(20);
    v_pay_grade      NUMBER;
    v_raise_status   VARCHAR2(30);
    v_proposed       NUMBER := 0;
    v_colleagues     NUMBER := 0;
    v_dept_high      NUMBER := 0;
    v_earn_more      NUMBER := 0;
    v_col            employees%ROWTYPE;
BEGIN
    ------------------------------------------------------------
    -- STEP 1: Profile
    ------------------------------------------------------------
    SELECT *
      INTO v_emp
      FROM employees
     WHERE employee_id = 5;

    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years < 2 THEN
        v_service := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_service := 'Confirmed';
    ELSE
        v_service := 'Senior Staff';
    END IF;

    ------------------------------------------------------------
    -- STEP 2: Salary analysis
    -- Pay grade ranges (stated per task requirement):
    --   1: salary < 40,000
    --   2: 40,000 - 59,999
    --   3: 60,000 - 79,999
    --   4: 80,000 - 99,999
    --   5: >= 100,000
    ------------------------------------------------------------
    v_pay_grade := CASE
        WHEN v_emp.salary < 40000  THEN 1
        WHEN v_emp.salary < 60000  THEN 2
        WHEN v_emp.salary < 80000  THEN 3
        WHEN v_emp.salary < 100000 THEN 4
        ELSE                            5
    END;

    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed     := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed     := v_emp.salary;
    END IF;

    ------------------------------------------------------------
    -- STEP 3: Department summary (FOR loop over Tom's dept, excluding Tom)
    ------------------------------------------------------------
    FOR v_col IN (SELECT * FROM employees
                   WHERE department = v_emp.department
                     AND employee_id <> v_emp.employee_id) LOOP
        v_colleagues := v_colleagues + 1;
        IF v_col.salary > v_dept_high THEN
            v_dept_high := v_col.salary;
        END IF;
        IF v_col.salary > v_emp.salary THEN
            v_earn_more := v_earn_more + 1;
        END IF;
    END LOOP;

    ------------------------------------------------------------
    -- STEP 4: Report
    ------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA STAFF Records System');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                         ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: '  || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: '   || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: '   || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                         ' | Years of Service: ' || ROUND(v_years, 1));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF '  || TO_CHAR(v_emp.salary, '999,999') ||
                         ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: '|| v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: '    || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_high, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
END;
/
-- TASK G1: Plain SQL equivalent of E2's report for Computer Science
-- Student: [Uwizeye Olga] | ID: [29586]

SELECT
    COUNT(*)                                                   AS total_employees,
    SUM(salary)                                                AS total_salary_bill,
    ROUND(AVG(salary), 2)                                      AS average_salary,
    SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END)            AS high_earners,
    SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END)            AS low_earners,
    MAX(CASE WHEN salary = (SELECT MAX(salary) FROM employees
                             WHERE department = 'Computer Science')
             THEN first_name || ' ' || last_name END)          AS highest_paid_name,
    MAX(salary)                                                AS highest_paid_salary
FROM employees
WHERE department = 'Computer Science';


