
--Section A: SQL Recap

--A1(a)
-- LEFT JOIN keeps departments that have no employees.
-- NVL turns the NULL sums/averages of those departments into 0.
-- The course count is a correlated subquery, so it is not multiplied by the employee rows.
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id) AS num_employees,
       NVL(SUM(e.salary), 0) AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0)  AS avg_salary,
       (SELECT COUNT(*)
          FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

--A1(b)
-- HAVING filters on the aggregated salary bill after GROUP BY.
SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

--Section B: Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT

--B1
SET SERVEROUTPUT ON;
DECLARE
  v_course  VARCHAR2(100);
  v_credits NUMBER(1) := 4;                  -- any value from 1 to 5
  v_start   DATE      := DATE '2024-09-01';
  v_heavy   BOOLEAN;
BEGIN
  -- take a real course name from the COURSES table
  SELECT course_name INTO v_course FROM courses WHERE course_id = 102;

  -- TRUE when credits are 3 or more, FALSE otherwise
  v_heavy := (v_credits >= 3);

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));
  -- a BOOLEAN can't be concatenated, so convert it to text with CASE
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

--B2

DECLARE
  v_name  courses.course_name%TYPE;
  v_instr courses.instructor%TYPE;
  v_cred  courses.credits%TYPE;
  v_max   courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
    INTO v_name, v_instr, v_cred, v_max
    FROM courses
   WHERE course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_cred);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/


--B3

DECLARE
  v_emp   employees%ROWTYPE;   -- holds the whole row
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;

  -- complete years = whole years between the hire date and today
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Complete Years of Service: ' || v_years);
END;
/

--Section C: IF / ELSIF / ELSE Conditions

--C1
SET SERVEROUTPUT ON;
DECLARE
  v_emp   employees%ROWTYPE;
  v_total NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 1;

  -- the branches are checked in order, so exactly one message prints
  IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
    DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
  ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
    DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
  ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard employee profile');
  END IF;

  -- NVL treats a missing commission as 0
  v_total := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_total, 'FM999,999.00'));
END;
/

--C2
DECLARE
  v_name courses.course_name%TYPE;
  v_max courses.max_students%TYPE;
  v_enrolled NUMBER;
  v_status   VARCHAR2(60);
BEGIN
  SELECT course_name, max_students INTO v_name, v_max
    FROM courses WHERE course_id = 103;

  -- count the enrollments for this course
  SELECT COUNT(*) INTO v_enrolled
    FROM enrollments WHERE course_id = 103;

  IF v_enrolled < v_max * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_max * 0.8 THEN       -- 50% up to and including 80%
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_max THEN              -- above 80% but not full
    v_status := 'Almost full, enroll soon';
  ELSE
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max);
  DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/

--C3
DECLARE
  v_stu students%ROWTYPE;
  v_age NUMBER;
BEGIN
  SELECT * INTO v_stu FROM students WHERE student_id = 1020;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_stu.date_of_birth) / 12);

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_stu.first_name || ' ' || v_stu.last_name || ' | Age: ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  -- separate IF for the cohort note
  IF EXTRACT(YEAR FROM v_stu.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollment_date));
  END IF;
END;
/

--Section D: CASE Statements and Expressions

--D1
SET SERVEROUTPUT ON;
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
    FROM enrollments
   WHERE enrollment_id = 5;

  -- searched CASE statement; the NULL test goes first because
  -- comparing NULL with >= is never true and would fall through to 'F'
  CASE
    WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
    WHEN v_score >= 90   THEN v_computed := 'A';
    WHEN v_score >= 80   THEN v_computed := 'B';
    WHEN v_score >= 70   THEN v_computed := 'C';
    WHEN v_score >= 60   THEN v_computed := 'D';
    ELSE v_computed := 'F';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL') ||
                       ' | Stored grade: ' || NVL(v_stored, 'NULL') ||
                       ' | Computed grade: ' || v_computed);

  IF v_stored = v_computed THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') ||
                         ', computed ' || v_computed || ')');
  END IF;
END;
/

--D2
DECLARE
  v_dept departments%ROWTYPE;
  v_code VARCHAR2(40);
BEGIN
  SELECT * INTO v_dept
    FROM departments
   WHERE department_name = 'Computer Science';

  -- simple CASE: one expression compared against several values
  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_code := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_code := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_code := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_code := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_code := 'BLD-PS | Humanities Wing';
    ELSE v_code := 'BLD-GN | General Wing';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_code);
  DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));

  -- CASE expression inside PUT_LINE (it returns a value, unlike a CASE statement)
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' ||
    CASE WHEN v_dept.budget > 600000  THEN 'Well Funded'
         WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
         ELSE 'Underfunded'
    END);
END;
/

--D3

SET SERVEROUTPUT ON;
DECLARE
  v_emp   employees%ROWTYPE;
  v_rank  NUMBER;
  v_title VARCHAR2(30);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

  -- searched CASE on job_title; the first matching WHEN wins,
  -- so the exact titles are tested before the LIKE patterns
  CASE
    WHEN v_emp.job_title = 'Full Professor' THEN
      v_rank := 1; v_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN
      v_rank := 2; v_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN
      v_rank := 3; v_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN
      v_rank := 4; v_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
      v_rank := 5; v_title := 'Administrative Staff';
    ELSE
      v_rank := 6; v_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank);
  DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_title);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999'));

  -- rank 2 or better means a rank number of 2 or lower
  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

--Section E: Loops

--E1
SET SERVEROUTPUT ON;
DECLARE
  c_rate          CONSTANT NUMBER := 150000;        -- RWF per credit
  v_course_id     courses.course_id%TYPE := 101;    -- start at course 101
  v_name          courses.course_name%TYPE;
  v_credits       courses.credits%TYPE;
  v_total_credits NUMBER := 0;
  v_total_fee     NUMBER := 0;
BEGIN
  LOOP
    -- fetch the current course
    SELECT course_name, credits INTO v_name, v_credits
      FROM courses
     WHERE course_id = v_course_id;

    -- update the running totals
    v_total_credits := v_total_credits + v_credits;
    v_total_fee     := v_total_credits * c_rate;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
                         v_total_credits || ' credits | RWF ' ||
                         TO_CHAR(v_total_fee, 'FM999,999,999'));

    EXIT WHEN v_total_credits >= 15;       -- stop once 15 credits are reached
    v_course_id := v_course_id + 1;        -- move to the next course_id
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' ||
                       TO_CHAR(v_total_fee, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
                       TO_CHAR(v_total_fee / v_total_credits, 'FM999,999'));
END;
/

--E2

DECLARE
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
      FROM employees
     WHERE department = 'Computer Science';
  r_emp      c_cs%ROWTYPE;
  v_count    NUMBER := 0;
  v_total    NUMBER := 0;
  v_high     NUMBER := 0;
  v_low      NUMBER := 0;
  v_top_sal  NUMBER := 0;
  v_top_name VARCHAR2(101);
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO r_emp;                     -- first fetch before the loop

  WHILE c_cs%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + r_emp.salary;

    IF r_emp.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF r_emp.salary < 65000 THEN v_low  := v_low  + 1; END IF;

    -- track the highest-paid employee
    IF r_emp.salary > v_top_sal THEN
      v_top_sal  := r_emp.salary;
      v_top_name := r_emp.first_name || ' ' || r_emp.last_name;
    END IF;

    FETCH c_cs INTO r_emp;                   -- fetch the next row, or the loop never ends
  END LOOP;
  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

--E3

SET SERVEROUTPUT ON;
DECLARE
  v_name    VARCHAR2(101);
  v_gpa     students.gpa%TYPE;
  v_enr     NUMBER;
  v_label   VARCHAR2(20);
  v_load    VARCHAR2(20);
  v_printed NUMBER := 0;
  n_summa   NUMBER := 0;
  n_magna   NUMBER := 0;
  n_cum     NUMBER := 0;
  n_sat     NUMBER := 0;
  n_prob    NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    -- name and GPA of the current student
    SELECT first_name || ' ' || last_name, gpa
      INTO v_name, v_gpa
      FROM students
     WHERE student_id = i;

    -- number of enrollments for this student
    SELECT COUNT(*) INTO v_enr
      FROM enrollments
     WHERE student_id = i;

    -- first CASE: performance label (tested from the highest GPA down)
    v_label := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                    WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                    WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                    WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                    ELSE 'Probation' END;

    -- second CASE: course load
    v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                   WHEN v_enr <= 3 THEN 'Normal Load'
                   ELSE 'Full Load' END;

    -- keep a counter for each performance label
    CASE v_label
      WHEN 'Summa Cum Laude' THEN n_summa := n_summa + 1;
      WHEN 'Magna Cum Laude' THEN n_magna := n_magna + 1;
      WHEN 'Cum Laude'       THEN n_cum   := n_cum   + 1;
      WHEN 'Satisfactory'    THEN n_sat   := n_sat   + 1;
      ELSE                        n_prob  := n_prob  + 1;
    END CASE;

    v_printed := v_printed + 1;
    DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || v_gpa ||
                         ' | ' || v_label || ' | ' || v_load);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || n_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || n_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || n_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || n_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: '       || n_prob);
END;
/

--Section F: Combined Challenge

--F1

SET SERVEROUTPUT ON;
DECLARE
  v_emp        employees%ROWTYPE;
  v_years      NUMBER;
  v_status     VARCHAR2(20);
  v_grade      NUMBER;
  v_raise      VARCHAR2(30);
  v_proposed   VARCHAR2(30);
  v_colleagues NUMBER := 0;
  v_max_sal    NUMBER := 0;
  v_earn_more  NUMBER := 0;
BEGIN
  -- Step 1: Profile
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN
    v_status := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_status := 'Confirmed';
  ELSE
    v_status := 'Senior Staff';
  END IF;

  -- Step 2: Salary analysis
  -- Pay grade ranges (my design):
  --   Grade 1: salary below 50,000
  --   Grade 2: 50,000 to 64,999
  --   Grade 3: 65,000 to 74,999
  --   Grade 4: 75,000 to 84,999
  --   Grade 5: 85,000 and above
  v_grade := CASE WHEN v_emp.salary < 50000 THEN 1
                  WHEN v_emp.salary < 65000 THEN 2
                  WHEN v_emp.salary < 75000 THEN 3
                  WHEN v_emp.salary < 85000 THEN 4
                  ELSE 5 END;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise    := 'Raise recommended';
    v_proposed := 'RWF ' || TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
  ELSE
    v_raise    := 'No raise due';
    v_proposed := 'N/A';
  END IF;

  -- Step 3: Department summary with a FOR loop
  FOR r IN (SELECT employee_id, salary
              FROM employees
             WHERE department = v_emp.department) LOOP
    -- the highest salary is taken over the whole department
    IF r.salary > v_max_sal THEN
      v_max_sal := r.salary;
    END IF;
    -- colleagues exclude Tom himself
    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN
        v_earn_more := v_earn_more + 1;
      END IF;
    END IF;
  END LOOP;

  -- Step 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                       ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||
                       ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

--Section G: SQL

--G1

-- One plain SQL query returning the same figures as the E2 report.
-- COUNT(CASE ...) counts only the rows where the condition is true.
-- KEEP (DENSE_RANK LAST ORDER BY salary) picks the name from the row with the highest salary.
SELECT COUNT(*)                                   AS total_employees,
       SUM(salary)                                AS total_salary_bill,
       ROUND(AVG(salary), 2)                      AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK LAST ORDER BY salary)   AS highest_paid_name,
       MAX(salary)                                AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';