--Section A
-- ===========================================
-- TASK A1(a): Department summary
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: LEFT JOIN to employees so empty departments still show up,
-- and a subquery for courses so the two counts don't get mixed together.
select d.department_name,d.location,COUNT(e.employee_id) AS number_of_employees ,
NVL(SUM(e.salary),0) AS total_salary ,NVL(ROUND(AVG(e.salary),2),0) AS average_salary ,
(select count(*) from courses c where c.department = d.department_name) AS num_courses
from departments d left join employees e on e.department = d.department_name 
GROUP BY d.department_name ,d.location
ORDER BY total_salary DESC;
-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: group by department and use HAVING to compare the salary
-- total with the budget, since WHERE can't see totals.
select d.department_name,d.budget, SUM(e.salary) AS total_salary, 
SUM(e.salary)-d.budget AS amount_over_budget
from departments d JOIN employees e on e.department = d.department_name
GROUP BY d.department_name,d.budget HAVING SUM(e.salary) > d.budget;

--Section B
- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: pull a real course from the table, work out the BOOLEAN,
-- then turn it into text because PUT_LINE can't print a BOOLEAN.
SET SERVEROUTPUT ON;
DECLARE 
 v_course_name  VARCHAR2(100) := 'Database Management Systems';
  v_credits      NUMBER(1)     := 4;
  v_start_date   DATE          := DATE '2024-09-01';
  v_is_heavy     BOOLEAN;
  v_heavy_text   VARCHAR2(5);
BEGIN
  v_is_heavy := (v_credits >= 3);

  IF v_is_heavy THEN
    v_heavy_text := 'TRUE';
  ELSE
    v_heavy_text := 'FALSE';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: '         || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: '        || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start_date, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: '   || v_heavy_text);
END;
/
-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: %TYPE variables so they match the columns, then SELECT INTO
-- for course 110 and a warning if seats are 25 or fewer.
DECLARE
  v_course_name  courses.course_name%TYPE;
  v_instructor   courses.instructor%TYPE;
  v_credits      courses.credits%TYPE;
  v_max_students courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO   v_course_name, v_instructor, v_credits, v_max_students
  FROM   courses
  WHERE  course_id = 110;

  DBMS_OUTPUT.PUT_LINE('Course: '       || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: '   || v_instructor);
  DBMS_OUTPUT.PUT_LINE('Credits: '      || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);

  IF v_max_students <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/
-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: load Amy's whole row into one record, then use TRUNC so only
-- fully completed years of service are counted.
DECLARE
  v_emp   employees%ROWTYPE;
  v_years NUMBER;
BEGIN
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = 22;

  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, '999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: '  || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Years of Service: ' || v_years);
END;
/

--Section C
-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: one IF/ELSIF/ELSE chain so only one message prints, using
-- IS NULL for the commission and NVL for the earnings.
DECLARE
  v_emp       employees%ROWTYPE;
  v_message   VARCHAR2(100);
  v_potential NUMBER;
BEGIN
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = 1;

  IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
    v_message := 'High-value manager with commission';
  ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
    v_message := 'Manager with commission, standard tier';
  ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
    v_message := 'Senior employee, consider adding a commission incentive';
  ELSE
    v_message := 'Standard employee profile';
  END IF;

  v_potential := v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0));

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);
  DBMS_OUTPUT.PUT_LINE(v_message);
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || v_potential);
END;
/
-- ===========================================
-- TASK C2: Course Availability Check
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: get the course, count its enrollments with a second query,
-- then use IF/ELSIF from the lowest fill level up.
DECLARE
  v_course_name  courses.course_name%TYPE;
  v_max_students courses.max_students%TYPE;
  v_enrolled     NUMBER;
  v_status       VARCHAR2(100);
BEGIN
  SELECT course_name, max_students
  INTO   v_course_name, v_max_students
  FROM   courses
  WHERE  course_id = 103;

  SELECT COUNT(*)
  INTO   v_enrolled
  FROM   enrollments
  WHERE  course_id = 103;

  IF v_enrolled < v_max_students * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_max_students * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_max_students THEN
    v_status := 'Almost full, enroll soon';
  ELSE
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Maximum capacity: ' || v_max_students);
  DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/
-- ===========================================
-- TASK C3: Student Age Check
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: work out Tom's age, use one IF chain for the age group and
-- a separate IF for the enrollment year note, as the question says. 
DECLARE
  v_student students%ROWTYPE;
  v_age     NUMBER;
BEGIN
  SELECT *
  INTO   v_student
  FROM   students
  WHERE  student_id = 1020;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_student.first_name || ' ' || v_student.last_name);
  DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);

  IF v_age < 18 THEN
    DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
  ELSIF v_age <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Traditional student age');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
  END IF;

  IF EXTRACT(YEAR FROM v_student.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_student.enrollment_date));
  END IF;
END;
/

--Section D
-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: a searched CASE with the NULL check first, so a missing score
-- doesn't turn into an F, then compare with the stored grade.
DECLARE
  v_score          enrollments.score%TYPE;
  v_stored_grade   enrollments.grade%TYPE;
  v_computed_grade VARCHAR2(20);
BEGIN
  SELECT score, grade
  INTO   v_score, v_stored_grade
  FROM   enrollments
  WHERE  enrollment_id = 5;

  v_computed_grade :=
    CASE
      WHEN v_score IS NULL THEN 'Not yet graded'
      WHEN v_score >= 90   THEN 'A'
      WHEN v_score >= 80   THEN 'B'
      WHEN v_score >= 70   THEN 'C'
      WHEN v_score >= 60   THEN 'D'
      ELSE 'F'
    END;

  DBMS_OUTPUT.PUT_LINE('Score: ' || v_score);
  DBMS_OUTPUT.PUT_LINE('Stored grade: ' || v_stored_grade);
  DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed_grade);

  IF v_stored_grade = v_computed_grade THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored_grade ||
                         ', computed ' || v_computed_grade || ')');
  END IF;
END;
/
-- ===========================================
-- TASK D2: Department Building Codes
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: a simple CASE for the building code and a CASE inside
-- PUT_LINE for the budget status. This needs only one Computer Science row
-- in DEPARTMENTS (I had to delete a duplicate with ID 210 first).
DECLARE
  v_dept          departments%ROWTYPE;
  v_building_code VARCHAR2(50);
BEGIN
  SELECT *
  INTO   v_dept
  FROM   departments
  WHERE  department_name = 'Computer Science';

  v_building_code :=
    CASE v_dept.department_name
      WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
      WHEN 'Mathematics'      THEN 'BLD-MT | Science Wing'
      WHEN 'Business'         THEN 'BLD-BS | Commerce Wing'
      WHEN 'Engineering'      THEN 'BLD-EN | Technical Wing'
      WHEN 'Psychology'       THEN 'BLD-PS | Humanities Wing'
      ELSE 'BLD-GN | General Wing'
    END;

  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building: ' || v_building_code);
  DBMS_OUTPUT.PUT_LINE('Budget: ' || v_dept.budget);
  DBMS_OUTPUT.PUT_LINE('Budget status: ' ||
    CASE
      WHEN v_dept.budget > 600000  THEN 'Well Funded'
      WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
      ELSE 'Underfunded'
    END);
END;
/
-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: a searched CASE statement, using LIKE for the grouped titles.
-- A lower rank number is better, so "rank 2 or better" means <= 2.
DECLARE
  v_emp        employees%ROWTYPE;
  v_rank_no    NUMBER;
  v_rank_title VARCHAR2(30);
BEGIN
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = 14;

  CASE
    WHEN v_emp.job_title = 'Full Professor' THEN
      v_rank_no    := 1;
      v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN
      v_rank_no    := 2;
      v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN
      v_rank_no    := 3;
      v_rank_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%'
      OR v_emp.job_title LIKE '%Engineer%' THEN
      v_rank_no    := 4;
      v_rank_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%'
      OR v_emp.job_title LIKE '%Coordinator%' THEN
      v_rank_no    := 5;
      v_rank_title := 'Administrative Staff';
    ELSE
      v_rank_no    := 6;
      v_rank_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank number: ' || v_rank_no);
  DBMS_OUTPUT.PUT_LINE('Rank title: ' || v_rank_title);
  DBMS_OUTPUT.PUT_LINE('Salary: ' || v_emp.salary);

  IF v_rank_no <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

--Section E
-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: a basic LOOP from course 101, adding one course per round
-- and stopping with EXIT WHEN at 15 credits. I add 1 to the course id each
-- time, otherwise the loop would never end.
DECLARE
  c_fee_per_credit CONSTANT NUMBER := 150000;
  v_course_id      courses.course_id%TYPE := 101;
  v_course_name    courses.course_name%TYPE;
  v_credits        courses.credits%TYPE;
  v_total_credits  NUMBER := 0;
  v_total_tuition  NUMBER := 0;
BEGIN
  LOOP
    SELECT course_name, credits
    INTO   v_course_name, v_credits
    FROM   courses
    WHERE  course_id = v_course_id;

    v_total_credits := v_total_credits + v_credits;
    v_total_tuition := v_total_tuition + (v_credits * c_fee_per_credit);

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_course_name || ' (' || v_credits || ')' ||
                         ' | Total: ' || v_total_credits || ' credits' ||
                         ' | RWF ' || v_total_tuition);

    EXIT WHEN v_total_credits >= 15;

    v_course_id := v_course_id + 1;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Final total credits: ' || v_total_credits);
  DBMS_OUTPUT.PUT_LINE('Final total tuition: RWF ' || v_total_tuition);
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' || v_total_tuition / v_total_credits);
END;
/
-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: an explicit cursor with a WHILE loop. One fetch before the
-- loop and one at the end of each round, so it moves forward and stops when
-- the rows run out. Totals should match A1(a).
DECLARE
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
    FROM   employees
    WHERE  department = 'Computer Science';

  v_first       employees.first_name%TYPE;
  v_last        employees.last_name%TYPE;
  v_salary      employees.salary%TYPE;

  v_count       NUMBER := 0;
  v_total       NUMBER := 0;
  v_high        NUMBER := 0;
  v_low         NUMBER := 0;
  v_max_salary  NUMBER := 0;
  v_max_name    VARCHAR2(100);
  v_avg         NUMBER;
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_first, v_last, v_salary;

  WHILE c_cs%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + v_salary;

    IF v_salary > 75000 THEN
      v_high := v_high + 1;
    END IF;

    IF v_salary < 65000 THEN
      v_low := v_low + 1;
    END IF;

    IF v_salary > v_max_salary THEN
      v_max_salary := v_salary;
      v_max_name   := v_first || ' ' || v_last;
    END IF;

    FETCH c_cs INTO v_first, v_last, v_salary;
  END LOOP;

  CLOSE c_cs;

  v_avg := ROUND(v_total / v_count, 2);

  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || v_total);
  DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || v_avg);
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || v_max_salary);
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/
-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: a FOR loop over IDs 1001 to 1010, with one query for the
-- name and GPA, one for the enrollment count, two CASEs for the labels and
-- some counters for the summary.
DECLARE
  v_name        VARCHAR2(100);
  v_gpa         students.gpa%TYPE;
  v_enrolled    NUMBER;
  v_label       VARCHAR2(30);
  v_load        VARCHAR2(20);

  v_printed     NUMBER := 0;
  v_summa       NUMBER := 0;
  v_magna       NUMBER := 0;
  v_cum         NUMBER := 0;
  v_satisf      NUMBER := 0;
  v_prob        NUMBER := 0;
BEGIN
  FOR i IN 1001..1010 LOOP

    SELECT first_name || ' ' || last_name, gpa
    INTO   v_name, v_gpa
    FROM   students
    WHERE  student_id = i;

    SELECT COUNT(*)
    INTO   v_enrolled
    FROM   enrollments
    WHERE  student_id = i;

    v_label :=
      CASE
        WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
        WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
        WHEN v_gpa >= 3.5 THEN 'Cum Laude'
        WHEN v_gpa >= 3.0 THEN 'Satisfactory'
        ELSE 'Probation'
      END;

    v_load :=
      CASE
        WHEN v_enrolled <= 1 THEN 'Under-enrolled'
        WHEN v_enrolled <= 3 THEN 'Normal Load'
        ELSE 'Full Load'
      END;

    IF v_label = 'Summa Cum Laude' THEN
      v_summa := v_summa + 1;
    ELSIF v_label = 'Magna Cum Laude' THEN
      v_magna := v_magna + 1;
    ELSIF v_label = 'Cum Laude' THEN
      v_cum := v_cum + 1;
    ELSIF v_label = 'Satisfactory' THEN
      v_satisf := v_satisf + 1;
    ELSE
      v_prob := v_prob + 1;
    END IF;

    DBMS_OUTPUT.PUT_LINE('ID:' || i ||
                         ' | ' || RPAD(v_name, 15) ||
                         ' | GPA:' || v_gpa ||
                         ' | ' || RPAD(v_label, 16) ||
                         ' | ' || v_load);

    v_printed := v_printed + 1;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || v_satisf);
  DBMS_OUTPUT.PUT_LINE('Probation: '       || v_prob);
END;
/

--Section F
-- ===========================================
-- TASK F1: Employee Profile Report
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: one block that mixes everything from earlier: %ROWTYPE and
-- IF/ELSIF for the profile, CASE for the pay grade, a FOR loop for the
-- department figures, and TO_CHAR to format the report.
DECLARE
  v_emp          employees%ROWTYPE;
  v_years        NUMBER;
  v_service      VARCHAR2(20);
  v_grade        NUMBER;
  v_raise_status VARCHAR2(30);
  v_proposed     VARCHAR2(20);
  v_colleagues   NUMBER := 0;
  v_max_salary   NUMBER := 0;
  v_earn_more    NUMBER := 0;
BEGIN
  -- Step 1: Profile
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = 5;

  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN
    v_service := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_service := 'Confirmed';
  ELSE
    v_service := 'Senior Staff';
  END IF;

  -- Step 2: Salary Analysis
  v_grade :=
    CASE
      WHEN v_emp.salary < 50000 THEN 1
      WHEN v_emp.salary < 65000 THEN 2
      WHEN v_emp.salary < 80000 THEN 3
      WHEN v_emp.salary < 95000 THEN 4
      ELSE 5
    END;

  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise_status := 'Raise recommended';
    v_proposed     := TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
  ELSE
    v_raise_status := 'No raise due';
    v_proposed     := 'N/A';
  END IF;

  -- Step 3: Department Summary
  FOR r IN (SELECT employee_id, salary
            FROM   employees
            WHERE  department = v_emp.department) LOOP

    IF r.salary > v_max_salary THEN
      v_max_salary := r.salary;
    END IF;

    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN
        v_earn_more := v_earn_more + 1;
      END IF;
    END IF;
  END LOOP;

  -- Step 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('       EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('       AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name ||
                       ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||
                       ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_salary, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

--Section G
- ===========================================
-- TASK G1: Plain SQL version of the E2 report
-- Student: Kalisa Jedidia | ID: 29565
-- ===========================================
-- My approach: one query on the Computer Science staff. COUNT with a CASE
-- inside counts only the matching rows, and KEEP DENSE_RANK picks the name of
-- the top earner.
SELECT COUNT(*)                                   AS total_employees,
       SUM(salary)                                AS total_salary_bill,
       ROUND(AVG(salary), 2)                      AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
       MAX(salary)                                AS highest_paid_salary
FROM   employees
WHERE  department = 'Computer Science';

 
 



