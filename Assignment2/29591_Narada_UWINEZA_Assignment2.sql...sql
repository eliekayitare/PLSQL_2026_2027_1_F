1) SELECT d.department_name,
       d.location,
       COUNT(e.employee_id)              AS num_employees,
       NVL(SUM(e.salary), 0)             AS total_salary_bill,
       NVL(ROUND(AVG(e.salary), 2), 0)   AS avg_salary,
       (SELECT COUNT(*)
          FROM courses c
         WHERE c.department = d.department_name) AS num_courses
FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name
GROUP BY d.department_name, d.location
ORDER BY total_salary_bill DESC;
comment:Uses a LEFT JOIN to ensure departments without employees are included, 
NVL to handle NULL aggregates, and a correlated subquery for course counts

2). SELECT d.department_name,
       d.budget,
       SUM(e.salary)            AS total_salary_bill,
       SUM(e.salary) - d.budget AS over_budget
FROM   departments d
JOIN   employees e ON e.department = d.department_name
GROUP BY d.department_name, d.budget
HAVING SUM(e.salary) > d.budget;
comment:Uses GROUP BY and HAVING to filter aggregated salary totals against the static 
department budget.

3.SET SERVEROUTPUT ON;

declare
v_course        VARCHAR2(100);
v_credits       NUMBER(1) := 4;
v_start         DATE := DATE '2024-09-01';
v_heavy         BOOLEAN;

BEGIN
SELECT course_name INTO v_course FROM courses WHERE ROWNUM = 1;
IF v_credits >= 3 THEN
        v_heavy := TRUE;
    ELSE
        v_heavy := FALSE;
    END IF;
    
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course);
DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits); 
DBMS_OUTPUT.PUT_LINE('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));
DBMS_OUTPUT.PUT_LINE('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

comment:Demonstrates variable initialization and manual Boolean-to-String conversion before displaying or passing to 
DBMS_OUTPUT.PUT_LINE

4.DECLARE

 v_course_name  courses.course_name%TYPE;
    v_instructor   courses.instructor%TYPE;
    v_credits      courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
BEGIN
SELECT course_name,
           instructor,
           credits,
           max_students
    INTO   v_course_name,
           v_instructor,
           v_credits,
           v_max_students
    FROM courses
    WHERE course_id = 110;

    DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_name);
    DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
    DBMS_OUTPUT.PUT_LINE('Credits: ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Maximum Students: ' || v_max_students);
IF v_max_students <= 25 THEN
        DBMS_OUTPUT.PUT_LINE('Limited seats available!');
    END IF;
END;
/

comment:Dynamically binds variable datatypes using %TYPE to ensure stability 
if database column definitions change.

5.DECLARE
v_emp employees%ROWTYPE;
BEGIN
SELECT * INTO v_emp FROM employees WHERE employee_id = 22;
 
DBMS_OUTPUT.PUT_LINE('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Hire Year: ' || EXTRACT(YEAR FROM v_emp.hire_date)); 
DBMS_OUTPUT.PUT_LINE('Years Worked: ' ||TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12));
END;
/

comment:Uses %ROWTYPE to store a complete row and MONTHS_BETWEEN to 
derive total completed years of employment

Section C: IF / ELSIF / ELSE Conditions (15 pts)
 
6. DECLARE
v_emp employees%ROWTYPE;
BEGIN
SELECT * INTO v_emp FROM employees WHERE employee_id = 1;
IF v_emp.commission_pct IS NOT NULL AND v_emp.salary > 80000 THEN
DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
ELSIF v_emp.commission_pct IS NOT NULL AND v_emp.salary <= 80000 THEN
DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF v_emp.commission_pct IS NULL AND v_emp.salary > 90000 THEN
DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');
ELSE
DBMS_OUTPUT.PUT_LINE('Standard employee profile');
END IF;  
DBMS_OUTPUT.PUT_LINE('Total potential earnings: RWF ' || TO_CHAR(v_emp.salary + (v_emp.salary * NVL(v_emp.commission_pct, 0)), 'FM999,999,999.00'));
END;
/

comment:Applies complex conditional branching alongside NVL to calculate potential earnings 
without NULL propagation errors.

7.DECLARE
v_course_name courses.course_name%TYPE;
v_max_students courses.max_students%TYPE;
v_enrolled NUMBER;
v_status VARCHAR2(100);
BEGIN
    
SELECT course_name, max_students INTO v_course_name, v_max_students FROM courses WHERE course_id = 103;
SELECT COUNT(*) INTO v_enrolled FROM enrollments WHERE course_id = 103;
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
DBMS_OUTPUT.PUT_LINE('Maximum Capacity: ' || v_max_students);
DBMS_OUTPUT.PUT_LINE('Current Enrollment: ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Availability: ' || v_status);
END;
/

comment:Evaluates current capacities against scalar percentage thresholds to generate 
dynamic status notifications.

8. SET SERVEROUTPUT ON;

DECLARE
    
v_first_name students.first_name%TYPE;
v_last_name students.last_name%TYPE;
v_date_of_birth students.date_of_birth%TYPE;
v_enrollment_date students.enrollment_date%TYPE;
v_age NUMBER;

BEGIN
 SELECT first_name,last_name, date_of_birth, enrollment_date
INTO v_first_name, v_last_name, v_date_of_birth, v_enrollment_date
FROM students WHERE student_id = 1024;
 v_age := TRUNC( MONTHS_BETWEEN(SYSDATE, v_date_of_birth) / 12 );

DBMS_OUTPUT.PUT_LINE( 'Student: ' || v_first_name || ' ' || v_last_name );
DBMS_OUTPUT.PUT_LINE( 'Age: ' || v_age );
 IF v_age < 18 THEN
DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
 ELSIF v_age <= 25 THEN
DBMS_OUTPUT.PUT_LINE('Traditional student age'  );
    ELSE
 DBMS_OUTPUT.PUT_LINE( 'Mature student, eligible for the evening program' );
 END IF;
  IF EXTRACT(YEAR FROM v_enrollment_date) = 2023 THEN
 DBMS_OUTPUT.PUT_LINE( 'First-year cohort (2023)' );
    ELSE
 DBMS_OUTPUT.PUT_LINE( 'Joined in ' || EXTRACT(YEAR FROM v_enrollment_date) );
 END IF;

END;
/


Section D: CASE Statements and Expressions 

9. DECLARE
v_score enrollments.score%TYPE;
v_stored_grade enrollments.grade%TYPE;
v_computed_grade VARCHAR2(20);
BEGIN
SELECT score, grade INTO v_score, v_stored_grade FROM enrollments WHERE enrollment_id = 5;

 v_computed_grade :=
CASE
 WHEN v_score IS NULL THEN 'Not yet graded'
 WHEN v_score >= 90 THEN 'A'
 WHEN v_score >= 80 THEN 'B'
 WHEN v_score >= 70 THEN 'C'
 WHEN v_score >= 60 THEN 'D'
  ELSE 'F'
  END;

 DBMS_OUTPUT.PUT_LINE('Score: ' || NVL(TO_CHAR(v_score), 'NULL'));
 DBMS_OUTPUT.PUT_LINE('Stored Grade: ' || v_stored_grade);
 DBMS_OUTPUT.PUT_LINE('Computed Grade: ' || v_computed_grade);

 IF v_stored_grade = v_computed_grade THEN
 DBMS_OUTPUT.PUT_LINE('Grade match: YES');
    ELSE
  DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored_grade || ', computed ' || v_computed_grade || ')' );
END IF;
END;
/

Comment:Uses a searched CASE statement to transform numerical ranges into categorical letter grades and 
validates them against stored data


10). DECLARE
    v_department departments.department_name%TYPE;
    v_budget departments.budget%TYPE;
    v_building VARCHAR2(50);
    v_status VARCHAR2(30);
BEGIN
SELECT department_name, budget INTO v_department, v_budget FROM departments WHERE department_name = 'Computer Science';
 v_building :=
        CASE v_department
            WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
            WHEN 'Mathematics' THEN 'BLD-MT | Science Wing'
            WHEN 'Business' THEN 'BLD-BS | Commerce Wing'
            WHEN 'Engineering' THEN 'BLD-EN | Technical Wing'
            WHEN 'Psychology' THEN 'BLD-PS | Humanities Wing'
            ELSE 'BLD-GN | General Wing'
 END;

    v_status :=
        CASE
WHEN v_budget > 600000 THEN 'Well Funded'
WHEN v_budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END;

    DBMS_OUTPUT.PUT_LINE('Department: ' || v_department);
    DBMS_OUTPUT.PUT_LINE('Building: ' || v_building);
    DBMS_OUTPUT.PUT_LINE('Budget: RWF ' || TO_CHAR(v_budget, '999,999'));
    DBMS_OUTPUT.PUT_LINE('Budget Status: ' || v_status);
END;
/
 
Comment: Combines a Simple CASE (exact match on department name) with a Searched CASE expression (range check on numerical 
budget)

11. DECLARE
    v_name VARCHAR2(100);
    v_job_title employees.job_title%TYPE;
    v_salary employees.salary%TYPE;
    v_rank NUMBER;
    v_rank_title VARCHAR2(50);
BEGIN

    SELECT first_name || ' ' || last_name, job_title,  salary
    INTO v_name, v_job_title, v_salary FROM employees WHERE employee_id = 14;

    CASE
        WHEN v_job_title = 'Full Professor' THEN
            v_rank := 1;
            v_rank_title := 'Senior Academic';

        WHEN v_job_title = 'Associate Professor' THEN
            v_rank := 2;
            v_rank_title := 'Mid Academic';

        WHEN v_job_title = 'Assistant Professor' THEN
            v_rank := 3;
            v_rank_title := 'Junior Academic';

        WHEN INSTR(v_job_title, 'Developer') > 0
          OR INSTR(v_job_title, 'Engineer') > 0 THEN
            v_rank := 4;
            v_rank_title := 'Technical Staff';

        WHEN INSTR(v_job_title, 'Admin') > 0
          OR INSTR(v_job_title, 'Coordinator') > 0 THEN
            v_rank := 5;
            v_rank_title := 'Administrative Staff';

        ELSE
            v_rank := 6;
            v_rank_title := 'General Staff';
    END CASE;

    DBMS_OUTPUT.PUT_LINE('Employee: ' || v_name);
    DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_job_title);
    DBMS_OUTPUT.PUT_LINE('Rank Number: ' || v_rank);
    DBMS_OUTPUT.PUT_LINE('Rank Title: ' || v_rank_title);
    DBMS_OUTPUT.PUT_LINE( 'Salary: RWF ' || TO_CHAR(v_salary, '999,999') );

 
    IF v_rank <= 2 AND v_salary < 100000 THEN
        DBMS_OUTPUT.PUT_LINE('Promotion eligible');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
    END IF;
END;
/

comment:Uses pattern matching inside a Searched CASE statement to group 
positions into organizational ranks


Section E: Loops

12. DECLARE
 v_course_id courses.course_id%TYPE := 101;
 v_course_name courses.course_name%TYPE;
 v_credits courses.credits%TYPE;
 v_total_credits NUMBER := 0;
 v_total_tuition NUMBER := 0;
 v_cost_per_credit NUMBER := 150000;
BEGIN
    LOOP
SELECT course_name, credits  INTO v_course_name, v_credits FROM courses WHERE course_id = v_course_id;
 v_total_credits := v_total_credits + v_credits;
 v_total_tuition :=
 v_total_tuition + (v_credits * v_cost_per_credit);

DBMS_OUTPUT.PUT_LINE( 'Added: ' || v_course_name || ' (' || v_credits || ')' || ' | Total: ' || v_total_credits || ' credits | RWF ' ||
TO_CHAR(v_total_tuition, '999,999')
);

 EXIT WHEN v_total_credits >= 15;
 v_course_id := v_course_id + 1;
END LOOP;

DBMS_OUTPUT.PUT_LINE( 'Final Total: ' || v_total_credits || ' credits');
DBMS_OUTPUT.PUT_LINE( 'Total Tuition: RWF ' || TO_CHAR(v_total_tuition, '999,999') );
DBMS_OUTPUT.PUT_LINE( 'Average Cost Per Credit: RWF ' || TO_CHAR( v_total_tuition / v_total_credits, '999,999') );
END;
/ 

comment:Demonstrates an explicit basic LOOP structure with manual cursor counter increments and 
explicit EXIT WHEN termination

13.DECLARE
   
    CURSOR emp_cursor IS
        SELECT employee_id, first_name, last_name, salary
        FROM employees WHERE department = 'Computer Science' ORDER BY employee_id;
    v_employee emp_cursor%ROWTYPE;
    v_total_employees NUMBER := 0;
    v_total_salary NUMBER := 0;
    v_high_earners NUMBER := 0;
    v_low_earners NUMBER := 0;

    v_highest_salary NUMBER := 0;
    v_highest_name VARCHAR2(100);

    v_more_rows BOOLEAN := TRUE;
BEGIN 
    OPEN emp_cursor;
    FETCH emp_cursor INTO v_employee;
    WHILE emp_cursor%FOUND LOOP
        v_total_employees := v_total_employees + 1;
        v_total_salary := v_total_salary + v_employee.salary;

        IF v_employee.salary > 75000 THEN v_high_earners := v_high_earners + 1;
        END IF;
    
        IF v_employee.salary < 65000 THEN  v_low_earners := v_low_earners + 1;
        END IF;

        IF v_employee.salary > v_highest_salary THEN v_highest_salary := v_employee.salary;  v_highest_name :=
         v_employee.first_name || ' ' ||    v_employee.last_name;
        END IF;
  FETCH emp_cursor INTO v_employee;
 END LOOP;
CLOSE emp_cursor;

    DBMS_OUTPUT.PUT_LINE(  '===== Computer Science Salary Report =====' );

    DBMS_OUTPUT.PUT_LINE(  'Total Employees: ' || v_total_employees);

    DBMS_OUTPUT.PUT_LINE( 'Total Salary Bill: RWF ' || TO_CHAR(v_total_salary, '999,999')  );

    DBMS_OUTPUT.PUT_LINE( 'Average Salary: RWF ' ||  TO_CHAR( v_total_salary / v_total_employees, '999,999.99' ) );

    DBMS_OUTPUT.PUT_LINE( 'High Earners (>75k): ' || v_high_earners );

    DBMS_OUTPUT.PUT_LINE( 'Low Earners (<65k): ' || v_low_earners );

    DBMS_OUTPUT.PUT_LINE(  'Highest Paid: ' || v_highest_name || ' - RWF ' || TO_CHAR(v_highest_salary, '999,999') );

    DBMS_OUTPUT.PUT_LINE( '==========================================' );
END;
/

comment:Processes dynamic query rows using an explicit cursor driven 
by a %FOUND-checked WHILE loop

14. 
DECLARE
 v_first_name students.first_name%TYPE;
 v_last_name students.last_name%TYPE;
v_gpa students.gpa%TYPE;
v_enrollments NUMBER;
v_performance VARCHAR2(30);
v_course_load VARCHAR2(30);
v_students_printed NUMBER := 0;
v_summa NUMBER := 0;
v_magna NUMBER := 0;
v_cum NUMBER := 0;
v_satisfactory NUMBER := 0;
v_probation NUMBER := 0;
BEGIN
 FOR i IN 1001..1010 LOOP       
 SELECT first_name, last_name, gpa
 INTO v_first_name, v_last_name, v_gpa  FROM students WHERE student_id = i;
 SELECT COUNT(*) INTO v_enrollments FROM enrollments WHERE student_id = i; v_performance :=
  CASE
 WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
WHEN v_gpa >= 3.5 THEN 'Cum Laude'
WHEN v_gpa >= 3.0 THEN 'Satisfactory'
ELSE 'Probation'
END;
 v_course_load :=
CASE
WHEN v_enrollments <= 1 THEN 'Under-enrolled'
WHEN v_enrollments <= 3 THEN 'Normal Load'
ELSE 'Full Load'
END;

 DBMS_OUTPUT.PUT_LINE(  'ID:' || i ||' | ' || v_first_name || ' ' || v_last_name || ' | GPA:' || v_gpa ||  ' | ' || v_performance ||  ' | ' || v_course_load  );
 v_students_printed := v_students_printed + 1;
 CASE 
 v_performance
 WHEN 'Summa Cum Laude' THEN v_summa := v_summa + 1;
 WHEN 'Magna Cum Laude' THEN v_magna := v_magna + 1;
 WHEN 'Cum Laude' THEN v_cum := v_cum + 1;
 WHEN 'Satisfactory' THEN v_satisfactory := v_satisfactory + 1;
 WHEN 'Probation' THEN v_probation := v_probation + 1;
 END CASE;
 END LOOP;

    DBMS_OUTPUT.PUT_LINE('------------------------------------------');
    DBMS_OUTPUT.PUT_LINE(    'Students Printed: ' || v_students_printed );
    DBMS_OUTPUT.PUT_LINE('Summa Cum Laude: ' || v_summa   );
    DBMS_OUTPUT.PUT_LINE(  'Magna Cum Laude: ' || v_magna  );
    DBMS_OUTPUT.PUT_LINE( 'Cum Laude: ' || v_cum );
    DBMS_OUTPUT.PUT_LINE(  'Satisfactory: ' || v_satisfactory  );
    DBMS_OUTPUT.PUT_LINE(  'Probation: ' || v_probation );
END;
/ 

comment: Executes a discrete numeric FOR loop across primary keys, applying inline classification and 
maintaining aggregate totals.

Section F: Combined Challenge

15.DECLARE
  v_emp        employees%ROWTYPE;
  v_years      NUMBER;
  v_status     VARCHAR2(20);
  v_grade      NUMBER;
  v_raise      VARCHAR2(30);
  v_proposed   VARCHAR2(20);
  v_colleagues NUMBER := 0;
  v_max_sal    NUMBER := 0;
  v_earn_more  NUMBER := 0;
BEGIN
  -- Step 1: Profile
  SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
  v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;
  IF v_years < 2 THEN v_status := 'Probationary';
  ELSIF v_years <= 5 THEN v_status := 'Confirmed';
  ELSE v_status := 'Senior Staff';
  END IF;
 
  -- Step 2: Salary analysis
  -- Pay grade ranges (my design): <50k=1, 50k-64,999=2, 65k-79,999=3, 80k-94,999=4, 95k+=5
  v_grade := CASE WHEN v_emp.salary < 50000 THEN 1
                  WHEN v_emp.salary < 65000 THEN 2
                  WHEN v_emp.salary < 80000 THEN 3
                  WHEN v_emp.salary < 95000 THEN 4
                  ELSE 5 END;
  IF v_years > 3 AND v_emp.salary < 85000 THEN
    v_raise    := 'Raise recommended';
    v_proposed := TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
  ELSE
    v_raise    := 'No raise due';
    v_proposed := 'N/A';
  END IF;
 
  -- Step 3: Department summary with a FOR loop over the department
  FOR r IN (SELECT employee_id, salary FROM employees
            WHERE department = v_emp.department) LOOP
    IF r.salary > v_max_sal THEN v_max_sal := r.salary; END IF;  
    IF r.employee_id <> v_emp.employee_id THEN                   
      v_colleagues := v_colleagues + 1;
      IF r.salary > v_emp.salary THEN v_earn_more := v_earn_more + 1; END IF;
    END IF;
  END LOOP;
 
  -- Step 4: Report
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE(' EMPLOYEE PROFILE REPORT');
  DBMS_OUTPUT.PUT_LINE(' AUCA Staff Records System');
  DBMS_OUTPUT.PUT_LINE('========================================');
  DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name || ' (ID: ' || v_emp.employee_id || ')');
  DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
  DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
  DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY') ||
                       ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
  DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999') || ' | Pay Grade: ' || v_grade);
  DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
  DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || v_proposed);
  DBMS_OUTPUT.PUT_LINE('----------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
  DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
  DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
  DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

comment:Integrates %ROWTYPE, conditional evaluation, scalar math, cursor FOR loops, and explicit output formatting 
into a complete end-to-end procedural block

Section G: SQL

16. SELECT COUNT(*)                                    AS total_employees,
SUM(salary)                                 AS total_salary_bill,
ROUND(AVG(salary), 2)                       AS avg_salary,
COUNT(CASE WHEN salary > 75000 THEN 1 END) AS high_earners,
COUNT(CASE WHEN salary < 65000 THEN 1 END) AS low_earners,
MAX(first_name || ' ' || last_name)           KEEP (DENSE_RANK FIRST ORDER BY salary DESC) AS highest_paid_name,
MAX(salary)                                AS highest_salary
FROM   employees  WHERE  department = 'Computer Science';

comment:Uses aggregate functions (COUNT, SUM, AVG) alongside conditional CASE expressions inside aggregates and the Oracle KEEP (DENSE_RANK LAST...) 
clause to identify the highest earner in a single query pass