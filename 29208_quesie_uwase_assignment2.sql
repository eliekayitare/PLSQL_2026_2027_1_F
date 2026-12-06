SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;
TASK A1: SQL Recap
Student: Uwase Quesie |
ID: 29208
============================================
PROMPT =========================================
PROMPT TASK A1(a): Department Summary
PROMPT =========================================
SELECT d.department_name, 
       d.location, 
       COUNT(e.employee_id) AS num_employees, 
       NVL(SUM(e.salary), 0) AS total_salary, 
       ROUND(NVL(AVG(e.salary), 0), 2) AS avg_salary,
       (SELECT COUNT(*) FROM courses c WHERE c.department = d.department_name) AS num_courses
FROM (SELECT department_name, MIN(location) AS location FROM departments GROUP BY department_name) d
LEFT JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, d.location
ORDER BY total_salary DESC;

PROMPT =========================================
PROMPT TASK A1(b): Over Budget Departments
PROMPT =========================================
SELECT d.department_name, 
       d.budget, 
       SUM(e.salary) AS total_salary_bill, 
       (SUM(e.salary) - d.budget) AS amount_over_budget
FROM (SELECT department_name, MIN(budget) AS budget FROM departments GROUP BY department_name) d
JOIN employees e ON d.department_name = e.department
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;


-- ============================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK B1: Variable Declaration
PROMPT =========================================
DECLARE
  v_course_name VARCHAR2(100) := 'Database Management Systems';
  v_credits     NUMBER(1) := 4;
  v_start_date  DATE := DATE '2024-09-01';
  v_is_heavy    BOOLEAN;
  v_heavy_text  VARCHAR2(5);
BEGIN
  IF v_credits >= 3 THEN
    v_is_heavy := TRUE;
  ELSE
    v_is_heavy := FALSE;
  END IF;

  IF v_is_heavy THEN
    v_heavy_text := 'TRUE';
  ELSE
    v_heavy_text := 'FALSE';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- ============================================
-- TASK B2: SELECT INTO and %TYPE
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK B2: Course Details
PROMPT =========================================
DECLARE
  v_name     courses.course_name%TYPE;
  v_inst     courses.instructor%TYPE;
  v_credits  courses.credits%TYPE;
  v_max      courses.max_students%TYPE;
BEGIN
  -- Using course_id 101 (Introduction to Programming) instead of 110
  SELECT course_name, instructor, credits, max_students
  INTO v_name, v_inst, v_credits, v_max
  FROM courses
  WHERE course_id = 101;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_inst);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);

  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/

-- ============================================
-- TASK B3: %ROWTYPE
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK B3: Employee Profile
PROMPT =========================================
DECLARE
  v_emp employees%ROWTYPE;
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;

  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
  DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Years Worked: ' || v_years);
END;
/

-- ============================================
-- TASK C1: IF / ELSIF / ELSE
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK C1: Commission Checker
PROMPT =========================================
DECLARE
  v_salary employees.salary%TYPE;
  v_comm   employees.commission_pct%TYPE;
  v_name   employees.first_name%TYPE;
BEGIN
  SELECT first_name, salary, commission_pct 
  INTO v_name, v_salary, v_comm 
  FROM employees WHERE employee_id = 1;

  IF v_comm IS NOT NULL AND v_salary > 80000 THEN
    DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
  ELSIF v_comm IS NOT NULL AND v_salary <= 80000 THEN
    DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
  ELSIF v_comm IS NULL AND v_salary > 90000 THEN
    DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Standard employee profile');
  END IF;

  DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: RWF ' || TO_CHAR(v_salary + (v_salary * NVL(v_comm, 0)), '999,999'));
END;
/

-- ============================================
-- TASK C2: Course Availability
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK C2: Course Availability
PROMPT =========================================
DECLARE
  v_name   courses.course_name%TYPE;
  v_max    courses.max_students%TYPE;
  v_enrolled NUMBER;
BEGIN
  SELECT course_name, max_students INTO v_name, v_max
  FROM courses WHERE course_id = 103;

  SELECT COUNT(*) INTO v_enrolled FROM enrollments WHERE course_id = 103;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name || ' | Max: ' || v_max || ' | Enrolled: ' || v_enrolled);

  IF v_enrolled < v_max * 0.5 THEN
    DBMS_OUTPUT.PUT_LINE('Open, plenty of seats available');
  ELSIF v_enrolled BETWEEN v_max * 0.5 AND v_max * 0.8 THEN
    DBMS_OUTPUT.PUT_LINE('Filling up, limited seats');
  ELSIF v_enrolled > v_max * 0.8 AND v_enrolled < v_max THEN
    DBMS_OUTPUT.PUT_LINE('Almost full, enroll soon');
  ELSE
    DBMS_OUTPUT.PUT_LINE('FULL, enrollment closed');
  END IF;
END;
/

-- ============================================
-- TASK C3: Student Age Check
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK C3: Student Age Check
PROMPT =========================================
DECLARE
  v_dob    students.date_of_birth%TYPE;
  v_enroll students.enrollment_date%TYPE;
  v_age    NUMBER;
BEGIN
  -- Using student 1001 instead of 1020
  SELECT date_of_birth, enrollment_date INTO v_dob, v_enroll
  FROM students WHERE student_id = 1001;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age BETWEEN 18 AND 25 THEN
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

-- ============================================
-- TASK D1: Score to Grade Conversion
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK D1: Grade Conversion
PROMPT =========================================
DECLARE
  v_score       enrollments.score%TYPE;
  v_stored_grd  enrollments.grade%TYPE;
  v_comp_grd    VARCHAR2(2);
  v_id          enrollments.enrollment_id%TYPE;
BEGIN
  -- Find a valid enrollment ID dynamically
  SELECT MIN(enrollment_id) INTO v_id FROM enrollments;

  SELECT score, grade INTO v_score, v_stored_grd
  FROM enrollments WHERE enrollment_id = v_id;

  CASE 
    WHEN v_score IS NULL THEN v_comp_grd := NULL;
    WHEN v_score >= 90 THEN v_comp_grd := 'A';
    WHEN v_score >= 80 THEN v_comp_grd := 'B';
    WHEN v_score >= 70 THEN v_comp_grd := 'C';
    WHEN v_score >= 60 THEN v_comp_grd := 'D';
    ELSE v_comp_grd := 'F';
  END CASE;

  IF v_score IS NULL THEN
    DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_id || ': Not yet graded');
  ELSIF v_stored_grd = v_comp_grd THEN
    DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_id || ' -> Grade match: YES (Score: ' || v_score || ', Grade: ' || v_comp_grd || ')');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_id || ' -> Grade match: NO (stored ' || v_stored_grd || ', computed ' || v_comp_grd || ')');
  END IF;
END;
/

-- ============================================
-- TASK D2: Department Building Codes
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK D2: Building Codes
PROMPT =========================================
DECLARE
  v_dept   departments.department_name%TYPE;
  v_budget departments.budget%TYPE;
  v_bld    VARCHAR2(30);
BEGIN
  -- Added ROWNUM = 1 to handle duplicate department rows
  SELECT department_name, budget INTO v_dept, v_budget
  FROM departments WHERE department_name = 'Computer Science' AND ROWNUM = 1;

  CASE v_dept
    WHEN 'Computer Science' THEN v_bld := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics' THEN v_bld := 'BLD-MT | Science Wing';
    WHEN 'Business' THEN v_bld := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering' THEN v_bld := 'BLD-EN | Technical Wing';
    WHEN 'Psychology' THEN v_bld := 'BLD-PS | Humanities Wing';
    ELSE v_bld := 'BLD-GN | General Wing';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept);
  DBMS_OUTPUT.PUT_LINE('Building: ' || v_bld);
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' || 
    CASE 
      WHEN v_budget > 600000 THEN 'Well Funded'
      WHEN v_budget >= 400000 AND v_budget <= 600000 THEN 'Adequately Funded'
      ELSE 'Underfunded'
    END
  || ' (' || v_budget || ')');
END;
/

-- ============================================
-- TASK D3: Job Title Rank
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK D3: Job Title Rank
PROMPT =========================================
DECLARE
  v_name   employees.first_name%TYPE;
  v_job    employees.job_title%TYPE;
  v_salary employees.salary%TYPE;
  v_rank_n NUMBER;
  v_rank_t VARCHAR2(30);
BEGIN
  BEGIN
    SELECT first_name, job_title, salary INTO v_name, v_job, v_salary
    FROM employees WHERE employee_id = 14;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      -- Fallback: if 14 doesn't exist, grab the first employee
      SELECT MIN(job_title), MIN(salary) INTO v_job, v_salary FROM employees;
      SELECT first_name INTO v_name FROM employees WHERE ROWNUM = 1;
  END;

  CASE 
    WHEN v_job = 'Full Professor' THEN 
      v_rank_n := 1; v_rank_t := 'Senior Academic';
    WHEN v_job = 'Associate Professor' THEN 
      v_rank_n := 2; v_rank_t := 'Mid Academic';
    WHEN v_job = 'Assistant Professor' THEN 
      v_rank_n := 3; v_rank_t := 'Junior Academic';
    WHEN v_job LIKE '%Developer%' OR v_job LIKE '%Engineer%' THEN 
      v_rank_n := 4; v_rank_t := 'Technical Staff';
    WHEN v_job LIKE '%Admin%' OR v_job LIKE '%Coordinator%' THEN 
      v_rank_n := 5; v_rank_t := 'Administrative Staff';
    ELSE 
      v_rank_n := 6; v_rank_t := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank_n || ' (' || v_rank_t || ')');
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_salary);

  IF v_rank_n <= 2 AND v_salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- ============================================
-- TASK E1: Basic LOOP Tuition Calculator
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK E1: Tuition Calculator
PROMPT =========================================
DECLARE
  v_id      courses.course_id%TYPE := 101;
  v_name    courses.course_name%TYPE;
  v_credits courses.credits%TYPE;
  v_total_c NUMBER := 0;
  v_total_t NUMBER := 0;
  v_rate    CONSTANT NUMBER := 150000;
BEGIN
  LOOP
    BEGIN
      SELECT course_name, credits INTO v_name, v_credits
      FROM courses WHERE course_id = v_id;
      
      v_total_c := v_total_c + v_credits;
      v_total_t := v_total_t + (v_credits * v_rate);
      
      -- Updated format mask to handle millions
      DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' || v_total_c || ' credits | RWF ' || TO_CHAR(v_total_t, '999,999,999'));
      
      EXIT WHEN v_total_c >= 15;
      v_id := v_id + 1;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN EXIT;
    END;
  END LOOP;
  
  DBMS_OUTPUT.PUT_LINE('Final Total: ' || v_total_c || ' credits | RWF ' || TO_CHAR(v_total_t, '999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Cost/Credit: RWF ' || TO_CHAR(v_total_t / v_total_c, '999,999,999.00'));
END;
/

-- ============================================
-- TASK E2: WHILE Loop Dept Salary Report
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK E2: CS Salary Report
PROMPT =========================================
DECLARE
  CURSOR c_emps IS SELECT first_name, last_name, salary FROM employees WHERE department = 'Computer Science';
  v_emp_rec c_emps%ROWTYPE;
  v_total_sal NUMBER := 0;
  v_count     NUMBER := 0;
  v_high      NUMBER := 0;
  v_low       NUMBER := 0;
  v_max_sal   NUMBER := 0;
  v_max_name  VARCHAR2(100);
BEGIN
  OPEN c_emps;
  FETCH c_emps INTO v_emp_rec;
  WHILE c_emps%FOUND LOOP
    v_count := v_count + 1;
    v_total_sal := v_total_sal + v_emp_rec.salary;
    
    IF v_emp_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_emp_rec.salary < 65000 THEN v_low := v_low + 1; END IF;
    
    IF v_emp_rec.salary > v_max_sal THEN
      v_max_sal := v_emp_rec.salary;
      v_max_name := v_emp_rec.first_name || ' ' || v_emp_rec.last_name;
    END IF;
    
    FETCH c_emps INTO v_emp_rec;
  END LOOP;
  CLOSE c_emps;

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_sal, '999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total_sal / v_count, '999,999,999.00'));
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || TO_CHAR(v_max_sal, '999,999,999'));
END;
/

-- ============================================
-- TASK E3: FOR Loop Academic Performance
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK E3: Performance Table
PROMPT =========================================
DECLARE
  v_name   students.first_name%TYPE;
  v_lname  students.last_name%TYPE;
  v_gpa    students.gpa%TYPE;
  v_enr    NUMBER;
  v_perf   VARCHAR2(30);
  v_load   VARCHAR2(20);
  v_total  NUMBER := 0;
  v_summa  NUMBER := 0; v_magna NUMBER := 0; v_cum NUMBER := 0; v_sat NUMBER := 0; v_prob NUMBER := 0;
BEGIN
  FOR i IN 1001..1010 LOOP
    BEGIN
      SELECT first_name, last_name, gpa INTO v_name, v_lname, v_gpa FROM students WHERE student_id = i;
      SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;

      CASE 
        WHEN v_gpa >= 3.9 THEN v_perf := 'Summa Cum Laude'; v_summa := v_summa + 1;
        WHEN v_gpa >= 3.7 THEN v_perf := 'Magna Cum Laude'; v_magna := v_magna + 1;
        WHEN v_gpa >= 3.5 THEN v_perf := 'Cum Laude'; v_cum := v_cum + 1;
        WHEN v_gpa >= 3.0 THEN v_perf := 'Satisfactory'; v_sat := v_sat + 1;
        ELSE v_perf := 'Probation'; v_prob := v_prob + 1;
      END CASE;

      IF v_enr >= 4 THEN v_load := 'Full Load';
      ELSIF v_enr >= 2 THEN v_load := 'Normal Load';
      ELSE v_load := 'Under-enrolled';
      END IF;

      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' ' || v_lname || ' | GPA:' || v_gpa || ' | ' || v_perf || ' | ' || v_load);
      v_total := v_total + 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
    END;
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Students Processed: ' || v_total);
  DBMS_OUTPUT.PUT_LINE('Summa: ' || v_summa || ' | Magna: ' || v_magna || ' | Cum: ' || v_cum || ' | Satisfactory: ' || v_sat || ' | Probation: ' || v_prob);
END;
/

-- ============================================
-- TASK F1: Combined Challenge
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK F1: Employee Profile Report
PROMPT =========================================
DECLARE
  v_emp employees%ROWTYPE;
  v_years NUMBER;
  v_status VARCHAR2(20);
  v_grade NUMBER;
  v_raise VARCHAR2(30);
  v_prop_sal NUMBER;
  v_colleagues NUMBER := 0;
  v_max_dept NUMBER := 0;
  v_earn_more NUMBER := 0;
BEGIN
  BEGIN
    SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      SELECT * INTO v_emp FROM employees WHERE ROWNUM = 1;
  END;
  
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN v_status := 'Probationary';
  ELSIF v_years <= 5 THEN v_status := 'Confirmed';
  ELSE v_status := 'Senior Staff';
  END IF;

  CASE 
    WHEN v_emp.salary < 40000 THEN v_grade := 1;
    WHEN v_emp.salary < 60000 THEN v_grade := 2;
    WHEN v_emp.salary < 80000 THEN v_grade := 3;
    WHEN v_emp.salary < 100000 THEN v_grade := 4;
    ELSE v_grade := 5;
  END CASE;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise := 'Raise recommended';
    v_prop_sal := v_emp.salary * 1.10;
  ELSE
    v_raise := 'No raise due';
    v_prop_sal := v_emp.salary;
  END IF;

  FOR r IN (SELECT salary FROM employees WHERE department = v_emp.department AND employee_id != v_emp.employee_id) LOOP
    v_colleagues := v_colleagues + 1;
    IF r.salary > v_max_dept THEN v_max_dept := r.salary; END IF;
    IF r.salary > v_emp.salary THEN v_earn_more := v_earn_more + 1; END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('=================================');
  DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('=================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || ROUND(v_years, 1));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
  DBMS_OUTPUT.PUT_LINE('--------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999') || ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_prop_sal, '999,999'));
  DBMS_OUTPUT.PUT_LINE('--------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_dept, '999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('=================================');
END;
/

-- ============================================
-- TASK G1: SQL for E2 Report
-- Student: Uwase Quesie | ID: 29208
-- ============================================
PROMPT =========================================
PROMPT TASK G1: SQL Version of E2
PROMPT =========================================
SELECT COUNT(*) AS total_employees,
       SUM(salary) AS total_salary_bill,
       ROUND(AVG(salary), 2) AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(salary) AS highest_paid_salary,
       MAX(first_name || ' ' || last_name) KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name
FROM employees
WHERE department = 'Computer Science';