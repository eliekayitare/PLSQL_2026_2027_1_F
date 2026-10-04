-- ===========================================
-- TASK  A1(a): Department Summary
-- Student: Uwera Justine | ID: 28866
-- ===========================================

-- This query lists every department, including departments  that currently have no employees. Employee salary are calculated using a LEFT JOIN.
-- The number of courses is calculated separately using a correlated subquery so employee rows do not multiply course counts.
--wrapping aggregate functions with NVL(..., 0) to replace any NULL values ​​with 0 
SELECT d.department_name, d.location, COUNT(e.employee_id) AS number_of_employees,NVL(SUM(e.salary), 0) AS total_salary_bill,
ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,(SELECT COUNT(*) FROM courses c WHERE c.department = d.department_name) AS number_of_courses
FROM departments d LEFT JOIN   employees e ON e.department = d.department_name GROUP BY  d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Uwera Justine | ID: 28866
-- ===========================================
-- This query groups employees by department and compares the total salary bill against their department budget.
-- HAVING removes departments whose salary bill are not  greater than their budget.
SELECT d.department_name,d.budget,SUM(e.salary) AS total_salary_bill, SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d JOIN employees e
ON e.department = d.department_name GROUP BY  d.department_name,d.budget HAVING SUM(e.salary) > d.budget ORDER BY  amount_over_budget DESC;
----------------------------------------------
SET SERVEROUTPUT ON;
-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: uwera justine| ID: 28866
-- ===========================================
-- This block declare and initialize  different PL/SQL variable types and displaying them using DBMS_OUTPUT.
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits     NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
    v_heavy_text VARCHAR2(5);
BEGIN
 -- A course with 3 or more credits is considered heavy.
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_course := FALSE;
        v_heavy_text := 'FALSE';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' ||
        TO_CHAR(v_semester_start, 'DD-MON-RR')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/
-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: uwera justine | ID: 28866
-- ===========================================
-- This block retrieves course 110 using SELECT INTO.
-- Variables use %TYPE so their data types automatically
-- match the corresponding columns in COURSES.

DECLARE
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
BEGIN
    SELECT
        course_name,
        instructor,
        credits,
        max_students
    INTO
        v_course_name,
        v_instructor,
        v_credits,
        v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);

    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/
-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: uwera justine | ID: 28866
-- ===========================================
-- This block retrieves course 110 using SELECT INTO Variables use %TYPE so their data types automatically match the declared columns in COURSES.
DECLARE
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
BEGIN
    SELECT
        course_name,instructor,credits,max_students INTO v_course_name,v_instructor,v_credits,v_max_students
    FROM courses WHERE course_id = 110;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/
-- ===========================================
-- TASK B3: %ROWTYPE Employee Record
--  Student: uwera justine | ID: 28866
-- ===========================================
-- The employee record uses %ROWTYPE, meaning the variable automatically contains the same data types  as a complete row from the EMPLOYEES table.
DECLARE
    v_employee employees%ROWTYPE;
    v_hire_year NUMBER;
    v_years_worked NUMBER;
BEGIN
    SELECT * INTO v_employee  FROM employees WHERE employee_id = 22;
    v_hire_year := EXTRACT(YEAR FROM v_employee.hire_date);
    v_years_worked :=
        TRUNC( MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_employee.first_name || ' ' || v_employee.last_name );
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department );
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE( 'Hire Year: ' || v_hire_year);

    DBMS_OUTPUT.PUT_LINE(
        'Complete Years Worked: ' || v_years_worked
    );
END;
/
-- ===========================================
-- TASK C1: Employee Commission Checker
--  Student: uwera justine | ID: 28866
-- ===========================================
-- This block retrieves employee 1 and uses IF/ELSIF/ELSE  to classify the employee according to salary and commission
DECLARE
    v_salary         employees.salary%TYPE;
    v_commission     employees.commission_pct%TYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT
        salary,commission_pct INTO  v_salary,v_commission FROM employees WHERE employee_id = 1;
    v_total_earnings := v_salary + (v_salary * NVL(v_commission, 0));
    IF v_commission IS NOT NULL AND v_salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_commission IS NOT NULL AND v_salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_commission IS NULL AND v_salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
   END IF;
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_total_earnings, '999,999,999'));
END;
/
-- ===========================================
-- TASK C2: Course Availability Check
-- Student:uwera justine | ID:28866
-- ===========================================
-- This block retrieves course 103 and counts the students currently enrolled in it IF/ELSIF conditions are then used to determine the availability status.
DECLARE
    v_course_name  courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled     NUMBER;
    v_status       VARCHAR2(100);
BEGIN
    SELECT course_name,max_students INTO  v_course_name,v_max_students FROM courses WHERE course_id = 103;
    SELECT COUNT(*)    INTO v_enrolled  FROM enrollments WHERE course_id = 103;
    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled <= v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled < v_max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled );
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status);
END;
/
-- ===========================================
-- TASK C3: Student Age Check
-- Student: Uwera  Justine | 28866
-- ===========================================
-- This query block retrieves student 1020 and calculates the student's age in complete years. IF/ELSIF/ELSE is used for the age classification 
--and  followed by a separate IF for the enrollment-year (2023)message.
DECLARE
    v_first_name      students.first_name%TYPE;
    v_last_name       students.last_name%TYPE;
    v_date_of_birth   students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;
    v_age             NUMBER;
    v_enrollment_year NUMBER;
BEGIN
    SELECT first_name,last_name,date_of_birth,enrollment_date INTO v_first_name,v_last_name, v_date_of_birth,v_enrollment_date 
    FROM students WHERE student_id = 1020;
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);
    v_enrollment_year :=EXTRACT(YEAR FROM v_enrollment_date);
    DBMS_OUTPUT.PUT_LINE('Student: ' ||  v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;
    IF v_enrollment_year = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || v_enrollment_year);
    END IF;
END;
/
-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Uwera Justine|28866
-- ===========================================
-- This block retrieves the score and stored grade for enrollment_id 5. A searched CASE converts the numeric score into the required 
--letter grade.The computed grade is then compared with the stored grade.
DECLARE
    v_score        enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
BEGIN
    SELECT score,grade INTO v_score,v_stored_grade FROM enrollments WHERE enrollment_id = 5;
    v_computed_grade :=
        CASE
            WHEN v_score IS NULL THEN 'Not yet graded'
            WHEN v_score >= 90 THEN 'A'
            WHEN v_score >= 80 THEN 'B'
            WHEN v_score >= 70 THEN 'C'
            WHEN v_score >= 60 THEN 'D'
            ELSE 'F'
        END;
    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || NVL(v_stored_grade, 'NULL'));
    DBMS_OUTPUT.PUT_LINE( 'Computed Grade: ' || v_computed_grade);
    IF v_stored_grade = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' ||  NVL(v_stored_grade, 'NULL') || ', computed ' || v_computed_grade ||')');
    END IF;
END;
/
-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Uwera Justine|28866
-- ===========================================
-- This block retrieves the Computer Science department.
-- A  CASE assigns the required building code based directly on department_name and a separate CASE expression determines the budget status.
DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget          departments.budget%TYPE;
    v_building_code   VARCHAR2(50);
    v_budget_status   VARCHAR2(30);
BEGIN
    SELECT department_name,budget INTO  v_department_name, v_budget  FROM departments  WHERE department_name = 'Computer Science';
    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
        END;
 -- CASE expression for budget classification.
    v_budget_status :=
        CASE
            WHEN v_budget > 600000 THEN 'Well Funded'
            WHEN v_budget >= 400000 THEN 'Adequately Funded'
            ELSE 'Underfunded'
        END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department_name );
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_budget, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/
-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Uwera Justine|28866
-- ===========================================

-- This block retrieves employee 14 and uses a searched CASE
-- to assign a rank number and rank title based on the employee's
-- job title. An IF statement then determines promotion eligibility.
DECLARE
    v_first_name employees.first_name%TYPE;
    v_last_name  employees.last_name%TYPE;
    v_job_title  employees.job_title%TYPE;
    v_salary     employees.salary%TYPE;
    v_rank_number NUMBER;
    v_rank_title  VARCHAR2(50);
BEGIN
    SELECT first_name, last_name, job_title, salary  INTO  v_first_name,v_last_name,v_job_title, v_salary FROM employees WHERE employee_id = 14;
    -- Searched CASE because the conditions use
    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';
        WHEN v_job_title = 'Associate Professor' THEN
            v_rank_number := 2;
            v_rank_title := 'Mid Academic';
        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';
        WHEN v_job_title LIKE '%Developer%'
             OR v_job_title LIKE '%Engineer%' THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';
        WHEN v_job_title LIKE '%Admin%'
             OR v_job_title LIKE '%Coordinator%' THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title );
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_number);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_salary, '999,999'));
    -- Promotion eligibility:
    -- Rank 1 or 2 AND salary below 100,000.
    IF v_rank_number <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE( 'Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE( 'Not eligible for promotion yet' );
    END IF;
END;
/
DECLARE
    -- Constants and Variables
    c_tuition_per_credit CONSTANT NUMBER := 150000;
    v_current_id          COURSES.course_id%TYPE := 101;
    v_course_name         COURSES.course_name%TYPE;
    v_credits             COURSES.credits%TYPE;
    v_total_credits       NUMBER := 0;
    v_total_tuition       NUMBER := 0;
    v_avg_cost_per_credit NUMBER := 0;
BEGIN
    LOOP
        -- Fetch course information for the current course_id
        SELECT course_name, credits
          INTO v_course_name, v_credits
          FROM COURSES
         WHERE course_id = v_current_id;

        -- Update running totals
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_tuition_per_credit);

        -- Print iteration details
        DBMS_OUTPUT.PUT_LINE(
            'Added: ' || v_course_name || ' (' || v_credits || ')' ||
            ' | Total: ' || v_total_credits || ' credits' ||
            ' | RWF ' || TO_CHAR(v_credits * c_tuition_per_credit, 'FM999,999,999')
        );

        -- Exit condition when threshold reached
        EXIT WHEN v_total_credits >= 15;

        -- Move to the next sequential course_id
        v_current_id := v_current_id + 1;
    END LOOP;

    -- Calculate average cost per credit
    IF v_total_credits > 0 THEN
        v_avg_cost_per_credit := v_total_tuition / v_total_credits;
    END IF;

    -- Print summary output
    DBMS_OUTPUT.NEW_LINE;
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits : ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition : RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost/Credit : RWF ' || TO_CHAR(v_avg_cost_per_credit, 'FM999,999,999.00'));

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Reached end of available records in COURSES table.');
END;
/
-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Uwera Justine|28866
-- ===========================================
-- This block uses a basic LOOP to process courses starting from course_id 101 in ascending order. Each course is added
-- to the running credit and tuition totals until the total reaches at least 15 credits.
DECLARE
    v_course_id      courses.course_id%TYPE := 101;
    v_course_name    courses.course_name%TYPE;
    v_credits        courses.credits%TYPE;

    v_total_credits  NUMBER := 0;
    v_total_tuition  NUMBER := 0;

    v_tuition_per_credit CONSTANT NUMBER := 150000;
BEGIN
    LOOP
        -- Fetch the current course.
        SELECT course_name, credits  INTO   v_course_name,  v_credits  FROM courses   WHERE course_id = v_course_id;
         -- Add the current course to the running totals.
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition :=  v_total_tuition + (v_credits * v_tuition_per_credit);
        DBMS_OUTPUT.PUT_LINE('Added: ' ||v_course_name ||' (' || v_credits || ')' || ' | Total: ' || ' | Total: ' || v_total_credits ||
        ' credits | RWF ' ||  TO_CHAR(v_total_tuition, '999,999,999'));      
        -- Stop once at least 15 credits have been reached.
        EXIT WHEN v_total_credits >= 15;

        -- Move to the next course.
        v_course_id := v_course_id + 1;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE( '-------------------------------------------' );
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE( 'Average Cost Per Credit: RWF ' ||TO_CHAR(v_total_tuition / v_total_credits,'999,999,999.00'));
END;
/
-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Uwera Justine|ID:28866
-- ===========================================
-- This block processes every Computer Science employee using an explicit cursor and a WHILE loop.
--It calculates total employees, total salary, average salary,high earners, low earners and the highest-paid employee.
DECLARE
    CURSOR c_cs_employees IS
        SELECT  employee_id,first_name,last_name,salary 
        FROM employees  WHERE department = 'Computer Science'  ORDER BY employee_id;
    v_employee_id employees.employee_id%TYPE;
    v_first_name  employees.first_name%TYPE;
    v_last_name   employees.last_name%TYPE;
    v_salary      employees.salary%TYPE;
    v_total_employees NUMBER := 0;
    v_total_salary    NUMBER := 0;
    v_high_earners    NUMBER := 0;
    v_low_earners     NUMBER := 0;
    v_highest_salary  employees.salary%TYPE := 0;
    v_highest_name    VARCHAR2(200);
BEGIN
    OPEN c_cs_employees;
    -- Fetch the first employee before entering the WHILE loop.
    FETCH c_cs_employees INTO v_employee_id, v_first_name,v_last_name,v_salary;
      WHILE c_cs_employees%FOUND LOOP
        -- Count employee.
        v_total_employees :=
           v_total_employees + 1;
        -- Add salary to total.
        v_total_salary :=
            v_total_salary + v_salary;
        -- Count employees earning above 75,000.
        IF v_salary > 75000 THEN
            v_high_earners :=
                v_high_earners + 1;
        END IF;
        -- Count employees earning below 65,000.
        IF v_salary < 65000 THEN
            v_low_earners :=
                v_low_earners + 1;
        END IF;
        -- Track the highest-paid employee.
        IF v_salary > v_highest_salary THEN
            v_highest_salary := v_salary;
            v_highest_name :=
                v_first_name || ' ' || v_last_name;
        END IF;
        -- Fetch the next employee.
        FETCH c_cs_employees   INTO   v_employee_id, v_first_name, v_last_name, v_salary;
    END LOOP;
    CLOSE c_cs_employees;
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====' );
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999,999'));
    IF v_total_employees > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total_salary / v_total_employees, '999,999.00'));
    ELSE
        DBMS_OUTPUT.PUT_LINE('Average Salary: RWF 0.00');
    END IF;
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' ||v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' ||v_highest_name ||' - RWF ' ||TO_CHAR(v_highest_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/
-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Uwera Justine |ID:28866
-- ===========================================
-- This block uses a numeric FOR loop to process student IDs 1001 through 1010. Each student's GPA is converted into
--a performance label using CASE, while enrollment count determines the course-load label.
DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name  students.last_name%TYPE;
    v_gpa        students.gpa%TYPE;
    v_enrollment_count NUMBER;
    v_performance VARCHAR2(30);
    v_course_load VARCHAR2(30);
    v_students_printed NUMBER := 0;
    v_summa_count NUMBER := 0;
    v_magna_count NUMBER := 0;
    v_cum_count   NUMBER := 0;
    v_satisfactory_count NUMBER := 0;
    v_probation_count NUMBER := 0;

BEGIN
    FOR v_student_id IN 1001..1010 LOOP
        -- Retrieve the student's name and GPA.
        SELECT  first_name, last_name,gpa   INTO v_first_name, v_last_name,v_gpa FROM students  WHERE student_id = v_student_id;
        -- Count the student's enrollments.
        SELECT COUNT(*)  INTO v_enrollment_count FROM enrollments WHERE student_id = v_student_id;     
        -- Assign academic performance.
        v_performance :=
            CASE
                WHEN v_gpa >= 3.9 THEN
                    'Summa Cum Laude'
                WHEN v_gpa >= 3.7 THEN
                    'Magna Cum Laude'
                WHEN v_gpa >= 3.5 THEN
                    'Cum Laude'
                WHEN v_gpa >= 3.0 THEN
                    'Satisfactory'
                ELSE
                    'Probation'
            END;
        -- Assign course-load classification.
        v_course_load :=
            CASE
                WHEN v_enrollment_count <= 1 THEN
                    'Under-enrolled'
                WHEN v_enrollment_count <= 3 THEN
                    'Normal Load'
                ELSE
                    'Full Load'
            END;
        -- Count the number of students printed.
        v_students_printed :=
            v_students_printed + 1;
        -- Count students by performance label.
        CASE v_performance
            WHEN 'Summa Cum Laude' THEN
                v_summa_count := v_summa_count + 1;
            WHEN 'Magna Cum Laude' THEN
                v_magna_count := v_magna_count + 1;
            WHEN 'Cum Laude' THEN
                v_cum_count := v_cum_count + 1;
            WHEN 'Satisfactory' THEN
                v_satisfactory_count :=
                    v_satisfactory_count + 1;
            WHEN 'Probation' THEN
                v_probation_count :=
                    v_probation_count + 1;
        END CASE;
        -- Print the formatted student row.
        DBMS_OUTPUT.PUT_LINE('ID:' || v_student_id || ' | ' || v_first_name || ' ' || v_last_name ||' | GPA:' || TO_CHAR(v_gpa, '0.0') ||' | ' || v_performance ||' | ' || v_course_load);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    DBMS_OUTPUT.PUT_LINE( 'Students Printed: ' || v_students_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa_count);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna_count);
    DBMS_OUTPUT.PUT_LINE( 'Cum Laude: ' || v_cum_count );
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory_count );
    DBMS_OUTPUT.PUT_LINE( 'Probation: ' || v_probation_count);
END;
/

-- ===========================================
-- TASK F1: Combined Employee Profile Report
-- Student: uwera justine | ID: 28866
-- ===========================================
DECLARE
    -- STEP 1: Employee Profile
    v_employee employees%ROWTYPE;
    v_years_service NUMBER;
    v_service_status VARCHAR2(30);
     -- STEP 2: Salary Analysis
    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(50);
    v_proposed_salary NUMBER;
    -- STEP 3: Department Summary
    v_colleagues NUMBER := 0;
    v_highest_salary employees.salary%TYPE := 0;
    v_colleagues_earning_more NUMBER := 0;

BEGIN
    -- STEP 1: Fetch Tom's complete employee row
    SELECT * INTO v_employee FROM employees WHERE employee_id = 5;  
    -- Calculate complete years of service.
    v_years_service :=MONTHS_BETWEEN(  SYSDATE, v_employee.hire_date ) / 12;  
    -- Classify service using IF / ELSIF / ELSE.
    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service <= 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;
    -- STEP 2: Salary Analysis
      -- Salary ranges:
    -- Grade 1: Below 60,000
    -- Grade 2: 60,000 - 69,999
    -- Grade 3: 70,000 - 84,999
    -- Grade 4: 85,000 - 99,999
    -- Grade 5: 100,000 or above
    v_pay_grade :=
        CASE
            WHEN v_employee.salary < 60000 THEN 1
            WHEN v_employee.salary < 70000 THEN 2
            WHEN v_employee.salary < 85000 THEN 3
            WHEN v_employee.salary < 100000 THEN 4
            ELSE 5
        END;
    -- Determine whether a raise is recommended.
    IF v_years_service > 3
       AND v_employee.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary :=
            v_employee.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary :=
            v_employee.salary;
    END IF;
    -- STEP 3: Department Summary
    -- Process every employee in Tom's department.
    FOR v_dept_employee IN ( SELECT employee_id, salary   FROM employees WHERE department = v_employee.department )
    LOOP
        -- Exclude Tom  from the colleague count.
        IF v_dept_employee.employee_id <> v_employee.employee_id THEN
            v_colleagues :=
                v_colleagues + 1;
            -- Count colleagues earning more than Tom.
            IF v_dept_employee.salary > v_employee.salary THEN
                v_colleagues_earning_more :=
                    v_colleagues_earning_more + 1;
            END IF;

        END IF;
        -- Track the highest salary in the department.
        IF v_dept_employee.salary > v_highest_salary THEN
            v_highest_salary :=
                v_dept_employee.salary;
        END IF;
    END LOOP;

    -- STEP 4: Employee Profile Report
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE( 'EMPLOYEE PROFILE REPORT' );
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System' );
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE( 'Employee: ' || v_employee.first_name || ' ' ||   v_employee.last_name || ' (ID: ' ||   v_employee.employee_id || ')' );
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department );
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_employee.job_title );
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR( v_employee.hire_date,'DD-MON-RR') || ' | Years of Service: ' || TO_CHAR(v_years_service, '0.0') ||
        ' | Service Status: ' || v_service_status );
    DBMS_OUTPUT.PUT_LINE('----------------------------------------' );
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR( v_employee.salary,'999,999') ||' | Pay Grade: ' ||v_pay_grade );          
    DBMS_OUTPUT.PUT_LINE(  'Raise Status: ' ||  v_raise_status );
    DBMS_OUTPUT.PUT_LINE( 'Proposed Salary: RWF ' ||   TO_CHAR( v_proposed_salary,'999,999') );
    DBMS_OUTPUT.PUT_LINE( '----------------------------------------' );
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR( v_highest_salary,  '999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_colleagues_earning_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/
-- ===========================================
-- TASK G1: SQL Computer Science Salary Report
-- Student: Uwera Justine | ID: 28866
-- ===========================================
-- This plain SQL query produces the same salary statistics calculated in E2, but without using PL/SQL.
-- Conditional aggregation is used to count high and low earners.
SELECT
    COUNT(*) AS total_employees,SUM(e.salary) AS total_salary_bill,ROUND(AVG(e.salary), 2) AS average_salary,
    SUM(
        CASE
            WHEN e.salary > 75000 THEN 1
            ELSE 0
        END
    ) AS high_earners,
    SUM(
        CASE
            WHEN e.salary < 65000 THEN 1
            ELSE 0
        END
    ) AS low_earners,
    MAX(e.salary) AS highest_paid_salary,
    MAX(e.first_name || ' ' || e.last_name) KEEP (DENSE_RANK LAST ORDER BY e.salary) AS highest_paid_employee
FROM employees e
WHERE e.department = 'Computer Science';