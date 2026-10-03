-- ============================================
-- TASK A1(a): Department summary (SQL recap)
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I start from DEPARTMENTS so every department shows up, even the ones
-- with no employees. That's why I used a LEFT JOIN to EMPLOYEES.
-- I count e.employee_id instead of * so an empty department gives 0, not 1.
-- NVL swaps the NULL totals for 0 when a department has nobody in it.
-- For the courses, I used a subquery that runs for each department and
-- counts the courses with the same department name.
SELECT d.department_name, d.location,
       COUNT(e.employee_id) AS num_employees,
       NVL(SUM(e.salary), 0) AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,
       (SELECT COUNT(*) FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM   departments d LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ============================================
-- TASK A1(b): Departments over budget
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I group the employees by department and add up their salaries.
-- The check "salary bill > budget" has to use HAVING, because WHERE
-- can't filter on a SUM. The last column is just the bill minus the budget.
SELECT d.department_name, d.budget,
       SUM(e.salary) AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM   departments d JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- ============================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I declared the course name and credits with %TYPE so they always match
-- the columns in COURSES (VARCHAR2(100) and NUMBER(1)), as the task asks.
-- The course comes from a SELECT INTO instead of being typed in by hand.
-- The date is set directly to 01-SEP-2024, as the task says.
-- DBMS_OUTPUT can't print a BOOLEAN, so I use a CASE to turn it into
-- the text 'TRUE' or 'FALSE' before printing.
SET SERVEROUTPUT ON
DECLARE
  v_course_name  courses.course_name%TYPE;
  v_credits courses.credits%TYPE;
  v_start_date DATE := DATE '2024-09-01';
  v_heavy BOOLEAN;
BEGIN
  SELECT course_name, credits INTO   v_course_name, v_credits FROM   courses
  WHERE  course_id = 102;
  -- a course is "heavy" when it has 3 or more credits
  v_heavy := (v_credits >= 3);
  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' ||
      CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ============================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- Each variable is declared with %TYPE of its own column, so I don't have
-- to guess the data types. SELECT INTO pulls the one row for course 110
-- straight into the variables. After printing, a simple IF checks the
-- seats and prints the warning when there are 25 or fewer.
DECLARE
  v_name courses.course_name%TYPE;
  v_teacher courses.instructor%TYPE;
  v_credits courses.credits%TYPE;
  v_max courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO v_name, v_teacher, v_credits, v_max FROM   courses
  WHERE  course_id = 110;
  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_teacher);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);
  IF v_max <= 25 THEN
  DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- ============================================
-- TASK B3: %ROWTYPE
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- v_emp is declared as employees%ROWTYPE, so it holds a whole employee row
-- and I can read each column with v_emp.column_name.
-- The hire year comes from EXTRACT(YEAR FROM hire_date).
-- For the complete years worked, I take the months between the hire date
-- and today, divide by 12 and TRUNC it, so a partial year doesn't count.
DECLARE
  v_emp employees%ROWTYPE;
  v_years NUMBER;
BEGIN
  SELECT * INTO   v_emp FROM   employees WHERE  employee_id = 22;
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);
  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_emp.salary, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Years at the university: ' || v_years);
END;
/

-- ============================================
-- TASK C1: Employee Commission Checker
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I fetch the whole row for employee 1 into a %ROWTYPE variable.
-- The IF/ELSIF/ELSE checks the commission first, because two of the four
-- messages depend on it being NOT NULL. Only one branch can run, so only
-- one message prints. Total earnings use NVL so a NULL commission counts as 0.
DECLARE
  v_emp employees%ROWTYPE;
  v_total  NUMBER;
BEGIN
  SELECT * INTO v_emp FROM   employees WHERE  employee_id = 1;
  IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
    DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
  ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
    DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
  ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard employee profile');
  END IF;
  -- total potential earnings = salary + (salary * commission)
  v_total := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || TO_CHAR(v_total, 'FM999,999.00'));
END;
/

-- ============================================
-- TASK C2: Course Availability Check
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I get the course details with SELECT INTO, then count the enrollments
-- for that course in a second SELECT INTO (COUNT always returns one row,
-- so it never raises NO_DATA_FOUND).
-- The IF/ELSIF goes from the emptiest case to the fullest. Because each
-- branch is only reached when the one before it was false, the ranges
-- don't overlap and nothing falls through the gaps.
DECLARE
  v_name courses.course_name%TYPE; 
  v_max courses.max_students%TYPE;
  v_enrolled  NUMBER; 
  v_status    VARCHAR2(50);
BEGIN
  SELECT course_name, max_students INTO v_name, v_max FROM courses WHERE course_id = 103;
  SELECT COUNT(*) INTO   v_enrolled FROM   enrollments WHERE  course_id = 103;
  IF v_enrolled < v_max * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_max * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_max THEN
    v_status := 'Almost full, enroll soon';
  ELSE
    v_status := 'FULL, enrollment closed';
  END IF;
  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Maximum capacity: ' || v_max);
  DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/

-- ============================================
-- TASK C3: Student Age Check
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I fetch student 1020 into a %ROWTYPE variable. The age is the months
-- between his birth date and today, divided by 12 and TRUNCated so only
-- complete years count.
-- The first IF/ELSIF/ELSE picks the age group. The second IF is separate,
-- as the task asks, and looks at the year of his enrollment_date.
DECLARE
  v_stu  students%ROWTYPE;
  v_age  NUMBER;
BEGIN
  SELECT * INTO v_stu FROM   students WHERE  student_id = 1020;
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

-- ============================================
-- TASK D1: Score to Grade Conversion
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I fetch the score and the stored grade of enrollment 5 with %TYPE variables.
-- A searched CASE turns the score into a letter. The NULL check goes first,
-- because a NULL score would otherwise fall through every comparison.
-- CASE checks top to bottom, so I only need the lower limit of each range.
-- v_computed is a plain VARCHAR2(20) because 'Not yet graded' is too long
-- for the grade column's type.
-- At the end I compare my computed grade with the stored one.
DECLARE
  v_score enrollments.score%TYPE;
  v_stored enrollments.grade%TYPE;
  v_computed  VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored FROM enrollments WHERE enrollment_id = 5;
  CASE
    WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
    WHEN v_score >= 90 THEN v_computed := 'A';
    WHEN v_score >= 80 THEN v_computed := 'B';
    WHEN v_score >= 70 THEN v_computed := 'C';
    WHEN v_score >= 60 THEN v_computed := 'D';
    ELSE v_computed := 'F';
  END CASE;
  DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);
  DBMS_OUTPUT.PUT_LINE('Stored grade: ' || v_stored);
  DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);
  IF v_stored = v_computed THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored ||
                         ', computed ' || v_computed || ')');
  END IF;
END;
/

-- ============================================
-- TASK D2: Department Building Codes
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I fetch the Computer Science row into a %ROWTYPE variable.
-- A simple CASE on department_name gives the building code, with ELSE
-- as the General Wing for any other department.
-- For the budget status I put a searched CASE expression directly inside
-- the PUT_LINE, so I don't need a separate variable for it.
DECLARE
  v_dept departments%ROWTYPE;
  v_building  VARCHAR2(40);
BEGIN
  SELECT * INTO v_dept FROM   departments WHERE  department_name = 'Computer Science';
  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_building := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics' THEN v_building := 'BLD-MT | Science Wing';
    WHEN 'Business' THEN v_building := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering' THEN v_building := 'BLD-EN | Technical Wing';
    WHEN 'Psychology' THEN v_building := 'BLD-PS | Humanities Wing';
    ELSE  v_building := 'BLD-GN | General Wing';
  END CASE;
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building: ' || v_building);
  DBMS_OUTPUT.PUT_LINE('Budget: ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Budget status: ' ||
    CASE
      WHEN v_dept.budget > 600000  THEN 'Well Funded'
      WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
      ELSE                              'Underfunded'
    END);
END;
/

-- ============================================
-- TASK D3: Job Title Rank
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I fetch employee 14 into a %ROWTYPE variable. A searched CASE on job_title
-- sets the rank number and the rank title together in each branch.
-- The exact titles go first and the LIKE checks come after them.
-- LIKE '%Developer%' catches any title that contains the word, such as
-- 'DevOps Engineer' or 'Full Stack Developer'.
-- At the end an IF decides promotion: rank 2 or better and salary under 100,000.
DECLARE
  v_emp employees%ROWTYPE;
  v_rank NUMBER;
  v_rank_title VARCHAR2(30);
BEGIN
  SELECT * INTO   v_emp FROM   employees WHERE  employee_id = 14;
  CASE
    WHEN v_emp.job_title = 'Full Professor' THEN
      v_rank := 1;  v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN
      v_rank := 2;  v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN
      v_rank := 3;  v_rank_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%'
      OR v_emp.job_title LIKE '%Engineer%' THEN
      v_rank := 4;  v_rank_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%'
      OR v_emp.job_title LIKE '%Coordinator%' THEN
      v_rank := 5;  v_rank_title := 'Administrative Staff';
    ELSE
      v_rank := 6;  v_rank_title := 'General Staff';
  END CASE;
  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank number: ' || v_rank);
  DBMS_OUTPUT.PUT_LINE('Rank title: ' || v_rank_title);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || TO_CHAR(v_emp.salary, 'FM999,999'));
  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- ============================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- The tuition rate (RWF 150,000 per credit) is in a constant so I only
-- type it once. The loop starts at course 101 and goes up one course_id
-- each time round. In every pass I fetch the course, add its credits to
-- the running total and print the line. EXIT WHEN comes after the adding,
-- so the loop stops once the total reaches 15 credits. It can end above 15
-- because a whole course is always added.
-- The average cost per credit is the total cost divided by the total credits.
DECLARE
  c_rate CONSTANT NUMBER := 150000;
  v_id  courses.course_id%TYPE := 101;
  v_name courses.course_name%TYPE;
  v_credits  courses.credits%TYPE;
  v_total_credits  NUMBER := 0;
  v_total_cost  NUMBER := 0;
BEGIN
  LOOP
    SELECT course_name, credits INTO v_name, v_credits FROM courses
    WHERE  course_id = v_id;
    v_total_credits := v_total_credits + v_credits;
    v_total_cost    := v_total_credits * c_rate;
    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ')'
      || ' | Total: ' || v_total_credits || ' credits'
      || ' | RWF ' || TO_CHAR(v_total_cost, 'FM999,999,999'));
    EXIT WHEN v_total_credits >= 15;
    v_id := v_id + 1;  -- go to the next course
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits');
  DBMS_OUTPUT.PUT_LINE('Final cost: RWF ' || TO_CHAR(v_total_cost, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF '
    || TO_CHAR(v_total_cost / v_total_credits, 'FM999,999,999'));
END;
/

-- ============================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- I used an explicit cursor with all the Computer Science employees.
-- I FETCH once before the loop, so %FOUND has a value to check, and the
-- WHILE keeps going as long as the last fetch found a row. The FETCH at
-- the bottom of the loop moves to the next employee. Without it the loop
-- would never end.
-- Inside the loop I add up the salaries, count the high earners (above
-- 75,000) and low earners (below 65,000), and remember the highest
-- salary and whose it is.
DECLARE
  CURSOR c_cs IS
SELECT first_name, last_name, salary FROM employees WHERE department = 'Computer Science';
  v_row c_cs%ROWTYPE;
  v_count     NUMBER := 0;
  v_total     NUMBER := 0;
  v_high      NUMBER := 0;
  v_low       NUMBER := 0;
  v_max_sal   employees.salary%TYPE := 0;
  v_max_name  VARCHAR2(101);
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_row;
  WHILE c_cs%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + v_row.salary;
    IF v_row.salary > 75000 THEN
      v_high := v_high + 1;
    END IF;
    IF v_row.salary < 65000 THEN
      v_low := v_low + 1;
    END IF;
    IF v_row.salary > v_max_sal THEN
      v_max_sal  := v_row.salary;
      v_max_name := v_row.first_name || ' ' || v_row.last_name;
    END IF;
    FETCH c_cs INTO v_row;  -- next employee
  END LOOP;
  CLOSE c_cs;
  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '
    || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,990.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF '
    || TO_CHAR(v_max_sal, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 42, '='));
END;
/

-- ============================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- The FOR loop counts i from 1001 to 1010, so I don't have to declare
-- or increase i myself. For each id I fetch the name and GPA, then count
-- that student's enrollments with COUNT(*), which always returns a row,
-- even when the count is 0.
-- The first CASE gives the performance label from the GPA. It also adds 1
-- to the counter for that label, so I can print the totals at the end.
-- The second CASE gives the course load from the number of enrollments.
-- RPAD pads the name and label so the columns line up like the sample.
DECLARE
  v_first students.first_name%TYPE;
  v_last  students.last_name%TYPE;
  v_gpa  students.gpa%TYPE;
  v_enrolled  NUMBER;
  v_label  VARCHAR2(20);
  v_load VARCHAR2(20);
  v_printed  NUMBER := 0;
  v_summa  NUMBER := 0;
  v_magna  NUMBER := 0;
  v_cum  NUMBER := 0;
  v_sat NUMBER := 0;
  v_prob NUMBER := 0;
BEGIN
  FOR i IN 1001..1010 LOOP
 SELECT first_name, last_name, gpa INTO   v_first, v_last, v_gpa FROM   students
 WHERE  student_id = i;
  SELECT COUNT(*) INTO   v_enrolled FROM   enrollments WHERE  student_id = i;
    CASE
      WHEN v_gpa >= 3.9 THEN
        v_label := 'Summa Cum Laude'; v_summa := v_summa + 1;
      WHEN v_gpa >= 3.7 THEN
        v_label := 'Magna Cum Laude'; v_magna := v_magna + 1;
      WHEN v_gpa >= 3.5 THEN
        v_label := 'Cum Laude'; v_cum := v_cum + 1;
      WHEN v_gpa >= 3.0 THEN
        v_label := 'Satisfactory'; v_sat   := v_sat + 1;
      ELSE
        v_label := 'Probation'; v_prob  := v_prob + 1;
    END CASE;
    CASE
      WHEN v_enrolled >= 4 THEN v_load := 'Full Load';
      WHEN v_enrolled >= 2 THEN v_load := 'Normal Load';
      ELSE  v_load := 'Under-enrolled';
    END CASE;
    DBMS_OUTPUT.PUT_LINE('ID:' || i
      || ' | ' || RPAD(v_first || ' ' || v_last, 15)
      || ' | GPA:' || v_gpa
      || ' | ' || RPAD(v_label, 17)
      || ' | ' || v_load);
    v_printed := v_printed + 1;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: ' || v_prob);
END;
/

-- ============================================
-- TASK F1: Employee Profile Report
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- STEP 1: I fetch Tom's whole row (employee 5) into a %ROWTYPE variable.
-- Years of service are the months since his hire date divided by 12.
-- The IF/ELSIF/ELSE gives the service status.
-- STEP 2: A searched CASE gives the pay grade from these salary ranges:
--   below 55,000 = 1 | 55,000 to 64,999 = 2 | 65,000 to 74,999 = 3
--   75,000 to 84,999 = 4 | 85,000 and above = 5
-- If he has more than 3 years of service and a salary below 85,000, a raise
-- is recommended and the proposed salary is salary * 1.10.
-- Otherwise the proposed salary stays the same as his current salary.
-- STEP 3: A FOR loop goes through every employee in Tom's department except
-- Tom. His department comes from his own row, so nothing is typed in by hand.
-- In each pass I count the colleague, keep the highest salary, and count
-- the colleagues who earn more than Tom.
-- STEP 4: I print everything in the layout from the task.
DECLARE
  v_emp employees%ROWTYPE;
  v_years NUMBER;
  v_status VARCHAR2(20);
  v_grade NUMBER;
  v_raise_msg VARCHAR2(20);
  v_proposed NUMBER;
  v_colleagues NUMBER := 0;
  v_max_sal employees.salary%TYPE := 0;
  v_more NUMBER := 0;
BEGIN
  SELECT * INTO v_emp FROM   employees WHERE  employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;
  IF v_years < 2 THEN
    v_status := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_status := 'Confirmed';
  ELSE
    v_status := 'Senior Staff';
  END IF;
  -- Step 2: salary analysis
  CASE
    WHEN v_emp.salary < 55000 THEN v_grade := 1;
    WHEN v_emp.salary < 65000 THEN v_grade := 2;
    WHEN v_emp.salary < 75000 THEN v_grade := 3;
    WHEN v_emp.salary < 85000 THEN v_grade := 4;
    ELSE                           v_grade := 5;
  END CASE;
  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise_msg := 'Raise recommended';
    v_proposed  := v_emp.salary * 1.10;
  ELSE
    v_raise_msg := 'No raise due';
    v_proposed  := v_emp.salary;
  END IF;
  -- Step 3: department summary (colleagues only, so Tom is excluded)
  FOR r IN (SELECT salary FROM   employees WHERE  department = v_emp.department
            AND    employee_id <> v_emp.employee_id) LOOP
    v_colleagues := v_colleagues + 1;
    IF r.salary > v_max_sal THEN v_max_sal := r.salary;
    END IF;
    IF r.salary > v_emp.salary THEN v_more := v_more + 1;
    END IF;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 40, '='));
  DBMS_OUTPUT.PUT_LINE('   EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('   AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 40, '='));
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name
                       || ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY')
                       || ' | Years of Service: ' || TO_CHAR(ROUND(v_years, 1), 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 40, '-'));
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999')
                       || ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_msg);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 40, '-'));
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_more);
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 40, '='));
END;
/

-- ============================================
-- TASK G1: Computer Science salary report in plain SQL
-- Student: Munana Leslie | ID: 29638
-- ============================================
-- One query over the Computer Science employees. COUNT, SUM and AVG give
-- the total employees, salary bill and average salary.
-- For high and low earners I put a CASE inside SUM: it adds 1 for each
-- employee who meets the condition and 0 for the rest, so the sum is the count.
-- The highest-paid name uses KEEP (DENSE_RANK FIRST ORDER BY salary DESC),
-- which picks the name from the row with the biggest salary.
-- MAX(salary) gives that salary. WHERE keeps only Computer Science.
SELECT COUNT(*) AS total_employees, SUM(salary) AS total_salary_bill,
       ROUND(AVG(salary), 2) AS average_salary,
       SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
       SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC)   AS highest_paid,
       MAX(salary)                       AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';