-- ============================================================
-- INSY 8311 - Assignment 2 (PL/SQL Fundamentals) - STUDY SOLUTIONS
-- ASSUMED COLUMN NAMES (adjust to match your schema if different):
--   students(student_id, first_name, last_name, date_of_birth, enrollment_date, gpa)
--   courses(course_id, course_name, instructor, credits, max_students, department)
--   enrollments(enrollment_id, student_id, course_id, score, grade)
--   employees(employee_id, first_name, last_name, job_title, salary,
--             commission_pct, hire_date, department)
--   departments(department_id, department_name, location, budget)
-- Run first:  SET SERVEROUTPUT ON
-- ============================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TASK A1(a): Department overview (plain SQL)
-- ===========================================
-- LEFT JOIN keeps departments with no employees (COUNT/SUM give 0 via NVL).
-- Course count is a correlated subquery so it does NOT multiply employee rows.
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)               AS num_employees,
       NVL(SUM(e.salary), 0)              AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0)    AS avg_salary,
       (SELECT COUNT(*) FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1(b): Departments over budget
-- ===========================================
SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bill,
       SUM(e.salary) - d.budget AS over_budget
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- ===========================================
DECLARE
  v_course  VARCHAR2(100);
  v_credits NUMBER(1) := 4;                 -- any value 1..5
  v_start   DATE      := DATE '2024-09-01';
  v_heavy   BOOLEAN;
BEGIN
  SELECT course_name INTO v_course FROM courses WHERE course_id = 101;
  v_heavy := (v_credits >= 3);
  DBMS_OUTPUT.PUT_LINE('Course: '         || v_course);
  DBMS_OUTPUT.PUT_LINE('Credits: '        || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));
  -- BOOLEAN can't be concatenated: convert with CASE
  DBMS_OUTPUT.PUT_LINE('Heavy Course: '   || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- ===========================================
DECLARE
  v_name  courses.course_name%TYPE;
  v_instr courses.instructor%TYPE;
  v_cred  courses.credits%TYPE;
  v_max   courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO   v_name, v_instr, v_cred, v_max
  FROM   courses WHERE course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: '       || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: '   || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: '      || v_cred);
  DBMS_OUTPUT.PUT_LINE('Max students: ' || v_max);
  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- ===========================================
DECLARE
  r_emp employees%ROWTYPE;
BEGIN
  SELECT * INTO r_emp FROM employees WHERE employee_id = 22;
  DBMS_OUTPUT.PUT_LINE('Name: '       || r_emp.first_name || ' ' || r_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || r_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: '     || r_emp.salary);
  DBMS_OUTPUT.PUT_LINE('Hire year: '  || EXTRACT(YEAR FROM r_emp.hire_date));
  -- complete years = TRUNC of months/12
  DBMS_OUTPUT.PUT_LINE('Years worked: ' ||
      TRUNC(MONTHS_BETWEEN(SYSDATE, r_emp.hire_date) / 12));
END;
/

-- ===========================================
-- TASK C1: Commission checker (IF/ELSIF/ELSE)
-- ===========================================
DECLARE
  r_emp employees%ROWTYPE;
BEGIN
  SELECT * INTO r_emp FROM employees WHERE employee_id = 1;
  IF r_emp.commission_pct IS NOT NULL AND r_emp.salary > 80000 THEN
    DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
  ELSIF r_emp.commission_pct IS NOT NULL AND r_emp.salary <= 80000 THEN
    DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
  ELSIF r_emp.commission_pct IS NULL AND r_emp.salary > 90000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard employee profile');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' ||
      (r_emp.salary + r_emp.salary * NVL(r_emp.commission_pct, 0)));
END;
/

-- ===========================================
-- TASK C2: Course availability
-- ===========================================
DECLARE
  v_name     courses.course_name%TYPE;
  v_max      courses.max_students%TYPE;
  v_enrolled NUMBER;
  v_status   VARCHAR2(50);
BEGIN
  SELECT course_name, max_students INTO v_name, v_max
  FROM courses WHERE course_id = 103;
  -- count with SQL, never hardcode
  SELECT COUNT(*) INTO v_enrolled FROM enrollments WHERE course_id = 103;

  IF v_enrolled >= v_max THEN
    v_status := 'FULL, enrollment closed';
  ELSIF v_enrolled > v_max * 0.8 THEN
    v_status := 'Almost full, enroll soon';
  ELSIF v_enrolled >= v_max * 0.5 THEN
    v_status := 'Filling up, limited seats';
  ELSE
    v_status := 'Open, plenty of seats available';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: '   || v_name);
  DBMS_OUTPUT.PUT_LINE('Capacity: ' || v_max);
  DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: '   || v_status);
END;
/

-- ===========================================
-- TASK C3: Student age check
-- ===========================================
DECLARE
  r_stu students%ROWTYPE;
  v_age NUMBER;
BEGIN
  SELECT * INTO r_stu FROM students WHERE student_id = 1020;
  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, r_stu.date_of_birth) / 12);
  DBMS_OUTPUT.PUT_LINE(r_stu.first_name || ' ' || r_stu.last_name || ', age ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  -- separate IF as the task requires
  IF EXTRACT(YEAR FROM r_stu.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM r_stu.enrollment_date));
  END IF;
END;
/

-- ===========================================
-- TASK D1: Score to grade (searched CASE)
-- ===========================================
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
  FROM enrollments WHERE enrollment_id = 5;

  v_computed := CASE
                  WHEN v_score IS NULL THEN 'Not yet graded'  -- NULL check first!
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
-- TASK D2: Simple CASE + CASE expression
-- ===========================================
DECLARE
  r_dep departments%ROWTYPE;
  v_code VARCHAR2(40);
BEGIN
  SELECT * INTO r_dep FROM departments WHERE department_name = 'Computer Science';

  -- simple CASE: compares ONE expression to several constants
  v_code := CASE r_dep.department_name
              WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
              WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
              WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
              WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
              WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
              ELSE 'BLD-GN | General Wing'
            END;

  DBMS_OUTPUT.PUT_LINE('Department: ' || r_dep.department_name);
  DBMS_OUTPUT.PUT_LINE('Building: '   || v_code);
  -- CASE expression directly inside PUT_LINE
  DBMS_OUTPUT.PUT_LINE('Budget status: ' ||
      CASE WHEN r_dep.budget > 600000 THEN 'Well Funded'
           WHEN r_dep.budget >= 400000 THEN 'Adequately Funded'
           ELSE 'Underfunded' END);
END;
/

-- ===========================================
-- TASK D3: Job title rank (searched CASE with LIKE)
-- ===========================================
DECLARE
  r_emp   employees%ROWTYPE;
  v_rank  NUMBER;
  v_title VARCHAR2(30);
BEGIN
  SELECT * INTO r_emp FROM employees WHERE employee_id = 14;

  -- order matters: exact titles first, LIKE patterns after
  CASE
    WHEN r_emp.job_title = 'Full Professor'      THEN v_rank := 1; v_title := 'Senior Academic';
    WHEN r_emp.job_title = 'Associate Professor' THEN v_rank := 2; v_title := 'Mid Academic';
    WHEN r_emp.job_title = 'Assistant Professor' THEN v_rank := 3; v_title := 'Junior Academic';
    WHEN r_emp.job_title LIKE '%Developer%' OR r_emp.job_title LIKE '%Engineer%'
                                                  THEN v_rank := 4; v_title := 'Technical Staff';
    WHEN r_emp.job_title LIKE '%Admin%' OR r_emp.job_title LIKE '%Coordinator%'
                                                  THEN v_rank := 5; v_title := 'Administrative Staff';
    ELSE v_rank := 6; v_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || r_emp.first_name || ' ' || r_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job title: ' || r_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' - ' || v_title);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || r_emp.salary);
  IF v_rank <= 2 AND r_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - tuition calculator
-- ===========================================
DECLARE
  c_rate    CONSTANT NUMBER := 150000;
  v_id      courses.course_id%TYPE := 101;
  v_name    courses.course_name%TYPE;
  v_credits courses.credits%TYPE;
  v_total   NUMBER := 0;
BEGIN
  LOOP
    SELECT course_name, credits INTO v_name, v_credits
    FROM courses WHERE course_id = v_id;

    v_total := v_total + v_credits;
    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: '
        || v_total || ' credits | RWF ' || TO_CHAR(v_total * c_rate, 'FM999,999,999'));

    EXIT WHEN v_total >= 15;      -- exit condition checked after adding
    v_id := v_id + 1;             -- don't forget to advance, or infinite loop!
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final: ' || v_total || ' credits | RWF '
      || TO_CHAR(v_total * c_rate, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF '
      || TO_CHAR((v_total * c_rate) / v_total, 'FM999,999,999'));
END;
/

-- ===========================================
-- TASK E2: WHILE loop - department salary report
-- ===========================================
DECLARE
  CURSOR c_emp IS
    SELECT first_name, last_name, salary
    FROM employees WHERE department = 'Computer Science';
  r_emp     c_emp%ROWTYPE;
  v_count   NUMBER := 0;
  v_total   NUMBER := 0;
  v_high    NUMBER := 0;
  v_low     NUMBER := 0;
  v_top_sal NUMBER := 0;
  v_top_nm  VARCHAR2(100);
BEGIN
  OPEN c_emp;
  FETCH c_emp INTO r_emp;                 -- priming fetch
  WHILE c_emp%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + r_emp.salary;
    IF r_emp.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF r_emp.salary < 65000 THEN v_low  := v_low  + 1; END IF;
    IF r_emp.salary > v_top_sal THEN
      v_top_sal := r_emp.salary;
      v_top_nm  := r_emp.first_name || ' ' || r_emp.last_name;
    END IF;
    FETCH c_emp INTO r_emp;               -- fetch again at the END of the body
  END LOOP;
  CLOSE c_emp;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: '   || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF '    || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): '   || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '    || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_nm || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: Numeric FOR loop - performance table
-- ===========================================
DECLARE
  v_first  students.first_name%TYPE;
  v_last   students.last_name%TYPE;
  v_gpa    students.gpa%TYPE;
  v_enr    NUMBER;
  v_perf   VARCHAR2(20);
  v_load   VARCHAR2(20);
  v_printed NUMBER := 0;
  v_summa NUMBER := 0; v_magna NUMBER := 0; v_cum NUMBER := 0;
  v_sat   NUMBER := 0; v_prob  NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    BEGIN
      SELECT first_name, last_name, gpa INTO v_first, v_last, v_gpa
      FROM students WHERE student_id = i;
      SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

      v_perf := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                     WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                     WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                     WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                     ELSE 'Probation' END;
      v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                     WHEN v_enr <= 3 THEN 'Normal Load'
                     ELSE 'Full Load' END;

      -- count per label
      CASE v_perf
        WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
        WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
        WHEN 'Cum Laude'       THEN v_cum   := v_cum   + 1;
        WHEN 'Satisfactory'    THEN v_sat   := v_sat   + 1;
        ELSE                        v_prob  := v_prob  + 1;
      END CASE;

      v_printed := v_printed + 1;
      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first || ' ' || v_last
          || ' | GPA:' || v_gpa || ' | ' || v_perf || ' | ' || v_load);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN NULL;   -- skip IDs that don't exist
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa: ' || v_summa || ' | Magna: ' || v_magna || ' | Cum Laude: ' || v_cum
      || ' | Satisfactory: ' || v_sat || ' | Probation: ' || v_prob);
END;
/

-- ===========================================
-- TASK F1: Employee profile report (combined)
-- ===========================================
DECLARE
  r_emp      employees%ROWTYPE;
  v_years    NUMBER;
  v_service  VARCHAR2(20);
  v_grade    NUMBER;
  v_raise    VARCHAR2(30);
  v_proposed VARCHAR2(20) := 'N/A';
  v_colleagues NUMBER := 0;
  v_max_sal    NUMBER := 0;
  v_earn_more  NUMBER := 0;
BEGIN
  -- Step 1: profile
  SELECT * INTO r_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, r_emp.hire_date) / 12;
  IF v_years < 2 THEN v_service := 'Probationary';
  ELSIF v_years <= 5 THEN v_service := 'Confirmed';
  ELSE v_service := 'Senior Staff';
  END IF;

  -- Step 2: pay grade ranges (my design):
  --   grade 1: < 50,000 | 2: 50,000-64,999 | 3: 65,000-79,999
  --   grade 4: 80,000-94,999 | 5: >= 95,000
  v_grade := CASE WHEN r_emp.salary < 50000 THEN 1
                  WHEN r_emp.salary < 65000 THEN 2
                  WHEN r_emp.salary < 80000 THEN 3
                  WHEN r_emp.salary < 95000 THEN 4
                  ELSE 5 END;
  IF v_years > 3 AND r_emp.salary < 85000 THEN
    v_raise    := 'Raise recommended';
    v_proposed := TO_CHAR(r_emp.salary * 1.10, 'FM999,999');
  ELSE
    v_raise := 'No raise due';
  END IF;

  -- Step 3: department summary with FOR loop over a cursor query
  FOR rec IN (SELECT employee_id, salary FROM employees
              WHERE department = r_emp.department) LOOP
    IF rec.salary > v_max_sal THEN v_max_sal := rec.salary; END IF;  -- includes Tom, fine for dept max
    IF rec.employee_id <> r_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;
      IF rec.salary > r_emp.salary THEN v_earn_more := v_earn_more + 1; END IF;
    END IF;
  END LOOP;

  -- Step 4: report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || r_emp.first_name || ' ' || r_emp.last_name
                       || ' (ID: ' || r_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || r_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: '  || r_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(r_emp.hire_date, 'DD-MON-YY')
                       || ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(r_emp.salary, 'FM999,999')
                       || ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

-- ===========================================
-- TASK G1: Same figures as E2 in ONE plain SQL query
-- ===========================================
-- KEEP ... DENSE_RANK LAST picks the name belonging to the max salary.
SELECT COUNT(*)                                   AS total_employees,
       SUM(salary)                                AS total_salary_bill,
       ROUND(AVG(salary), 2)                      AS avg_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK LAST ORDER BY salary)   AS highest_paid_name,
       MAX(salary)                                AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';
