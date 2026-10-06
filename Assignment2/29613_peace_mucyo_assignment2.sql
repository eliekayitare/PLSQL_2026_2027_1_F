- ===========================================
-- TASK A1(a): Department summary
-- ===========================================
-- one row per department with employee stats and course count.
-- LEFT JOIN keeps departments that have no employees (they show 0 via NVL).
-- The course count uses a correlated subquery so it does not multiply rows.
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)            AS num_employees,   -- counts only real employees (0 if none)
       NVL(SUM(e.salary), 0)           AS total_salary,    -- salary bill, 0 if no employees
       NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,      -- average rounded to 2 decimals
       (SELECT COUNT(*)                                    -- runs once per department row
          FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary DESC;                                -- highest salary bill first

-- ===========================================
-- TASK A1(b): Departments over budget
-- ===========================================
--  only departments whose total salaries exceed their budget.
-- HAVING filters AFTER grouping (WHERE cannot use SUM).
SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary,
       SUM(e.salary) - d.budget AS over_budget             -- how much the budget is exceeded
FROM departments d
JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- ===========================================
--declare 4 variables of different types and print them.
DECLARE
  v_course  VARCHAR2(100) := 'Database Management Systems'; -- a course name from COURSES
  v_credits NUMBER(1)     := 4;                              -- credits between 1 and 5
  v_start   DATE          := DATE '2024-09-01';              -- date literal
  v_heavy   BOOLEAN;                                         -- set below from credits
BEGIN
  v_heavy := (v_credits >= 3);                               -- TRUE when credits are 3 or more

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));  -- format the date
  -- BOOLEAN cannot be concatenated or printed, so convert it to text with CASE
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- ===========================================
-- fetch one course row into variables whose types copy the table columns.
DECLARE
  v_name   courses.course_name%TYPE;     -- %TYPE copies the column's data type
  v_instr  courses.instructor%TYPE;
  v_credit courses.credits%TYPE;
  v_max    courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
    INTO v_name, v_instr, v_credit, v_max   -- SELECT INTO must return exactly one row
    FROM courses
   WHERE course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credit);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

  IF v_max <= 25 THEN                       -- warning only when seats are few
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- ===========================================
--  load a whole employee row into one record variable.
DECLARE
  v_emp   employees%ROWTYPE;   -- record with one field per column of EMPLOYEES
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;

  -- complete years = months between hire date and today / 12, cut off with TRUNC
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
  DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Years of Service: ' || v_years);
END;
/

-- ===========================================
-- TASK C1: Employee Commission Checker
-- ===========================================
--  print exactly ONE message depending on commission and salary.
DECLARE
  v_emp employees%ROWTYPE;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 1;
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);

  -- IF/ELSIF stops at the first true branch, so only one message prints
  IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
    DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
  ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
    DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
  ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard employee profile');
  END IF;

  -- NVL turns a NULL commission into 0 so the arithmetic does not return NULL
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' ||
      (v_emp.salary + v_emp.salary * NVL(v_emp.commission_pct, 0)));
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- ===========================================
--compare current enrollment to course capacity.
DECLARE
  v_name     courses.course_name%TYPE;
  v_max      courses.max_students%TYPE;
  v_enrolled NUMBER;
  v_status   VARCHAR2(60);
BEGIN
  SELECT course_name, max_students INTO v_name, v_max
    FROM courses WHERE course_id = 103;

  -- enrollment is counted from ENROLLMENTS, not hardcoded
  SELECT COUNT(*) INTO v_enrolled
    FROM enrollments WHERE course_id = 103;

  -- Conditions are ordered from the strictest (FULL) to the loosest so each range is exclusive
  IF v_enrolled >= v_max THEN
    v_status := 'FULL, enrollment closed';
  ELSIF v_enrolled > v_max * 0.8 THEN
    v_status := 'Almost full, enroll soon';
  ELSIF v_enrolled >= v_max * 0.5 THEN
    v_status := 'Filling up, limited seats';
  ELSE
    v_status := 'Open, plenty of seats available';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Max Capacity: ' || v_max);
  DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- ===========================================
--classify a student by age, then add a separate cohort note.
DECLARE
  v_stu  students%ROWTYPE;
  v_age  NUMBER;
  v_year NUMBER;
BEGIN
  SELECT * INTO v_stu FROM students WHERE student_id = 1020;

  v_age  := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stu.date_of_birth) / 12);  -- age in whole years
  v_year := EXTRACT(YEAR FROM v_stu.enrollment_date);                  -- year he enrolled

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_stu.first_name || ' ' || v_stu.last_name);
  DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

  -- First IF chain: age category
  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  -- Separate IF (independent of the chain above): enrollment cohort note
  IF v_year = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
  END IF;
END;
/

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- ===========================================
-- use a SEARCHED CASE to compute a letter grade and compare with the stored one.
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
    FROM enrollments WHERE enrollment_id = 5;

  -- Searched CASE: each WHEN holds its own condition. NULL is checked FIRST,
  -- because comparisons with NULL are never true.
  v_computed := CASE
                  WHEN v_score IS NULL THEN 'Not yet graded'
                  WHEN v_score >= 90   THEN 'A'
                  WHEN v_score >= 80   THEN 'B'
                  WHEN v_score >= 70   THEN 'C'
                  WHEN v_score >= 60   THEN 'D'
                  ELSE 'F'
                END;

  DBMS_OUTPUT.PUT_LINE('Score: ' || v_score || ' | Computed grade: ' || v_computed);

  IF v_computed = v_stored THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')');
  END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- ===========================================
--simple CASE for the building code, CASE expression for budget status.
DECLARE
  v_dept departments%ROWTYPE;
  v_code VARCHAR2(40);
BEGIN
  SELECT * INTO v_dept FROM departments WHERE department_name = 'Computer Science';

  -- Simple CASE: one expression (department_name) compared with fixed values
  v_code := CASE v_dept.department_name
              WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
              WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
              WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
              WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
              WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
              ELSE 'BLD-GN | General Wing'
            END;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building: ' || v_code);

  -- CASE expression written directly inside PUT_LINE
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' ||
      CASE WHEN v_dept.budget > 600000  THEN 'Well Funded'
           WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
           ELSE 'Underfunded'
      END);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- ===========================================
-- rank an employee from the job title, then check promotion eligibility.
DECLARE
  v_emp        employees%ROWTYPE;
  v_rank       NUMBER;
  v_rank_title VARCHAR2(30);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

  -- Searched CASE: needed because some conditions use LIKE (partial matches)
  v_rank := CASE
              WHEN v_emp.job_title = 'Full Professor'      THEN 1
              WHEN v_emp.job_title = 'Associate Professor' THEN 2
              WHEN v_emp.job_title = 'Assistant Professor' THEN 3
              WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%'  THEN 4
              WHEN v_emp.job_title LIKE '%Admin%'     OR v_emp.job_title LIKE '%Coordinator%' THEN 5
              ELSE 6
            END;

  -- Rank title is looked up from the rank number
  v_rank_title := CASE v_rank
                    WHEN 1 THEN 'Senior Academic'
                    WHEN 2 THEN 'Mid Academic'
                    WHEN 3 THEN 'Junior Academic'
                    WHEN 4 THEN 'Technical Staff'
                    WHEN 5 THEN 'Administrative Staff'
                    ELSE 'General Staff'
                  END;

  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' (' || v_rank_title || ')');
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);

  -- "rank 2 or better" means rank number 2 or LOWER (1 is the best)
  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- ===========================================
-- add courses in course_id order until total credits reach 15.
DECLARE
  c_fee_per_credit CONSTANT NUMBER := 150000;     -- tuition per credit (RWF)
  v_prev_id        courses.course_id%TYPE := 100; -- last processed id; next course is the smallest id above it
  v_id             courses.course_id%TYPE;
  v_name           courses.course_name%TYPE;
  v_credits        courses.credits%TYPE;
  v_total_credits  NUMBER := 0;                   -- running total of credits
  v_total_fee      NUMBER := 0;                   -- running total of tuition
BEGIN
  LOOP
    -- Pick the next course by id (this also works if some ids are missing)
    SELECT course_id, course_name, credits
      INTO v_id, v_name, v_credits
      FROM courses
     WHERE course_id = (SELECT MIN(course_id) FROM courses WHERE course_id > v_prev_id);

    v_total_credits := v_total_credits + v_credits;
    v_total_fee     := v_total_credits * c_fee_per_credit;
    v_prev_id       := v_id;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: '
        || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));

    EXIT WHEN v_total_credits >= 15;   -- stop condition checked every iteration
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total credits: ' || v_total_credits);
  DBMS_OUTPUT.PUT_LINE('Final tuition: RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
      TO_CHAR(v_total_fee / v_total_credits, 'FM999,999,999'));
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- ===========================================
-- loop over Computer Science employees with an explicit cursor and build a report.
DECLARE
  -- Explicit cursor: the list of rows we will walk through
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
      FROM employees
     WHERE department = 'Computer Science';

  v_row        c_cs%ROWTYPE;          -- record matching the cursor's columns
  v_count      NUMBER := 0;
  v_total      NUMBER := 0;
  v_high       NUMBER := 0;           -- earners above 75,000
  v_low        NUMBER := 0;           -- earners below 65,000
  v_top_name   VARCHAR2(100);
  v_top_salary NUMBER := 0;
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_row;              -- first fetch BEFORE the loop

  WHILE c_cs%FOUND LOOP               -- keep going while the last fetch returned a row
    v_count := v_count + 1;
    v_total := v_total + v_row.salary;

    IF v_row.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_row.salary < 65000 THEN v_low  := v_low  + 1; END IF;

    -- remember the highest-paid employee seen so far
    IF v_row.salary > v_top_salary THEN
      v_top_salary := v_row.salary;
      v_top_name   := v_row.first_name || ' ' || v_row.last_name;
    END IF;

    FETCH c_cs INTO v_row;            -- fetch the next row at the END of each iteration
  END LOOP;
  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  -- guard against dividing by zero if the department had no employees
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' ||
      TO_CHAR(ROUND(v_total / NULLIF(v_count, 0), 2), 'FM999,999,990.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_salary, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- ===========================================
-- one formatted row per student 1001-1010, then summary counts.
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
  FOR i IN 1001 .. 1010 LOOP          -- numeric FOR loop: i is created and incremented automatically
    BEGIN                             -- inner block so a missing student does not stop the loop
      SELECT first_name, last_name, gpa
        INTO v_fname, v_lname, v_gpa
        FROM students WHERE student_id = i;

      SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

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

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || n_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || n_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || n_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || n_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: ' || n_prob);
END;
/

-- ===========================================
-- TASK F1: Employee Profile Report (combined challenge)
-- ===========================================
--one block that combines %ROWTYPE, IF, CASE and a FOR loop.
DECLARE
  v_emp        employees%ROWTYPE;
  v_years      NUMBER;
  v_status     VARCHAR2(20);
  v_grade      NUMBER;
  v_raise      VARCHAR2(30);
  v_proposed   VARCHAR2(20) := 'N/A';
  v_colleagues NUMBER := 0;
  v_dept_max   NUMBER := 0;
  v_earn_more  NUMBER := 0;
BEGIN
  -- STEP 1: Profile
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;   -- years of service (decimal)

  IF v_years < 2 THEN
    v_status := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_status := 'Confirmed';
  ELSE
    v_status := 'Senior Staff';
  END IF;

  -- STEP 2: Salary analysis
  -- Pay grade ranges (my own design):
  --   Grade 1: below 50,000   Grade 2: 50,000 - 64,999   Grade 3: 65,000 - 79,999
  --   Grade 4: 80,000 - 94,999   Grade 5: 95,000 and above
  v_grade := CASE WHEN v_emp.salary < 50000 THEN 1
                  WHEN v_emp.salary < 65000 THEN 2
                  WHEN v_emp.salary < 80000 THEN 3
                  WHEN v_emp.salary < 95000 THEN 4
                  ELSE 5 END;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise    := 'Raise recommended';
    v_proposed := TO_CHAR(v_emp.salary * 1.10, 'FM999,999');   -- current salary + 10%
  ELSE
    v_raise    := 'No raise due';
  END IF;

  -- STEP 3: Department summary using a FOR loop over a query (implicit cursor)
  FOR r IN (SELECT employee_id, salary FROM employees WHERE department = v_emp.department) LOOP
    IF r.employee_id <> v_emp.employee_id THEN        -- skip Tom himself
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN                 -- colleague earns more than Tom
        v_earn_more := v_earn_more + 1;
      END IF;
    END IF;
    IF r.salary > v_dept_max THEN v_dept_max := r.salary; END IF;  -- highest salary in dept
  END LOOP;

  -- STEP 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(ROUND(v_years, 1), 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') || ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- ===========================================
-- TASK G1: Plain SQL version of the E2 report
-- ===========================================
--get the same figures as E2 with ONE query and no PL/SQL.
SELECT COUNT(*)                                  AS total_employees,
       SUM(salary)                               AS total_salary_bill,
       ROUND(AVG(salary), 2)                     AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,   -- COUNT ignores NULLs, so only matching rows count
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       -- KEEP (DENSE_RANK FIRST ...) picks the name belonging to the highest salary
       MAX(first_name || ' ' || last_name)
           KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
       MAX(salary)                               AS highest_salary
FROM employees
WHERE department = 'Computer Science';
