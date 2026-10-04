===========================================
-- TASK A1(a): Department overview =
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
--   USE OF LEFT JOIN employees so departments with no employees still appear (counts become 0).
-- Courses are counted in a correlated subquery so they do NOT get multiplied by the employee rows.
SELECT d.department_name,
d.location,
COUNT(e.employee_id) AS num_employees,
NVL(SUM(e.salary), 0)  AS total_salary_bill,
NVL(ROUND(AVG(e.salary), 2), 0)  AS avg_salary,
(SELECT COUNT(*)
FROM courses c
WHERE c.department = d.department_name)AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_id, d.department_name, d.location
ORDER BY total_salary_bill DESC;
-- ===========================================
-- TASK A1(b): Departments over budget 
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- GROUP BY department, then HAVING keeps only groups whose salary bill exceeds the budget by use select statement also to fetch
--data
SELECT d.department_name,
d.budget,
SUM(e.salary)AS total_salary_bill,
SUM(e.salary) - d.budget AS over_budget
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;
 ===========================================
-- TASK B1: Variables and DBMS_OUTPUT
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- use of declare to intialize  four variables  that are going to hold data according to 
--the data type and then use of dbms_output to display the data and use of case to display the boolean value as true or false  
DECLARE
  v_course_name    VARCHAR2(100) := 'Database Management Systems'; 
  v_credits        NUMBER(1)     := 4;                            
  v_semester_start DATE          := DATE '2024-09-01';
  v_heavy          BOOLEAN;
BEGIN
  v_heavy := (v_credits >= 3);
  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_semester_start, 'DD-MON-YY'));
  DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/
-- ===========================================
-- TASK B2: SELECT INTO with %TYPE
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- use of declare to intialize  four variables that are going to hold data  and then use of select into to fetch data 
-- with % type in order to avoid guessing the data type where it copies data type from matching column and then use of dbms_output to display 
--the data and use of if statement with a a given condition to display a message if the condition is met
DECLARE
  
  v_name     courses.course_name%TYPE;
  v_instr    courses.instructor%TYPE;
  v_credits  courses.credits%TYPE;
  v_max      courses.max_students%TYPE;
BEGIN
  SELECT course_name, instructor, credits, max_students
  INTO   v_name, v_instr, v_credits, v_max
  FROM   courses
  WHERE  course_id = 110;
  DBMS_OUTPUT.PUT_LINE('Course: ' || v_name);
  DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instr);
  DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
  DBMS_OUTPUT.PUT_LINE('Max Students: ' || v_max);
  IF v_max <= 25 THEN
    DBMS_OUTPUT.PUT_LINE('Limited seats available!');
  END IF;
END;
/
-- ===========================================
-- TASK B3: %ROWTYPE
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===============================================
-- the variable v_emp declares a variable with rowtype which holds  the whole row of the employees andin order to fetch
--the data of the employee with id 22 and her full data and calculate the number of complete years worked 
--by using  months between now and hire date and then use of dbms_output to display the data and 
--use of trunc to round down the number of years worked
DECLARE
  v_emp   employees%ROWTYPE;   
  v_years NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 22;
  v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12);
  DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date));
  DBMS_OUTPUT.PUT_LINE('Complete Years Worked: ' || v_years);
END;
/
-- ===========================================
-- TASK C1: Employee Commission Checker (IF/ELSIF/ELSE)
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- variable holds v_emp holds a whole row of employee table IF, ELSIF, and ELSE It checks whether the 
--commission is NULL or not and compares the salary with specific limits. 
--Then, NVL replaces a NULL commission with 0 so the total
-- potential earnings can be calculated correctly, and TO_CHAR formats the final earnings as RWF currency.

DECLARE
  v_emp      employees%ROWTYPE;
  v_earnings NUMBER;
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 1;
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
  DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_earnings, 'FM999,999,990.00'));
END;
- ===========================================
-- TASK C2: Course Availability Check
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- the v-course holds a whole row of courses It first retrieves the course information where course_id is 103 
--and counts students enrolled in that course and then use IF, ELSIF, and ELSE with the conditions  to determine the availablity
--and then output is displayed according to the conditions met
DECLARE
  v_course   courses%ROWTYPE;
  v_enrolled NUMBER;
  v_status   VARCHAR2(60);
BEGIN
  SELECT * INTO v_course FROM courses WHERE course_id = 103;
  SELECT COUNT(*) INTO v_enrolled FROM enrollments WHERE course_id = v_course.course_id;
  IF v_enrolled >= v_course.max_students THEN
    v_status := 'FULL, enrollment closed';
  ELSIF v_enrolled > v_course.max_students * 0.8 THEN
    v_status := 'Almost full, enroll soon';
  ELSIF v_enrolled >= v_course.max_students * 0.5 THEN
    v_status := 'Filling up, limited seats';
  ELSE
    v_status := 'Open, plenty of seats available';
  END IF;
  DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_name);
  DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_course.max_students);
  DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
  DBMS_OUTPUT.PUT_LINE('Status: ' || v_status);
END;
/
-- ===========================================
-- TASK C3: Student Age Check
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
DECLARE
-- declaration of variable of student which holds a whole row of students  select  student with id of 1020
-- calculate the age of student by using a function which calculates number of months between now and date of birth in addition
--also of trunc to round down the number of years and then use of if statement to 
--check the age of student and display a message according to the condition met and
-- another separetate if statement to check the cohort note and then display a message according to the condition met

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
  IF EXTRACT(YEAR FROM v_stu.enrollment_date) = 2023 THEN
    DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Joined in ' || EXTRACT(YEAR FROM v_stu.enrollment_date));
  END IF;
END;
/
-- ===========================================
-- TASK D1: Score to Grade Conversion (searched CASE)
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- -- TASK D1
-- enrollment_id 5 is the ID given in the task, so it is used as given
-- %TYPE copies the column types, so the variables match the table
-- searched CASE: the first true WHEN wins
-- NULL is checked first, because a NULL score is never true for the number comparisons
-- compare the stored grade with the computed one and print YES or NO
DECLARE
  v_score    enrollments.score%TYPE;
  v_stored   enrollments.grade%TYPE;
  v_computed VARCHAR2(20);
BEGIN
  SELECT score, grade INTO v_score, v_stored FROM enrollments WHERE enrollment_id = 5;
  CASE
    WHEN v_score IS NULL THEN v_computed := 'Not yet graded';
    WHEN v_score >= 90   THEN v_computed := 'A';
    WHEN v_score >= 80   THEN v_computed := 'B';
    WHEN v_score >= 70   THEN v_computed := 'C';
    WHEN v_score >= 60   THEN v_computed := 'D';
    ELSE                      v_computed := 'F';
  END CASE;
 
  DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('Stored grade: ' || v_stored);
  DBMS_OUTPUT.PUT_LINE('Computed grade: ' || v_computed);
 
  IF v_stored = v_computed THEN
    DBMS_OUTPUT.PUT_LINE('Grade match: YES');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')');
  END IF;
END;
/
 -- ===========================================
-- TASK D2: Department Building Codes (simple CASE + CASE expression)
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- v_dept holds a whole row of departments, and v_code is a string for the building code
-- and then simple case assignment is used to assign a building code based on the department name
-- and then use of dbms_output to display the data and use of case expression inside put_line 
-- to display the budget status according to the condition met
DECLARE
  v_dept DEPARTMENTS%ROWTYPE;
  v_code VARCHAR2(40);
BEGIN
  SELECT * INTO v_dept FROM departments WHERE department_name = 'Computer Science';
  CASE v_dept.department_name
    WHEN 'Computer Science' THEN v_code := 'BLD-CS | ICT Wing';
    WHEN 'Mathematics'      THEN v_code := 'BLD-MT | Science Wing';
    WHEN 'Business'         THEN v_code := 'BLD-BS | Commerce Wing';
    WHEN 'Engineering'      THEN v_code := 'BLD-EN | Technical Wing';
    WHEN 'Psychology'       THEN v_code := 'BLD-PS | Humanities Wing';
    ELSE                         v_code := 'BLD-GN | General Wing';
  END CASE;
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_dept.department_name);
  DBMS_OUTPUT.PUT_LINE('Building Code: ' || v_code);
  DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));
  
  DBMS_OUTPUT.PUT_LINE('Budget Status: ' ||
    CASE
      WHEN v_dept.budget > 600000  THEN 'Well Funded'
      WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
      ELSE                              'Underfunded'
    END);
END;
/
-- ===========================================
-- TASK D3: Job Title Rank (searched CASE)
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- employee_id 14 is the ID given in the task, so it is used as given
-- %ROWTYPE holds the whole employee row in one variable
-- searched CASE: order matters, exact professor titles first, then LIKE patterns
-- LIKE '%Developer%' matches any title that contains the word
-- the IF uses AND in order to check both rank and salary for promotion eligibility

DECLARE
  v_emp        employees%ROWTYPE;
  v_rank       NUMBER;
  v_rank_title VARCHAR2(30);
BEGIN
  SELECT * INTO v_emp FROM employees WHERE employee_id = 14;
  CASE
    WHEN v_emp.job_title = 'Full Professor'      THEN v_rank := 1; v_rank_title := 'Senior Academic';
    WHEN v_emp.job_title = 'Associate Professor' THEN v_rank := 2; v_rank_title := 'Mid Academic';
    WHEN v_emp.job_title = 'Assistant Professor' THEN v_rank := 3; v_rank_title := 'Junior Academic';
    WHEN v_emp.job_title LIKE '%Developer%' OR v_emp.job_title LIKE '%Engineer%' THEN v_rank := 4; v_rank_title := 'Technical Staff';
    WHEN v_emp.job_title LIKE '%Admin%' OR v_emp.job_title LIKE '%Coordinator%' THEN v_rank := 5; v_rank_title := 'Administrative Staff';
    ELSE v_rank := 6; v_rank_title := 'General Staff';
  END CASE;
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Rank: ' || v_rank || ' (' || v_rank_title || ')');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999'));
  IF v_rank <= 2 AND v_emp.salary < 100000 THEN
    DBMS_OUTPUT.PUT_LINE('Promotion eligible');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
  END IF;
END;
/
 
 ===========================================
-- TASK E1: Basic LOOP - Tuition Fee Calculator
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
TASK E1
-- the fee per credit is a CONSTANT which is 1500,000 so it cannot be changed by mistake  Fetch the next course in course_id order
-- loop  the body runs once, then EXIT WHEN checks the total credits are reached 
-- one course is add a course per pass, starting at course_id 101 and fetch course name and credits into variables
-- running totals are updated before printing each line
-- average cost per credit = total fee / total credits
DECLARE
  c_fee_per_credit CONSTANT NUMBER := 150000;
  v_course_id      courses.course_id%TYPE := 101;
  v_name           courses.course_name%TYPE;
  v_credits        courses.credits%TYPE;
  v_total_credits  NUMBER := 0;
  v_total_fee      NUMBER := 0;
BEGIN
  LOOP
    SELECT course_name, credits INTO v_name, v_credits
    FROM   courses
    WHERE  course_id = v_course_id;
    v_total_credits := v_total_credits + v_credits;
    v_total_fee     := v_total_credits * c_fee_per_credit;
    DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: ' || 
    v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));
    v_course_id := v_course_id + 1;
    EXIT WHEN v_total_credits >= 15;  
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total_credits || ' credits | RWF ' || TO_CHAR(v_total_fee, 'FM999,999,999'));
  DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF ' || TO_CHAR(v_total_fee / v_total_credits, 'FM999,999,999'));
END;
/
===========================================
-- TASK E2: WHILE Loop - Department Salary Report
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- An explicit cursor and a WHILE loop  process each Computer Science employee once,
-- using a priming FETCH before the loop and a second FETCH at the end of the body.
-- Each pass adds to the total salary, counts high earners  and low earners and tracks the highest-paid employee.
-- The average is printed only when the count is above 0, and the totals were checked
-- against the Computer Science row of A1(a).
DECLARE
  CURSOR c_cs IS
    SELECT first_name, last_name, salary
    FROM   employees
    WHERE  department = 'Computer Science';

  v_rec       c_cs%ROWTYPE;
  v_count     NUMBER := 0;
  v_total     NUMBER := 0;
  v_high      NUMBER := 0;        
  v_low       NUMBER := 0;
  v_max_sal   NUMBER := -1;
  v_max_name  VARCHAR2(101);
BEGIN
  OPEN c_cs;
  FETCH c_cs INTO v_rec;           
  WHILE c_cs%FOUND LOOP         
    v_count := v_count + 1;
    v_total := v_total + v_rec.salary;
    IF v_rec.salary > 75000 THEN v_high := v_high + 1; END IF;
    IF v_rec.salary < 65000 THEN v_low  := v_low  + 1; END IF;
    IF v_rec.salary > v_max_sal THEN     
      v_max_sal  := v_rec.salary;
      v_max_name := v_rec.first_name || ' ' || v_rec.last_name;
    END IF;
    FETCH c_cs INTO v_rec;           
  END LOOP;
  CLOSE c_cs;
  DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
  DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
  DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
  IF v_count > 0 THEN   -- guard against divide-by-zero
    DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total / v_count, 'FM999,999,990.00'));
  END IF;
  DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
  DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
  DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_max_name || ' - RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('==========================================');
END;
/
 ===========================================
-- TASK E3: FOR Loop - Academic Performance Table
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
--A numeric FOR loop runs i from 1001 to 1010. i is implicitly declared read-only
--and used directly as the student_id Each pass runs COUNT(*) on ENROLLMENTS
--one searched CASE maps the GPA to a performance label
 --a second CASE maps the enrollment count to a course load 
DECLARE
  v_first   students.first_name%TYPE;
  v_last    students.last_name%TYPE;
  v_gpa     students.gpa%TYPE;
  v_enr     NUMBER;
  v_label   VARCHAR2(30);
  v_load    VARCHAR2(20);
  v_printed NUMBER := 0;
  -- one counter per performance label
  v_summa NUMBER := 0;  v_magna NUMBER := 0;  v_cum NUMBER := 0;
  v_sat   NUMBER := 0;  v_prob  NUMBER := 0;
BEGIN
  FOR i IN 1001..1010 LOOP    -- i is the student_id
    SELECT first_name, last_name, gpa INTO v_first, v_last, v_gpa
    FROM   students WHERE student_id = i;
    SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;
    v_label := CASE
    WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
    WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
    WHEN v_gpa >= 3.5 THEN 'Cum Laude'
    WHEN v_gpa >= 3.0 THEN 'Satisfactory'
   ELSE 'Probation'
   END;
   v_load := CASE
  WHEN v_enr <= 1 THEN 'Under-enrolled'
   WHEN v_enr <= 3 THEN 'Normal Load'
  ELSE  'Full Load'
    END;
    CASE v_label
      WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
      WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
      WHEN 'Cum Laude'       THEN v_cum   := v_cum   + 1;
      WHEN 'Satisfactory'    THEN v_sat   := v_sat   + 1;
      ELSE                        v_prob  := v_prob  + 1;
    END CASE;
    v_printed := v_printed + 1;
    DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_first || ' ' || v_last ||
    ' | GPA:' || TO_CHAR(v_gpa, 'FM0.0') || ' | ' || v_label || ' | ' || v_load);
  END LOOP;
  DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
  DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa);
  DBMS_OUTPUT.PUT_LINE('Magna Cum Laude: ' || v_magna);
  DBMS_OUTPUT.PUT_LINE('Cum Laude: '       || v_cum);
  DBMS_OUTPUT.PUT_LINE('Satisfactory: '    || v_sat);
  DBMS_OUTPUT.PUT_LINE('Probation: '       || v_prob);
END;
/
- ===========================================
-- TASK F1: Employee Profile Report (combined challenge)
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
-- so this query combines concepts we saw which include: %ROWTYPE, IF/ELSIF/ELSE, CASE, FOR LOOP, and DBMS_OUTPUT
--so the variable with %ROWTYPE holds a whole row of employees and then the number
-- of complete years worked is calculated by using months between now and hire date
-- if elseif and else statements are used to determine the services status when the condition is met a message 
--is displayed and then the pay grade is determined by using case statement
--for loop goes through emplooyees in same department and counts the number of colleagues,
-- the number of colleagues earning more and the highest salary in the department


DECLARE
  v_emp        employees%ROWTYPE;
  v_years      NUMBER;
  v_service    VARCHAR2(20);
  v_grade      NUMBER;
  v_raise      VARCHAR2(30);
  v_proposed   VARCHAR2(20);
  v_colleagues NUMBER := 0;
  v_dept_max   NUMBER := 0;
  v_earn_more  NUMBER := 0;
BEGIN
  
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;
  IF v_years < 2 THEN
    v_service := 'Probationary';
  ELSIF v_years <= 5 THEN
    v_service := 'Confirmed';
  ELSE
    v_service := 'Senior Staff';
  END IF;
  v_grade := CASE
 WHEN v_emp.salary < 50000 THEN 1
 WHEN v_emp.salary < 65000 THEN 2
 WHEN v_emp.salary < 80000 THEN 3
WHEN v_emp.salary < 95000 THEN 4
 ELSE 5
END;
 
  IF v_years > 3 AND v_emp.salary < 85000 THEN
  v_raise    := 'Raise recommended';
  v_proposed := TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
  ELSE
    v_raise    := 'No raise due';
    v_proposed := 'N/A';
  END IF;
  FOR r IN (SELECT employee_id, salary
            FROM   employees
            WHERE  department = v_emp.department) LOOP
    IF r.employee_id <> v_emp.employee_id THEN
      v_colleagues := v_colleagues + 1;             
      IF r.salary > v_emp.salary THEN
        v_earn_more := v_earn_more + 1;             
      END IF;
    END IF;
    IF r.salary > v_dept_max THEN
      v_dept_max := r.salary;                        
    END IF;
  END LOOP;
 
  -- STEP 4: report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') || ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_service);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') ||  ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_dept_max, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/
 
 ==========================================
-- TASK G1: Same figures as E2 in one plain SQL query
-- Student: Rwigamba Irakoze Corban | ID: 2021sen254
-- ===========================================
--one plain SQL query gives the same figures as the E2 report
-- COUNT(CASE ... END) counts only the rows where the condition is true
-- KEEP (DENSE_RANK LAST ORDER BY salary) returns the name of the highest-paid employee
-- no loop and no PL/SQL so the database does the work in a single pass
SELECT COUNT(*)                                                  AS total_employees,
       SUM(salary)                                               AS total_salary_bill,
       ROUND(AVG(salary), 2)                                     AS avg_salary,
       COUNT(CASE WHEN salary > 75000 THEN 1 END)                AS high_earners,
       COUNT(CASE WHEN salary < 65000 THEN 1 END)                AS low_earners,
       MAX(first_name || ' ' || last_name)
         KEEP (DENSE_RANK LAST ORDER BY salary)                  AS highest_paid_name,
       MAX(salary)                                               AS highest_salary
FROM   employees
WHERE  department = 'Computer Science';