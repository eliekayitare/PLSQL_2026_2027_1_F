
--SECTION A.
-- ===========================================
-- TASK A1(a): Department Summary
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================


-- Show all departments with employee and course information.
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,

    -- Count courses for each department.
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS number_of_courses

FROM departments d

-- Keep departments with no employees.
LEFT JOIN employees e
    ON e.department = d.department_name

GROUP BY
    d.department_name,
    d.location

-- Highest salary bill first.
ORDER BY total_salary_bill DESC;


-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================

-- Show departments whose salary bill exceeds the budget.
SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,

    -- Calculate the amount over budget.
    SUM(e.salary) - d.budget AS amount_over_budget

FROM departments d

JOIN employees e
    ON e.department = d.department_name

GROUP BY
    d.department_name,
    d.budget

-- Keep only departments over budget.
HAVING SUM(e.salary) > d.budget

ORDER BY amount_over_budget DESC;

--SECTION B
-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================

SET SERVEROUTPUT ON;

-- B1: Variables and DBMS_OUTPUT

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_start_date DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
BEGIN
    -- Check if credits are 3 or more.
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
    ELSE
        v_heavy_course := FALSE;
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' ||
                         TO_CHAR(v_start_date, 'DD-MON-YY'));

    -- Convert BOOLEAN to text for output.
    IF v_heavy_course THEN
        DBMS_OUTPUT.PUT_LINE('Heavy Course: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Heavy Course: FALSE');
    END IF;
END;
/


-- ===========================================
-- TASK B2: SELECT INTO and %TYPE
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================

DECLARE
    v_course_name COURSES.course_name%TYPE;
    v_instructor COURSES.instructor%TYPE;
    v_credits COURSES.credits%TYPE;
    v_max_students COURSES.max_students%TYPE;
BEGIN
    -- Get course 110 details.
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

    -- Check if seats are limited.
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================

DECLARE
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
    -- Get the complete employee record.
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;

    -- Calculate complete years worked.
    v_years_worked := TRUNC(
        MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12
    );

    DBMS_OUTPUT.PUT_LINE('Full Name: ' ||
        v_employee.first_name || ' ' || v_employee.last_name);

    DBMS_OUTPUT.PUT_LINE('Department: ' ||
        v_employee.department);

    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' ||
        TO_CHAR(v_employee.salary, '999,999'));

    DBMS_OUTPUT.PUT_LINE('Hire Year: ' ||
        EXTRACT(YEAR FROM v_employee.hire_date));

    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' ||
        v_years_worked);
END;
/

--SECTION C:

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Henriette Uwamariya| ID: 29585
-- ===========================================


SET SERVEROUTPUT ON;
DECLARE
    -- %ROWTYPE holds the whole employee row, so no data types are guessed
    v_emp       employees%ROWTYPE;
    v_message   VARCHAR2(100);
    v_potential NUMBER;
BEGIN
    -- Fetch the full row for employee 1
    SELECT *
    INTO   v_emp
    FROM   employees
    WHERE  employee_id = 1;

    -- Exactly one branch runs, based on commission and salary
    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        v_message := 'High-value manager with commission';
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        v_message := 'Manager with commission, standard tier';
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        v_message := 'Senior employee, consider adding a commission incentive';
    ELSE
        v_message := 'Standard employee profile';
    END IF;

    -- NVL treats a missing commission as 0
    v_potential := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_potential, '999,999,999'));
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================

DECLARE
    v_course_name  courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled     NUMBER;
    v_status       VARCHAR2(50);
BEGIN
    -- Course details for course 103
    SELECT course_name, max_students
    INTO   v_course_name, v_max_students
    FROM   courses
    WHERE  course_id = 103;

    -- Count current enrollments for this course
    SELECT COUNT(*)
    INTO   v_enrolled
    FROM   enrollments
    WHERE  course_id = 103;

    -- Checked from the highest threshold down so the ranges never overlap
    IF v_enrolled >= v_max_students THEN
        v_status := 'FULL, enrollment closed';
    ELSIF v_enrolled > v_max_students * 0.8 THEN
        v_status := 'Almost full, enroll soon';
    ELSIF v_enrolled >= v_max_students * 0.5 THEN
        v_status := 'Filling up, limited seats';
    ELSE
        v_status := 'Open, plenty of seats available';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/



-- ===========================================
-- TASK C3: Student Age Check
-- Student: Henriette Uwamariya| ID: 29585
-- ===========================================

DECLARE
    v_first_name  students.first_name%TYPE;
    v_last_name   students.last_name%TYPE;
    v_dob         students.date_of_birth%TYPE;
    v_enroll_date students.enrollment_date%TYPE;
    v_age         NUMBER;
    v_age_msg     VARCHAR2(100);
    v_cohort_msg  VARCHAR2(50);
BEGIN
    SELECT first_name, last_name, date_of_birth, enrollment_date
    INTO   v_first_name, v_last_name, v_dob, v_enroll_date
    FROM   students
    WHERE  student_id = 1020;

    -- Age in whole years
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

    -- First IF: age category
    IF v_age < 18 THEN
        v_age_msg := 'Minor student, parental consent required';
    ELSIF v_age <= 25 THEN
        v_age_msg := 'Traditional student age';
    ELSE
        v_age_msg := 'Mature student, eligible for the evening program';
    END IF;

    -- Separate IF: enrollment cohort
    IF EXTRACT(YEAR FROM v_enroll_date) = 2023 THEN
        v_cohort_msg := 'First-year cohort (2023)';
    ELSE
        v_cohort_msg := 'Joined in ' || EXTRACT(YEAR FROM v_enroll_date);
    END IF;

    DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
    DBMS_OUTPUT.PUT_LINE('Category: ' || v_age_msg);
    DBMS_OUTPUT.PUT_LINE('Cohort: ' || v_cohort_msg);
END;
/


--SECTION D
-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================

DECLARE
    v_score    enrollments.score%TYPE;
    v_stored   enrollments.grade%TYPE;
    v_computed VARCHAR2(20);
BEGIN
    -- Fetch score and stored grade for enrollment 5
    SELECT score, grade
    INTO   v_score, v_stored
    FROM   enrollments
    WHERE  enrollment_id = 5;

    -- Searched CASE: the NULL check comes first, because a NULL score
    -- would otherwise fall through every comparison into the ELSE branch
    v_computed := CASE
                      WHEN v_score IS NULL THEN 'Not yet graded'
                      WHEN v_score >= 90   THEN 'A'
                      WHEN v_score >= 80   THEN 'B'
                      WHEN v_score >= 70   THEN 'C'
                      WHEN v_score >= 60   THEN 'D'
                      ELSE 'F'
                  END;

    DBMS_OUTPUT.PUT_LINE('Enrollment ID: 5');
    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed);

    -- Compare computed grade with the stored one
    IF v_computed = v_stored THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL')
                             || ', computed ' || v_computed || ')');
    END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================
DECLARE
    v_dept      departments%ROWTYPE;
    v_building  VARCHAR2(50);
    v_funding   VARCHAR2(30);
BEGIN
    -- Fetch the Computer Science row
    SELECT *
    INTO   v_dept
    FROM   departments
    WHERE  department_name = 'Computer Science';

    -- Simple CASE: compares department_name against each exact value
    v_building := CASE v_dept.department_name
                      WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
                      WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
                      WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
                      WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
                      WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
                      ELSE 'BLD-GN | General Wing'
                  END;

    -- CASE expression used directly in an assignment for the budget status
    v_funding := CASE
                     WHEN v_dept.budget > 600000  THEN 'Well Funded'
                     WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
                     ELSE 'Underfunded'
                 END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building: ' || v_building);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_funding);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student:Henriette Uwamariya| ID: 29585
-- ===========================================
DECLARE
    v_emp        employees%ROWTYPE;
    v_rank_no    NUMBER;
    v_rank_title VARCHAR2(30);
BEGIN
    -- Fetch employee 14
    SELECT *
    INTO   v_emp
    FROM   employees
    WHERE  employee_id = 14;

    -- Searched CASE on job_title. Exact titles are checked first, then the
    -- keyword patterns (LIKE), so a title like 'Full Professor' is never
    -- caught by a broader pattern.
    v_rank_no := CASE
                     WHEN v_emp.job_title = 'Full Professor'      THEN 1
                     WHEN v_emp.job_title = 'Associate Professor' THEN 2
                     WHEN v_emp.job_title = 'Assistant Professor' THEN 3
                     WHEN v_emp.job_title LIKE '%Developer%'
                       OR v_emp.job_title LIKE '%Engineer%'       THEN 4
                     WHEN v_emp.job_title LIKE '%Admin%'
                       OR v_emp.job_title LIKE '%Coordinator%'    THEN 5
                     ELSE 6
                 END;

    v_rank_title := CASE
                        WHEN v_emp.job_title = 'Full Professor'      THEN 'Senior Academic'
                        WHEN v_emp.job_title = 'Associate Professor' THEN 'Mid Academic'
                        WHEN v_emp.job_title = 'Assistant Professor' THEN 'Junior Academic'
                        WHEN v_emp.job_title LIKE '%Developer%'
                          OR v_emp.job_title LIKE '%Engineer%'       THEN 'Technical Staff'
                        WHEN v_emp.job_title LIKE '%Admin%'
                          OR v_emp.job_title LIKE '%Coordinator%'    THEN 'Administrative Staff'
                        ELSE 'General Staff'
                    END;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank_no || ' (' || v_rank_title || ')');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));

    -- Promotion check: rank 2 or better (1 or 2) and salary below 100,000
    IF v_rank_no <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/

--SECTION E
-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student:Henriette Uwamariya| ID: 29585
-- ===========================================
DECLARE
    c_fee_per_credit CONSTANT NUMBER := 150000;
    v_course_id      courses.course_id%TYPE := 101;   -- start at course 101
    v_max_id         courses.course_id%TYPE;
    v_name           courses.course_name%TYPE;
    v_credits        courses.credits%TYPE;
    v_total_credits  NUMBER := 0;
    v_total_tuition  NUMBER := 0;
BEGIN
    -- Derive the last course_id instead of hardcoding it (safety stop)
    SELECT MAX(course_id) INTO v_max_id FROM courses;

    LOOP
        -- Fetch the current course
        SELECT course_name, credits
        INTO   v_name, v_credits
        FROM   courses
        WHERE  course_id = v_course_id;

        -- Update running totals
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_fee_per_credit);

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: '
                             || v_total_credits || ' credits | RWF '
                             || TO_CHAR(v_total_tuition, '999,999,999'));

        -- Exit when 15 credits are reached, or when no more courses exist
        EXIT WHEN v_total_credits >= 15 OR v_course_id >= v_max_id;

        v_course_id := v_course_id + 1;   -- move to the next course
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('-----------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF '
                         || TO_CHAR(v_total_tuition / v_total_credits, '999,999,999'));
END;
/
-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student:Henriette Uwamariya | ID:29585
-- ===========================================

DECLARE
    -- Explicit cursor over the Computer Science employees
    CURSOR c_emp IS
        SELECT first_name, last_name, salary
        FROM   employees
        WHERE  department = 'Computer Science';

    v_first       employees.first_name%TYPE;
    v_last        employees.last_name%TYPE;
    v_salary      employees.salary%TYPE;

    v_count       NUMBER := 0;
    v_total       NUMBER := 0;
    v_high        NUMBER := 0;   -- earners above 75,000
    v_low         NUMBER := 0;   -- earners below 65,000
    v_top_name    VARCHAR2(100);
    v_top_salary  NUMBER := 0;
BEGIN
    OPEN c_emp;
    FETCH c_emp INTO v_first, v_last, v_salary;   -- priming fetch

    -- Loop runs while the last fetch found a row
    WHILE c_emp%FOUND LOOP
        v_count := v_count + 1;
        v_total := v_total + v_salary;

        IF v_salary > 75000 THEN
            v_high := v_high + 1;
        END IF;
        IF v_salary < 65000 THEN
            v_low := v_low + 1;
        END IF;

        -- Track the highest-paid employee
        IF v_salary > v_top_salary THEN
            v_top_salary := v_salary;
            v_top_name   := v_first || ' ' || v_last;
        END IF;

        FETCH c_emp INTO v_first, v_last, v_salary;   -- fetch the next row
    END LOOP;
    CLOSE c_emp;

    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, '999,999,999'));
    IF v_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), '999,999,999.00'));
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_salary, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Henriette Uwamariya| ID: 29585
-- ===========================================

DECLARE
    v_first      students.first_name%TYPE;
    v_last       students.last_name%TYPE;
    v_gpa        students.gpa%TYPE;
    v_enrolled   NUMBER;
    v_perf       VARCHAR2(30);
    v_load       VARCHAR2(30);

    v_printed    NUMBER := 0;
    -- One counter per performance label
    v_summa      NUMBER := 0;
    v_magna      NUMBER := 0;
    v_cum        NUMBER := 0;
    v_satis      NUMBER := 0;
    v_prob       NUMBER := 0;
BEGIN
    FOR v_id IN 1001 .. 1010 LOOP
        -- Student name and GPA
        SELECT first_name, last_name, gpa
        INTO   v_first, v_last, v_gpa
        FROM   students
        WHERE  student_id = v_id;

        -- Number of enrollments for this student
        SELECT COUNT(*)
        INTO   v_enrolled
        FROM   enrollments
        WHERE  student_id = v_id;

        -- CASE 1: performance label from GPA
        v_perf := CASE
                      WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                      WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                      WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                      WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                      ELSE 'Probation'
                  END;

        -- CASE 2: course load from enrollment count
        v_load := CASE
                      WHEN v_enrolled <= 1 THEN 'Under-enrolled'
                      WHEN v_enrolled <= 3 THEN 'Normal Load'
                      ELSE 'Full Load'
                  END;

        -- Update the per-label counters
        CASE v_perf
            WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
            WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
            WHEN 'Cum Laude'       THEN v_cum   := v_cum + 1;
            WHEN 'Satisfactory'    THEN v_satis := v_satis + 1;
            ELSE                        v_prob  := v_prob + 1;
        END CASE;

        v_printed := v_printed + 1;

        DBMS_OUTPUT.PUT_LINE('ID:' || v_id || ' | ' || v_first || ' ' || v_last
                             || ' | GPA:' || v_gpa || ' | ' || v_perf || ' | ' || v_load);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('-----------------------------------');
    DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || v_satis);
    DBMS_OUTPUT.PUT_LINE('Probation: '       || v_prob);
END;
/

--SECTION F

-- ===========================================
-- TASK F1: Employee Profile Report (Combined Challenge)
-- Student: Henriette Uwamariya | ID:29585
-- ===========================================

DECLARE
    -- Step 1: whole employee row, so no data types are guessed
    v_emp          employees%ROWTYPE;
    v_years        NUMBER;
    v_status       VARCHAR2(20);

    -- Step 2: salary analysis
    v_grade        NUMBER;
    v_raise_status VARCHAR2(30);
    v_proposed     VARCHAR2(20);

    -- Step 3: department summary
    v_colleagues   NUMBER := 0;
    v_dept_max     NUMBER := 0;
    v_earn_more    NUMBER := 0;
BEGIN
    -- ---------- STEP 1: Profile ----------
    SELECT *
    INTO   v_emp
    FROM   employees
    WHERE  employee_id = 5;

    -- Years of service, as a decimal
    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    -- Service classification
    IF v_years < 2 THEN
        v_status := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_status := 'Confirmed';
    ELSE
        v_status := 'Senior Staff';
    END IF;

    -- ---------- STEP 2: Salary Analysis ----------
    -- Pay grade ranges (my own design, in RWF):
    --   Grade 1: below 50,000
    --   Grade 2: 50,000 to 64,999
    --   Grade 3: 65,000 to 79,999
    --   Grade 4: 80,000 to 94,999
    --   Grade 5: 95,000 and above
    v_grade := CASE
                   WHEN v_emp.salary < 50000 THEN 1
                   WHEN v_emp.salary < 65000 THEN 2
                   WHEN v_emp.salary < 80000 THEN 3
                   WHEN v_emp.salary < 95000 THEN 4
                   ELSE 5
               END;

    -- Raise rule: more than 3 years of service and salary below 85,000
    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed     := TO_CHAR(v_emp.salary * 1.10, '999,999');
    ELSE
        v_raise_status := 'No raise due';
        v_proposed     := 'N/A';
    END IF;

    -- ---------- STEP 3: Department Summary ----------
    -- FOR loop over every employee in Tom's department
    FOR r IN (SELECT employee_id, salary
              FROM   employees
              WHERE  department = v_emp.department)
    LOOP
        -- Highest salary in the department (Tom included)
        IF r.salary > v_dept_max THEN
            v_dept_max := r.salary;
        END IF;

        -- Colleagues only: skip Tom himself
        IF r.employee_id <> v_emp.employee_id THEN
            v_colleagues := v_colleagues + 1;
            IF r.salary > v_emp.salary THEN
                v_earn_more := v_earn_more + 1;
            END IF;
        END IF;
    END LOOP;

    -- ---------- STEP 4: Report ----------
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name
                         || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY')
                         || ' | Years of Service: ' || TRIM(TO_CHAR(v_years, '990.0')));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_emp.salary, '999,999'))
                         || ' | Pay Grade: ' || v_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TRIM(v_proposed));
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_dept_max, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

--SECTION G
-- ===========================================
-- TASK G1: Plain SQL version of the E2 report
-- Student: Henriette Uwamariya | ID: 29585
-- ===========================================
SELECT COUNT(*)                         
          AS total_employees,
       SUM(salary)                         
              AS total_salary_bill,
       ROUND(AVG(salary), 2)                   
          AS average_salary,
       -- COUNT ignores NULLs, so CASE without ELSE counts only matching rows
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       -- KEEP (DENSE_RANK FIRST) picks the name from the row(s) with the top salary
       MAX(first_name || ' ' || last_name)
           KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
       MAX(salary)                                AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';
