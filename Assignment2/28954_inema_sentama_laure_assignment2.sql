-- ===========================================
-- TASK A1(a): Department Summary
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================

SELECT
    d.department_name,
    d.location,
    COUNT(e.employee_id) AS number_of_employees,
    NVL(SUM(e.salary), 0) AS total_salary_bill,
    NVL(ROUND(AVG(e.salary), 2), 0) AS average_salary,
    (
        SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name
    ) AS number_of_courses
FROM departments d
LEFT JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.location
ORDER BY
    total_salary_bill DESC;

    -- ===========================================
-- TASK A1(b): Departments Over Budget
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================

SELECT
    d.department_name,
    d.budget,
    SUM(e.salary) AS total_salary_bill,
    SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
    ON e.department = d.department_name
GROUP BY
    d.department_name,
    d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY
    amount_over_budget DESC;

    -- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================

DECLARE
    v_course_name VARCHAR2(100) := 'Database Management Systems';
    v_credits NUMBER(1) := 4;
    v_semester_start DATE := DATE '2024-09-01';
    v_heavy_course BOOLEAN;
BEGIN
    -- A course with 3 or more credits is considered heavy
    v_heavy_course := v_credits >= 3;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE(
        'Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY')
    );

    IF v_heavy_course THEN
        DBMS_OUTPUT.PUT_LINE('Heavy Course: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Heavy Course: FALSE');
    END IF;
END;
/
-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_name   courses.course_name%TYPE;
  v_instr  courses.instructor%TYPE;
  v_cred   courses.credits%TYPE;
  v_max    courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO   v_name, v_instr, v_cred, v_max
  FROM   courses
  WHERE  course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: '       || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: '   || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: '      || v_cred);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);
  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/
-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_emp   employees%ROWTYPE;   -- holds the whole row
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;
  -- Complete years = whole months / 12, truncated
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: '  || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Complete years of service: ' || v_years);
END;
/
-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_emp employees%ROWTYPE;
  v_msg VARCHAR2(100);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 1;

  -- Exactly one branch runs; order matters (most specific first)
  IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
    v_msg := 'High-value manager with commission';
  ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
    v_msg := 'Manager with commission, standard tier';
  ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
    v_msg := 'Senior employee, consider adding a commission incentive';
  ELSE
    v_msg := 'Standard employee profile';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE(v_msg);
  -- NVL treats a missing commission as 0
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' ||
     TO_CHAR(v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0)), 'FM999,999,999.00'));
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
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

  -- Tested from the fullest state downward so the ranges never overlap
  IF v_enrolled >= v_max THEN
    v_status := 'FULL, enrollment closed';
  ELSIF v_enrolled > v_max * 0.8 THEN
    v_status := 'Almost full, enroll soon';
  ELSIF v_enrolled >= v_max * 0.5 THEN
    v_status := 'Filling up, limited seats';
  ELSE
    v_status := 'Open, plenty of seats available';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: '      || v_name);
  DBMS_OUTPUT.PUT_LINE('Capacity: '    || v_max);
  DBMS_OUTPUT.PUT_LINE('Enrolled: '    || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: '      || v_status);
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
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

  -- Separate IF: independent of the age check above
  IF EXTRACT(YEAR FROM v_stu.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollment_date));
  END IF;
END;
/

-- ===========================================
-- TASK D1: Score to Grade (searched CASE)
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored
  FROM   enrollments WHERE enrollment_id = 5;

  -- NULL check must come first: comparisons with NULL are never true
  v_computed := CASE
                  WHEN v_score IS NULL THEN 'Not yet graded'
                  WHEN v_score >= 90   THEN 'A'
                  WHEN v_score >= 80   THEN 'B'
                  WHEN v_score >= 70   THEN 'C'
                  WHEN v_score >= 60   THEN 'D'
                  ELSE 'F'
                END;

  DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);
  -- Use NVL so a NULL stored grade does not make the comparison NULL
  IF NVL(v_stored, '~') = v_computed THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') ||
                         ', computed ' || v_computed || ')');
  END IF;
END;
/

-- ===========================================
-- TASK D2: Department Building Codes (simple CASE + CASE expression)
--Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_dept   departments%ROWTYPE;
  v_code   VARCHAR2(40);
BEGIN
  SELECT * INTO v_dept FROM departments WHERE department_name = 'Computer Science';

  -- Simple CASE: compares one expression against several values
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
  -- CASE expression inside PUT_LINE
  DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999') || ' - ' ||
     CASE WHEN v_dept.budget > 600000  THEN 'Well Funded'
          WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
          ELSE 'Underfunded' END);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_emp        employees%ROWTYPE;
  v_rank       NUMBER;
  v_rank_title VARCHAR2(30);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;

  -- Exact titles first, then pattern matches, then default
  CASE
    WHEN v_emp.job_title = 'Full Professor'      THEN v_rank := 1; v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN v_rank := 2; v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN v_rank := 3; v_rank_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%'
                                                 THEN v_rank := 4; v_rank_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%'
                                                 THEN v_rank := 5; v_rank_title := 'Administrative Staff';
    ELSE v_rank := 6; v_rank_title := 'General Staff';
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
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  c_fee_per_credit CONSTANT NUMBER := 150000;
  v_id        courses.course_id%TYPE := 101;   -- start at course 101
  v_max_id    courses.course_id%TYPE;
  v_name      courses.course_name%TYPE;
  v_credits   courses.credits%TYPE;
  v_tot_cred  NUMBER := 0;
  v_tot_fee   NUMBER := 0;
BEGIN
  SELECT MAX(course_id) INTO v_max_id FROM courses;  -- safety stop if courses run out
  LOOP
    SELECT course_name, credits INTO v_name, v_credits
    FROM   courses WHERE course_id = v_id;

    v_tot_cred := v_tot_cred + v_credits;
    v_tot_fee  := v_tot_cred * c_fee_per_credit;

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' ||
        v_tot_cred || ' credits | RWF ' || TO_CHAR(v_tot_fee, 'FM999,999,999'));

    EXIT WHEN v_tot_cred >= 15 OR v_id >= v_max_id;
    v_id := v_id + 1;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total: ' || v_tot_cred || ' credits | RWF ' ||
                       TO_CHAR(v_tot_fee, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' ||
                       TO_CHAR(v_tot_fee / v_tot_cred, 'FM999,999,999'));
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  -- Explicit cursor; ordered by salary so the first row is the top earner
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
    FROM   employees
    WHERE  department = 'Computer Science'
    ORDER BY salary DESC;

  v_rec      c_cs%ROWTYPE;
  v_count    NUMBER := 0;
  v_total    NUMBER := 0;
  v_high     NUMBER := 0;
  v_low      NUMBER := 0;
  v_top_name VARCHAR2(100);
  v_top_sal  NUMBER := 0;
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_rec;                 -- priming fetch
  WHILE c_cs%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + v_rec.salary;
    IF v_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_rec.salary < 65000 THEN v_low  := v_low  + 1; END IF;
    IF v_rec.salary > v_top_sal THEN
      v_top_sal  := v_rec.salary;
      v_top_name := v_rec.first_name || ' ' || v_rec.last_name;
    END IF;
    FETCH c_cs INTO v_rec;               -- next row, or %FOUND becomes FALSE
  END LOOP;
  CLOSE c_cs;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '  || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_name    VARCHAR2(100);
  v_gpa     students.gpa%TYPE;
  v_enr     NUMBER;
  v_label   VARCHAR2(20);
  v_load    VARCHAR2(20);
  v_printed NUMBER := 0;
  n_summa NUMBER := 0; n_magna NUMBER := 0; n_cum NUMBER := 0;
  n_sat   NUMBER := 0; n_prob  NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    BEGIN  -- inner block so a missing student does not stop the loop
      SELECT first_name || ' ' || last_name, gpa INTO v_name, v_gpa
      FROM   students WHERE student_id = i;

      SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

      v_label := CASE WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                      WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                      WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                      WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                      ELSE 'Probation' END;

      v_load := CASE WHEN v_enr <= 1 THEN 'Under-enrolled'
                     WHEN v_enr <= 3 THEN 'Normal Load'
                     ELSE 'Full Load' END;

      -- Tally per label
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
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | not found');
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || n_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || n_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || n_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || n_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: '       || n_prob);
END;
/

-- ===========================================
-- TASK F1: Employee Profile Report (employee_id 5)
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
DECLARE
  v_emp       employees%ROWTYPE;
  v_years     NUMBER;
  v_service   VARCHAR2(20);
  v_grade     NUMBER;
  v_raise     VARCHAR2(30);
  v_proposed  VARCHAR2(30);
  v_colleagues NUMBER := 0;
  v_max_sal   NUMBER  := 0;
  v_earn_more NUMBER  := 0;
BEGIN
  -- STEP 1: Profile
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN v_service := 'Probationary';
  ELSIF v_years <= 5 THEN v_service := 'Confirmed';
  ELSE v_service := 'Senior Staff';
  END IF;

  -- STEP 2: Salary analysis
  -- Pay grade ranges (my design):
  --   Grade 1: < 50,000 | Grade 2: 50,000-64,999 | Grade 3: 65,000-79,999
  --   Grade 4: 80,000-94,999 | Grade 5: >= 95,000
  v_grade := CASE WHEN v_emp.salary < 50000 THEN 1
                  WHEN v_emp.salary < 65000 THEN 2
                  WHEN v_emp.salary < 80000 THEN 3
                  WHEN v_emp.salary < 95000 THEN 4
                  ELSE 5 END;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise    := 'Raise recommended';
    v_proposed := 'RWF ' || TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
  ELSE
    v_raise    := 'No raise due';
    v_proposed := 'N/A';
  END IF;

  -- STEP 3: Department summary via FOR loop over the same department
  FOR r IN (SELECT employee_id, salary FROM employees
            WHERE  department = v_emp.department) LOOP
    IF r.salary > v_max_sal THEN v_max_sal := r.salary; END IF;
    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;                 -- exclude Tom himself
      IF r.salary > v_emp.salary THEN v_earn_more := v_earn_more + 1; END IF;
    END IF;
  END LOOP;

  -- STEP 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                       ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: '  || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-RR') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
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

-- ===========================================
-- TASK G1: Same figures as E2 in one plain SQL query
-- Student: Inema Sentama Laure | ID: 28954
-- ===========================================
-- Conditional aggregation replaces the loop counters; KEEP (DENSE_RANK FIRST)
-- picks the name belonging to the maximum salary.
SELECT COUNT(*)                                   AS total_employees,
       SUM(salary)                                AS total_salary_bill,
       ROUND(AVG(salary), 2)                      AS avg_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
       MAX(salary)                                AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';
