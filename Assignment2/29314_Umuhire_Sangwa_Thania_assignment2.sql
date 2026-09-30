
SET SERVEROUTPUT ON;

-- ===========================================
-- TASK A1(a): Department overview
-- Student: Umuhire Sangwa Thania  | ID: 29314
-- ===========================================
-- Goal: one row per department with employee stats and a course count.
-- LEFT JOIN from departments to employees keeps departments that have no
-- employees (an inner join would drop them).
-- COUNT(e.employee_id) counts only real matched employees; it gives 0 when
-- there is no match (COUNT(*) would wrongly give 1).
-- NVL replaces NULL (SUM/AVG of nothing) with 0, as the task requires.
-- The course count is a correlated subquery: it runs once per department row
-- using that row's name, so it cannot multiply the employee rows.

SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)                 AS num_employees,       
       NVL(SUM(e.salary), 0)                AS total_salary_bill,   
       NVL(ROUND(AVG(e.salary), 2), 0)      AS avg_salary,          
       (SELECT COUNT(*)
        FROM   courses c
        WHERE  c.department = d.department_name) AS num_courses     
FROM   departments d
LEFT   JOIN employees e ON e.department = d.department_name         
GROUP  BY d.department_id, d.department_name, d.location            
ORDER  BY total_salary_bill DESC  ;                                   

-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: Umuhire Sangwa Thania  | ID: 29314
-- ===========================================
-- Goal: only departments whose total salaries exceed their budget.
-- GROUP BY builds one salary total per department.
-- HAVING filters those totals. WHERE cannot do this because WHERE runs
-- before grouping, when the totals do not exist yet.
-- d.budget is in GROUP BY so it can be used in SELECT and HAVING.
-- This may return 0 rows if no department is over budget; that is a valid result.

SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bill,     
       SUM(e.salary) - d.budget AS amount_over_budget     
FROM   departments d
JOIN   employees e ON e.department = d.department_name    
GROUP  BY d.department_id, d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;                          

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: declare four variables of different types and print them.
-- A comparison returns a BOOLEAN, so its result can be assigned directly.
-- TRUE when credits are 3 or more, FALSE otherwise.
-- || joins text together. PUT_LINE prints one line of text.
-- TO_CHAR sets how the date is shown (DD-MON-YY gives 01-SEP-24)
-- PUT_LINE cannot print a BOOLEAN, so a CASE expression converts it to text

DECLARE
  v_course_name    VARCHAR2(100) := 'Database Management Systems'; 
  v_credits        NUMBER(1)     := 4;                           
  v_semester_start DATE          := DATE '2024-09-01';            
  v_heavy          BOOLEAN;                                       
BEGIN
 
  v_heavy := (v_credits >= 3);

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);            
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: read one course row into variables and print it.
-- %TYPE copies the data type of a column, so each variable always fits
-- the column it will receive (no guessing sizes or types).
-- SELECT INTO copies column values into variables, in the same order.
-- It must return exactly one row (course_id is the primary key, so it does).
-- Print the warning only when the course has 25 or fewer seats

DECLARE
 
  v_name       courses.course_name%TYPE;  
  v_instructor courses.instructor%TYPE;     
  v_credits    courses.credits%TYPE;        
  v_max        courses.max_students%TYPE; 
  
BEGIN
 
  SELECT course_name, instructor, credits, max_students
  INTO   v_name, v_instructor, v_credits, v_max
  FROM   courses
  WHERE  course_id = 110;                   

  DBMS_OUTPUT.PUT_LINE('Course: '       || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: '   || v_instructor);
  DBMS_OUTPUT.PUT_LINE('Credits: '      || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Umuhire Sangwa Thania| ID: 29314
-- ===========================================
-- Goal: fetch a whole employee row into one variable and use its columns.
-- %ROWTYPE gives one variable with a field for every column of EMPLOYEES.
-- A column is read as v_emp.column_name.
-- SELECT * INTO fills every field of v_emp from the matching row
-- EXTRACT pulls just the year out of a DATE
-- MONTHS_BETWEEN gives months worked; dividing by 12 gives years;
-- TRUNC removes the fraction so only COMPLETE years are counted.
-- 'FM999,999,999' adds thousands separators; FM removes padding spaces

DECLARE
  v_emp        employees%ROWTYPE;
  v_hire_year  NUMBER;    
  v_years      NUMBER;    
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;   
  v_hire_year := EXTRACT(YEAR FROM v_emp.hire_date);
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: '  || v_hire_year);
  DBMS_OUTPUT.PUT_LINE('Complete Years of Service: ' || v_years);
END;
/

-- ===========================================
-- TASK C1: Employee Commission Checker (IF/ELSIF/ELSE)
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: print exactly one message based on commission and salary.
-- Conditions are checked from top to bottom; the FIRST true one runs
-- and the rest are skipped, so exactly one message is printed.
-- Default when none of the conditions matched
-- NVL treats a NULL commission as 0. Without it, the whole calculation
-- would become NULL for employees who have no commission.

DECLARE
  v_emp      employees%ROWTYPE;   
  v_earnings NUMBER;              
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 1;   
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
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_earnings, 'FM999,999,999.00'));
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: compare current enrollment with capacity and report a status.
-- Count enrollments with SQL instead of typing a number by hand
-- Checked top to bottom, so each ELSIF already knows the earlier tests
-- failed. That is why the lower bounds do not need to be repeated

DECLARE
  v_course   courses%ROWTYPE;    
  v_enrolled NUMBER;             
  v_status   VARCHAR2(50);      
BEGIN
  SELECT * INTO v_course FROM courses WHERE course_id = 103;   
  SELECT COUNT(*) INTO v_enrolled
  FROM   enrollments
  WHERE  course_id = v_course.course_id;

  IF v_enrolled < v_course.max_students * 0.5 THEN            
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_course.max_students * 0.8 THEN        
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_course.max_students THEN               
    v_status := 'Almost full, enroll soon';
  ELSE                                                        
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: '             || v_course.course_name);
  DBMS_OUTPUT.PUT_LINE('Maximum Capacity: '   || v_course.max_students);
  DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: '             || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: work out a student's age, classify it, and note the enrollment year.
 -- Months since birth / 12 = years; TRUNC drops the part-year (whole years only)
 -- Age classification: only one of the three messages prints
DECLARE
  v_stu students%ROWTYPE;   
  v_age NUMBER;             
BEGIN
  SELECT * INTO v_stu FROM students WHERE student_id = 1020;   
  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stu.date_of_birth) / 12);

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_stu.first_name || ' ' || v_stu.last_name);
  DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN                        
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE                                           
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  IF EXTRACT(YEAR FROM v_stu.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollment_date));
  END IF;
END;
/

-- ===========================================
-- TASK D1: Score to Grade Conversion (searched CASE statement)
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: compute a letter grade from the score and compare with the stored grade.
 -- Not %TYPE on purpose: the column is VARCHAR2(2), too short for 'Not yet graded'
  -- Searched CASE: every WHEN has its own full condition; the first true one runs.
  -- The NULL test is first because comparing NULL with >= is never true, so a
  -- NULL score would othELSIF): this check is independent of the age check above,
  -- so both results are printed.erwise fall through to 'F'.
  -- NVL(..., 'NULL') lets NULL values print as text instead of blank
DECLARE
  v_stored   enrollments.grade%TYPE;   
  v_score    enrollments.score%TYPE;   
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
  FROM   enrollments
  WHERE  enrollment_id = 5;

  CASE
    WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
    WHEN v_score >= 90   THEN v_computed := 'A';
    WHEN v_score >= 80   THEN v_computed := 'B';  
    WHEN v_score >= 70   THEN v_computed := 'C';
    WHEN v_score >= 60   THEN v_computed := 'D';
    ELSE                      v_computed := 'F';   
  END CASE;   

  DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Stored grade: ' || NVL(v_stored, 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);

  IF v_stored = v_computed THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') ||
                         ', computed ' || v_computed || ')');
  END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes (simple CASE + CASE expression)
-- Student: Umuhire Sangwa Thania| ID: 29314
-- ===========================================
-- Goal: map a department name to a building code, and its budget to a status.
-- Simple CASE: ONE value (department_name) is compared against constants.
-- Use this form when you test a single value for equality.
-- CASE expression: it RETURNS a value, so it sits on the right of :=
-- (unlike the CASE statement above, which runs assignments inside it).

DECLARE
  v_dept   departments%ROWTYPE;   
  v_code   VARCHAR2(50);          
  v_status VARCHAR2(30);          
BEGIN
  SELECT * INTO v_dept FROM departments WHERE department_name = 'Computer Science';
  
  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_code := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_code := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_code := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_code := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_code := 'BLD-PS | Humanities Wing';
    ELSE                         v_code := 'BLD-GN | General Wing';   
  END CASE;
 
  v_status := CASE
                WHEN v_dept.budget > 600000  THEN 'Well Funded'
                WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'   
                ELSE 'Underfunded'                                      
              END;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_code);
  DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_status);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: assign a rank number and title from the job title, then check promotion.
-- Searched CASE, because some rules test conditions other than equality.
-- LIKE '%word%' matches titles that only CONTAIN a keyword, for example
-- 'Full Stack Developer' or 'Administrative Officer'.
-- Order matters: the exact professor titles are tested before the keywords.
-- "Rank 2 or better" means a rank NUMBER of 2 or lower (1 is the best rank)

DECLARE
  v_emp        employees%ROWTYPE;   
  v_rank       NUMBER;              
  v_rank_title VARCHAR2(30);       
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;   -- Nina

  CASE
    WHEN v_emp.job_title = 'Full Professor'      THEN v_rank := 1; v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN v_rank := 2; v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN v_rank := 3; v_rank_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%'
                                                 THEN v_rank := 4; v_rank_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%'
                                                 THEN v_rank := 5; v_rank_title := 'Administrative Staff';
    ELSE                                              v_rank := 6; v_rank_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' (' || v_rank_title || ')');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));

  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: add courses in order until total credits reach 15, printing each step.
-- basic LOOP: repeats until an EXIT statement runs
-- Fetch the current course by its id
-- Update the running totals
-- A basic LOOP has no built-in condition, so EXIT WHEN provides the stop rule:
-- leave the loop once 15 or more credits are reached.
-- After the loop: final figures
-- Average cost per credit = total tuition / total credits

DECLARE
  c_fee_per_credit CONSTANT NUMBER := 150000;        
  v_course_id      courses.course_id%TYPE := 101;    
  v_name           courses.course_name%TYPE;         
  v_credits        courses.credits%TYPE;             
  v_total_credits  NUMBER := 0;                     
  v_total_tuition  NUMBER := 0;                      
BEGIN
  LOOP   
    SELECT course_name, credits INTO v_name, v_credits
    FROM   courses
    WHERE  course_id = v_course_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_tuition := v_total_credits * c_fee_per_credit;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
                         v_total_credits || ' credits | RWF ' ||
                         TO_CHAR(v_total_tuition, 'FM999,999,999'));

    EXIT WHEN v_total_credits >= 15;

    v_course_id := v_course_id + 1;  
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total credits: ' || v_total_credits);
  DBMS_OUTPUT.PUT_LINE('Final tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
                       TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999'));
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Computer Science Salary Report
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: loop over every Computer Science employee and build a salary report.
-- Explicit cursor: a named query whose rows are fetched one at a time
-- %FOUND is TRUE while the last FETCH returned a row.
-- WHILE tests it before every pass, so the loop stops when rows run out.
-- Two independent checks, so each has its own IF (a person is only in one band)
-- Keep the largest salary and remember whose it is
-- Fetch the NEXT row at the end of each pass.
-- Forgetting this line would make the loop run forever.

DECLARE
  
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
    FROM   employees
    WHERE  department = 'Computer Science';

  v_rec        c_cs%ROWTYPE;     
  v_count      NUMBER := 0;     
  v_total      NUMBER := 0;     
  v_high       NUMBER := 0;      
  v_low        NUMBER := 0;     
  v_max_salary NUMBER := 0;     
  v_max_name   VARCHAR2(100);    
BEGIN
  OPEN c_cs;                    
  FETCH c_cs INTO v_rec;         

 
  WHILE c_cs%FOUND LOOP
    v_count := v_count + 1;                 
    v_total := v_total + v_rec.salary;      

    
    IF v_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_rec.salary < 65000 THEN v_low  := v_low  + 1; END IF;

   
   
    IF v_rec.salary > v_max_salary THEN
      v_max_salary := v_rec.salary;
      v_max_name   := v_rec.first_name || ' ' || v_rec.last_name;
    END IF;

    FETCH c_cs INTO v_rec;
  END LOOP;
  CLOSE c_cs;                    
  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  IF v_count > 0 THEN   
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total / v_count, 'FM999,999,990.00'));
  END IF;
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || TO_CHAR(v_max_salary, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: print one formatted row per student 1001-1010, then summary counts.
-- Numeric FOR loop: i is created automatically, goes 1001, 1002 ... 1010,
-- and disappears after the loop. No manual counter or EXIT is needed.
-- First CASE: performance label from GPA. Each branch also raises its own
-- counter, which is used for the summary after the loop.
-- Second CASE (expression): course load from the enrollment count
          
DECLARE
  v_name     VARCHAR2(101);         
  v_gpa      students.gpa%TYPE;      
  v_enrolled NUMBER;                 
  v_label    VARCHAR2(20);          
  v_load     VARCHAR2(20);           
  v_printed  NUMBER := 0;            
  v_summa    NUMBER := 0;            
  v_magna    NUMBER := 0;
  v_cum      NUMBER := 0;
  v_satis    NUMBER := 0;
  v_prob     NUMBER := 0;
BEGIN
 
  FOR i IN 1001 .. 1010 LOOP
    
    SELECT first_name || ' ' || last_name, gpa
    INTO   v_name, v_gpa
    FROM   students
    WHERE  student_id = i;

    SELECT COUNT(*) INTO v_enrolled
    FROM   enrollments
    WHERE  student_id = i;

    CASE
      WHEN v_gpa >= 3.9 THEN v_label := 'Summa Cum Laude'; v_summa := v_summa + 1;
      WHEN v_gpa >= 3.7 THEN v_label := 'Magna Cum Laude'; v_magna := v_magna + 1;
      WHEN v_gpa >= 3.5 THEN v_label := 'Cum Laude';       v_cum   := v_cum   + 1;
      WHEN v_gpa >= 3.0 THEN v_label := 'Satisfactory';    v_satis := v_satis + 1;
      ELSE                   v_label := 'Probation';       v_prob  := v_prob  + 1;   
    END CASE;

    v_load := CASE
                WHEN v_enrolled <= 1 THEN 'Under-enrolled'   
                WHEN v_enrolled <= 3 THEN 'Normal Load'      
                ELSE 'Full Load'                             
              END;

    v_printed := v_printed + 1;  
    DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || v_gpa ||
                         ' | ' || v_label || ' | ' || v_load);
  END LOOP;

  -- Summary after the loop
  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || v_satis);
  DBMS_OUTPUT.PUT_LINE('Probation: '       || v_prob);
END;
/

-- ===========================================
-- TASK F1: Employee Profile Report (combined challenge)
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: one block that combines %ROWTYPE, IF, CASE and a FOR loop.

DECLARE
  v_emp          employees%ROWTYPE;   
  v_years        NUMBER;              
  v_service      VARCHAR2(20);        
  v_pay_grade    NUMBER;              
  v_raise_status VARCHAR2(30);        
  v_proposed     VARCHAR2(20);       
  v_colleagues   NUMBER := 0;         
  v_dept_max     NUMBER := 0;         
  v_earn_more    NUMBER := 0;         
BEGIN
  -- STEP 1: Profile
  -- Years with the fraction kept (no TRUNC), as this step asks
   -- Classify the length of service
   
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;  
 
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN
    v_service := 'Probationary';
  ELSIF v_years <= 5 THEN               
    v_service := 'Confirmed';
  ELSE                                  
    v_service := 'Senior Staff';
  END IF;

  -- STEP 2: Salary analysis
  -- Pay grade ranges I designed (RWF):
  --   grade 1: below 50,000        grade 2: 50,000 - 64,999
  --   grade 3: 65,000 - 79,999     grade 4: 80,000 - 94,999
  --   grade 5: 95,000 and above
  
  v_pay_grade := CASE
                   WHEN v_emp.salary < 50000 THEN 1
                   WHEN v_emp.salary < 65000 THEN 2
                   WHEN v_emp.salary < 80000 THEN 3
                   WHEN v_emp.salary < 95000 THEN 4
                   ELSE 5
                 END;

  -- Raise rule: more than 3 years of service AND salary below 85,000
  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise_status := 'Raise recommended';
    v_proposed     := TO_CHAR(v_emp.salary * 1.10, 'FM999,999');  
  ELSE
    v_raise_status := 'No raise due';
    v_proposed     := 'N/A';
  END IF;

  -- STEP 3: Department summary.
  -- FOR loop over a query: Oracle opens the cursor, fetches every row into r
  -- and closes the cursor by itself.
  
  FOR r IN (SELECT employee_id, salary
            FROM   employees
            WHERE  department = v_emp.department) LOOP   -- same department as Tom
    -- Highest salary considers everyone, Tom included
    IF r.salary > v_dept_max THEN
      v_dept_max := r.salary;
    END IF;
    -- Colleagues are everyone EXCEPT Tom
    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN       
        v_earn_more := v_earn_more + 1;
      END IF;
    END IF;
  END LOOP;

  -- STEP 4: Print the report in the required layout
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                       ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  -- 'FM90.0' shows one decimal place (for example 7.0)
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM90.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||
                       ' | Pay Grade: ' || v_pay_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- ===========================================
-- TASK G1: One SQL query that reproduces the E2 report
-- Student: Umuhire Sangwa Thania | ID: 29314
-- ===========================================
-- Goal: the same figures as E2, with no PL/SQL at all.
-- COUNT(CASE WHEN ... THEN 1 END) counts only rows where the CASE returns a
-- value, because COUNT ignores NULL and the CASE gives NULL otherwise.
-- KEEP (DENSE_RANK FIRST ORDER BY salary DESC) picks the name from the row
-- with the highest salary, in the same single pass over the table.

SELECT COUNT(*)                                   AS total_employees,    
       SUM(salary)                                AS total_salary_bill,
       ROUND(AVG(salary), 2)                      AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
       MAX(salary)                                AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';