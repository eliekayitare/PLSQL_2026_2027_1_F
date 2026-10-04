SET SERVEROUTPUT ON;

-- ===========================================
-- SECTION A: SQL RECAP
-- ===========================================

-- ===========================================
-- TASK A1(a): Department Aggregates
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - I select department details (name and location) from the DEPARTMENTS table.
  - A LEFT JOIN is used with EMPLOYEES so departments with 0 employees still appear in the output[cite: 26].
  - COUNT(DISTINCT e.employee_id) counts employees per department without duplicating[cite: 26].
  - SUM and AVG aggregate employee salaries per department, wrapped with NVL/ROUND for clean output[cite: 26].
  - A correlated subquery calculates course counts per department to prevent Cartesian duplicate joins[cite: 26].
  - Results are grouped by department attributes and sorted by total salary bill descending[cite: 26].
*/
SELECT 
    d.department_name,
    d.location,
    COUNT(DISTINCT e.employee_id) AS num_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    ROUND(NVL(AVG(e.salary), 0), 2) AS avg_salary,
    (
        SELECT COUNT(*) 
        FROM COURSES c 
        WHERE c.department = d.department_name
    ) AS num_courses
FROM DEPARTMENTS d
LEFT JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1(b): Over-Budget Departments
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - I JOIN DEPARTMENTS with EMPLOYEES on department name[cite: 26].
  - SUM(e.salary) calculates the total salary bill per department[cite: 26].
  - GROUP BY aggregates data per department name and budget[cite: 26].
  - HAVING SUM(e.salary) > d.budget filters out departments that are within budget[cite: 26].
*/
SELECT 
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    (SUM(e.salary) - d.budget) AS over_budget_amount
FROM DEPARTMENTS d
JOIN EMPLOYEES e 
    ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


-- ===========================================
-- SECTION B: VARIABLES, %TYPE, %ROWTYPE & DBMS_OUTPUT
-- ===========================================

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - I declare variables for course name, credits, start date, and a boolean flag.
  - v_is_heavy evaluates whether credits >= 3[cite: 26].
  - Since DBMS_OUTPUT cannot print BOOLEAN types directly, an IF statement converts 
    the boolean value into a readable string ('TRUE' or 'FALSE') before outputting.
*/
DECLARE
    v_course_name   VARCHAR2(100) := 'Database Management Systems';
    v_credits       NUMBER(1) := 4;
    v_start_date    DATE := DATE '2024-09-01';
    v_is_heavy      BOOLEAN;
    v_heavy_text    VARCHAR2(10);
BEGIN
    -- Evaluate boolean logic
    v_is_heavy := (v_credits >= 3);
    
    -- Convert boolean to text for output
    IF v_is_heavy THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;
    
    -- Display formatted output
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name || 
                         ' Credits: ' || v_credits || 
                         ' Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY') || 
                         ' Heavy Course: ' || v_heavy_text);
END;
/

-- ===========================================
-- TASK B2: Course Details with %TYPE
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - I use %TYPE anchor declarations so variable data types dynamically match the COURSES table schema.
  - SELECT INTO fetches columns for course_id 110 into our declared variables.
  - An IF condition checks if max_students <= 25 and prints a notification if true.
*/
DECLARE
    v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
    -- Fetch record from database
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM COURSES
    WHERE course_id = 110;

    -- Print course details
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

    -- Check seat capacity condition
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- ===========================================
-- TASK B3: Employee Record with %ROWTYPE
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - v_emp uses employees%ROWTYPE to hold an entire table row structure.
  - SELECT * INTO loads the complete row for employee_id 22 (Amy).
  - EXTRACT(YEAR FROM hire_date) isolates her hire year.
  - MONTHS_BETWEEN and TRUNC derive the exact complete years worked up to today.
*/
DECLARE
    v_emp employees%ROWTYPE;
    v_hire_year NUMBER;
    v_years_worked NUMBER;
BEGIN
    -- Fetch full employee row
    SELECT * INTO v_emp
    FROM EMPLOYEES
    WHERE employee_id = 22;

    -- Date logic calculations
    v_hire_year := EXTRACT(YEAR FROM v_emp.hire_date);
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

    -- Print output
    DBMS_OUTPUT.PUT_LINE('Full Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || v_hire_year);
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || v_years_worked);
END;
/


-- ===========================================
-- SECTION C: IF / ELSIF / ELSE CONDITIONS
-- ===========================================

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Fetches employee_id 1 into a %ROWTYPE record[cite: 26].
  - Evaluates commission_pct and salary using IF/ELSIF/ELSE branching rules.
  - Calculates potential total earnings using NVL to handle NULL commission percentages safely.
*/
DECLARE
    v_emp employees%ROWTYPE;
    v_total_earnings NUMBER;
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 1;

    -- Evaluate multi-tier condition logic
    IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;

    -- Calculate total earnings including potential commission
    v_total_earnings := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: ' || v_total_earnings);
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Queries max capacity for course 103 and counts active enrollments.
  - Uses IF/ELSIF branching to categorize capacity utilization into 4 tiers.
  - Displays course name, capacity, active enrollment, and availability status.
*/
DECLARE
    v_course_name courses.course_name%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_status VARCHAR2(50);
BEGIN
    SELECT course_name, max_students INTO v_course_name, v_max_students
    FROM COURSES WHERE course_id = 103;

    SELECT COUNT(*) INTO v_enrolled
    FROM ENROLLMENTS WHERE course_id = 103;

    -- Availability threshold branching
    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled BETWEEN v_max_students * 0.5 AND v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled > v_max_students * 0.8 AND v_enrolled < v_max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Fetches student date_of_birth and enrollment_date for student_id 1020.
  - Calculates age in whole years using TRUNC(MONTHS_BETWEEN(...) / 12).
  - Evaluates age categories (Minor, Traditional, Mature)[cite: 26].
  - A separate IF statement evaluates whether the enrollment cohort year was 2023.
*/
DECLARE
    v_dob students.date_of_birth%TYPE;
    v_enroll_date students.enrollment_date%TYPE;
    v_age NUMBER;
BEGIN
    SELECT date_of_birth, enrollment_date INTO v_dob, v_enroll_date
    FROM STUDENTS WHERE student_id = 1020;

    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

    -- Age classification logic
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age BETWEEN 18 AND 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;

    -- Cohort year classification
    IF EXTRACT(YEAR FROM v_enroll_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enroll_date));
    END IF;
END;
/


-- ===========================================
-- SECTION D: CASE STATEMENTS AND EXPRESSIONS
-- ===========================================

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Queries score and stored grade from ENROLLMENTS for enrollment_id 5.
  - A searched CASE statement evaluates numerical ranges to calculate a letter grade.
  - Compares computed grade against the database stored grade and prints match results.
*/
DECLARE
    v_score enrollments.score%TYPE;
    v_stored_grade enrollments.grade%TYPE;
    v_computed_grade VARCHAR2(2);
BEGIN
    SELECT score, grade INTO v_score, v_stored_grade
    FROM ENROLLMENTS WHERE enrollment_id = 5;

    -- Searched CASE statement
    CASE 
        WHEN v_score IS NULL THEN v_computed_grade := 'Not yet graded';
        WHEN v_score >= 90 THEN v_computed_grade := 'A';
        WHEN v_score >= 80 THEN v_computed_grade := 'B';
        WHEN v_score >= 70 THEN v_computed_grade := 'C';
        WHEN v_score >= 60 THEN v_computed_grade := 'D';
        ELSE v_computed_grade := 'F';
    END CASE;

    -- Verification logic
    IF NVL(v_stored_grade, 'N/A') = v_computed_grade THEN
        DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored_grade, 'NULL') || ', computed ' || v_computed_grade || ')');
    END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Fetches department row for 'Computer Science'[cite: 26].
  - Uses a simple CASE statement on department_name to assign exact building codes.
  - Uses an inline searched CASE expression to derive budget funding classification.
*/
DECLARE
    v_dept departments%ROWTYPE;
    v_building_code VARCHAR2(100);
    v_budget_status VARCHAR2(50);
BEGIN
    SELECT * INTO v_dept FROM DEPARTMENTS WHERE department_name = 'Computer Science';

    -- Simple CASE statement
    CASE v_dept.department_name
        WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
        WHEN 'Mathematics' THEN v_building_code := 'BLD-MT | Science Wing';
        WHEN 'Business' THEN v_building_code := 'BLD-BS | Commerce Wing';
        WHEN 'Engineering' THEN v_building_code := 'BLD-EN | Technical Wing';
        WHEN 'Psychology' THEN v_building_code := 'BLD-PS | Humanities Wing';
        ELSE v_building_code := 'BLD-GN | General Wing';
    END CASE;

    -- Inline CASE expression for budget
    v_budget_status := CASE 
        WHEN v_dept.budget > 600000 THEN 'Well Funded'
        WHEN v_dept.budget BETWEEN 400000 AND 600000 THEN 'Adequately Funded'
        ELSE 'Underfunded'
    END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
    DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Loads employee_id 14 (Nina)[cite: 26].
  - Uses a searched CASE statement using string matching (LIKE) on job_title to set rank number and rank title.
  - An IF statement checks promotion eligibility criteria (Rank <= 2 AND salary < 100,000).
*/
DECLARE
    v_emp employees%ROWTYPE;
    v_rank_num NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 14;

    -- Searched CASE with pattern matching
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

    DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank_num);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);

    -- Promotion evaluation
    IF v_rank_num <= 2 AND v_emp.salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/


-- ===========================================
-- SECTION E: LOOPS
-- ===========================================

-- ===========================================
-- TASK E1: Tuition Fee Calculator (Basic LOOP)
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Declares a constant tuition rate of 150,000 RWF per credit.
  - Uses a basic LOOP (LOOP ... EXIT WHEN ... END LOOP) starting from course_id 101.
  - Accumulates total credits and tuition[cite: 26].
  - Exits when cumulative credits reach or exceed 15[cite: 26].
  - Outputs summary statistics and average cost per credit after loop termination.
*/
DECLARE
    c_rate CONSTANT NUMBER := 150000;
    v_curr_id NUMBER := 101;
    v_course_name courses.course_name%TYPE;
    v_credits courses.credits%TYPE;
    v_total_credits NUMBER := 0;
    v_total_tuition NUMBER := 0;
BEGIN
    LOOP
        SELECT course_name, credits INTO v_course_name, v_credits
        FROM COURSES WHERE course_id = v_curr_id;

        v_total_credits := v_total_credits + v_credits;
        v_total_tuition := v_total_tuition + (v_credits * c_rate);

        DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ') | Total: ' || 
                             v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));

        EXIT WHEN v_total_credits >= 15;
        v_curr_id := v_curr_id + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Final Total Credits: ' || v_total_credits);
    DBMS_OUTPUT.PUT_LINE('Final Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' || TO_CHAR(v_total_tuition / v_total_credits, '999,999.00'));
END;
/

-- ===========================================
-- TASK E2: Department Salary Report (WHILE Loop)
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Declares an explicit cursor c_cs_emp to query all Computer Science staff.
  - Uses a WHILE c_cs_emp%FOUND loop to process rows one by one[cite: 26].
  - Accumulates total salaries, counts high earners (>75k) and low earners (<65k), and tracks highest earner.
  - Prints summary report matching the figures from Task A1(a).
*/
DECLARE
    CURSOR c_cs_emp IS 
        SELECT first_name, last_name, salary 
        FROM EMPLOYEES 
        WHERE department = 'Computer Science';
    
    v_rec c_cs_emp%ROWTYPE;
    v_total_emp NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;
    v_highest_name VARCHAR2(100);
    v_highest_salary NUMBER := 0;
BEGIN
    OPEN c_cs_emp;
    FETCH c_cs_emp INTO v_rec;

    WHILE c_cs_emp%FOUND LOOP
        v_total_emp := v_total_emp + 1;
        v_total_salary := v_total_salary + v_rec.salary;

        IF v_rec.salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;

        IF v_rec.salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;

        IF v_rec.salary > v_highest_salary THEN
            v_highest_salary := v_rec.salary;
            v_highest_name := v_rec.first_name || ' ' || v_rec.last_name;
        END IF;

        FETCH c_cs_emp INTO v_rec;
    END LOOP;
    CLOSE c_cs_emp;

    -- Output formatted report
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_emp);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total_salary / NVL(NULLIF(v_total_emp,0),1), '999,999.00'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' - RWF ' || TO_CHAR(v_highest_salary, '999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: Academic Performance Table (FOR Loop)
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Uses a numeric FOR loop (FOR i IN 1001..1010) to iterate through student IDs 1001 to 1010.
  - SELECT INTO fetches each student's combined full name and GPA from the STUDENTS table.
  - A subquery counts active course enrollments for the student from the ENROLLMENTS table.
  - The first searched CASE statement classifies the student's academic standing based on GPA thresholds 
    (Summa Cum Laude, Magna Cum Laude, Cum Laude, Satisfactory, Probation) and increments the respective tally counter.
  - The second searched CASE statement classifies the course load based on enrollment count 
    (Under-enrolled, Normal Load, Full Load).
  - DBMS_OUTPUT.PUT_LINE outputs a formatted line for each student using RPAD and TO_CHAR.
  - Uses END LOOP; to properly terminate the FOR loop[cite: 27].
  - Finally, prints summary statistics including total students processed and counts per performance category.
*/
DECLARE
    v_name         VARCHAR2(100);
    v_gpa          students.gpa%TYPE;
    v_enroll_cnt   NUMBER;
    v_perf_label   VARCHAR2(20);
    v_load_label   VARCHAR2(20);
    v_printed_cnt  NUMBER := 0;
    
    v_summa NUMBER := 0;
    v_magna NUMBER := 0;
    v_cum   NUMBER := 0;
    v_sat   NUMBER := 0;
    v_prob  NUMBER := 0;
BEGIN
    FOR i IN 1001..1010 LOOP
        SELECT first_name || ' ' || last_name, gpa INTO v_name, v_gpa
        FROM STUDENTS WHERE student_id = i;

        SELECT COUNT(*) INTO v_enroll_cnt
        FROM ENROLLMENTS WHERE student_id = i;

        -- CASE 1: Performance Label & Category Counter
        CASE 
            WHEN v_gpa >= 3.9 THEN v_perf_label := 'Summa Cum Laude'; v_summa := v_summa + 1;
            WHEN v_gpa >= 3.7 THEN v_perf_label := 'Magna Cum Laude'; v_magna := v_magna + 1;
            WHEN v_gpa >= 3.5 THEN v_perf_label := 'Cum Laude';       v_cum   := v_cum + 1;
            WHEN v_gpa >= 3.0 THEN v_perf_label := 'Satisfactory';    v_sat   := v_sat + 1;
            ELSE                   v_perf_label := 'Probation';       v_prob  := v_prob + 1;
        END CASE;

        -- CASE 2: Course Load Classification
        CASE 
            WHEN v_enroll_cnt <= 1 THEN v_load_label := 'Under-enrolled';
            WHEN v_enroll_cnt <= 3 THEN v_load_label := 'Normal Load';
            ELSE                        v_load_label := 'Full Load';
        END CASE;

        -- Print student summary row
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || RPAD(v_name, 15) || ' | GPA:' || TO_CHAR(v_gpa, '0.0') || 
                             ' | ' || RPAD(v_perf_label, 18) || ' | ' || v_load_label);
        v_printed_cnt := v_printed_cnt + 1;
    END LOOP;

    -- Print aggregate summary tallies
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Total Students Processed: ' || v_printed_cnt);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa || ' | Magna Cum Laude: ' || v_magna || 
                         ' | Cum Laude: ' || v_cum || ' | Satisfactory: ' || v_sat || ' | Probation: ' || v_prob);
END;
/

-- ===========================================
-- SECTION F: COMBINED CHALLENGE
-- ===========================================

-- ===========================================
-- TASK F1: Combined Employee Profile Report
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - Step 1: Loads employee_id 5 (Tom) into %ROWTYPE, derives years of service, and classifies service tenure.
  - Step 2: Assigns pay grade 1 to 5 using salary ranges via CASE[cite: 26].
            (Grade 1: <60k, Grade 2: 60k-74.9k, Grade 3: 75k-89.9k, Grade 4: 90k-104.9k, Grade 5: >=105k).
            Checks raise eligibility (>3 years service & salary <85k) and calculates 10% raise.
  - Step 3: Uses a cursor FOR loop over department colleagues to count colleagues, highest department salary, 
            and how many colleagues earn more than Tom.
  - Step 4: Outputs the complete formatted report with standard thousands-separated currency formatting.
*/
DECLARE
    -- Step 1 Variables
    v_emp employees%ROWTYPE;
    v_years_service NUMBER;
    v_service_status VARCHAR2(20);

    -- Step 2 Variables
    v_pay_grade NUMBER;
    v_raise_status VARCHAR2(30);
    v_proposed_salary NUMBER;

    -- Step 3 Variables
    v_colleague_count NUMBER := 0;
    v_max_dept_salary NUMBER := 0;
    v_earns_more_count NUMBER := 0;
BEGIN
    -- Step 1: Fetch and Service Calculation
    SELECT * INTO v_emp FROM EMPLOYEES WHERE employee_id = 5;
    v_years_service := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

    IF v_years_service < 2 THEN
        v_service_status := 'Probationary';
    ELSIF v_years_service BETWEEN 2 AND 5 THEN
        v_service_status := 'Confirmed';
    ELSE
        v_service_status := 'Senior Staff';
    END IF;

    -- Step 2: Salary Analysis and Custom Pay Grade Mapping
    CASE 
        WHEN v_emp.salary < 60000 THEN v_pay_grade := 1;
        WHEN v_emp.salary < 75000 THEN v_pay_grade := 2;
        WHEN v_emp.salary < 90000 THEN v_pay_grade := 3;
        WHEN v_emp.salary < 105000 THEN v_pay_grade := 4;
        ELSE v_pay_grade := 5;
    END CASE;

    IF v_years_service > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed_salary := v_emp.salary * 1.10;
    ELSE
        v_raise_status := 'No raise due';
        v_proposed_salary := v_emp.salary;
    END IF;

    -- Step 3: Cursor FOR Loop for Department Aggregates
    FOR col IN (SELECT employee_id, salary FROM EMPLOYEES WHERE department = v_emp.department) LOOP
        IF col.employee_id != v_emp.employee_id THEN
            v_colleague_count := v_colleague_count + 1;
            IF col.salary > v_emp.salary THEN
                v_earns_more_count := v_earns_more_count + 1;
            END IF;
        END IF;
        
        IF col.salary > v_max_dept_salary THEN
            v_max_dept_salary := col.salary;
        END IF;
    END LOOP;

    -- Step 4: Formatted Report Output
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('    EMPLOYEE PROFILE REPORT    ');
    DBMS_OUTPUT.PUT_LINE('    AUCA Staff Records System ');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years_service, 'FM990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TRIM(TO_CHAR(v_emp.salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Pay Grade: ' || v_pay_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TRIM(TO_CHAR(v_proposed_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleague_count);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TRIM(TO_CHAR(v_max_dept_salary, '999,999')));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earns_more_count);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/


-- ===========================================
-- SECTION G: SQL VERIFICATION
-- ===========================================

-- ===========================================
-- TASK G1: Plain SQL Department Summary
-- Student: Iradukunda Diane | ID: 20251SEN123
-- ===========================================
/*
  EXPLANATION OF THE CODE:
  - I used conditional aggregation COUNT(CASE WHEN ...) to count high and low earners in a single query pass.
  - Used standard SQL aggregate functions (COUNT, SUM, AVG, MAX) for Computer Science department staff.
  - Analytical KEEP (DENSE_RANK LAST ORDER BY salary) returns the exact full name of the top-earning employee.
*/
SELECT 
    COUNT(*) AS total_employees,
    SUM(salary) AS total_salary_bill,
    ROUND(AVG(salary), 2) AS avg_salary,
    COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
    COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
    MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK LAST ORDER BY salary) AS highest_paid_name,
    MAX(salary) AS highest_salary
FROM EMPLOYEES
WHERE department = 'Computer Science';
