-- ===========================================
-- TASK A1 (a): Department summary
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
-- I start from DEPARTMENTS so every department shows up, even the ones with no employees. LEFT JOIN to EMPLOYEES does that, and the CASEturns the NULL totals into 0 for those empty departments.
-- The number of courses comes from a correlated subquery, because joining COURSES in the same query would multiply the employee rows.
SELECT d.department_name,
       d.location,
       COUNT(e.employee_id) AS num_employee,
       CASE WHEN SUM(e.salary) IS NULL THEN 0 ELSE SUM(e.salary) END AS total_salary_bill,
       CASE WHEN AVG(e.salary) IS NULL THEN 0 ELSE ROUND(AVG(e.salary), 2) END AS average_salary,
       (SELECT COUNT(*)
        FROM courses c
        WHERE c.department = d.department_name) AS num_courses
FROM departments d
LEFT JOIN employees e
       ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;

-- ===========================================
-- TASK A1 (b): Departments over budget
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
-- Here I only want departments that spend more on salaries than their
-- budget, so I use HAVING (WHERE can't filter on SUM). The last column
-- is just how much they are over by. Biggest overspend comes first.
SELECT d.department_name,
       d.budget,
       SUM(e.salary) AS total_salary_bill,
       SUM(e.salary) - d.budget AS amount_over_budget
FROM departments d
JOIN employees e
  ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget
ORDER BY amount_over_budget DESC;

-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- Four variables: course name, credits, semester start date and a boolean.
-- DBMS_OUTPUT can't print a BOOLEAN, so I copy it into a text variable
-- ('TRUE' or 'FALSE') with an IF and print that instead.
DECLARE
    v_course_name     VARCHAR2(100) := 'Database Management Systems';
    v_credits         NUMBER(1)     := 4;
    v_semester_start  DATE          := DATE '2024-09-01';
    v_heavy_course    BOOLEAN;
    v_heavy_text      VARCHAR2(5);
BEGIN
    -- heavy course = 3 credits or more
    v_heavy_course := (v_credits >= 3);
 
    IF v_heavy_course THEN
        v_heavy_text := 'TRUE';
    ELSE
        v_heavy_text := 'FALSE';
    END IF;
 
    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY'));
    DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || v_heavy_text);
END;
/

-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- Every variable uses %TYPE so it copies the datatype of the column in
-- COURSES. I fetch course 111 (Machine Learning) with SELECT INTO and
-- print the values.
DECLARE
    v_course_name   courses.course_name%TYPE;
    v_instructor    courses.instructor%TYPE;
    v_credits       courses.credits%TYPE;
    v_max_students  courses.max_students%TYPE;
BEGIN
    SELECT course_name, instructor, credits, max_students
    INTO v_course_name, v_instructor, v_credits, v_max_students
    FROM courses
    WHERE course_id = 111;
 
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max_students);
 
    IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- %ROWTYPE lets me grab the whole row of employee 22 in one variable
-- and then use v_employee.column_name for each field.
DECLARE
    v_employee      employees%ROWTYPE;
    v_years_worked  NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 22;
 
    DBMS_OUTPUT.PUT_LINE('Name: ' || v_employee.first_name || ' ' || v_employee.last_name);
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_employee.department);
    DBMS_OUTPUT.PUT_LINE('Salary: ' || v_employee.salary);
    DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_employee.hire_date));
 
    -- months between today and the hire date, divided by 12, and TRUNC
    -- so I only count the complete years
    v_years_worked := TRUNC(MONTHS_BETWEEN(SYSDATE, v_employee.hire_date) / 12);
    DBMS_OUTPUT.PUT_LINE('Years Worked: ' || v_years_worked);
END;
/

-- ===========================================
-- TASK C1: Employee Commission Checker
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- i Fetch employee 1, then use IF/ELSIF/ELSE so that only one message
-- prints. the commission ones
-- are checked first, then the no-commission ones.
DECLARE
    v_employee        employees%ROWTYPE;
    v_total_earnings  NUMBER;
BEGIN
    SELECT *
    INTO v_employee
    FROM employees
    WHERE employee_id = 1;
 
    IF v_employee.commission_pct IS NOT NULL AND v_employee.salary > 80000 THEN
        DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
    ELSIF v_employee.commission_pct IS NOT NULL AND v_employee.salary <= 80000 THEN
        DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
    ELSIF v_employee.commission_pct IS NULL AND v_employee.salary > 90000 THEN
        DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Standard employee profile');
    END IF;
 
    -- NVL gives 0 when there is no commission, so the math doesn't turn into NULL
    v_total_earnings := v_employee.salary + (v_employee.salary * NVL(v_employee.commission_pct, 0));
    DBMS_OUTPUT.PUT_LINE('Total Potential Earnings: ' || v_total_earnings);
END;
/
 
 -- ===========================================
-- TASK C2: Course Availability Check
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- Get the course info, then count how many students are enrolled in it
-- from ENROLLMENTS. I compare that count with max_students (50%, 80%
-- and full) to pick the status message.
DECLARE
    v_course_id     courses.course_id%TYPE := 103;
    v_course_name   courses.course_name%TYPE;
    v_max_students  courses.max_students%TYPE;
    v_enrolled      NUMBER;
    v_status        VARCHAR2(100);
BEGIN
    SELECT course_name, max_students
    INTO v_course_name, v_max_students
    FROM courses
    WHERE course_id = v_course_id;
 
    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = v_course_id;
 
    IF v_enrolled < v_max_students * 0.5 THEN
        v_status := 'Open, plenty of seats available';
    ELSIF v_enrolled <= v_max_students * 0.8 THEN
        v_status := 'Filling up, limited seats';
    ELSIF v_enrolled < v_max_students THEN
        v_status := 'Almost full, enroll soon';
    ELSE
        v_status := 'FULL, enrollment closed';
    END IF;
 
    DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
    DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('Availability Status: ' || v_status);
END;
/
 
 -- ===========================================
-- TASK C3: Student Age Check
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- Fetch student 1020 and work out his age in whole years. One IF/ELSIF
-- chain is for the age group, and a second separate IF is for the
-- enrollment year note, like the question asked.
DECLARE
    v_first_name       students.first_name%TYPE;
    v_last_name        students.last_name%TYPE;
    v_date_of_birth    students.date_of_birth%TYPE;
    v_enrollment_date  students.enrollment_date%TYPE;
    v_age              NUMBER;
BEGIN
    SELECT first_name, last_name, date_of_birth, enrollment_date
    INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
    FROM students
    WHERE student_id = 1020;
 
    v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12);
 
    DBMS_OUTPUT.PUT_LINE('Student: ' || v_first_name || ' ' || v_last_name);
    DBMS_OUTPUT.PUT_LINE('Age: ' || v_age);
 
    -- age group
    IF v_age < 18 THEN
        DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
    ELSIF v_age <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Traditional student age');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
    END IF;
 
    -- cohort note (separate IF)
    IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
        DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_enrollment_date));
    END IF;
END;
/
 
 -- ===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- I load all the Computer Science employees into a collection with
-- BULK COLLECT, then go through them with a WHILE loop. Inside the loop
-- I add up the salaries, count high and low earners, and keep track of
-- who earns the most. The report prints after the loop.
DECLARE
    CURSOR emp_cursor IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees
        WHERE department = 'Computer Science'
        ORDER BY employee_id;
 
    TYPE emp_table_type IS TABLE OF emp_cursor%ROWTYPE
        INDEX BY PLS_INTEGER;
    v_employees        emp_table_type;
 
    v_index            NUMBER := 1;
    v_total_employees  NUMBER := 0;
    v_total_salary     NUMBER := 0;
    v_high_earners     NUMBER := 0;
    v_low_earners      NUMBER := 0;
    v_highest_salary   NUMBER := 0;
    v_highest_name     VARCHAR2(100);
BEGIN
    OPEN emp_cursor;
    FETCH emp_cursor BULK COLLECT INTO v_employees;
    CLOSE emp_cursor;
 
    WHILE v_index <= v_employees.COUNT LOOP
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_employees(v_index).salary;
 
        IF v_employees(v_index).salary > 75000 THEN
            v_high_earners := v_high_earners + 1;
        END IF;
 
        IF v_employees(v_index).salary < 65000 THEN
            v_low_earners := v_low_earners + 1;
        END IF;
 
        -- keep the biggest salary seen so far and the name that goes with it
        IF v_employees(v_index).salary > v_highest_salary THEN
            v_highest_salary := v_employees(v_index).salary;
            v_highest_name := v_employees(v_index).first_name || ' ' || v_employees(v_index).last_name;
        END IF;
 
        v_index := v_index + 1;
    END LOOP;
 
    DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
    DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_total_employees);
    DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total_salary / v_total_employees, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high_earners);
    DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low_earners);
    DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_highest_name || ' - RWF ' || TO_CHAR(v_highest_salary, 'FM999,999,999'));
    DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/

-- ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- Numeric FOR loop from student 1001 to 1010. For each one I get the
-- name and GPA, count the enrollments, then use two CASEs: one for the
-- performance label and one for the course load. The counters at the
-- bottom keep the totals per label. If an ID doesn't exist the
-- NO_DATA_FOUND handler skips it so the loop doesn't crash.
DECLARE
    v_name          VARCHAR2(100);
    v_gpa           NUMBER;
    v_enrollments   NUMBER;
    v_performance   VARCHAR2(50);
    v_load          VARCHAR2(30);
    v_printed       NUMBER := 0;
    v_summa         NUMBER := 0;
    v_magna         NUMBER := 0;
    v_cum           NUMBER := 0;
    v_satisfactory  NUMBER := 0;
    v_probation     NUMBER := 0;
BEGIN
    FOR v_id IN 1001..1010 LOOP
        BEGIN
            SELECT first_name || ' ' || last_name, gpa
            INTO v_name, v_gpa
            FROM students
            WHERE student_id = v_id;
 
            SELECT COUNT(*)
            INTO v_enrollments
            FROM enrollments
            WHERE student_id = v_id;
 
            -- performance label from the GPA
            v_performance :=
                CASE
                    WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
                    WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
                    WHEN v_gpa >= 3.5 THEN 'Cum Laude'
                    WHEN v_gpa >= 3.0 THEN 'Satisfactory'
                    ELSE 'Probation'
                END;
 
            -- course load from the number of enrollments
            v_load :=
                CASE
                    WHEN v_enrollments <= 1 THEN 'Under-enrolled'
                    WHEN v_enrollments BETWEEN 2 AND 3 THEN 'Normal Load'
                    ELSE 'Full Load'
                END;
 
            DBMS_OUTPUT.PUT_LINE(
                'ID:' || v_id || ' | ' || v_name ||
                ' | GPA:' || v_gpa || ' | ' || v_performance ||
                ' | ' || v_load
            );
 
            v_printed := v_printed + 1;
 
            -- add one to the counter of the label this student got
            CASE v_performance
                WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
                WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
                WHEN 'Cum Laude'       THEN v_cum := v_cum + 1;
                WHEN 'Satisfactory'    THEN v_satisfactory := v_satisfactory + 1;
                WHEN 'Probation'       THEN v_probation := v_probation + 1;
                ELSE NULL;
            END CASE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('ID:' || v_id || ' | not found, skipped');
        END;
    END LOOP;
 
    DBMS_OUTPUT.PUT_LINE('-----------------------------');
    DBMS_OUTPUT.PUT_LINE('Students Printed: ' || v_printed);
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
    DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
    DBMS_OUTPUT.PUT_LINE('Cum Laude: ' || v_cum);
    DBMS_OUTPUT.PUT_LINE('Satisfactory: ' || v_satisfactory);
    DBMS_OUTPUT.PUT_LINE('Probation: ' || v_probation);
END;
/

-- ===========================================
-- TASK F1: Employee Profile Report
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
SET SERVEROUTPUT ON;
 
-- Combined task for employee 5. Step 1 gets the row and classifies the
-- years of service, step 2 does the pay grade and raise check, step 3
-- loops over the department, and step 4 prints the report.
DECLARE
    -- step 1 variables
    v_emp           employees%ROWTYPE;
    v_name          VARCHAR2(100);
    v_years         NUMBER;
    v_status        VARCHAR2(20);
 
    -- step 2 variables
    v_grade         NUMBER;
    v_raise_status  VARCHAR2(30);
    v_proposed      VARCHAR2(20);
 
    -- step 3 variables
    v_colleagues    NUMBER := 0;
    v_highest_sal   NUMBER := 0;
    v_earn_more     NUMBER := 0;
BEGIN
    -- STEP 1: fetch the full row and work out the years of service
    SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
 
    v_name  := v_emp.first_name || ' ' || v_emp.last_name;
    v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;
 
    IF v_years < 2 THEN
        v_status := 'Probationary';
    ELSIF v_years <= 5 THEN
        v_status := 'Confirmed';
    ELSE
        v_status := 'Senior Staff';
    END IF;
 
    -- STEP 2: pay grade ranges that I decided on:
    --   Grade 1: below 50,000
    --   Grade 2: 50,000 - 64,999
    --   Grade 3: 65,000 - 79,999
    --   Grade 4: 80,000 - 99,999
    --   Grade 5: 100,000 and above
    v_grade :=
        CASE
            WHEN v_emp.salary < 50000  THEN 1
            WHEN v_emp.salary < 65000  THEN 2
            WHEN v_emp.salary < 80000  THEN 3
            WHEN v_emp.salary < 100000 THEN 4
            ELSE 5
        END;
 
    -- raise only if more than 3 years of service and salary under 85,000
    IF v_years > 3 AND v_emp.salary < 85000 THEN
        v_raise_status := 'Raise recommended';
        v_proposed     := 'RWF ' || TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
    ELSE
        v_raise_status := 'No raise due';
        v_proposed     := 'N/A';
    END IF;
 
    -- STEP 3: FOR loop over everyone in the same department
    -- (the highest salary includes Tom, the colleague count doesn't)
    FOR r IN (SELECT employee_id, salary
              FROM employees
              WHERE department = v_emp.department) LOOP
 
        IF r.salary > v_highest_sal THEN
            v_highest_sal := r.salary;
        END IF;
 
        IF r.employee_id <> v_emp.employee_id THEN
            v_colleagues := v_colleagues + 1;
            IF r.salary > v_emp.salary THEN
                v_earn_more := v_earn_more + 1;
            END IF;
        END IF;
    END LOOP;
 
    -- STEP 4: print the report
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
    DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_name || ' (ID: ' || v_emp.employee_id || ')');
    DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
    DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                         ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
    DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||
                         ' | Pay Grade: ' || v_grade);
    DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise_status);
    DBMS_OUTPUT.PUT_LINE('Proposed Salary: ' || v_proposed);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
    DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_highest_sal, 'FM999,999'));
    DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/
 
 -- ===========================================
-- TASK G1: One SQL query for the E2 figures
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
-- Same numbers as the E2 report but with plain SQL only. The first
-- subquery (s) does the totals with COUNT, SUM, AVG and COUNT(CASE...)
-- for the high and low earners. The second one (h) picks the top paid
-- employee with ORDER BY salary DESC and FETCH FIRST 1 ROW ONLY.
-- CROSS JOIN glues them together since each one returns just one row.
SELECT s.total_employees,
       s.total_salary_bill,
       s.average_salary,
       s.high_earners,
       s.low_earners,
       h.first_name || ' ' || h.last_name AS highest_paid_name,
       h.salary                           AS highest_salary
FROM (SELECT COUNT(*)                                   AS total_employees,
             SUM(salary)                                AS total_salary_bill,
             ROUND(AVG(salary), 2)                      AS average_salary,
             COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
             COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners
      FROM employees
      WHERE department = 'Computer Science') s
CROSS JOIN
     (SELECT first_name, last_name, salary
      FROM employees
      WHERE department = 'Computer Science'
      ORDER BY salary DESC, employee_id
      FETCH FIRST 1 ROW ONLY) h;

SET SERVEROUTPUT ON;

-- ===========================================
-- TASK D1: Score to Grade Conversion
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
DECLARE
  v_score   enrollments.score%TYPE;
  v_stored  enrollments.grade%TYPE;
  v_grade   VARCHAR2(20);
BEGIN
  -- get the score and the grade saved in the table for enrollment 5d
  SELECT score, grade
    INTO v_score, v_stored
    FROM enrollments
   WHERE enrollment_id = 5;
 
  -- searched CASE to turn the score into a letter
  -- I check NULL first, because if I don't, a NULL score would end up as F
  CASE
    WHEN v_score IS NULL THEN v_grade := 'Not yet graded';
    WHEN v_score >= 90   THEN v_grade := 'A';
    WHEN v_score >= 80   THEN v_grade := 'B';
    WHEN v_score >= 70   THEN v_grade := 'C';
    WHEN v_score >= 60   THEN v_grade := 'D';
    ELSE                      v_grade := 'F';
  END CASE;
 
  DBMS_OUTPUT.PUT_LINE('Enrollment ID : 5');
  DBMS_OUTPUT.PUT_LINE('Score         : ' || NVL(TO_CHAR(v_score), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_grade);
 
  -- compare my grade with the stored one
  -- NVL is there in case the stored grade is empty
  IF v_grade = NVL(v_stored, 'Not yet graded') THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || NVL(v_stored, 'NULL') ||
                         ', computed ' || v_grade || ')');
  END IF;
END;
/
 
 -- ===========================================
-- TASK D2: Department Building Codes
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
DECLARE
  v_dept      departments%ROWTYPE;
  v_building  VARCHAR2(50);
BEGIN
  -- take the whole Computer Science row
  SELECT *
    INTO v_dept
    FROM departments
   WHERE department_name = 'Computer Science'
   AND department_id = 10;
 
  -- simple CASE: match the department name to its building code
  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_building := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_building := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_building := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_building := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_building := 'BLD-PS | Humanities Wing';
    ELSE                         v_building := 'BLD-GN | General Wing';
  END CASE;
 
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building  : ' || v_building);
  DBMS_OUTPUT.PUT_LINE('Budget    : RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));
 
  -- CASE expression written directly inside PUT_LINE for the budget status
  DBMS_OUTPUT.PUT_LINE('Status    : ' ||
    CASE
      WHEN v_dept.budget > 600000  THEN 'Well Funded'
      WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
      ELSE                              'Underfunded'
    END);
END;
/

-- ===========================================
-- TASK D3: Job Title Rank
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
DECLARE
  v_emp         employees%ROWTYPE;
  v_rank        NUMBER(1);
  v_rank_title  VARCHAR2(30);
BEGIN
  -- get the full row of employee 14
  SELECT *
    INTO v_emp
    FROM employees
   WHERE employee_id = 14;
 
  -- searched CASE on job_title
  -- exact titles come first, then the ones that contain a word, then the rest
  CASE
    WHEN v_emp.job_title = 'Full Professor' THEN
      v_rank := 1; v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN
      v_rank := 2; v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN
      v_rank := 3; v_rank_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN
      v_rank := 4; v_rank_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN
      v_rank := 5; v_rank_title := 'Administrative Staff';
    ELSE
      v_rank := 6; v_rank_title := 'General Staff';
  END CASE;
 
  DBMS_OUTPUT.PUT_LINE('Employee  : ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title : ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank      : ' || v_rank || ' - ' || v_rank_title);
  DBMS_OUTPUT.PUT_LINE('Salary    : RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));
 
  -- rank 2 or better means rank 1 or 2, and the salary must be under 100,000
  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/

-- ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Isaro Kelly | ID: 20251SEN153
-- ===========================================
DECLARE
  c_fee_per_credit CONSTANT NUMBER := 150000;   -- RWF per credit
 
  -- my course_id numbers skip 102 (101 then 103), so I can't just add 1
  -- each time. I use a cursor instead, it only gives the courses that
  -- really exist, in order of course_id, starting from 101
  CURSOR c_courses IS
    SELECT course_name, credits
      FROM courses
     WHERE course_id >= 101
     ORDER BY course_id;
 
  v_name           courses.course_name%TYPE;
  v_credits        courses.credits%TYPE;
  v_total_credits  NUMBER := 0;
  v_total_tuition  NUMBER := 0;
BEGIN
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_name, v_credits;
    -- stop if there are no more courses before reaching 15 credits
    EXIT WHEN c_courses%NOTFOUND;
 
    -- add this course to the running totals
    v_total_credits := v_total_credits + v_credits;
    v_total_tuition := v_total_tuition + (v_credits * c_fee_per_credit);
 
    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ')' ||
                         ' | Total: ' || v_total_credits || ' credits' ||
                         ' | RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
 
    -- leave the loop when we reach 15 credits or more
    EXIT WHEN v_total_credits >= 15;
  END LOOP;
  CLOSE c_courses;
 
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Final total credits : ' || v_total_credits);
  DBMS_OUTPUT.PUT_LINE('Final total tuition : RWF ' || TO_CHAR(v_total_tuition, 'FM999,999,999'));
  -- only divide if at least one course was added (avoid dividing by zero)
  IF v_total_credits > 0 THEN
    DBMS_OUTPUT.PUT_LINE('Average cost/credit : RWF ' ||
                         TO_CHAR(v_total_tuition / v_total_credits, 'FM999,999,999'));
  END IF;
END;
/

 