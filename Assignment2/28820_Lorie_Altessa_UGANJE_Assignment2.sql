-- INSY 8311 Database Development with PL/SQL
-- Assignment 2: PL/SQL Fundamentals (Variables, Conditions and Loops)
-- Lorie Altessa UGANJE - 28820
-- Schema: lecturer @ XEPDB1 (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS)

-- DBMS_OUTPUT only shows text when server output is switched on.
SET SERVEROUTPUT ON;

--------------------------------------SECTION A-------------------------------------------------------------

-- ===========================================
-- TASK A1(a): Department summary (plain SQL)
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- LEFT JOIN keeps every department, even one with no employees
-- (COUNT(e.employee_id) then gives 0, and NVL turns the NULL SUM/AVG into 0).
-- The course count comes from a correlated subquery that runs once per
-- department row, so it is never multiplied by the number of employees.
SELECT d.department_name,
  d.location,
  COUNT(e.employee_id) AS num_employees,
  NVL(SUM(e.salary), 0) AS total_salary_bill,
  NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,
  (SELECT COUNT(*)
   FROM courses c
   WHERE c.department = d.department_name) AS num_courses
FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1(b): Departments over budget (plain SQL)
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- GROUP BY collapses each department's employees into one row; HAVING then
-- keeps only the groups whose SUM(salary) is larger than the budget.
-- WHERE cannot be used here because SUM only exists after grouping.
-- (If no department is over budget, the query correctly returns no rows.)
SELECT d.department_name,
  d.budget,
  SUM(e.salary) AS total_salary_bill,
  SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;

--------------------------------------SECTION B-------------------------------------------------------------

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- The four variables use the exact types the task asks for.
-- The course name and credits are read from COURSES (course 102) with
-- SELECT INTO, so the values come from the table, not typed by hand.
-- A BOOLEAN cannot be passed to PUT_LINE, so a CASE expression turns it
-- into the text 'TRUE' / 'FALSE' before printing.
DECLARE
  v_course_name    VARCHAR2(100);
  v_credits        NUMBER(1);
  v_semester_start DATE := DATE '2024-09-01';
  v_heavy_course   BOOLEAN;
BEGIN
  SELECT course_name, credits
  INTO v_course_name, v_credits
  FROM courses
  WHERE course_id = 102;

  -- TRUE when the course carries 3 or more credits.
  v_heavy_course := (v_credits >= 3);

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' ||
    CASE WHEN v_heavy_course THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- Each variable is anchored to its column with %TYPE, so if a column's
-- size or type changes in the table, the block still compiles.
-- One SELECT INTO fills all four variables for course 110 (Machine Learning).
DECLARE
  v_course_name  courses.course_name%TYPE;
  v_instructor   courses.instructor%TYPE;
  v_credits      courses.credits%TYPE;
  v_max_students courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO v_course_name, v_instructor, v_credits, v_max_students
  FROM courses
  WHERE course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

  -- Small classes (25 seats or fewer) get an extra warning line.
  IF v_max_students <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- employees%ROWTYPE creates one record with a field for every column,
-- so SELECT * INTO fills the whole row in one statement.
-- Complete years worked = whole months since hire_date / 12, truncated
-- (TRUNC drops the unfinished part of the current year).
DECLARE
  v_emp        employees%ROWTYPE;
  v_years_work NUMBER;
BEGIN
  SELECT *
  INTO v_emp
  FROM employees
  WHERE employee_id = 22;

  v_years_work := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
  DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years_work);
END;
/

--------------------------------------SECTION C-------------------------------------------------------------

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- IF/ELSIF/ELSE stops at the first true branch, so exactly one message is
-- printed. NULL must be tested with IS NULL / IS NOT NULL (never = NULL).
-- NVL(commission_pct, 0) treats "no commission" as 0 so the earnings
-- formula does not become NULL.
DECLARE
  v_first_name     employees.first_name%TYPE;
  v_last_name      employees.last_name%TYPE;
  v_salary         employees.salary%TYPE;
  v_commission_pct employees.commission_pct%TYPE;
  v_total_earnings NUMBER;
BEGIN
  SELECT first_name, last_name, salary, commission_pct
  INTO v_first_name, v_last_name, v_salary, v_commission_pct
  FROM employees
  WHERE employee_id = 1;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);

  IF v_commission_pct IS NOT NULL AND v_salary > 80000 THEN
    DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
  ELSIF v_commission_pct IS NOT NULL AND v_salary <= 80000 THEN
    DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
  ELSIF v_commission_pct IS NULL AND v_salary > 90000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard employee profile');
  END IF;

  v_total_earnings := v_salary + (v_salary * NVL(v_commission_pct, 0));
  DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: ' ||
    TO_CHAR(v_total_earnings, 'FM999,999,990.00'));
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- The capacity comes from COURSES and the head-count is counted live from
-- ENROLLMENTS (COUNT returns 0, never NO_DATA_FOUND, if nobody enrolled).
-- The branches follow the four ranges in the task: < 50%, 50%-80%
-- (inclusive), above 80% but not full, and full.
DECLARE
  v_course_name  courses.course_name%TYPE;
  v_max_students courses.max_students%TYPE;
  v_enrolled     NUMBER;
  v_status       VARCHAR2(50);
BEGIN
  SELECT course_name, max_students
  INTO v_course_name, v_max_students
  FROM courses
  WHERE course_id = 103;

  SELECT COUNT(*)
  INTO v_enrolled
  FROM enrollments
  WHERE course_id = 103;

  IF v_enrolled < v_max_students * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled BETWEEN v_max_students * 0.5 AND v_max_students * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled > v_max_students * 0.8 AND v_enrolled < v_max_students THEN
    v_status := 'Almost full, enroll soon';
  ELSIF v_enrolled >= v_max_students THEN
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
  DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- MONTHS_BETWEEN / 12 gives the age in (fractional) years; TRUNC keeps
-- only completed years. The first IF classifies the age group; a second,
-- independent IF looks at the year the student joined.
DECLARE
  v_first_name      students.first_name%TYPE;
  v_last_name       students.last_name%TYPE;
  v_date_of_birth   students.date_of_birth%TYPE;
  v_enrollment_date students.enrollment_date%TYPE;
  v_age             NUMBER;
BEGIN
  SELECT first_name, last_name, date_of_birth, enrollment_date
  INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
  FROM students
  WHERE student_id = 1020;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
  DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  -- Separate IF: cohort note based on the enrollment year.
  IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enrollment_date));
  END IF;
END;
/

--------------------------------------SECTION D-------------------------------------------------------------

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- A searched CASE statement tests a full condition in each WHEN.
-- The NULL check comes first; then the thresholds go from high to low, so
-- e.g. 89.99 fails ">= 90" and is caught by ">= 80" (grade B).
-- v_computed is VARCHAR2(20) (not grade%TYPE) because 'Not yet graded'
-- is longer than the 2-character grade column.
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade
  INTO v_score, v_stored
  FROM enrollments
  WHERE enrollment_id = 5;

  CASE
    WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
    WHEN v_score >= 90   THEN v_computed := 'A';
    WHEN v_score >= 80   THEN v_computed := 'B';
    WHEN v_score >= 70   THEN v_computed := 'C';
    WHEN v_score >= 60   THEN v_computed := 'D';
    ELSE                      v_computed := 'F';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed);

  -- A NULL stored grade is treated as 'Not yet graded' so that an
  -- ungraded enrollment still counts as a match.
  IF NVL(v_stored, 'Not yet graded') = v_computed THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') ||
      ', computed ' || v_computed || ')');
  END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- A simple CASE compares one value (department_name) against a list of
-- constants. The budget status uses a CASE *expression* that returns a
-- value directly into the assignment.
DECLARE
  v_dept          departments%ROWTYPE;
  v_building_code VARCHAR2(50);
  v_budget_status VARCHAR2(30);
BEGIN
  SELECT *
  INTO v_dept
  FROM departments
  WHERE department_name = 'Computer Science';

  -- Simple CASE statement on department_name.
  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_building_code := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_building_code := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_building_code := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_building_code := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_building_code := 'BLD-PS | Humanities Wing';
    ELSE                         v_building_code := 'BLD-GN | General Wing';
  END CASE;

  -- CASE expression inside the assignment.
  v_budget_status := CASE
                       WHEN v_dept.budget > 600000  THEN 'Well Funded'
                       WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
                       ELSE 'Underfunded'
                     END;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Location: ' || v_dept.location);
  DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_building_code);
  DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_budget_status);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- A searched CASE lets each WHEN use a different test: exact matches for
-- the professor titles, and LIKE '%...%' for "title contains" rules.
-- Each branch sets two variables (rank number and rank title).
DECLARE
  v_first_name employees.first_name%TYPE;
  v_last_name  employees.last_name%TYPE;
  v_job_title  employees.job_title%TYPE;
  v_salary     employees.salary%TYPE;
  v_rank_no    NUMBER(1);
  v_rank_title VARCHAR2(30);
BEGIN
  SELECT first_name, last_name, job_title, salary
  INTO v_first_name, v_last_name, v_job_title, v_salary
  FROM employees
  WHERE employee_id = 14;

  CASE
    WHEN v_job_title = 'Full Professor' THEN
      v_rank_no := 1; v_rank_title := 'Senior Academic';
    WHEN v_job_title = 'Associate Professor' THEN
      v_rank_no := 2; v_rank_title := 'Mid Academic';
    WHEN v_job_title = 'Assistant Professor' THEN
      v_rank_no := 3; v_rank_title := 'Junior Academic';
    WHEN v_job_title LIKE '%Developer%' OR v_job_title LIKE '%Engineer%' THEN
      v_rank_no := 4; v_rank_title := 'Technical Staff';
    WHEN v_job_title LIKE '%Admin%' OR v_job_title LIKE '%Coordinator%' THEN
      v_rank_no := 5; v_rank_title := 'Administrative Staff';
    ELSE
      v_rank_no := 6; v_rank_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_first_name || ' ' || v_last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank_no || ' - ' || v_rank_title);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_salary, 'FM999,999,999'));

  -- "Rank 2 or better" means a rank number of 2 or lower.
  IF v_rank_no <= 2 AND v_salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

--------------------------------------SECTION E-------------------------------------------------------------

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- A basic LOOP has no built-in stop condition; EXIT WHEN ends it.
-- Each pass reads the next course (course_id 101, 102, ...), adds its
-- credits and tuition to the running totals and prints one line.
-- The loop exits as soon as the total reaches 15 credits; a second EXIT
-- guards against running past the last course in the table.
DECLARE
  c_rate_per_credit CONSTANT NUMBER := 150000;
  v_course_id     courses.course_id%TYPE := 101;
  v_max_course_id courses.course_id%TYPE;
  v_course_name   courses.course_name%TYPE;
  v_credits       courses.credits%TYPE;
  v_total_credits NUMBER := 0;
  v_total_tuition NUMBER := 0;
BEGIN
  SELECT MAX(course_id) INTO v_max_course_id FROM courses;

  LOOP
    EXIT WHEN v_course_id > v_max_course_id;

    SELECT course_name, credits
    INTO v_course_name, v_credits
    FROM courses
    WHERE course_id = v_course_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_tuition := v_total_tuition + (v_credits * c_rate_per_credit);

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ')' ||
      ' | Total: ' || v_total_credits || ' credits' ||
      ' | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));

    v_course_id := v_course_id + 1;
    EXIT WHEN v_total_credits >= 15;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Final Total: ' || v_total_credits || ' credits | RWF ' ||
    TO_CHAR(v_total_tuition, 'FM999,999,999'));
  -- Average cost per credit is computed from the totals, not assumed.
  DBMS_OUTPUT.PUT_LINE('Average Cost per Credit: RWF ' ||
    TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999'));
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- An explicit cursor selects every Computer Science employee. The first
-- FETCH happens before the loop; WHILE c_cs%FOUND keeps looping as long as
-- the last FETCH returned a row, and the next FETCH is the last statement
-- inside the loop. The department name is read from DEPARTMENTS, not typed
-- into the counts. Totals must match the Computer Science row of A1(a).
DECLARE
  v_dept_name departments.department_name%TYPE;

  CURSOR c_cs IS
    SELECT first_name, last_name, salary
    FROM employees
    WHERE department = v_dept_name
    ORDER BY employee_id;

  v_emp          c_cs%ROWTYPE;
  v_count        NUMBER := 0;
  v_total_salary NUMBER := 0;
  v_high_earners NUMBER := 0;
  v_low_earners  NUMBER := 0;
  v_top_first    employees.first_name%TYPE;
  v_top_last     employees.last_name%TYPE;
  v_top_salary   employees.salary%TYPE := 0;
BEGIN
  SELECT department_name
  INTO v_dept_name
  FROM departments
  WHERE department_name = 'Computer Science';

  OPEN c_cs;
  FETCH c_cs INTO v_emp;

  WHILE c_cs%FOUND LOOP
    v_count        := v_count + 1;
    v_total_salary := v_total_salary + v_emp.salary;

    IF v_emp.salary > 75000 THEN
      v_high_earners := v_high_earners + 1;
    ELSIF v_emp.salary < 65000 THEN
      v_low_earners := v_low_earners + 1;
    END IF;

    -- Keep the highest salary seen so far (first one wins on a tie).
    IF v_emp.salary > v_top_salary THEN
      v_top_salary := v_emp.salary;
      v_top_first  := v_emp.first_name;
      v_top_last   := v_emp.last_name;
    END IF;

    FETCH c_cs INTO v_emp;
  END LOOP;

  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('===== ' || v_dept_name || ' Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, 'FM999,999,999.00'));
  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' ||
      TO_CHAR(ROUND(v_total_salary / v_count, 2), 'FM999,999,999.00'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF 0');
  END IF;
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_first || ' ' || v_top_last ||
    ' - RWF ' || TO_CHAR(v_top_salary, 'FM999,999,999.00'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- A numeric FOR loop declares its own counter (i) and runs 1001..1010.
-- For each ID: fetch name and GPA, count enrollments, then two CASE
-- expressions give the performance label and the course-load label.
-- The fetch sits in a nested BEGIN/EXCEPTION block so a missing ID is
-- skipped instead of stopping the whole loop. RPAD lines up the columns.
DECLARE
  v_first_name students.first_name%TYPE;
  v_last_name  students.last_name%TYPE;
  v_gpa        students.gpa%TYPE;
  v_enr_count  NUMBER;
  v_perf       VARCHAR2(20);
  v_load       VARCHAR2(20);
  v_printed    NUMBER := 0;
  v_summa      NUMBER := 0;
  v_magna      NUMBER := 0;
  v_cum        NUMBER := 0;
  v_satis      NUMBER := 0;
  v_probation  NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    BEGIN
      SELECT first_name, last_name, gpa
      INTO v_first_name, v_last_name, v_gpa
      FROM students
      WHERE student_id = i;

      SELECT COUNT(*)
      INTO v_enr_count
      FROM enrollments
      WHERE student_id = i;

      -- Thresholds from high to low so each GPA falls in one band only.
      v_perf := CASE
                  WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                  WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                  WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                  WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                  ELSE 'Probation'
                END;

      v_load := CASE
                  WHEN v_enr_count <= 1 THEN 'Under-enrolled'
                  WHEN v_enr_count <= 3 THEN 'Normal Load'
                  ELSE 'Full Load'
                END;

      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' ||
        RPAD(v_first_name || ' ' || v_last_name, 16) || ' | ' ||
        'GPA:' || RPAD(TO_CHAR(v_gpa), 4) || ' | ' ||
        RPAD(v_perf, 16) || ' | ' || v_load);

      -- Update the counters for the summary.
      v_printed := v_printed + 1;
      CASE v_perf
        WHEN 'Summa Cum Laude' THEN v_summa     := v_summa + 1;
        WHEN 'Magna Cum Laude' THEN v_magna     := v_magna + 1;
        WHEN 'Cum Laude'       THEN v_cum       := v_cum + 1;
        WHEN 'Satisfactory'    THEN v_satis     := v_satis + 1;
        ELSE                        v_probation := v_probation + 1;
      END CASE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        NULL; -- no student with this ID: skip it
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satis);
  DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/

--------------------------------------SECTION F-------------------------------------------------------------

-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- One block, four steps:
--   Step 1: %ROWTYPE fetch + years of service + IF/ELSIF/ELSE status.
--   Step 2: CASE pay grade + IF raise rule.
--   Step 3: cursor FOR loop over the employee's department.
--   Step 4: formatted report (TO_CHAR with thousands separators).
--
-- Pay grade ranges (my design):
--   Grade 1: salary >= 100,000
--   Grade 2: 85,000 - 99,999.99
--   Grade 3: 70,000 - 84,999.99
--   Grade 4: 55,000 - 69,999.99
--   Grade 5: below 55,000
DECLARE
  v_emp             employees%ROWTYPE;
  v_years           NUMBER;
  v_service_status  VARCHAR2(20);
  v_pay_grade       NUMBER(1);
  v_raise_status    VARCHAR2(30);
  v_proposed_salary employees.salary%TYPE;
  v_colleagues      NUMBER := 0;
  v_dept_max_salary employees.salary%TYPE := 0;
  v_earning_more    NUMBER := 0;
BEGIN
  -- Step 1: Profile
  SELECT *
  INTO v_emp
  FROM employees
  WHERE employee_id = 5;

  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN
    v_service_status := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_service_status := 'Confirmed';
  ELSE
    v_service_status := 'Senior Staff';
  END IF;

  -- Step 2: Salary Analysis
  v_pay_grade := CASE
                   WHEN v_emp.salary >= 100000 THEN 1
                   WHEN v_emp.salary >= 85000  THEN 2
                   WHEN v_emp.salary >= 70000  THEN 3
                   WHEN v_emp.salary >= 55000  THEN 4
                   ELSE 5
                 END;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise_status    := 'Raise recommended';
    v_proposed_salary := v_emp.salary * 1.10;
  ELSE
    v_raise_status    := 'No raise due';
    v_proposed_salary := v_emp.salary; -- unchanged
  END IF;

  -- Step 3: Department Summary
  -- The cursor FOR loop opens, fetches and closes the cursor itself.
  -- Every row counts toward the department's highest salary, but only
  -- other employees (not Tom himself) count as colleagues.
  FOR r IN (SELECT employee_id, salary
            FROM employees
            WHERE department = v_emp.department) LOOP
    IF r.salary > v_dept_max_salary THEN
      v_dept_max_salary := r.salary;
    END IF;

    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN
        v_earning_more := v_earning_more + 1;
      END IF;
    END IF;
  END LOOP;

  -- Step 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('   EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('   AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
    ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
    ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service_status);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||
    ' | Pay Grade: ' || v_pay_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
  IF v_raise_status = 'Raise recommended' THEN
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, 'FM999,999'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed_salary, 'FM999,999') ||
      ' (unchanged)');
  END IF;
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max_salary, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earning_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

--------------------------------------SECTION G-------------------------------------------------------------

-- ===========================================
-- TASK G1: E2 figures in one plain SQL query
-- Student: Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- Conditional aggregation: COUNT(CASE WHEN ... THEN 1 END) counts only the
-- rows where the CASE is not NULL, so one pass gives both earner counts.
-- MAX(...) KEEP (DENSE_RANK LAST ORDER BY salary) returns the name that
-- belongs to the highest salary, without a second query or a join.
SELECT COUNT(*) AS total_employees,
  SUM(salary) AS total_salary_bill,
  ROUND(AVG(salary), 2) AS avg_salary,
  COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
  COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
  MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK LAST ORDER BY salary) AS highest_paid,
  MAX(salary) AS highest_salary
FROM employees
WHERE department = 'Computer Science';
