-- ============================================================================
-- TASK A1: SQL Recap
-- Student: Umwali Karima Belyse ID: 28963
-- ============================================================================

-- (a) Department Summary Query
SELECT 
    d.department_name,
    d.location,
    COUNT(DISTINCT e.employee_id) AS total_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS average_salary,
    (SELECT COUNT(*) 
     FROM COURSES c 
     WHERE c.department = d.department_name) AS course_count
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- (b) Over-Budget Departments Query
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
-- ============================================================================
-- TASK B1: Variables, Types, and DBMS_OUTPUT
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits     NUMBER(1)     := 4;
    v_start_date  DATE          := DATE '2024-09-01';
    v_is_heavy    BOOLEAN;
    v_heavy_str   VARCHAR2(5);
BEGIN
    -- Evaluate boolean condition
    v_is_heavy := (v_credits >= 3);
    
    -- Convert boolean to printable text
    IF v_is_heavy THEN
        v_heavy_str := 'TRUE';
    ELSE
        v_heavy_str := 'FALSE';
    END IF;

    -- Print formatted output matching the sample format
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_str);
END;
/
-- ============================================================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    -- Declare local variables anchored to table column data types
    v_course_name  COURSES.course_name%TYPE;
    v_instructor   COURSES.instructor%TYPE;
    v_credits      COURSES.credits%TYPE;
    v_max_students COURSES.max_students%TYPE;
BEGIN
    -- Fetch details for course_id 110 (Machine Learning) into variables
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM COURSES
    WHERE course_id = 110;

    -- Output fetched course details
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

    -- Check seating capacity and display alert if 25 or fewer seats
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/


-- ============================================================================
-- TASK B3: %ROWTYPE, Date Extraction, and Years of Service
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    -- Declare a record variable matching the entire EMPLOYEES table structure
    v_emp EMPLOYEES%ROWTYPE;
    
    -- Variables to hold calculated year metrics
    v_hire_year     NUMBER;
    v_years_worked  NUMBER;
BEGIN
    -- Fetch full employee row into the record variable
    SELECT *
    INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 22;

    -- Extract hire year using EXTRACT
    v_hire_year := EXTRACT(YEAR FROM v_emp.hire_date);

    -- Calculate complete years worked using MONTHS_BETWEEN
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    -- Output required employee details
    DBMS_OUTPUT.PUT_LINE('Employee Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_worked);
END;
/
-- ============================================================================
-- TASK C1: IF / ELSIF / ELSE Employee Commission Checker
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_emp_id        EMPLOYEES.employee_id%TYPE := 1;
    v_first_name    EMPLOYEES.first_name%TYPE;
    v_last_name     EMPLOYEES.last_name%TYPE;
    v_salary        EMPLOYEES.salary%TYPE;
    v_comm_pct      EMPLOYEES.commission_pct%TYPE;
    
    v_total_earnings NUMBER(12, 2);
    v_tier_msg       VARCHAR2(100);
BEGIN
    -- Fetch employee details for ID 1
    SELECT first_name, last_name, salary, commission_pct
    INTO v_first_name, v_last_name, v_salary, v_comm_pct
    FROM EMPLOYEES
    WHERE employee_id = v_emp_id;

    -- Evaluate conditional rules using IF / ELSIF / ELSE
    IF v_comm_pct IS NOT NULL AND v_salary > 80000 THEN
        v_tier_msg := 'High-value manager with commission';
    ELSIF v_comm_pct IS NOT NULL AND v_salary <= 80000 THEN
        v_tier_msg := 'Manager with commission, standard tier';
    ELSIF v_comm_pct IS NULL AND v_salary > 90000 THEN
        v_tier_msg := 'Senior employee, consider adding a commission incentive';
    ELSE
        v_tier_msg := 'Standard employee profile';
    END IF;

    -- Calculate total potential earnings: salary + (salary * commission)
    v_total_earnings := v_salary + (v_salary * NVL(v_comm_pct, 0));

    -- Output results
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_salary, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Commission PCT: ' || NVL(TO_CHAR(v_comm_pct), 'None'));
    DBMS_OUTPUT.PUT_LINE('Profile Status: ' || v_tier_msg);
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_total_earnings, 'FM999,999,999.00'));
END;
/
-- ============================================================================
-- TASK C2: Course Availability Check using IF / ELSIF
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_course_id     COURSES.course_id%TYPE := 103;
    v_course_name   COURSES.course_name%TYPE;
    v_max_students  COURSES.max_students%TYPE;
    v_enrolled      NUMBER;
    v_status_msg    VARCHAR2(100);
BEGIN
    -- Fetch course details for course_id 103
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
    FROM COURSES
    WHERE course_id = v_course_id;

    -- Count total current enrollments for this course
    SELECT COUNT(*)
    INTO v_enrolled
    FROM ENROLLMENTS
    WHERE course_id = v_course_id;

    -- Determine availability status based on capacity thresholds
    IF v_enrolled < (v_max_students * 0.5) THEN
        v_status_msg := 'Open, plenty of seats available';
    ELSIF v_enrolled BETWEEN (v_max_students * 0.5) AND (v_max_students * 0.8) THEN
        v_status_msg := 'Filling up, limited seats';
    ELSIF v_enrolled > (v_max_students * 0.8) AND v_enrolled < v_max_students THEN
        v_status_msg := 'Almost full, enroll soon';
    ELSE
        v_status_msg := 'FULL, enrollment closed';
    END IF;

    -- Output course information and status
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status_msg);
END;
/

-- ============================================================================
-- TASK C3: Student Age and Cohort Check
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_student_id     STUDENTS.student_id%TYPE := 1020;
    v_first_name     STUDENTS.first_name%TYPE;
    v_last_name      STUDENTS.last_name%TYPE;
    v_dob            STUDENTS.date_of_birth%TYPE;
    v_enroll_date    STUDENTS.enrollment_date%TYPE;
    
    v_age            NUMBER;
    v_enroll_year    NUMBER;
    v_age_category   VARCHAR2(100);
    v_cohort_note    VARCHAR2(100);
BEGIN
    -- Fetch details for student_id 1020 (Tom Clark)
    SELECT first_name, last_name, date_of_birth, enrollment_date
    INTO v_first_name, v_last_name, v_dob, v_enroll_date
    FROM STUDENTS
    WHERE student_id = v_student_id;

    -- Calculate age in complete years
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
    
    -- Extract enrollment year
    v_enroll_year := EXTRACT(YEAR FROM v_enroll_date);

    -- Primary IF/ELSIF/ELSE: Categorize age
    IF v_age < 18 THEN
        v_age_category := 'Minor student, parental consent required';
    ELSIF v_age BETWEEN 18 AND 25 THEN
        v_age_category := 'Traditional student age';
    ELSE
        v_age_category := 'Mature student, eligible for the evening program';
    END IF;

    -- Separate IF: Check enrollment cohort
    IF v_enroll_year = 2023 THEN
        v_cohort_note := 'First-year cohort (2023)';
    ELSE
        v_cohort_note := 'Joined in ' || v_enroll_year;
    END IF;

    -- Print formatted output
    DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age || ' years');
    DBMS_OUTPUT.PUT_LINE('Age Category: ' || v_age_category);
    DBMS_OUTPUT.PUT_LINE('Cohort Note: ' || v_cohort_note);
END;
/

-- ============================================================================
-- TASK D1: Score to Grade Conversion using Searched CASE
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_enrollment_id   ENROLLMENTS.enrollment_id%TYPE := 5;
    v_score           ENROLLMENTS.score%TYPE;
    v_stored_grade    ENROLLMENTS.grade%TYPE;
    v_computed_grade  VARCHAR2(15);
    v_match_status    VARCHAR2(100);
BEGIN
    -- Fetch score and stored grade for enrollment_id 5
    SELECT score, grade
    INTO v_score, v_stored_grade
    FROM ENROLLMENTS
    WHERE enrollment_id = v_enrollment_id;

    -- Searched CASE statement to compute letter grade from score
    CASE
        WHEN v_score IS NULL THEN
            v_computed_grade := 'Not yet graded';
        WHEN v_score >= 90 THEN
            v_computed_grade := 'A';
        WHEN v_score >= 80 AND v_score < 90 THEN
            v_computed_grade := 'B';
        WHEN v_score >= 70 AND v_score < 80 THEN
            v_computed_grade := 'C';
        WHEN v_score >= 60 AND v_score < 70 THEN
            v_computed_grade := 'D';
        ELSE
            v_computed_grade := 'F';
    END CASE;

    -- Compare computed grade with stored grade
    IF v_stored_grade IS NULL AND v_computed_grade = 'Not yet graded' THEN
        v_match_status := 'Grade match: YES';
    ELSIF v_stored_grade = v_computed_grade THEN
        v_match_status := 'Grade match: YES';
    ELSE
        v_match_status := 'Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') || 
                          ', computed ' || v_computed_grade || ')';
    END IF;

    -- Output formatted results
    DBMS_OUTPUT.PUT_LINE('Enrollment ID: ' || v_enrollment_id);
    DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || NVL(v_stored_grade, 'NULL'));
    DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);
    DBMS_OUTPUT.PUT_LINE('Verification: ' || v_match_status);
END;
/
-- ============================================================================
-- TASK D2: Simple CASE Statement and Budget CASE Expression
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_dept_name      DEPARTMENTS.department_name%TYPE := 'Computer Science';
    v_budget         DEPARTMENTS.budget%TYPE;
    v_building_code  VARCHAR2(50);
    v_budget_status  VARCHAR2(30);
BEGIN
    -- Fetch details for Computer Science department
    SELECT budget
    INTO v_budget
    FROM DEPARTMENTS
    WHERE department_name = v_dept_name;

    -- Simple CASE statement to assign building code based on department name
    CASE v_dept_name
        WHEN 'Computer Science' THEN
            v_building_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics' THEN
            v_building_code := 'BLD-MT | Science Wing';
        WHEN 'Business' THEN
            v_building_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering' THEN
            v_building_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology' THEN
            v_building_code := 'BLD-PS | Humanities Wing';
        ELSE
            v_building_code := 'BLD-GN | General Wing';
    END CASE;

    -- CASE expression to evaluate budget status
    v_budget_status := CASE
        WHEN v_budget > 600000 THEN 'Well Funded'
        WHEN v_budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    -- Output formatted details
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_budget, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

-- ============================================================================
-- TASK D3: Job Title Rank and Promotion Eligibility
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_emp_id            EMPLOYEES.employee_id%TYPE := 14;
    v_first_name        EMPLOYEES.first_name%TYPE;
    v_last_name         EMPLOYEES.last_name%TYPE;
    v_job_title         EMPLOYEES.job_title%TYPE;
    v_salary            EMPLOYEES.salary%TYPE;
    
    v_rank_num          NUMBER;
    v_rank_title        VARCHAR2(50);
    v_promotion_status  VARCHAR2(100);
BEGIN
    -- Fetch employee details for ID 14 (Nina)
    SELECT first_name, last_name, job_title, salary
    INTO v_first_name, v_last_name, v_job_title, v_salary
    FROM EMPLOYEES
    WHERE employee_id = v_emp_id;

    -- Searched CASE statement to determine academic/staff rank
    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank_num := 1;
            v_rank_title := 'Senior Academic';
        WHEN v_job_title = 'Associate Professor' THEN
            v_rank_num := 2;
            v_rank_title := 'Mid Academic';
        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank_num := 3;
            v_rank_title := 'Junior Academic';
        WHEN v_job_title LIKE '%Developer%' OR v_job_title LIKE '%Engineer%' THEN
            v_rank_num := 4;
            v_rank_title := 'Technical Staff';
        WHEN v_job_title LIKE '%Admin%' OR v_job_title LIKE '%Coordinator%' THEN
            v_rank_num := 5;
            v_rank_title := 'Administrative Staff';
        ELSE
            v_rank_num := 6;
            v_rank_title := 'General Staff';
    END CASE;

    -- IF statement to evaluate promotion eligibility (Rank 2 or better AND salary < 100,000)
    IF v_rank_num <= 2 AND v_salary < 100000 THEN
        v_promotion_status := 'Promotion eligible';
    ELSE
        v_promotion_status := 'Not eligible for promotion yet';
    END IF;

    -- Output formatted employee results
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_salary, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Promotion Status: ' || v_promotion_status);
END;
/

-- ============================================================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    -- Constants and tracking variables
    c_cost_per_credit CONSTANT NUMBER := 150000;
    
    v_curr_course_id  COURSES.course_id%TYPE := 101;
    v_course_name     COURSES.course_name%TYPE;
    v_credits         COURSES.credits%TYPE;
    
    v_total_credits   NUMBER := 0;
    v_total_tuition   NUMBER := 0;
    v_avg_cost_credit NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- TUITION FEE CALCULATOR (BASIC LOOP) ---');

    LOOP
        -- Fetch course name and credits for current course ID
        SELECT course_name, credits
        INTO v_course_name, v_credits
        FROM COURSES
        WHERE course_id = v_curr_course_id;

        -- Accumulate running totals
        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_credits * c_cost_per_credit;

        -- Print iteration breakdown
        DBMS_OUTPUT.PUT_LINE('Course ID: ' || v_curr_course_id || 
                            ' | Name: ' || v_course_name || 
                            ' | Credits: ' || v_credits || 
                            ' | Running Credits: ' || v_total_credits || 
                            ' | Running Tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999.00'));

        -- Exit loop condition: exit when total credits reach 15 or more
        EXIT WHEN v_total_credits >= 15;

        -- Increment course ID for next iteration
        v_curr_course_id := v_curr_course_id + 1;
    END LOOP;

    -- Calculate average cost per credit
    v_avg_cost_credit := v_total_tuition / v_total_credits;

    -- Output final summary totals
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Average Cost Per Credit: RWF ' || TO_CHAR(v_avg_cost_credit, 'FM999,999,999.00'));
END;
/
-- ============================================================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    -- Explicit cursor to select employees in Computer Science
    CURSOR c_cs_emps IS
        SELECT first_name, last_name, salary
        FROM EMPLOYEES
        WHERE department = 'Computer Science';
        
    v_emp_rec           c_cs_emps%ROWTYPE;
    
    -- Summary counters and accumulators
    v_total_emps        NUMBER := 0;
    v_total_salary      NUMBER := 0;
    v_avg_salary        NUMBER := 0;
    v_high_earners      NUMBER := 0;
    v_low_earners       NUMBER := 0;
    
    -- Tracking highest paid employee
    v_highest_name      VARCHAR2(100) := 'N/A';
    v_highest_salary    NUMBER := 0;
BEGIN
    -- Open explicit cursor
    OPEN c_cs_emps;
    
    -- Initial fetch before entering the WHILE loop
    FETCH c_cs_emps INTO v_emp_rec;
    
    -- WHILE loop continues as long as a row was found
    WHILE c_cs_emps%FOUND LOOP
        v_total_emps := v_total_emps + 1;
        v_total_salary := v_total_salary + v_emp_rec.salary;
        
        -- Count high earners (> 75,000)
        IF v_emp_rec.salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;
        
        -- Count low earners (< 65,000)
        IF v_emp_rec.salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;
        
        -- Track highest paid employee
        IF v_emp_rec.salary > v_highest_salary THEN
            v_highest_salary := v_emp_rec.salary;
            v_highest_name := v_emp_rec.first_name || ' ' || v_emp_rec.last_name;
        END IF;
        
        -- Fetch next row for loop condition check
        FETCH c_cs_emps INTO v_emp_rec;
    END LOOP;
    
    -- Close cursor after processing
    CLOSE c_cs_emps;
    
    -- Compute average salary if employees exist
    IF v_total_emps > 0 THEN
        v_avg_salary := v_total_salary / v_total_emps;
    END IF;

    -- Output formatted summary report
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_emps);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_avg_salary, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' - RWF ' || TO_CHAR(v_highest_salary, 'FM999,999,999.00'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/ 

-- ============================================================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    v_first_name       STUDENTS.first_name%TYPE;
    v_last_name        STUDENTS.last_name%TYPE;
    v_gpa              STUDENTS.gpa%TYPE;
    v_enroll_count     NUMBER;
    
    v_perf_label       VARCHAR2(30);
    v_load_label       VARCHAR2(30);
    
    v_total_students   NUMBER := 0;
    
    -- Summary counter variables for performance categories
    v_count_summa      NUMBER := 0;
    v_count_magna      NUMBER := 0;
    v_count_cum_laude  NUMBER := 0;
    v_count_satis      NUMBER := 0;
    v_count_probation  NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- ACADEMIC PERFORMANCE TABLE ---');

    -- Numeric FOR loop iterating through student IDs 1001 to 1010
    FOR i IN 1001..1010 LOOP
        BEGIN
            -- Fetch student name and GPA
            SELECT first_name, last_name, gpa
            INTO v_first_name, v_last_name, v_gpa
            FROM STUDENTS
            WHERE student_id = i;

            -- Count enrollments for current student
            SELECT COUNT(*)
            INTO v_enroll_count
            FROM ENROLLMENTS
            WHERE student_id = i;

            -- Evaluative CASE statement 1: Performance Label based on GPA
            CASE
                WHEN v_gpa >= 3.9 THEN
                    v_perf_label := 'Summa Cum Laude';
                    v_count_summa := v_count_summa + 1;
                WHEN v_gpa >= 3.7 AND v_gpa < 3.9 THEN
                    v_perf_label := 'Magna Cum Laude';
                    v_count_magna := v_count_magna + 1;
                WHEN v_gpa >= 3.5 AND v_gpa < 3.7 THEN
                    v_perf_label := 'Cum Laude';
                    v_count_cum_laude := v_count_cum_laude + 1;
                WHEN v_gpa >= 3.0 AND v_gpa < 3.5 THEN
                    v_perf_label := 'Satisfactory';
                    v_count_satis := v_count_satis + 1;
                ELSE
                    v_perf_label := 'Probation';
                    v_count_probation := v_count_probation + 1;
            END CASE;

            -- Evaluative CASE statement 2: Course Load based on enrollment count
            CASE
                WHEN v_enroll_count <= 1 THEN
                    v_load_label := 'Under-enrolled';
                WHEN v_enroll_count BETWEEN 2 AND 3 THEN
                    v_load_label := 'Normal Load';
                ELSE
                    v_load_label := 'Full Load';
            END CASE;

            v_total_students := v_total_students + 1;

            -- Format per row output
            DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first_name || ' ' || v_last_name || 
                                ' | GPA:' || TO_CHAR(v_gpa, 'FM9.09') || 
                                ' | ' || v_perf_label || 
                                ' | ' || v_load_label);

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;
    END LOOP;

    -- Output summary counts
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Processed: ' || v_total_students);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_count_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_count_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_count_cum_laude);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_count_satis);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_count_probation);
END;
/
-- ============================================================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
DECLARE
    -- Step 1 Variables
    v_emp_rec            EMPLOYEES%ROWTYPE;
    v_years_service      NUMBER;
    v_service_status     VARCHAR2(30);

    -- Step 2 Variables
    v_pay_grade          NUMBER;
    v_raise_status       VARCHAR2(30);
    v_proposed_salary    NUMBER;

    -- Step 3 Variables
    v_colleague_count    NUMBER := 0;
    v_dept_max_salary    NUMBER := 0;
    v_earning_more_count NUMBER := 0;

/* 
   PAY GRADE RANGES:
   Grade 1: Salary < 60,000
   Grade 2: Salary 60,000 to 74,999.99
   Grade 3: Salary 75,000 to 89,999.99
   Grade 4: Salary 90,000 to 104,999.99
   Grade 5: Salary >= 105,000
*/
BEGIN
    -- STEP 1: Profile & Service Calculation
    SELECT *
    INTO v_emp_rec
    FROM EMPLOYEES
    WHERE employee_id = 5;

    v_years_service := ROUND(MONTHS_BETWEEN(SYSDATE, v_emp_rec.hire_date) / 12, 1);

    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service BETWEEN 2 AND 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- STEP 2: Salary Analysis & Raise Eligibility
    CASE
        WHEN v_emp_rec.salary < 60000 THEN
            v_pay_grade := 1;
        WHEN v_emp_rec.salary BETWEEN 60000 AND 74999.99 THEN
            v_pay_grade := 2;
        WHEN v_emp_rec.salary BETWEEN 75000 AND 89999.99 THEN
            v_pay_grade := 3;
        WHEN v_emp_rec.salary BETWEEN 90000 AND 104999.99 THEN
            v_pay_grade := 4;
        ELSE
            v_pay_grade := 5;
    END CASE;

    IF v_years_service > 3 AND v_emp_rec.salary < 85000 THEN
        v_raise_status    := 'Raise recommended';
        v_proposed_salary := v_emp_rec.salary * 1.10;
    ELSE
        v_raise_status    := 'No raise due';
        v_proposed_salary := v_emp_rec.salary;
    END IF;

    -- STEP 3: Department Summary via Cursor FOR Loop
    FOR dept_emp IN (
        SELECT employee_id, salary
        FROM EMPLOYEES
        WHERE department = v_emp_rec.department
    ) LOOP
        -- Track maximum salary in department
        IF dept_emp.salary > v_dept_max_salary THEN
            v_dept_max_salary := dept_emp.salary;
        END IF;

        -- Process colleagues (excluding Tom himself)
        IF dept_emp.employee_id != v_emp_rec.employee_id THEN
            v_colleague_count := v_colleague_count + 1;
            
            IF dept_emp.salary > v_emp_rec.salary THEN
                v_earning_more_count := v_earning_more_count + 1;
            END IF;
        END IF;
    END LOOP;

    -- STEP 4: Formatted Report Output
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp_rec.first_name || ' ' || v_emp_rec.last_name || 
                         ' (ID: ' || v_emp_rec.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp_rec.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp_rec.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp_rec.hire_date, 'DD-MON-YY') || 
                         ' | Years of Service: ' || TO_CHAR(v_years_service, 'FM90.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_emp_rec.salary, '999,999')) || 
                         ' | Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TRIM(TO_CHAR(v_proposed_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleague_count);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_dept_max_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more_count);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- ============================================================================
-- TASK G1: Plain SQL Department Salary Aggregation
-- Student: Umwali Karima Belyse  ID: 28963
-- ============================================================================
SELECT 
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS average_salary,
    COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners_above_75k,
    COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners_below_65k,
    MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK LAST ORDER BY salary) AS highest_paid_name,
    MAX(salary) AS highest_paid_salary
FROM EMPLOYEES
WHERE department = 'Computer Science';