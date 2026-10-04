-- ===========================================
-- TASK A1(a): Department summary (plain SQL)
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. DEPARTMENTS is the driving table, so every department appears (6 rows).
-- 2. LEFT JOIN to EMPLOYEES keeps departments that have no employees.
-- 3. COUNT(e.employee_id) counts only real employees (0 when none); NVL turns NULL sums/averages into 0.
-- 4. ROUND(AVG(...), 2) gives the average salary to 2 decimal places.
-- 5. The number of courses is a correlated subquery on COURSES, so it does not
--    multiply the employee rows (see README explanation).
-- 6. ORDER BY the salary bill, highest first.
-- 7. The COLUMN lines only narrow the display; they do not change the query.
SET LINESIZE 150
SET PAGESIZE 50
COLUMN department_name   FORMAT A18
COLUMN location          FORMAT A22
COLUMN num_employees     FORMAT 999
COLUMN total_salary_bill FORMAT 9,999,999
COLUMN avg_salary        FORMAT 999,990.00
COLUMN num_courses       FORMAT 999
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)            AS num_employees,
       NVL(SUM(e.salary), 0)           AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,
       (SELECT COUNT(*)
          FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- OUTPUT:
-- DEPARTMENT_NAME   LOCATION              NUM_EMPLOYEES TOTAL_SALARY_BILL AVG_SALARY NUM_COURSES
-- Computer Science  Building A - Floor 3  15            1,082,000         72,133.33  10
-- Engineering       Building D - Floor 4  6             588,168           98,028.00  0
-- Business          Building C - Floor 1  9             517,000           57,444.44  1
-- Psychology        Building E - Floor 2  5             335,000           67,000.00  1
-- Mathematics       Building B - Floor 2  4             330,000           82,500.00  2
-- English           Building F - Floor 1  0             0                 0.00       1


-- ===========================================
-- TASK A1(b): Departments over budget (plain SQL)
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. JOIN EMPLOYEES to DEPARTMENTS and GROUP BY department so SUM(salary) is per department.
-- 2. HAVING filters after grouping: only departments whose salary bill exceeds their budget.
-- 3. amount_over_budget = salary bill - budget.
-- 4. The COLUMN lines only narrow the display; they do not change the query.
SET LINESIZE 150
SET PAGESIZE 50
COLUMN department_name    FORMAT A18
COLUMN budget             FORMAT 9,999,999
COLUMN total_salary_bill  FORMAT 9,999,999
COLUMN amount_over_budget FORMAT 9,999,999
SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- OUTPUT:
-- DEPARTMENT_NAME      BUDGET TOTAL_SALARY_BILL AMOUNT_OVER_BUDGET
-- Computer Science    750,000         1,082,000            332,000


-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. v_course_name uses %TYPE because it holds a column value (courses.course_name, VARCHAR2(100)).
-- 2. v_credits is NUMBER(1) holding a value between 1 and 5.
-- 3. v_start is a DATE initialised with the date literal DATE '2024-09-01'.
-- 4. v_heavy is a BOOLEAN: TRUE when credits >= 3, FALSE otherwise.
-- 5. DBMS_OUTPUT cannot print a BOOLEAN, so a CASE expression converts it to text.
-- 6. TO_CHAR formats the date as DD-MON-YY.
SET SERVEROUTPUT ON
DECLARE
  v_course_name courses.course_name%TYPE;
  v_credits     NUMBER(1) := 4;
  v_start       DATE := DATE '2024-09-01';
  v_heavy       BOOLEAN;
BEGIN
  SELECT course_name INTO v_course_name
  FROM   courses
  WHERE  course_id = 102;

  v_heavy := (v_credits >= 3);

  DBMS_OUTPUT.PUT_LINE('Course: '         || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: '        || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: '   || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- OUTPUT:
-- Course: Database Management Systems
-- Credits: 4
-- Semester Start: 01-SEP-24
-- Heavy Course: TRUE


-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. Each variable is declared with %TYPE so it always matches its column's data type.
-- 2. SELECT ... INTO fetches the four columns of course_id 110 into the variables.
-- 3. An IF prints a warning when max_students is 25 or fewer.
SET SERVEROUTPUT ON
DECLARE
  v_name    courses.course_name%TYPE;
  v_instr   courses.instructor%TYPE;
  v_credits courses.credits%TYPE;
  v_max     courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO   v_name, v_instr, v_credits, v_max
  FROM   courses
  WHERE  course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: '       || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: '   || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: '      || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- OUTPUT:
-- Course: Machine Learning
-- Instructor: Dr. Thomas
-- Credits: 4
-- Max Students: 20
-- Limited seats available!


-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. v_emp is declared as employees%ROWTYPE, a record that holds a whole row.
-- 2. SELECT * INTO fetches employee 22 into the record; fields are read as v_emp.column.
-- 3. EXTRACT(YEAR FROM hire_date) gives the hire year.
-- 4. TRUNC(MONTHS_BETWEEN(SYSDATE, hire_date) / 12) gives COMPLETE years worked.
SET SERVEROUTPUT ON
DECLARE
  v_emp   employees%ROWTYPE;
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;

  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: '             || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: '       || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF '       || TO_CHAR(v_emp.salary, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: '        || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Years of service: ' || v_years);
END;
/

-- OUTPUT (years of service depends on today's date):
-- Name: Amy Professor
-- Department: Computer Science
-- Salary: RWF 102,000
-- Hire Year: 2014
-- Years of service: 12


-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. employees%ROWTYPE holds employee 1.
-- 2. IF / ELSIF / ELSE prints exactly one message; the first true condition wins.
-- 3. IS NOT NULL / IS NULL are used for commission_pct (never = NULL).
-- 4. NVL(commission_pct, 0) treats a missing commission as 0 in the earnings formula.
SET SERVEROUTPUT ON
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
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_earnings, 'FM999,999,999.00'));
END;
/

-- OUTPUT:
-- High-value manager with commission
-- Total potential earnings: RWF 89,250.00


-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. %TYPE variables hold the course name and capacity of course 103.
-- 2. SELECT COUNT(*) on ENROLLMENTS gives the current enrollment (derived, not typed in).
-- 3. IF / ELSIF compares enrollment with 50% and 80% of capacity, then with full capacity.
-- 4. The status text is stored in v_status and printed with the other details.
SET SERVEROUTPUT ON
DECLARE
  v_name     courses.course_name%TYPE;
  v_max      courses.max_students%TYPE;
  v_enrolled NUMBER;
  v_status   VARCHAR2(60);
BEGIN
  SELECT course_name, max_students INTO v_name, v_max
  FROM   courses WHERE course_id = 103;

  SELECT COUNT(*) INTO v_enrolled
  FROM   enrollments WHERE course_id = 103;

  IF v_enrolled < v_max * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_max * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_max THEN
    v_status := 'Almost full, enroll soon';
  ELSE
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: '             || v_name);
  DBMS_OUTPUT.PUT_LINE('Maximum capacity: '   || v_max);
  DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: '             || v_status);
END;
/

-- OUTPUT:
-- Course: PL/SQL Programming
-- Maximum capacity: 25
-- Current enrollment: 10
-- Status: Open, plenty of seats available


-- ===========================================
-- TASK C3: Student Age Check
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. students%ROWTYPE holds student 1020.
-- 2. Age in whole years = TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12).
-- 3. IF / ELSIF / ELSE classifies the age: under 18, 18 to 25, over 25.
-- 4. A SEPARATE IF checks whether enrollment_date is in 2023 and prints the cohort note.
SET SERVEROUTPUT ON
DECLARE
  v_stud students%ROWTYPE;
  v_age  NUMBER;
BEGIN
  SELECT * INTO v_stud FROM students WHERE student_id = 1020;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stud.date_of_birth) / 12);
  DBMS_OUTPUT.PUT_LINE('Student: ' || v_stud.first_name || ' ' || v_stud.last_name || ' | Age: ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  IF EXTRACT(YEAR FROM v_stud.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stud.enrollment_date));
  END IF;
END;
/

-- OUTPUT (age depends on today's date):
-- Student: Tom Clark | Age: 22
-- Traditional student age
-- Joined in 2024


-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. %TYPE variables hold the score and stored grade of enrollment_id 5.
-- 2. A searched CASE STATEMENT (CASE WHEN condition ...) converts the score to a letter.
-- 3. The NULL test is first, otherwise a NULL score would fall through to ELSE ('F').
-- 4. The computed grade is compared with the stored grade and the result printed.
SET SERVEROUTPUT ON
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
  FROM   enrollments WHERE enrollment_id = 5;

  CASE
    WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
    WHEN v_score >= 90   THEN v_computed := 'A';
    WHEN v_score >= 80   THEN v_computed := 'B';
    WHEN v_score >= 70   THEN v_computed := 'C';
    WHEN v_score >= 60   THEN v_computed := 'D';
    ELSE                      v_computed := 'F';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Score: '          || NVL(TO_CHAR(v_score), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Stored grade: '   || NVL(v_stored, 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);
  IF v_computed = v_stored THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') || ', computed ' || v_computed || ')');
  END IF;
END;
/

-- OUTPUT:
-- Score: 80
-- Stored grade: B
-- Computed grade: B
-- Grade match: YES


-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. departments%ROWTYPE holds the Computer Science row.
-- 2. The row is found through its primary key (the lowest department_id for that name),
--    so SELECT INTO always receives exactly one row.
-- 3. A SIMPLE CASE statement (CASE variable WHEN value ...) maps the name to a building code.
-- 4. A CASE EXPRESSION inside PUT_LINE returns the budget status text directly.
SET SERVEROUTPUT ON
DECLARE
  v_dept departments%ROWTYPE;
  v_code VARCHAR2(40);
BEGIN
  SELECT * INTO v_dept
  FROM   departments
  WHERE  department_id = (SELECT MIN(department_id)
                          FROM   departments
                          WHERE  department_name = 'Computer Science');

  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_code := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_code := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_code := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_code := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_code := 'BLD-PS | Humanities Wing';
    ELSE                         v_code := 'BLD-GN | General Wing';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building: '   || v_code);
  DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Budget status: ' ||
    CASE WHEN v_dept.budget > 600000  THEN 'Well Funded'
         WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
         ELSE 'Underfunded' END);
END;
/

-- OUTPUT:
-- Department: Computer Science
-- Building: BLD-CS | ICT Wing
-- Budget: RWF 750,000
-- Budget status: Well Funded


-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. employees%ROWTYPE holds employee 14.
-- 2. A searched CASE on job_title assigns a rank number and rank title; LIKE '%word%'
--    matches titles that contain Developer / Engineer / Admin / Coordinator.
-- 3. Exact titles are tested first so 'Full Professor' etc. are never caught by LIKE branches.
-- 4. An IF decides promotion eligibility: rank 2 or better AND salary below 100,000.
SET SERVEROUTPUT ON
DECLARE
  v_emp   employees%ROWTYPE;
  v_rank  NUMBER;
  v_title VARCHAR2(30);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

  CASE
    WHEN v_emp.job_title = 'Full Professor'
      THEN v_rank := 1; v_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor'
      THEN v_rank := 2; v_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor'
      THEN v_rank := 3; v_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%'
      THEN v_rank := 4; v_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%'
      THEN v_rank := 5; v_title := 'Administrative Staff';
    ELSE
      v_rank := 6; v_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: '  || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: '      || v_rank || ' - ' || v_title);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));

  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- OUTPUT:
-- Employee: Nina Professor
-- Job Title: Assistant Professor
-- Rank: 3 - Junior Academic
-- Salary: RWF 88,000
-- Not eligible for promotion yet


-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. c_fee is a CONSTANT (RWF 150,000 per credit).
-- 2. The first course_id (101) and the last course_id are read from COURSES, not typed in.
-- 3. LOOP ... EXIT WHEN ... END LOOP: each pass fetches one course, adds its credits to the
--    running total and recalculates the tuition.
-- 4. The loop exits when total credits reach 15 or more (or when courses run out, as a safety guard).
-- 5. After the loop the final total and average cost per credit are printed.
SET SERVEROUTPUT ON
DECLARE
  c_fee           CONSTANT NUMBER := 150000;
  v_id            courses.course_id%TYPE;
  v_max_id        courses.course_id%TYPE;
  v_name          courses.course_name%TYPE;
  v_credits       courses.credits%TYPE;
  v_total_credits NUMBER := 0;
  v_total_fee     NUMBER := 0;
BEGIN
  SELECT MIN(course_id), MAX(course_id) INTO v_id, v_max_id FROM courses;

  LOOP
    SELECT course_name, credits INTO v_name, v_credits
    FROM   courses WHERE course_id = v_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_fee     := v_total_credits * c_fee;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
                         v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));

    v_id := v_id + 1;
    EXIT WHEN v_total_credits >= 15 OR v_id > v_max_id;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' || TO_CHAR(v_total_fee / v_total_credits, 'FM999,999,999'));
END;
/

-- OUTPUT:
-- Added: Introduction to Programming (3) | Total: 3 credits | RWF 450,000
-- Added: Database Management Systems (4) | Total: 7 credits | RWF 1,050,000
-- Added: PL/SQL Programming (3) | Total: 10 credits | RWF 1,500,000
-- Added: Data Structures (4) | Total: 14 credits | RWF 2,100,000
-- Added: Web Development (3) | Total: 17 credits | RWF 2,550,000
-- Final total: 17 credits | RWF 2,550,000
-- Average cost per credit: RWF 150,000


-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. An explicit cursor selects every Computer Science employee.
-- 2. A priming FETCH reads the first row; WHILE c_emp%FOUND repeats while a row was fetched;
--    a FETCH at the end of each pass reads the next row.
-- 3. Inside the loop: count employees, add to the salary total, count high earners (> 75,000)
--    and low earners (< 65,000), and remember the highest paid employee.
-- 4. After the loop the average is total / count and the report is printed.
-- 5. Totals must agree with the Computer Science row of A1(a).
SET SERVEROUTPUT ON
DECLARE
  CURSOR c_emp IS
    SELECT first_name, last_name, salary
    FROM   employees
    WHERE  department = 'Computer Science';

  v_rec     c_emp%ROWTYPE;
  v_count   NUMBER := 0;
  v_total   NUMBER := 0;
  v_high    NUMBER := 0;
  v_low     NUMBER := 0;
  v_top_sal NUMBER := -1;
  v_top_nm  VARCHAR2(101);
BEGIN
  OPEN c_emp;
  FETCH c_emp INTO v_rec;
  WHILE c_emp%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + v_rec.salary;
    IF v_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_rec.salary < 65000 THEN v_low  := v_low  + 1; END IF;
    IF v_rec.salary > v_top_sal THEN
      v_top_sal := v_rec.salary;
      v_top_nm  := v_rec.first_name || ' ' || v_rec.last_name;
    END IF;
    FETCH c_emp INTO v_rec;
  END LOOP;
  CLOSE c_emp;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: '     || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '  || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '  || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_nm || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- OUTPUT:
-- ===== Computer Science Salary Report =====
-- Total Employees: 15
-- Total Salary Bill: RWF 1,082,000
-- Average Salary: RWF 72,133.33
-- High Earners (>75k): 5
-- Low Earners (<65k): 4
-- Highest Paid: Amy Professor - RWF 102,000
-- ==========================================


-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. A numeric FOR loop (FOR i IN 1001 .. 1010) visits each student id; i is declared automatically.
-- 2. Each pass fetches the name and GPA, and counts that student's enrollments with COUNT(*).
-- 3. One CASE assigns the performance label from the GPA (highest threshold first);
--    a second CASE assigns the course-load label from the enrollment count.
-- 4. A CASE statement on the label increments one counter per label.
-- 5. RPAD pads text so the columns line up; TO_CHAR 'FM0.0' shows GPA with one decimal (e.g. 3.8).
-- 6. After the loop the number of students and the count per label are printed.
SET SERVEROUTPUT ON
DECLARE
  v_first   students.first_name%TYPE;
  v_last    students.last_name%TYPE;
  v_gpa     students.gpa%TYPE;
  v_enr     NUMBER;
  v_label   VARCHAR2(20);
  v_load    VARCHAR2(20);
  v_printed NUMBER := 0;
  v_summa   NUMBER := 0;
  v_magna   NUMBER := 0;
  v_cum     NUMBER := 0;
  v_sat     NUMBER := 0;
  v_prob    NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    SELECT first_name, last_name, gpa INTO v_first, v_last, v_gpa
    FROM   students WHERE student_id = i;

    SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

    v_label := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                    WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                    WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                    WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                    ELSE 'Probation' END;

    v_load  := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                    WHEN v_enr <= 3 THEN 'Normal Load'
                    ELSE 'Full Load' END;

    CASE v_label
      WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
      WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
      WHEN 'Cum Laude'       THEN v_cum   := v_cum   + 1;
      WHEN 'Satisfactory'    THEN v_sat   := v_sat   + 1;
      ELSE                        v_prob  := v_prob  + 1;
    END CASE;
    v_printed := v_printed + 1;

    DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || RPAD(v_first || ' ' || v_last, 16) ||
                         '| GPA:' || TO_CHAR(v_gpa, 'FM0.0') || ' | ' ||
                         RPAD(v_label, 19) || '| ' || v_load);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: '  || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: '  || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '        || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '     || v_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: '        || v_prob);
END;
/

-- OUTPUT:
-- ID:1001 | Alice Johnson   | GPA:3.8 | Magna Cum Laude    | Full Load
-- ID:1002 | Bob Smith       | GPA:3.2 | Satisfactory       | Normal Load
-- ID:1003 | Carol White     | GPA:3.5 | Cum Laude          | Normal Load
-- ID:1004 | David Green     | GPA:2.9 | Probation          | Normal Load
-- ID:1005 | Emma Davis      | GPA:3.9 | Summa Cum Laude    | Normal Load
-- ID:1006 | Frank Miller    | GPA:3.4 | Satisfactory       | Normal Load
-- ID:1007 | Grace Wilson    | GPA:3.7 | Magna Cum Laude    | Normal Load
-- ID:1008 | Henry Moore     | GPA:3.1 | Satisfactory       | Normal Load
-- ID:1009 | Ivy Taylor      | GPA:3.6 | Cum Laude          | Normal Load
-- ID:1010 | Jack Anderson   | GPA:2.8 | Probation          | Normal Load
-- Students printed: 10
-- Summa Cum Laude: 1
-- Magna Cum Laude: 2
-- Cum Laude: 2
-- Satisfactory: 3
-- Probation: 2


-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- STEP 1 (Profile): employees%ROWTYPE holds employee 5; years of service =
--   MONTHS_BETWEEN(SYSDATE, hire_date) / 12; IF/ELSIF/ELSE classifies the service
--   (under 2 years Probationary, 2 to 5 Confirmed, over 5 Senior Staff).
-- STEP 2 (Salary analysis): a CASE assigns the pay grade using these ranges (RWF):
--   Grade 1: below 50,000 | Grade 2: 50,000 to 64,999 | Grade 3: 65,000 to 79,999
--   Grade 4: 80,000 to 94,999 | Grade 5: 95,000 and above.
--   If service > 3 years AND salary < 85,000 -> 'Raise recommended' with salary * 1.10.
-- STEP 3 (Department summary): a FOR loop over all employees of Tom's department counts
--   colleagues (excluding Tom), finds the highest salary, and counts colleagues paid more than Tom.
-- STEP 4 (Report): prints the layout with TO_CHAR thousands separators.
SET SERVEROUTPUT ON
DECLARE
  v_emp        employees%ROWTYPE;
  v_years      NUMBER;
  v_service    VARCHAR2(20);
  v_grade      NUMBER;
  v_raise      VARCHAR2(30);
  v_proposed   VARCHAR2(20);
  v_colleagues NUMBER := 0;
  v_dept_max   NUMBER := 0;
  v_earn_more  NUMBER := 0;
BEGIN
  -- STEP 1: Profile
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN
    v_service := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_service := 'Confirmed';
  ELSE
    v_service := 'Senior Staff';
  END IF;

  -- STEP 2: Salary analysis (pay grade ranges are listed in the header comment)
  v_grade := CASE WHEN v_emp.salary < 50000 THEN 1
                  WHEN v_emp.salary < 65000 THEN 2
                  WHEN v_emp.salary < 80000 THEN 3
                  WHEN v_emp.salary < 95000 THEN 4
                  ELSE 5 END;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise    := 'Raise recommended';
    v_proposed := TO_CHAR(v_emp.salary * 1.10, 'FM999,999,999');
  ELSE
    v_raise    := 'No raise due';
    v_proposed := 'N/A';
  END IF;

  -- STEP 3: Department summary
  FOR r IN (SELECT employee_id, salary FROM employees WHERE department = v_emp.department) LOOP
    IF r.salary > v_dept_max THEN
      v_dept_max := r.salary;
    END IF;
    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN
        v_earn_more := v_earn_more + 1;
      END IF;
    END IF;
  END LOOP;

  -- STEP 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: '  || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: '  || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999') || ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- OUTPUT (years of service depends on today's date):
-- ========================================
-- EMPLOYEE PROFILE REPORT
-- AUCA Staff Records System
-- ========================================
-- Employee: Tom Engineer (ID: 5)
-- Department: Computer Science
-- Job Title: Software Engineer
-- Hire Date: 15-SEP-19 | Years of Service: 7.1
-- Service Status: Senior Staff
-- ----------------------------------------
-- Salary: RWF 80,000 | Pay Grade: 4
-- Raise Status: Raise recommended
-- Proposed Salary: RWF 88,000
-- ----------------------------------------
-- Dept. Colleagues: 14
-- Dept. Highest Salary: RWF 102,000
-- Colleagues Earning More: 2
-- ========================================


-- ===========================================
-- TASK G1: One plain SQL query matching the E2 report
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================
-- Explanation of the code used:
-- 1. WHERE limits the rows to the Computer Science department.
-- 2. COUNT(*), SUM and ROUND(AVG) give employees, salary bill and average salary.
-- 3. COUNT(CASE WHEN ... THEN 1 END) counts only the rows meeting a condition (high / low earners).
-- 4. MAX(name) KEEP (DENSE_RANK FIRST ORDER BY salary DESC) returns the name of the top earner;
--    MAX(salary) returns that salary. This replaces the whole WHILE loop of E2 with one statement.
SET LINESIZE 150
COLUMN highest_paid_name FORMAT A18
SELECT COUNT(*)                                    AS total_employees,
       SUM(salary)                                 AS total_salary_bill,
       ROUND(AVG(salary), 2)                       AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END)  AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END)  AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
       MAX(salary)                                 AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';

-- OUTPUT:
-- TOTAL_EMPLOYEES TOTAL_SALARY_BILL AVERAGE_SALARY HIGH_EARNERS LOW_EARNERS HIGHEST_PAID_NAME HIGHEST_SALARY
-- 15              1082000           72133.33       5            4           Amy Professor     102000
