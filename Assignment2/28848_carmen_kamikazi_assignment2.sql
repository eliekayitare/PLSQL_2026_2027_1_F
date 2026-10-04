-- ===========================================
-- TASK A1(a): Variables and DBMS_OUTPUT
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We want one row per department, including departments with no employees or no courses.
-- The LEFT JOIN keeps every department even if it has no employees.
-- COUNT(e.ROWID) counts only real employee rows. It returns 0 for a department with no employees. This is because the NULL rows created by the LEFT JOIN are not counted.
-- NVL(...,0) This turns NULL into 0.
-- Correlated subquery: this counts courses per department separately, so the employee rows are never multiplied by course rows.
-- ORDER BY this makes the highest salary bill come first.
SELECT d.department_name,
       d.location,
       COUNT(e.ROWID) AS num_employees,
       NVL(SUM(e.salary), 0) AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0) AS avg_salary,
       (SELECT COUNT(*)
          FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM   departments d
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP  BY d.department_name, d.location
ORDER  BY total_salary_bill DESC;

-- ===========================================
-- TASK A1(b): Departments over budget
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We want to list only departments whose salary bill exceeds their budget.
-- GROUP BY one row per department.
-- HAVING this filters on the aggregate SUM(salary), which WHERE cannot do.
-- An inner JOIN is enough, since a department with no employees has a bill of 0 and cannot be over budget.
SELECT d.department_name,
       d.budget,
       SUM(e.salary) AS total_salary_bill,
       SUM(e.salary) - d.budget AS over_budget
FROM   departments d
JOIN   employees e
       ON e.department = d.department_name
GROUP  BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget
ORDER  BY over_budget DESC;

-- ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We need to declare and initialise four variables of different types and print them in a formatted way.
-- BOOLEAN cannot be printed by DBMS_OUTPUT, so a CASE expression converts it to the text 'TRUE' or 'FALSE' first.
SET SERVEROUTPUT ON;
DECLARE
  v_course_name  VARCHAR2(100) := 'Database Management Systems'; 
  v_credits      NUMBER(1)     := 4;                             
  v_sem_start    DATE          := DATE '2024-09-01';            
  v_heavy        BOOLEAN;                                        
BEGIN
  v_heavy := (v_credits >= 3);

  DBMS_OUTPUT.PUT_LINE('Course: '         || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: '        || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_sem_start, 'DD-MON-YY', 'NLS_DATE_LANGUAGE=ENGLISH'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: '   || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);

END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We want to fetch one course row (course_id 110) into variables whose types are copied from the table columns with %TYPE, so they always match the column definitions.
-- The 110 comes from the task statement, so it may be used as given.
SET SERVEROUTPUT ON;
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
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No course found with course_id 110.');
  WHEN TOO_MANY_ROWS THEN
    DBMS_OUTPUT.PUT_LINE('More than one row returned for course_id 110.');
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE record
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We want to fetch an entire employee row into one %ROWTYPE record, then  print selected fields and calculate complete years of service.
-- The 22 comes from the task statement, so it may be used as given.
SET SERVEROUTPUT ON;
DECLARE
  v_emp    employees%ROWTYPE;   
  v_years  NUMBER;              
BEGIN
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = 22;

  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);

  DBMS_OUTPUT.PUT_LINE('Name: '       || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: '     || TO_CHAR(v_emp.salary, 'FM999,999,990.00'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: '  || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Years of Service: ' || v_years || ' complete years');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 22.');
  END;
  /

  -- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848] 
-- ===========================================
-- We want to fetch employee 1 into a %ROWTYPE record and print exactly ONE profile message chosen with IF / ELSIF / ELSE.
-- NVL(commission_pct, 0) treats a missing commission as 0, so the total earnings never become NULL.
-- The 1 comes from the task statement, so it may be used as given.
SET SERVEROUTPUT ON;
DECLARE
  v_emp       employees%ROWTYPE;   
  v_earnings  NUMBER;              
BEGIN
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = 1;

  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);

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
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || TO_CHAR(v_earnings, 'FM999,999,990.00'));
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 1.');
END;
/

-- ===========================================
-- TASK C2: Course Availability Check
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We want to fetch course 103, count its enrollments with SQL, then classify availability with IF / ELSIF.
-- Thresholds are calculated from max_students, never hardcoded numbers:
-- < 50%          -> Open
-- 50% to 80%     -> Filling up (80% itself is included here)
-- > 80% and < max -> Almost full
-- >= max         -> FULL
-- The conditions are tested from lowest to highest, so each ELSIF only sees values that failed the earlier tests, and there are no gaps.
-- The 103 comes from the task statement, so it may be used as given.
SET SERVEROUTPUT ON;
DECLARE
  v_course    courses%ROWTYPE;     
  v_enrolled  NUMBER;              
  v_status    VARCHAR2(60);        
BEGIN
  SELECT *
  INTO   v_course
  FROM   courses
  WHERE  course_id = 103;


  SELECT COUNT(*)
  INTO   v_enrolled
  FROM   enrollments
  WHERE  course_id = v_course.course_id;

  IF v_enrolled < v_course.max_students * 0.5 THEN
    v_status := 'Open, plenty of seats available';
  ELSIF v_enrolled <= v_course.max_students * 0.8 THEN
    v_status := 'Filling up, limited seats';
  ELSIF v_enrolled < v_course.max_students THEN
    v_status := 'Almost full, enroll soon';
  ELSE
    v_status := 'FULL, enrollment closed';
  END IF;

  DBMS_OUTPUT.PUT_LINE('Course: '             || v_course.course_name);
  DBMS_OUTPUT.PUT_LINE('Maximum capacity: '   || v_course.max_students);
  DBMS_OUTPUT.PUT_LINE('Current enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: '             || v_status);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No course found with course_id 103.');
END;
/

-- ===========================================
-- TASK C3: Student Age Check
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- Fetch student 1020, calculate age in whole years, then use one IF/ELSIF/ELSE for the age group and a SEPARATE IF/ELSE for the enrollment-year note, as the task requires.
-- TRUNC(MONTHS_BETWEEN(...)/12) drops the fraction, giving complete years.
-- EXTRACT(YEAR ...) reads the year from the enrollment_date column.
-- The 1020 comes from the task statement, so it may be used as given.
SET SERVEROUTPUT ON;
DECLARE
  v_student  students%ROWTYPE;    
  v_age      NUMBER;              
BEGIN
  SELECT *
  INTO   v_student
  FROM   students
  WHERE  student_id = 1020;

  v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);

  DBMS_OUTPUT.PUT_LINE('Student: ' || v_student.first_name || ' ' || v_student.last_name);
  DBMS_OUTPUT.PUT_LINE('Age: '     || v_age || ' years');

 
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
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No student found with student_id 1020.');
END;
/

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- Fetch score and stored grade of enrollment 5, compute the letter grade with a SEARCHED CASE statement, then compare the two.
-- Variables use %TYPE so they match the column definitions.
-- The NULL test comes FIRST: a NULL score fails every numeric comparison, so without it the score would wrongly fall through to 'F'.
-- Conditions run from highest to lowest, so ">= 80" only sees scores below 90 and no lower bound is needed (covers 89.99 and 89.995).
-- The 5 comes from the task statement, so it may be used as given.
SET SERVEROUTPUT ON;
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade
  INTO   v_score, v_stored
  FROM   enrollments
  WHERE  enrollment_id = 5;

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

  IF v_stored = v_computed
     OR (v_score IS NULL AND v_stored IS NULL) THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') || ', computed ' || v_computed || ')');
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No enrollment found with enrollment_id 5.');
END;
/

-- ===========================================
-- TASK D2: Department Building Codes
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- Fetch the Computer Science department row, assign a building code with a SIMPLE CASE on department_name, and print the budget status using a CASE EXPRESSION inside PUT_LINE.
-- Simple CASE compares one selector (department_name) to fixed values.
-- ELSE gives the "any other" code. A CASE statement without ELSE raises ORA-06592 when nothing matches, so ELSE is always included.
-- Budget bands: > 600,000 Well Funded; 400,000 to 600,000 (both ends included) Adequately Funded; < 400,000 Underfunded.
SET SERVEROUTPUT ON;
DECLARE
  v_dept  departments%ROWTYPE;      
  v_code  VARCHAR2(30);             
BEGIN
  SELECT *
  INTO   v_dept
  FROM   departments
  WHERE  department_name = 'Computer Science';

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
  DBMS_OUTPUT.PUT_LINE('Budget: '     || TO_CHAR(v_dept.budget, 'FM999,999,990'));
  DBMS_OUTPUT.PUT_LINE('Budget status: ' ||
    CASE
      WHEN v_dept.budget > 600000  THEN 'Well Funded'
      WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
      ELSE 'Underfunded'
    END);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('Computer Science department not found.');
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- Fetch employee 14, use a SEARCHED CASE on job_title to set a rank number and rank title, then use an IF for promotion eligibility.
-- Exact titles are tested first, then LIKE patterns for the "contains" rules. UPPER() makes the LIKE tests case-insensitive.
-- Every branch sets BOTH rank number and rank title; ELSE covers all other titles (rank 6) and prevents ORA-06592.
-- The 14 comes from the task statement, so it may be used as given.
SET SERVEROUTPUT ON;
DECLARE
  v_emp        employees%ROWTYPE;     
  v_rank_no    NUMBER(1);             
  v_rank_title VARCHAR2(30);          
BEGIN
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = 14;

  CASE
    WHEN v_emp.job_title = 'Full Professor' THEN
      v_rank_no := 1; v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN
      v_rank_no := 2; v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN
      v_rank_no := 3; v_rank_title := 'Junior Academic';
    WHEN UPPER(v_emp.job_title) LIKE '%DEVELOPER%'
      OR UPPER(v_emp.job_title) LIKE '%ENGINEER%' THEN
      v_rank_no := 4; v_rank_title := 'Technical Staff';
    WHEN UPPER(v_emp.job_title) LIKE '%ADMIN%'
      OR UPPER(v_emp.job_title) LIKE '%COORDINATOR%' THEN
      v_rank_no := 5; v_rank_title := 'Administrative Staff';
    ELSE
      v_rank_no := 6; v_rank_title := 'General Staff';
  END CASE;

  DBMS_OUTPUT.PUT_LINE('Employee: '   || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job title: '  || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: '       || v_rank_no);
  DBMS_OUTPUT.PUT_LINE('Rank title: ' || v_rank_title);
  DBMS_OUTPUT.PUT_LINE('Salary: '     || TO_CHAR(v_emp.salary, 'FM999,999,990.00'));

  IF v_rank_no <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 14.');
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We are going to add courses one at a time in course_id order, starting from 101, keeping a running total of credits and tuition, and stop once the total reaches 15 credits or more.
-- A cursor ordered by course_id is used instead of a counter (101, 102, ...), so the loop still works if course_ids are not consecutive.
-- Construct: basic LOOP ... EXIT WHEN ... END LOOP, as the task requires.
-- The rate (150,000) and target (15) come from the task statement, so they are constants rather than magic numbers buried in the code.
SET SERVEROUTPUT ON;
DECLARE
  c_rate          CONSTANT NUMBER := 150000;   
  c_target        CONSTANT NUMBER := 15;       
  CURSOR c_courses IS
    SELECT course_name, credits
    FROM   courses
    WHERE  course_id >= 101
    ORDER  BY course_id;
  v_name          courses.course_name%TYPE;
  v_credits       courses.credits%TYPE;
  v_total_credits NUMBER := 0;                 
  v_total_tuition NUMBER := 0;                 
BEGIN
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_name, v_credits;
    EXIT WHEN c_courses%NOTFOUND;

    v_total_credits := v_total_credits + v_credits;
    v_total_tuition := v_total_tuition + (v_credits * c_rate);

    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ')' || ' | Total: ' || v_total_credits || ' credits' || ' | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,990'));
    EXIT WHEN v_total_credits >= c_target;
  END LOOP;
  CLOSE c_courses;

  DBMS_OUTPUT.PUT_LINE('--------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Final total credits: ' || v_total_credits);
  DBMS_OUTPUT.PUT_LINE('Final total tuition: RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,990'));
  IF v_total_credits > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' || TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,990'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('No courses were added.');
  END IF;
END;
/

-- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- We need to loop over every Computer Science employee with an explicit cursor and a WHILE loop that runs while rows are found, accumulating the totals for the report.
-- Pattern: OPEN, first FETCH before the loop, WHILE cursor%FOUND, and a FETCH as the LAST statement inside the loop. Without that final FETCH the loop would never end.
-- Nothing is hardcoded: the employee count, total, average, high/low earners and top earner are all derived from the fetched rows.
-- The department name comes from the task and is passed as a cursor parameter. High earner: salary > 75,000. Low earner: < 65,000.
SET SERVEROUTPUT ON;
DECLARE
  c_dept      CONSTANT departments.department_name%TYPE := 'Computer Science';
  CURSOR c_emp (p_dept employees.department%TYPE) IS
    SELECT *
    FROM   employees
    WHERE  department = p_dept
    ORDER  BY employee_id;
  v_emp       c_emp%ROWTYPE;                     
  v_count     NUMBER := 0;                      
  v_total     NUMBER := 0;                       
  v_high      NUMBER := 0;                       
  v_low       NUMBER := 0;                       
  v_top_name  VARCHAR2(100);                     
  v_top_sal   employees.salary%TYPE;             
BEGIN
  OPEN c_emp(c_dept);
  FETCH c_emp INTO v_emp;                        

  WHILE c_emp%FOUND LOOP
    v_count := v_count + 1;
    v_total := v_total + v_emp.salary;

    IF v_emp.salary > 75000 THEN
      v_high := v_high + 1;
    ELSIF v_emp.salary < 65000 THEN
      v_low := v_low + 1;
    END IF;

    IF v_top_sal IS NULL OR v_emp.salary > v_top_sal THEN
      v_top_sal  := v_emp.salary;
      v_top_name := v_emp.first_name || ' ' || v_emp.last_name;
    END IF;

    FETCH c_emp INTO v_emp;                      
  END LOOP;
  CLOSE c_emp;

  DBMS_OUTPUT.PUT_LINE('===== ' || c_dept || ' Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,990'));

  IF v_count > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,990.00'));
  ELSE
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF 0');
  END IF;
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): '  || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || NVL(v_top_name, 'N/A') || ' - RWF ' || TO_CHAR(NVL(v_top_sal, 0), 'FM999,999,990'));
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 42, '='));
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- Numeric FOR loop over student IDs 1001 to 1010. For each ID fetch name and GPA, count enrollments, label performance and course load with two searched CASE expressions, and print one row.
-- Loop bounds 1001 and 1010 come from the task statement.
-- CASE conditions run from highest to lowest, so a GPA such as 3.895 still lands in "Magna Cum Laude" (no gap between 3.89 and 3.9).
-- A NULL GPA is checked first so it does not fall through to 'Probation'.
-- A nested BEGIN...EXCEPTION block handles a missing student, so one missing ID does not stop the whole loop.
SET SERVEROUTPUT ON;
DECLARE
  v_first      students.first_name%TYPE;
  v_last       students.last_name%TYPE;
  v_gpa        students.gpa%TYPE;
  v_enrolled   NUMBER;
  v_label      VARCHAR2(30);
  v_load       VARCHAR2(20);
  v_printed    NUMBER := 0;
  v_summa      NUMBER := 0;
  v_magna      NUMBER := 0;
  v_cum        NUMBER := 0;
  v_satis      NUMBER := 0;
  v_prob       NUMBER := 0;
  v_nogpa      NUMBER := 0;
BEGIN
  FOR i IN 1001 .. 1010 LOOP
    BEGIN
      SELECT first_name, last_name, gpa
      INTO   v_first, v_last, v_gpa
      FROM   students
      WHERE  student_id = i;

      SELECT COUNT(*)
      INTO   v_enrolled
      FROM   enrollments
      WHERE  student_id = i;

      v_label := CASE
                   WHEN v_gpa IS NULL THEN 'No GPA'
                   WHEN v_gpa >= 3.9  THEN 'Summa Cum Laude'
                   WHEN v_gpa >= 3.7  THEN 'Magna Cum Laude'
                   WHEN v_gpa >= 3.5  THEN 'Cum Laude'
                   WHEN v_gpa >= 3.0  THEN 'Satisfactory'
                   ELSE                    'Probation'
                 END;

      CASE v_label
        WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
        WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
        WHEN 'Cum Laude'       THEN v_cum   := v_cum   + 1;
        WHEN 'Satisfactory'    THEN v_satis := v_satis + 1;
        WHEN 'Probation'       THEN v_prob  := v_prob  + 1;
        ELSE                        v_nogpa := v_nogpa + 1;
      END CASE;

      v_load := CASE
                  WHEN v_enrolled <= 1 THEN 'Under-enrolled'
                  WHEN v_enrolled <= 3 THEN 'Normal Load'
                  ELSE                      'Full Load'
                END;

      DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first || ' ' || v_last || ' | GPA:' || TO_CHAR(v_gpa, 'FM0.00') || ' | ' || v_label || ' | ' || v_load);
      v_printed := v_printed + 1;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | student not found, skipped');
    END;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('--------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || v_satis);
  DBMS_OUTPUT.PUT_LINE('Probation: '       || v_prob);
  IF v_nogpa > 0 THEN
    DBMS_OUTPUT.PUT_LINE('No GPA recorded: ' || v_nogpa);
  END IF;
END;
/

-- ===========================================
-- TASK F1: Combined Challenge - Employee Profile Report
-- Student: [Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- One anonymous block that builds a full profile report for employee 5 by combining %ROWTYPE (B), IF/ELSIF/ELSE (C), CASE (D) and a FOR loop (E).
-- The 5 comes from the task statement, so it may be used as given.
-- Nothing else is hardcoded: years of service, colleague counts, highest salary and "earning more" counts are all derived from the data.

-- PAY GRADE RANGES:
-- Grade 1: salary <  50,000
-- Grade 2: 50,000 to 64,999.99
-- Grade 3: 65,000 to 79,999.99
-- Grade 4: 80,000 to 94,999.99
-- Grade 5: 95,000 and above

SET SERVEROUTPUT ON;
DECLARE

  c_emp_id        CONSTANT employees.employee_id%TYPE := 5;
  c_raise_years   CONSTANT NUMBER := 3;        
  c_raise_ceiling CONSTANT NUMBER := 85000;    
  c_raise_factor  CONSTANT NUMBER := 1.10;     

  v_emp           employees%ROWTYPE;           
  v_years         NUMBER;                     
  v_service       VARCHAR2(20);                
  v_grade         NUMBER(1);                   
  v_raise_status  VARCHAR2(30);                
  v_proposed_txt  VARCHAR2(30);                

  v_colleagues    NUMBER := 0;                 
  v_max_salary    employees.salary%TYPE;       
  v_earn_more     NUMBER := 0;                 
BEGIN
  SELECT *
  INTO   v_emp
  FROM   employees
  WHERE  employee_id = c_emp_id;

  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;

  IF v_years < 2 THEN
    v_service := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_service := 'Confirmed';
  ELSE
    v_service := 'Senior Staff';
  END IF;

  v_grade := CASE
               WHEN v_emp.salary >= 95000 THEN 5
               WHEN v_emp.salary >= 80000 THEN 4
               WHEN v_emp.salary >= 65000 THEN 3
               WHEN v_emp.salary >= 50000 THEN 2
               ELSE 1
             END;

  IF v_years > c_raise_years AND v_emp.salary < c_raise_ceiling THEN
    v_raise_status := 'Raise recommended';
    v_proposed_txt := 'RWF ' ||
      TO_CHAR(v_emp.salary * c_raise_factor, 'FM999,999,990');
  ELSE
    v_raise_status := 'No raise due';
    v_proposed_txt := 'N/A';   
  END IF;

  FOR r IN (SELECT employee_id, salary
            FROM   employees
            WHERE  department = v_emp.department) LOOP

    IF v_max_salary IS NULL OR r.salary > v_max_salary THEN
      v_max_salary := r.salary;
    END IF;

    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN
        v_earn_more := v_earn_more + 1;  
      END IF;
    END IF;
  END LOOP;

  DBMS_OUTPUT.PUT_LINE(RPAD('=', 40, '='));
  DBMS_OUTPUT.PUT_LINE('        EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE('       AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 40, '='));
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: '  || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY', 'NLS_DATE_LANGUAGE=ENGLISH') || ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 40, '-'));
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,990') || ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: ' || v_proposed_txt);
  DBMS_OUTPUT.PUT_LINE(RPAD('-', 40, '-'));
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(NVL(v_max_salary, 0), 'FM999,999,990'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE(RPAD('=', 40, '='));
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('No employee found with employee_id 5.');
END;
/

-- ===========================================
-- TASK G1: One plain SQL query equivalent to the E2 report
-- Student: [ Kamikazi Carmen Mignonne] | ID: [28848]
-- ===========================================
-- Return every figure of the E2 PL/SQL report in ONE set-based query, with no loop, cursor or variables.
-- COUNT(*)                : total employees in the department.
-- SUM / ROUND(AVG, 2)     : total salary bill and average salary.
-- COUNT(CASE ... END)     : conditional count. CASE gives NULL when the condition is false, and COUNT ignores NULLs, so only the matching rows are counted (high > 75,000; low < 65,000).
-- KEEP (DENSE_RANK FIRST ORDER BY salary DESC, employee_id): picks the name from the highest-paid row. Adding employee_id as a tie-breaker makes the result the same as E2, where the first employee (lowest employee_id) wins a tie.
-- MAX(salary)             : salary of the highest-paid employee.

SELECT COUNT(*)                                        AS total_employees,
       SUM(salary)                                     AS total_salary_bill,
       ROUND(AVG(salary), 2)                           AS average_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END)      AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END)      AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK FIRST ORDER BY salary DESC, employee_id) AS highest_paid_name,
       MAX(salary)  AS highest_paid_salary
FROM   employees
WHERE  department = 'Computer Science';
