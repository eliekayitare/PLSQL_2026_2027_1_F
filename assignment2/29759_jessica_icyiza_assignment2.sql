-- ===========================================
-- TASK A1(a): Departments 
-- ===========================================
-- This query displays information about every department.
-- COUNT and SUM are used to calculate employee numbers and total salaries.
SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS employee_count, 
    NVL(SUM(e.salary), 0) AS total_salary,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
-- A correlated subquery counts the courses offered by each department.
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS course_count

FROM departments d
-- LEFT JOIN is used so that departments with no employees are still shown.
LEFT JOIN employees e
    ON e.department = d.department_name
-- The result is ordered from the department with the highest salary bill
-- to the lowest salary bill.
GROUP BY
    d.department_name,
    d.location

ORDER BY total_salary DESC;
-- ===========================================
-- TASK A1(b): Departments Over Budget
-- ===========================================
-- This query calculates the total salary paid by each department.
SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS amount_over_budget

FROM departments d

JOIN employees e
    ON e.department = d.department_name
-- GROUP BY creates one group for each department.
GROUP BY
    d.department_name,
    d.budget
-- HAVING filters the groups after the salary totals are calculated.
HAVING SUM(e.salary) > d.budget
-- Only departments whose total salary is greater than their budget are displayed.
ORDER BY amount_over_budget DESC;
-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- ===========================================
-- This block demonstrates how to declare and initialize variables.
SET SERVEROUTPUT ON;
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
	
    v_heavy_text VARCHAR2(5);
BEGIN

    -- A course with 3 or more credits is considered heavy
	-- A BOOLEAN variable checks whether the course has 3 or more credits.
    IF v_credits >= 3 THEN
        v_heavy_course := TRUE;
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_course := FALSE;
        v_heavy_text := 'FALSE';
    END IF;
-- Since DBMS_OUTPUT cannot directly print BOOLEAN values,
-- the BOOLEAN value is converted into text before printing.
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY')
    );
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);

END;
/

-- ===========================================
-- TASK B2: SELECT INTO and %TYPE
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
-- %TYPE makes the variables use the same data types as the table columns.
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
-- This block uses SELECT INTO to retrieve information about course 110.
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
-- The retrieved course information is then displayed using DBMS_OUTPUT.
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);
-- An IF statement checks whether the course has 25 or fewer seats.
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;

END;
/
-- ===========================================
-- TASK B3: %ROWTYPE
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
-- This block uses %ROWTYPE to store an entire employee record.
    v_employee employees%ROWTYPE;
    v_years_worked NUMBER;
BEGIN
-- Employee 22 is fetched from the EMPLOYEES table.

    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;
-- MONTHS_BETWEEN is used to calculate the employee's complete years of service.
    v_years_worked :=
        TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);
-- The employee's name, department, salary and hire year are displayed.
    DBMS_OUTPUT.PUT_LINE(
        'Name: ' ||
        v_employee.first_name || ' ' ||
        v_employee.last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_employee.department
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' || TO_CHAR(v_employee.salary, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Hire Year: ' ||
        EXTRACT(YEAR FROM v_employee.hire_date)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Complete Years Worked: ' || v_years_worked
    );

END;
/
-- ===========================================
-- TASK C1: Employee Commission Checker
-- ===========================================
SET SERVEROUTPUT ON;
-- This block retrieves information about employee 1.
DECLARE
    v_employee employees%ROWTYPE;
    v_total_earnings NUMBER;
BEGIN

    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 1;
-- IF/ELSIF/ELSE is used to classify the employee based on salary
-- and whether the employee receives a commission.
    IF v_employee.commission_pct IS NOT NULL
       AND v_employee.salary > 80000 THEN

        DBMS_OUTPUT.PUT_LINE(
            'High-value manager with commission'
        );

    ELSIF v_employee.commission_pct IS NOT NULL
          AND v_employee.salary <= 80000 THEN

        DBMS_OUTPUT.PUT_LINE(
            'Manager with commission, standard tier'
        );

    ELSIF v_employee.commission_pct IS NULL
          AND v_employee.salary > 90000 THEN

        DBMS_OUTPUT.PUT_LINE(
            'Senior employee, consider adding a commission incentive'
        );

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Standard employee profile'
        );

    END IF;
-- NVL is used so that a NULL commission is treated as zero.
    v_total_earnings :=
        v_employee.salary +
        (v_employee.salary * NVL(v_employee.commission_pct, 0));
-- The employee's total potential earnings are then calculated.
    DBMS_OUTPUT.PUT_LINE(
        'Total Potential Earnings: RWF ' ||
        TO_CHAR(v_total_earnings, '999,999.99')
    );

END;
/
-- ===========================================
-- TASK C2: Course Availability Check
-- ===========================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
	-- This block retrieves course 103 and counts its enrolled students.
BEGIN

    SELECT
        course_name,
        max_students
    INTO
        v_course_name,
        v_max_students
    FROM courses
    WHERE course_id = 103;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = 103;
-- The number of enrolled students is compared with the maximum capacity.
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE(
        'Maximum Capacity: ' || v_max_students
    );
    DBMS_OUTPUT.PUT_LINE(
        'Current Enrollment: ' || v_enrolled
    );

-- IF/ELSIF/ELSE determines whether the course has many seats,
-- limited seats, is almost full, or is completely full.
    IF v_enrolled < v_max_students * 0.5 THEN

        DBMS_OUTPUT.PUT_LINE(
            'Availability: Open, plenty of seats available'
        );

    ELSIF v_enrolled <= v_max_students * 0.8 THEN

        DBMS_OUTPUT.PUT_LINE(
            'Availability: Filling up, limited seats'
        );

    ELSIF v_enrolled < v_max_students THEN

        DBMS_OUTPUT.PUT_LINE(
            'Availability: Almost full, enroll soon'
        );

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Availability: FULL, enrollment closed'
        );

    END IF;

END;
/
-- ===========================================
-- TASK C3: Student Age Check
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_first_name students.first_name%TYPE;
    v_last_name students.last_name%TYPE;
    v_date_of_birth students.date_of_birth%TYPE;
    v_enrollment_date students.enrollment_date%TYPE;

    v_age NUMBER;
    v_enrollment_year NUMBER;
	-- This block retrieves information about student 1020.
	
    BEGIN

    SELECT
        first_name,
        last_name,
        date_of_birth,
        enrollment_date
    INTO
        v_first_name,
        v_last_name,
        v_date_of_birth,
        v_enrollment_date
    FROM students
    WHERE student_id = 1020;
-- The student's age is calculated using MONTHS_BETWEEN and TRUNC.
    v_age :=
        TRUNC(
            MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12
        );

    DBMS_OUTPUT.PUT_LINE(
        'Student: ' || v_first_name || ' ' || v_last_name
    );

    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
-- IF/ELSIF/ELSE classifies the student according to age.
    IF v_age < 18 THEN

        DBMS_OUTPUT.PUT_LINE(
            'Minor student, parental consent required'
        );

    ELSIF v_age <= 25 THEN

        DBMS_OUTPUT.PUT_LINE(
            'Traditional student age'
        );

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Mature student, eligible for the evening program'
        );

    END IF;

    v_enrollment_year :=
        EXTRACT(YEAR FROM v_enrollment_date);
-- A separate IF statement checks whether the student joined in 2023.
    IF v_enrollment_year = 2023 THEN

        DBMS_OUTPUT.PUT_LINE(
            'First-year cohort (2023)'
        );

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Joined in ' || v_enrollment_year
        );

    END IF;

END;
/
-- ===========================================
-- TASK D1: Score to Grade Conversion
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(20);
	-- This block retrieves the score and stored grade for enrollment 5.
BEGIN

    SELECT
        score,
        grade
    INTO v_score,v_stored_grade
    FROM enrollments
    WHERE enrollment_id = 5;
-- A searched CASE statement converts the numerical score into a letter grade.
    v_computed_grade :=
        CASE
            WHEN v_score IS NULL THEN 'Not yet graded'
            WHEN v_score >= 90 THEN 'A'
            WHEN v_score >= 80 THEN 'B'
            WHEN v_score >= 70 THEN 'C'
            WHEN v_score >= 60 THEN 'D'
            ELSE 'F'
        END;
-- NULL scores are treated as "Not yet graded".
    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL') );

    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || v_stored_grade );

    DBMS_OUTPUT.PUT_LINE(
        'Computed Grade: ' || v_computed_grade
    );
-- The calculated grade is compared with the grade already stored in the database.
    IF v_stored_grade = v_computed_grade THEN

        DBMS_OUTPUT.PUT_LINE('Grade match: YES');

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Grade match: NO (stored ' ||
            v_stored_grade ||
            ', computed ' ||
            v_computed_grade ||
            ')'
        );

    END IF;

END;
/
-- ===========================================
-- TASK D2: Department Building Codes
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_department_name departments.department_name%TYPE;
    v_budget departments.budget%TYPE;

    v_building_code VARCHAR2(50);
    v_budget_status VARCHAR2(30);
	-- This block retrieves the Computer Science department.
BEGIN

    SELECT
        department_name,
        budget
    INTO
        v_department_name,
        v_budget
    FROM departments
    WHERE department_name = 'Computer Science';
-- A simple CASE statement assigns a building code based on the department name.
    v_building_code :=
        CASE v_department_name
            WHEN 'Computer Science'
                THEN 'BLD-CS | ICT Wing'

            WHEN 'Mathematics'
                THEN 'BLD-MT | Science Wing'

            WHEN 'Business'
                THEN 'BLD-BS | Commerce Wing'

            WHEN 'Engineering'
                THEN 'BLD-EN | Technical Wing'

            WHEN 'Psychology'
                THEN 'BLD-PS | Humanities Wing'

            ELSE 'BLD-GN | General Wing'
        END;
-- A second CASE expression classifies the department according to its budget.
    v_budget_status :=
        CASE
            WHEN v_budget > 600000
                THEN 'Well Funded'

            WHEN v_budget >= 400000
                THEN 'Adequately Funded'

            ELSE 'Underfunded'
        END;

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' || v_department_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Building Code: ' || v_building_code
    );

    DBMS_OUTPUT.PUT_LINE(
        'Budget: RWF ' ||
        TO_CHAR(v_budget, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Budget Status: ' || v_budget_status
    );

END;
/
-- ===========================================
-- TASK D3: Job Title Rank
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_employee employees%ROWTYPE;

    v_rank_number NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
-- This block retrieves employee 14.
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 14;
--A searched CASE statement assigns a rank based on the employee's job title.
    CASE
        WHEN v_employee.job_title = 'Full Professor' THEN
            v_rank_number := 1;
            v_rank_title := 'Senior Academic';

        WHEN v_employee.job_title = 'Associate Professor' THEN
            v_rank_number := 2;
            v_rank_title := 'Mid Academic';

        WHEN v_employee.job_title = 'Assistant Professor' THEN
            v_rank_number := 3;
            v_rank_title := 'Junior Academic';
-- LIKE is used to identify job titles containing words such as Developer,
-- Engineer, Admin or Coordinator.
        WHEN v_employee.job_title LIKE '%Developer%'
          OR v_employee.job_title LIKE '%Engineer%' THEN
            v_rank_number := 4;
            v_rank_title := 'Technical Staff';

        WHEN v_employee.job_title LIKE '%Admin%'
          OR v_employee.job_title LIKE '%Coordinator%' THEN
            v_rank_number := 5;
            v_rank_title := 'Administrative Staff';

        ELSE
            v_rank_number := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' ||
        v_employee.first_name || ' ' ||
        v_employee.last_name
    );

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' || v_employee.job_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rank Number: ' || v_rank_number
    );

    DBMS_OUTPUT.PUT_LINE(
        'Rank Title: ' || v_rank_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(v_employee.salary, '999,999')
    );
-- An IF statement then checks whether the employee qualifies for promotion.
    IF v_rank_number <= 2
       AND v_employee.salary < 100000 THEN

        DBMS_OUTPUT.PUT_LINE('Promotion eligible');

    ELSE

        DBMS_OUTPUT.PUT_LINE(
            'Not eligible for promotion yet'
        );

    END IF;

END;
/
-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- ===========================================

DECLARE
  c_fee_per_credit CONSTANT NUMBER := 150000;     
  v_prev_id        courses.course_id%TYPE := 100; 
  v_id             courses.course_id%TYPE;
  v_name           courses.course_name%TYPE;
  v_credits        courses.credits%TYPE;
  v_total_credits  NUMBER := 0;                   
  v_total_fee      NUMBER := 0;                   
BEGIN
-- This block uses a basic LOOP to process courses in course ID order.
  LOOP
    SELECT course_id, course_name, credits
      INTO v_id, v_name, v_credits
      FROM courses
     WHERE course_id = (SELECT MIN(course_id) FROM courses WHERE course_id > v_prev_id);
-- Each course's credits are added to a running total.
    v_total_credits := v_total_credits + v_credits;
    v_total_fee     := v_total_credits * c_fee_per_credit;
    v_prev_id       := v_id;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: '
        || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));

    EXIT WHEN v_total_credits >= 15;   -- stop condition checked every iteration
  END LOOP;
-- The loop stops when the accumulated credits reach at least 15.
  DBMS_OUTPUT.PUT_LINE('Final total credits: ' || v_total_credits);
  DBMS_OUTPUT.PUT_LINE('Final tuition: RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
      TO_CHAR(v_total_fee / v_total_credits, 'FM999,999,999'));
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- ===========================================

DECLARE
-- A cursor is used to retrieve the employees one by one.
    CURSOR c_cs_employees IS
        SELECT
            employee_id,
            first_name,
            last_name,
            salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;

    v_employee_id employees.employee_id%TYPE;
    v_first_name employees.first_name%TYPE;
    v_last_name employees.last_name%TYPE;
    v_salary employees.salary%TYPE;

    v_total_employees NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;

    v_highest_salary NUMBER := 0;
    v_highest_name VARCHAR2(100);
-- This block processes employees belonging to the Computer Science department.
BEGIN

    OPEN c_cs_employees;

    FETCH c_cs_employees
    INTO
        v_employee_id,
        v_first_name,
        v_last_name,
        v_salary;
-- A WHILE loop continues processing while another employee is available.
    WHILE c_cs_employees%FOUND LOOP
-- The block calculates the total salary, number of high earners,
-- number of low earners and the highest salary.
        v_total_employees :=
            v_total_employees + 1;

        v_total_salary :=
            v_total_salary + v_salary;

        IF v_salary > 75000 THEN
            v_high_earners :=
                v_high_earners + 1;
        END IF;

        IF v_salary < 65000 THEN
            v_low_earners :=
                v_low_earners + 1;
        END IF;

        IF v_salary > v_highest_salary THEN

            v_highest_salary := v_salary;

            v_highest_name :=
                v_first_name || ' ' || v_last_name;

        END IF;

        FETCH c_cs_employees
        INTO
            v_employee_id,
            v_first_name,
            v_last_name,
            v_salary;

    END LOOP;

    CLOSE c_cs_employees;
-- The results can be compared with the department figures from A1(a).
    DBMS_OUTPUT.PUT_LINE(
        '===== Computer Science Salary Report ====='
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Employees: ' || v_total_employees
    );

    DBMS_OUTPUT.PUT_LINE(
        'Total Salary Bill: RWF ' ||
        TO_CHAR(v_total_salary, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Average Salary: RWF ' ||
        TO_CHAR(
            v_total_salary / v_total_employees,
            '999,999.00'
        )
    );

    DBMS_OUTPUT.PUT_LINE(
        'High Earners (>75k): ' ||
        v_high_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Low Earners (<65k): ' ||
        v_low_earners
    );

    DBMS_OUTPUT.PUT_LINE(
        'Highest Paid: ' ||
        v_highest_name ||
        ' - RWF ' ||
        TO_CHAR(v_highest_salary, '999,999')
    );

    DBMS_OUTPUT.PUT_LINE(
        '=========================================='
    );

END;
/
-- ===========================================
-- TASK E3: FOR Loop - Academic Performance
-- ===========================================

DECLARE
  v_fname   students.first_name%TYPE;
  v_lname   students.last_name%TYPE;
  v_gpa     students.gpa%TYPE;
  v_enr     NUMBER;
  v_label   VARCHAR2(30);
  v_load    VARCHAR2(20);
  v_printed NUMBER := 0;
  -- one counter per performance label
  n_summa NUMBER := 0; n_magna NUMBER := 0; n_cum NUMBER := 0;
  n_sat   NUMBER := 0; n_prob  NUMBER := 0;
BEGIN
-- This block uses a numeric FOR loop to process student IDs 1001 to 1010.
  FOR i IN 1001 .. 1010 LOOP          -- numeric FOR loop: i is created and incremented automatically
    BEGIN                             -- inner block so a missing student does not stop the loop
      SELECT first_name, last_name, gpa
        INTO v_fname, v_lname, v_gpa
        FROM students WHERE student_id = i;

      SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;
-- For each student, the block retrieves the student's name and GPA
-- and counts the number of enrollments.
      -- CASE 1: performance label from GPA
      v_label := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                      WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                      WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                      WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                      ELSE 'Probation' END;

      -- CASE 2: course load from number of enrollments
      v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                     WHEN v_enr <= 3 THEN 'Normal Load'
                     ELSE 'Full Load' END;

      -- update the counter that matches this student's label
      IF    v_label = 'Summa Cum Laude' THEN n_summa := n_summa + 1;
      ELSIF v_label = 'Magna Cum Laude' THEN n_magna := n_magna + 1;
      ELSIF v_label = 'Cum Laude'       THEN n_cum   := n_cum   + 1;
      ELSIF v_label = 'Satisfactory'    THEN n_sat   := n_sat   + 1;
      ELSE                                   n_prob  := n_prob  + 1;
      END IF;

      v_printed := v_printed + 1;
      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_fname || ' ' || v_lname ||
          ' | GPA:' || v_gpa || ' | ' || v_label || ' | ' || v_load);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | student not found');
    END;
  END LOOP;
-- Totals are maintained for the number of students and each performance category.
  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || n_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || n_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || n_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || n_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: ' || n_prob);
END;
/
-- ===========================================
-- TASK F1: Combined Employee Profile Report
-- ===========================================

DECLARE

    -- ---------------------------------------
    -- Employee information
    -- ---------------------------------------

    v_employee employees%ROWTYPE;

    v_years_service NUMBER;
    v_service_status VARCHAR2(30);

    -- ---------------------------------------
    -- Salary information
    -- ---------------------------------------

    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(30);
    v_proposed_salary NUMBER;

    -- Pay Grade Design:
    -- Grade 1: below 60,000
    -- Grade 2: 60,000 - 74,999
    -- Grade 3: 75,000 - 89,999
    -- Grade 4: 90,000 - 109,999
    -- Grade 5: 110,000 and above

    -- ---------------------------------------
    -- Department information
    -- ---------------------------------------

    v_colleagues NUMBER := 0;
    v_highest_salary NUMBER := 0;
    v_colleagues_earning_more NUMBER := 0;

BEGIN

    -- =======================================
    -- STEP 1: Profile
    -- =======================================
-- Step 1: Retrieve the complete employee record
-- and calculate years of service.
-- the employee's complete record is retrieved using %ROWTYPE.
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 5;

    v_years_service :=
        MONTHS_BETWEEN(
            SYSDATE,
            v_employee.hire_date
        ) / 12;
-- Next, years of service are calculated and classified.
    IF v_years_service < 2 THEN

        v_service_status := 'Probationary';

    ELSIF v_years_service <= 5 THEN

        v_service_status := 'Confirmed';

    ELSE

        v_service_status := 'Senior Staff';

    END IF;


    -- =======================================
    -- STEP 2: Salary Analysis
    -- =======================================
-- A CASE statement assigns a salary pay grade.
-- An IF statement checks whether the employee qualifies for a raise.
    v_pay_grade :=
        CASE
            WHEN v_employee.salary < 60000 THEN 1
            WHEN v_employee.salary < 75000 THEN 2
            WHEN v_employee.salary < 90000 THEN 3
            WHEN v_employee.salary < 110000 THEN 4
            ELSE 5
        END;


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


    -- =======================================
    -- STEP 3: Department Summary
    -- =======================================
-- A FOR loop processes other employees in the same department.
-- to calculate department statistics.
    FOR dept_employee IN
        (
            SELECT
                employee_id,
                salary
            FROM employees
            WHERE department = v_employee.department
        )
    LOOP

        -- Exclude Tom himself
        IF dept_employee.employee_id
           <> v_employee.employee_id THEN

            v_colleagues :=
                v_colleagues + 1;

            IF dept_employee.salary >
               v_employee.salary THEN

                v_colleagues_earning_more :=
                    v_colleagues_earning_more + 1;

            END IF;

        END IF;


        -- Highest salary in the department
        IF dept_employee.salary >
           v_highest_salary THEN

            v_highest_salary :=
                dept_employee.salary;

        END IF;

    END LOOP;


    -- =======================================
    -- STEP 4: Report
    -- =======================================
-- Step 4: Display the employee information
-- in the required report format.
    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );

    DBMS_OUTPUT.PUT_LINE(
        ' EMPLOYEE PROFILE REPORT'
    );

    DBMS_OUTPUT.PUT_LINE(
        ' AUCA Staff Records System'
    );

    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Employee: ' ||
        v_employee.first_name || ' ' ||
        v_employee.last_name ||
        ' (ID: ' ||
        v_employee.employee_id || ')'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Department: ' ||
        v_employee.department
    );

    DBMS_OUTPUT.PUT_LINE(
        'Job Title: ' ||
        v_employee.job_title
    );

    DBMS_OUTPUT.PUT_LINE(
        'Hire Date: ' ||
        TO_CHAR(
            v_employee.hire_date,
            'DD-MON-YY'
        ) ||
        ' | Years of Service: ' ||
        TO_CHAR(v_years_service, '0.0')
    );

    DBMS_OUTPUT.PUT_LINE(
        'Service Status: ' ||
        v_service_status
    );

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Salary: RWF ' ||
        TO_CHAR(
            v_employee.salary,
            '999,999'
        ) ||
        ' | Pay Grade: ' ||
        v_pay_grade
    );

    DBMS_OUTPUT.PUT_LINE(
        'Raise Status: ' ||
        v_raise_status
    );

    DBMS_OUTPUT.PUT_LINE(
        'Proposed Salary: RWF ' ||
        TO_CHAR(
            v_proposed_salary,
            '999,999'
        )
    );

    DBMS_OUTPUT.PUT_LINE(
        '----------------------------------------'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Colleagues: ' ||
        v_colleagues
    );

    DBMS_OUTPUT.PUT_LINE(
        'Dept. Highest Salary: RWF ' ||
        TO_CHAR(
            v_highest_salary,
            '999,999'
        )
    );

    DBMS_OUTPUT.PUT_LINE(
        'Colleagues Earning More: ' ||
        v_colleagues_earning_more
    );

    DBMS_OUTPUT.PUT_LINE(
        '========================================'
    );

END;
/
-- ===========================================
-- TASK G1: Complete Computer Science Report
-- ===========================================

-- This query produces the same employee statistics calculated in E2.
-- It uses normal SQL aggregate functions to calculate the total number
-- of employees, total salary, average salary, high earners and low earners.

SELECT
    COUNT(*) AS total_employees,

    SUM(salary) AS total_salary_bill,

    ROUND(AVG(salary), 2) AS average_salary,
-- It also identifies the highest-paid employee in Computer Science.
    SUM(
        CASE
            WHEN salary > 75000 THEN 1
            ELSE 0
        END
    ) AS high_earners,

    SUM(
        CASE
            WHEN salary < 65000 THEN 1
            ELSE 0
        END
    ) AS low_earners,

    MAX(salary) AS highest_salary,

    (
        SELECT
            first_name || ' ' || last_name
        FROM employees e2
        WHERE e2.department = 'Computer Science'
          AND e2.salary = (
              SELECT MAX(e3.salary)
              FROM employees e3
              WHERE e3.department = 'Computer Science'
          )
        FETCH FIRST 1 ROW ONLY
    ) AS highest_paid_employee

FROM employees
WHERE department = 'Computer Science';
-- The result is compared with the procedural solution from E2.