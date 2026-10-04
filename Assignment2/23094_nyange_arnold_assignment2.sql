-------------- SECTION A--------------
-- ===============================================
-- TASK A1(a): Department summary report
-- Student: Nyange Arnold || ID: 23094
-- ===============================================
--LEFT JOIN: we used it to keep every department, even English with no staff.
--NVL(...0): This command turns empty sums into 0. The subquery counts each department's courses separately so the join doesn't mess up the counts

SELECT d.department_name, d.location,
       COUNT(e.employee_id) AS num_employees,
       NVL(SUM(e.salary), 0) AS total_salary_bill,
       ROUND(NVL(AVG(e.salary), 0), 2) AS avg_salary,
       (SELECT COUNT(*) FROM courses c WHERE c.department = d.department_name) AS num_courses
FROM departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ================================================
-- TASK A1(b): Departments over budget
-- Student: Nyange Arnold | ID: 23094
-- ================================================
--JOIN: We used join to link each employee to their department's budget.
--GROUP BY: We used this command to make one row per department.
-- HAVING: This command keeps only departments whose salary total is above the budget

SELECT e.department AS department_name,
       d.budget,
       SUM(e.salary) AS total_salary_bill,
       SUM(e.salary) - d.budget AS over_budget
FROM employees e
JOIN departments d ON e.department = d.department_name
GROUP BY e.department, d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY over_budget DESC;

--------------------- SECTION B -----------------

-- =======================================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Nyange Arnold | ID: 23094
-- =======================================================
-- DECLARE: This is a command used that creates the variables and gives them starting values.
-- BOOLEAN: this is a true/false variable; we convert it to text before printing.
-- IF/ELSE: It is a condition that turns the boolean into 'TRUE' or 'FALSE'
--  DBMS_OUTPUT.PUT_LINE: prints text to the screen.
-- TO_CHAR: It formats the date as DD-MON-YY.

SET SERVEROUTPUT ON
DECLARE
   v_course    VARCHAR2(100) := 'Database Management Systems';
   v_credits   NUMBER(1)     := 4;
   v_start     DATE          := DATE '2024-09-01';
   v_heavy     BOOLEAN       := v_credits >= 3;
   v_heavy_txt VARCHAR2(5);
BEGIN
   IF v_heavy THEN
      v_heavy_txt := 'TRUE';
   ELSE
      v_heavy_txt := 'FALSE';
   END IF;

   DBMS_OUTPUT.PUT_LINE('Course: '      || v_course);
   DBMS_OUTPUT.PUT_LINE('Credits: '     || v_credits);
   DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));
   DBMS_OUTPUT.PUT_LINE('Heavy Course: '   || v_heavy_txt);
END;
/

-- ==========================================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Nyange Arnold | ID: 23094
-- ==========================================================
-- %TYPE: This is what I use to declare a variable that takes the same data type as a column, so the fetched value always fits
-- SELECT INTO: This is the query that fetches one row from the courses table and stores the columns into variables listed after INTO.
--  IF ... THEN ... END IF: this is the condition that only runs the code
-- inside it when the condition is true.

SET SERVEROUTPUT ON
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

   DBMS_OUTPUT.PUT_LINE('Course: '       || v_course_name);
   DBMS_OUTPUT.PUT_LINE('Instructor: '   || v_instructor);
   DBMS_OUTPUT.PUT_LINE('Credits: '      || v_credits);
   DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

   IF v_max_students <= 25 THEN
      DBMS_OUTPUT.PUT_LINE('Limited seats available!');
   END IF;
END;
/

-- ====================================================
-- TASK B3: %ROWTYPE with employee 22
-- Student: Nyange Arnold | ID: 23094
-- ====================================================
--- employees%ROWTYPE: this is what I use to declare a variable that holds
-- a whole row of the employees table, so every column becomes available.
--   One variable carries all columns at once, no need to declare each.
-- SELECT * INTO: this is the query that fetches the entire row of
-- employee 22 and stores it inside the %ROWTYPE variable. After that,
-- each column is read with v_emp.column_name.
-- MONTHS_BETWEEN(SYSDATE, hire_date): this is a date function that
-- counts the months from the hire date until today. Dividing by 12 and
-- using TRUNC gives the number of complete years worked.
-- EXTRACT(YEAR FROM hire_date): this is a date function that pulls out
-- only the year part of a date, which I use to show the hire year.

SET SERVEROUTPUT ON
DECLARE
   v_emp   employees%ROWTYPE;
   v_years NUMBER;
BEGIN
   SELECT * INTO v_emp FROM employees WHERE employee_id = 22;

   v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

   DBMS_OUTPUT.PUT_LINE('Name: '        || v_emp.first_name || ' ' || v_emp.last_name);
   DBMS_OUTPUT.PUT_LINE('Department: '  || v_emp.department);
   DBMS_OUTPUT.PUT_LINE('Salary: '      || v_emp.salary);
   DBMS_OUTPUT.PUT_LINE('Hire Year: '   || EXTRACT(YEAR FROM v_emp.hire_date));
   DBMS_OUTPUT.PUT_LINE('Years Worked: '|| v_years);
END;
/

----------------- SECTION C ----------------------
-- =====================================================
-- TASK C1: Employee Commission Checker
-- Student: Nyange Arnold | ID: 23094
-- =====================================================
-- %TYPE: this is what I use to declare variables that match the data
-- types of the employees columns.
-- SELECT INTO: this is the query that fetches the values of employee 1
-- and stores them so the rest of the code can use them.
-- IF / ELSIF / ELSE: this is the condition that checks the cases in
-- order and prints exactly one message. When a check is true its line
-- runs and the rest are skipped; if none match, the ELSE runs.
-- NVL(v_comm, 0): this is a function that turns a NULL commission into
-- 0 so the total potential earnings can always be calculated.
SET SERVEROUTPUT ON
DECLARE
   v_first employees.first_name%TYPE;
   v_last  employees.last_name%TYPE;
   v_sal   employees.salary%TYPE;
   v_comm  employees.commission_pct%TYPE;
   v_total employees.salary%TYPE;
BEGIN
   SELECT first_name, last_name, salary, commission_pct
   INTO v_first, v_last, v_sal, v_comm
   FROM employees
   WHERE employee_id = 1;

   IF v_comm IS NOT NULL AND v_sal > 80000 THEN
      DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
   ELSIF v_comm IS NOT NULL AND v_sal <= 80000 THEN
      DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
   ELSIF v_comm IS NULL AND v_sal > 90000 THEN
      DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
   ELSE
      DBMS_OUTPUT.PUT_LINE('Standard employee profile');
   END IF;

   v_total := v_sal + (v_sal * NVL(v_comm, 0));

   DBMS_OUTPUT.PUT_LINE('Name: '                    || v_first || ' ' || v_last);
   DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: '|| v_total);
END;
/

-- ===============================================================
-- TASK C2: Course availabilty check
-- Student: Nyange Arnold | ID: 23094
-- =================================================================
-- %TYPE: this is what I use to declare variables that match the data
-- types of the courses columns.
-- SELECT COUNT INTO: this is the query that counts the enrollments of
-- course 103 and stores the number in the enrolled variable.
-- IF / ELSIF / ELSE: this is the condition that checks which availability
-- stage the course is in. It compares the enrollment count against parts
-- of the max students value (50%, 80%) and prints the matching message.
SET SERVEROUTPUT ON
DECLARE
   v_name     courses.course_name%TYPE;
   v_max      courses.max_students%TYPE;
   v_enrolled NUMBER;
BEGIN
   SELECT course_name, max_students
   INTO v_name, v_max
   FROM courses
   WHERE course_id = 103;

   SELECT COUNT(*)
   INTO v_enrolled
   FROM enrollments
   WHERE course_id = 103;

   DBMS_OUTPUT.PUT_LINE('Course: '            || v_name);
   DBMS_OUTPUT.PUT_LINE('Max Capacity: '      || v_max);
   DBMS_OUTPUT.PUT_LINE('Current Enrollment: '|| v_enrolled);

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

-- ==========================================================
-- TASK C3: Student Age Check
-- Student: Nyange Arnold | ID: 23094
-- ==========================================================
-- %TYPE: this is what I use to declare variables that match the data
-- types of the students columns.
-- SELECT INTO: this is the query that fetches Tom Clark's details from
-- the students table using his id.
-- MONTHS_BETWEEN(SYSDATE, date_of_birth): this is a date function that
-- counts the months between the birth date and today. Dividing by 12 and
-- cleaning it with TRUNC gives the student's age in whole years.
-- IF / ELSIF / ELSE: this is the condition that prints the right age
-- group message based on the calculated age.
-- EXTRACT(YEAR FROM enrollment_date): this is a date function that takes
-- only the year part of the enrollment date, used by the second IF to
-- check if the student joined in the 2023 first-year cohort.
SET SERVEROUTPUT ON
DECLARE
   v_first  students.first_name%TYPE;
   v_last   students.last_name%TYPE;
   v_dob    students.date_of_birth%TYPE;
   v_enroll students.enrollment_date%TYPE;
   v_age    NUMBER;
BEGIN
   SELECT first_name, last_name, date_of_birth, enrollment_date
   INTO v_first, v_last, v_dob, v_enroll
   FROM students
   WHERE student_id = 1020;

   v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

   DBMS_OUTPUT.PUT_LINE('Name: ' || v_first || ' ' || v_last);
   DBMS_OUTPUT.PUT_LINE('Age: '  || v_age);

   IF v_age < 18 THEN
      DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
   ELSIF v_age <= 25 THEN
      DBMS_OUTPUT.PUT_LINE('Traditional student age');
   ELSE
      DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
   END IF;

   IF EXTRACT(YEAR FROM v_enroll) = 2023 THEN
      DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
   ELSE
      DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enroll));
   END IF;
END;
/

----------------- SECTION D ------------------------
-- =========================================================
-- TASK D1: Score to Grade Conversion
-- Student: Nyange Arnold | ID: 23094
-- =========================================================
-- %TYPE: this is what I use to declare variables that match the data
-- types of the enrollments columns.
-- SELECT INTO: this is the query that fetches the score and the stored
-- grade of enrollment 5.
-- CASE (searched): this is a condition that checks the score against
-- ranges and returns the matching letter. A NULL score falls through
-- every check and reaches ELSE, which gives 'Not yet graded'.
-- IF: this is the condition that compares the computed grade with the
-- stored one and prints whether they match or not.
SET SERVEROUTPUT ON
DECLARE
   v_score    enrollments.score%TYPE;
   v_stored   enrollments.grade%TYPE;
   v_computed VARCHAR2(20);
BEGIN
   SELECT score, grade
   INTO v_score, v_stored
   FROM enrollments
   WHERE enrollment_id = 5;

   v_computed := CASE WHEN v_score >= 90 THEN 'A'
                      WHEN v_score >= 80 THEN 'B'
                      WHEN v_score >= 70 THEN 'C'
                      WHEN v_score >= 60 THEN 'D'
                      WHEN v_score >= 0  THEN 'F'
                      ELSE 'Not yet graded'
                 END;

   DBMS_OUTPUT.PUT_LINE('Score: '         || v_score);
   DBMS_OUTPUT.PUT_LINE('Stored Grade: '  || v_stored);
   DBMS_OUTPUT.PUT_LINE('Computed Grade: '|| v_computed);

   IF v_computed = v_stored THEN
      DBMS_OUTPUT.PUT_LINE('Grade match: YES');
   ELSE
      DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored ||
                           ', computed ' || v_computed || ')');
   END IF;
END;
/

-- ========================================================
-- TASK D2: Department Building Codes
-- Student: Nyange Arnold | ID: 23094
-- ========================================================
-- SELECT INTO: this is the query that fetches the Computer Science row
-- from the departments table.
-- CASE (simple): this is a condition that compares the department name
-- against the listed values and assigns the matching building code.
-- Anything not on the list gets the ELSE code.
-- CASE (expression): this is a condition that checks the budget amount
-- and assigns the funding status word.
SET SERVEROUTPUT ON
DECLARE
   v_dept   departments.department_name%TYPE;
   v_loc    departments.location%TYPE;
   v_budget departments.budget%TYPE;
   v_code   VARCHAR2(30);
   v_status VARCHAR2(30);
BEGIN
   SELECT department_name, location, budget
   INTO v_dept, v_loc, v_budget
   FROM departments
   WHERE department_name = 'Computer Science';

   v_code := CASE v_dept
                WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
                WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
                WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
                WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
                WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
                ELSE 'BLD-GN | General Wing'
             END;

   v_status := CASE
                 WHEN v_budget > 600000     THEN 'Well Funded'
                 WHEN v_budget >= 400000    THEN 'Adequately Funded'
                 ELSE 'Underfunded'
               END;

   DBMS_OUTPUT.PUT_LINE('Department: '      || v_dept);
   DBMS_OUTPUT.PUT_LINE('Location: '        || v_loc);
   DBMS_OUTPUT.PUT_LINE('Building Code: '   || v_code);
   DBMS_OUTPUT.PUT_LINE('Budget: '          || v_budget);
   DBMS_OUTPUT.PUT_LINE('Budget Status: '   || v_status);
END;
/

-- ==========================================================
-- TASK D3: Job Title Rank
-- Student: Nyange Arnold | ID: 23094
-- =========================================================
-- %TYPE: this is what I use to declare variables that match the data
-- types of the employees columns.
-- SELECT INTO: this is the query that fetches employee 14's details.
-- CASE (searched): this is a condition that checks the job title and
-- returns the rank number for the first matching rule. LIKE is used to
-- catch any title that contains the word.
-- IF: this is the condition that checks the rank and salary to print
-- whether the employee is eligible for promotion.
SET SERVEROUTPUT ON
DECLARE
   v_first   employees.first_name%TYPE;
   v_last    employees.last_name%TYPE;
   v_title   employees.job_title%TYPE;
   v_salary  employees.salary%TYPE;
   v_rank    NUMBER(1);
   v_rank_t  VARCHAR2(30);
BEGIN
   SELECT first_name, last_name, job_title, salary
   INTO v_first, v_last, v_title, v_salary
   FROM employees
   WHERE employee_id = 14;

   v_rank := CASE
               WHEN v_title = 'Full Professor'                    THEN 1
               WHEN v_title = 'Associate Professor'               THEN 2
               WHEN v_title = 'Assistant Professor'               THEN 3
               WHEN v_title LIKE '%Developer%'
                 OR v_title LIKE '%Engineer%'                     THEN 4
               WHEN v_title LIKE '%Admin%'
                 OR v_title LIKE '%Coordinator%'                  THEN 5
               ELSE 6
             END;

   v_rank_t := CASE
                 WHEN v_title = 'Full Professor'    THEN 'Senior Academic'
                 WHEN v_title = 'Associate Professor' THEN 'Mid Academic'
                 WHEN v_title = 'Assistant Professor' THEN 'Junior Academic'
                 WHEN v_title LIKE '%Developer%'
                   OR v_title LIKE '%Engineer%'       THEN 'Technical Staff'
                 WHEN v_title LIKE '%Admin%'
                   OR v_title LIKE '%Coordinator%'    THEN 'Administrative Staff'
                 ELSE 'General Staff'
               END;

   DBMS_OUTPUT.PUT_LINE('Name: '      || v_first || ' ' || v_last);
   DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_title);
   DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank);
   DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_t);
   DBMS_OUTPUT.PUT_LINE('Salary: '    || v_salary);

   IF v_rank <= 2 AND v_salary < 100000 THEN
      DBMS_OUTPUT.PUT_LINE('Promotion eligible');
   ELSE
      DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
   END IF;
END;
/

--------------------- SECTION E -------------------
-- ===================================================
-- TASK E1: Tuition Fee Calculator (Basic LOOP)
-- Student: Nyange Arnold | ID: 23094
-- ===================================================
-- CURSOR: this is what I use to fetch the courses in id order starting
-- from 101, giving me their names and credits one by one.
-- OPEN / FETCH / CLOSE: these are the cursor commands that start the
-- cursor, pull each next course into variables, and finish it.
-- LOOP ... END LOOP: this is the basic loop that keeps repeating until
-- we make it stop.
-- EXIT WHEN: this is the condition that stops the loop. It stops either
-- when there are no more courses or when the credit total reached 15.
-- TO_CHAR(...,'FM999,999'): this is a formatting function that prints
-- money with thousand separators like the sample output.
SET SERVEROUTPUT ON
DECLARE
   CURSOR c_courses IS
      SELECT course_name, credits
      FROM courses
      WHERE course_id >= 101
      ORDER BY course_id;

   v_name       courses.course_name%TYPE;
   v_credits    courses.credits%TYPE;
   v_tot_cred   NUMBER := 0;
   v_tot_tuition NUMBER := 0;
   v_rate       NUMBER := 150000;
BEGIN
   OPEN c_courses;

   LOOP
      FETCH c_courses INTO v_name, v_credits;
      EXIT WHEN c_courses%NOTFOUND;

      v_tot_cred   := v_tot_cred + v_credits;
      v_tot_tuition := v_tot_tuition + (v_credits * v_rate);

      DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits ||
         ') | Total: ' || v_tot_cred || ' credits | RWF ' ||
         TO_CHAR(v_tot_tuition, 'FM999,999'));

      EXIT WHEN v_tot_cred >= 15;
   END LOOP;

   CLOSE c_courses;

   DBMS_OUTPUT.PUT_LINE('Final Total Credits: '    || v_tot_cred);
   DBMS_OUTPUT.PUT_LINE('Total Tuition: RWF '      || TO_CHAR(v_tot_tuition, 'FM999,999'));
   DBMS_OUTPUT.PUT_LINE('Average Cost Per Credit: RWF ' ||
         TO_CHAR(ROUND(v_tot_tuition / v_tot_cred, 2), 'FM999,999'));
END;
/

-- ===========================================
-- TASK E2: Computer Science Salary Report (WHILE Loop)
-- Student: Nyange Arnold | ID: 23094
-- ===========================================
-- CURSOR: this is what I use to fetch every Computer Science employee's
-- first name, last name and salary.
-- WHILE c_emp%FOUND LOOP: this is the WHILE loop that keeps running as
-- long as the cursor still has a valid row. %FOUND is the cursor state
-- that tells us whether the last FETCH returned a row.
-- FETCH: this is the command that pulls the next row into variables.
-- The one before the loop loads the first row, and the one inside the
-- loop loads the next row after each pass, so the loop can stop safely.
-- IF: these are the conditions that count high earners and low earners
-- and track the highest salary seen so far.
SET SERVEROUTPUT ON
DECLARE
   CURSOR c_emp IS
      SELECT first_name, last_name, salary
      FROM employees
      WHERE department = 'Computer Science';

   v_first  employees.first_name%TYPE;
   v_last   employees.last_name%TYPE;
   v_sal    employees.salary%TYPE;
   v_count  NUMBER := 0;
   v_total  NUMBER := 0;
   v_high   NUMBER := 0;
   v_low    NUMBER := 0;
   v_high_sal employees.salary%TYPE := 0;
   v_high_name employees.first_name%TYPE;
   v_high_last employees.last_name%TYPE;
BEGIN
   OPEN c_emp;
   FETCH c_emp INTO v_first, v_last, v_sal;

   WHILE c_emp%FOUND LOOP
      v_count := v_count + 1;
      v_total := v_total + v_sal;

      IF v_sal > 75000 THEN
         v_high := v_high + 1;
      END IF;

      IF v_sal < 65000 THEN
         v_low := v_low + 1;
      END IF;

      IF v_sal > v_high_sal THEN
         v_high_sal   := v_sal;
         v_high_name  := v_first;
         v_high_last  := v_last;
      END IF;

      FETCH c_emp INTO v_first, v_last, v_sal;
   END LOOP;

   CLOSE c_emp;

   DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
   DBMS_OUTPUT.PUT_LINE('Total Employees: '        || v_count);
   DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF '  || v_total);
   DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '     || ROUND(v_total / v_count, 2));
   DBMS_OUTPUT.PUT_LINE('High Earners (>75k): '    || v_high);
   DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '     || v_low);
   DBMS_OUTPUT.PUT_LINE('Highest Paid: '           || v_high_name || ' ' || v_high_last || ' - RWF ' || v_high_sal);
   DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: Academic Performance Table (FOR Loop)
-- Student: Nyange Arnold | ID: 23094
-- ===========================================
-- FOR i IN 1001..1010 LOOP: this is the numeric FOR loop that gives us
-- the student id automatically (i) and runs the body once per id. When
-- it reaches 1010 it stops on its own, no counter needed.
-- SELECT INTO: fetches each student's name, last name and GPA using the
-- loop variable i, and counts that student's enrollments.
-- CASE (expression): the first one turns the GPA into a performance
-- label, the second one turns the enrollment count into a load label.
-- Both store their answer in a variable.
-- IF: each one increases the correct counter for the performance label
-- so I can show the totals after the loop.
SET SERVEROUTPUT ON
DECLARE
   v_name students.first_name%TYPE;
   v_last students.last_name%TYPE;
   v_gpa  students.gpa%TYPE;
   v_enr  NUMBER;
   v_perf VARCHAR2(20);
   v_load VARCHAR2(20);
   v_cnt  NUMBER := 0;
   v_summa   NUMBER := 0;
   v_magna   NUMBER := 0;
   v_cum     NUMBER := 0;
   v_sat     NUMBER := 0;
   v_prob    NUMBER := 0;
BEGIN
   FOR i IN 1001..1010 LOOP
      SELECT first_name, last_name, gpa
      INTO v_name, v_last, v_gpa
      FROM students
      WHERE student_id = i;

      SELECT COUNT(*)
      INTO v_enr
      FROM enrollments
      WHERE student_id = i;

      v_perf := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                     WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                     WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                     WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                     ELSE 'Probation'
                END;

      v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                     WHEN v_enr <= 3 THEN 'Normal Load'
                     ELSE 'Full Load'
                END;

      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' ' || v_last ||
         ' | GPA:' || v_gpa || ' | ' || v_perf || ' | ' || v_load);

      v_cnt := v_cnt + 1;
      IF v_perf = 'Summa Cum Laude' THEN v_summa := v_summa + 1; END IF;
      IF v_perf = 'Magna Cum Laude' THEN v_magna := v_magna + 1; END IF;
      IF v_perf = 'Cum Laude'       THEN v_cum   := v_cum   + 1; END IF;
      IF v_perf = 'Satisfactory'    THEN v_sat   := v_sat   + 1; END IF;
      IF v_perf = 'Probation'       THEN v_prob  := v_prob  + 1; END IF;
   END LOOP;

   DBMS_OUTPUT.PUT_LINE('Students printed: '       || v_cnt);
   DBMS_OUTPUT.PUT_LINE('Summa Cum Laude count: '  || v_summa);
   DBMS_OUTPUT.PUT_LINE('Magna Cum Laude count: '  || v_magna);
   DBMS_OUTPUT.PUT_LINE('Cum Laude count: '        || v_cum);
   DBMS_OUTPUT.PUT_LINE('Satisfactory count: '     || v_sat);
   DBMS_OUTPUT.PUT_LINE('Probation count: '        || v_prob);
END;
/

------------------ SECTION F ---------------
-- ================================================
-- TASK F1: Employee Profile Report
-- Student: Nyange Arnold | ID: 23094
-- ===========================================
-- %ROWTYPE: holds Tom's whole employees row.
-- MONTHS_BETWEEN/12: converts months between hire date and today into
-- years with decimals, used to classify the service status.
-- IF / ELSIF: picks the service status from the years of service.
-- CASE: assigns the pay grade.
--   Pay grade ranges: 100k+ = 1, 85k-99.99k = 2, 70k-84.99k = 3,
--   55k-69.99k = 4, below 55k = 5.
-- FOR rec IN (SELECT ...): loop that goes over every employee in Tom's
-- department to count colleagues, find the highest salary, and count
-- who earns more than him.
-- TO_CHAR(x,'999,999'): formats numbers with thousand separators.
SET SERVEROUTPUT ON
DECLARE
   v_emp      employees%ROWTYPE;
   v_service  NUMBER;
   v_status   VARCHAR2(20);
   v_paygrade NUMBER(1);
   v_raise    VARCHAR2(30);
   v_proposed employees.salary%TYPE;
   v_colleagues NUMBER := 0;
   v_dept_high  employees.salary%TYPE := 0;
   v_more       NUMBER := 0;
BEGIN
   SELECT * INTO v_emp FROM employees WHERE employee_id = 5;

   v_service := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

   IF v_service < 2 THEN
      v_status := 'Probationary';
   ELSIF v_service <= 5 THEN
      v_status := 'Confirmed';
   ELSE
      v_status := 'Senior Staff';
   END IF;

   v_paygrade := CASE WHEN v_emp.salary >= 100000 THEN 1
                      WHEN v_emp.salary >= 85000  THEN 2
                      WHEN v_emp.salary >= 70000  THEN 3
                      WHEN v_emp.salary >= 55000  THEN 4
                      ELSE 5
                 END;

   IF v_service > 3 AND v_emp.salary < 85000 THEN
      v_raise    := 'Raise recommended';
      v_proposed := v_emp.salary * 1.10;
   ELSE
      v_raise    := 'No raise due';
      v_proposed := 0;
   END IF;

   FOR rec IN (SELECT employee_id, salary
               FROM employees
               WHERE department = v_emp.department) LOOP
      IF rec.employee_id <> v_emp.employee_id THEN
         v_colleagues := v_colleagues + 1;
      END IF;

      IF rec.salary > v_dept_high THEN
         v_dept_high := rec.salary;
      END IF;

      IF rec.employee_id <> v_emp.employee_id
         AND rec.salary > v_emp.salary THEN
         v_more := v_more + 1;
      END IF;
   END LOOP;

   DBMS_OUTPUT.PUT_LINE('========================================');
   DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
   DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
   DBMS_OUTPUT.PUT_LINE('========================================');
   DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
      ' (ID: ' || v_emp.employee_id || ')');
   DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
   DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
   DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
      ' | Years of Service: ' || ROUND(v_service, 1));
   DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
   DBMS_OUTPUT.PUT_LINE('');
   DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') ||
      ' | Pay Grade: ' || v_paygrade);
   DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
   DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, '999,999'));
   DBMS_OUTPUT.PUT_LINE('');
   DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
   DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_high, '999,999'));
   DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_more);
   DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

--------------------- SECTION G --------------------------
-- ===========================================
-- TASK G1: Computer Science summary (plain SQL)
-- Student: Nyange Arnold | ID: 23094
-- ===========================================
-- COUNT, SUM, AVG: the aggregate functions that add up the figures.
-- CASE inside SUM: counts only the rows that match the condition, used
-- for the high and low earner counts.
-- KEEP (DENSE_RANK FIRST ORDER BY salary DESC): picks the name of the
-- employee whose salary is first when sorted from highest to lowest,
-- so it pairs the name with the max salary.
-- MAX(salary): returns the highest salary value itself.
SELECT COUNT(*) AS total_employees,
       SUM(salary) AS total_salary_bill,
       ROUND(AVG(salary), 2) AS average_salary,
       SUM(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       SUM(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid,
       MAX(salary) AS highest_salary
FROM employees
WHERE department = 'Computer Science';

 

