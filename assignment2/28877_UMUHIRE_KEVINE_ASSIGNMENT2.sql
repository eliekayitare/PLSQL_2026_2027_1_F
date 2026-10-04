--=================================================================================================================================
--task A1:plain sql
--Student:[Umuhire kevine]|[28877]

-- SELECT is used to choose/selecting what must be displayed like department name location number of employees, total salary 
--inorder to get it i used SUM(), number of courses, average salary where to get average i used AVG()and there is also AS keyword
--used to rename the column. grouped by department name and location this helps to group the details that are in the same department and 
--they are in descending order based on total salary, LEFT JOIN is also used to join the tables employees and departments even though they may 
--have no matching column.

SELECT d.department_name, d.location, COUNT(e.employee_id) AS employee_number,NVL(SUM(e.salary),0) AS total_salary, 
NVL(ROUND(AVG(e.salary),2),0) AS average_salary,(SELECT COUNT(*) FROM courses c WHERE c.department=d.department_name) 
AS number_courses FROM departments d LEFT JOIN employees e ON e.department=d.department_name GROUP BY d.department_name, 
d.location ORDER BY total_salary desc;
--================================================================================================================================
--task A2:use GROUP BY and HAVING so that dapartment name and budget, total salary and the amount over budget will be displayed
         --according to the condition of where total salary > budget
--Student:[Umuhire kevine]|[28877]

SELECT d.department_name, d.budget,SUM(e.salary) AS total_salarybill,(SUM(e.salary)- d.budget) AS amountover_budget FROM departments d LEFT JOIN employees e 
ON e.department=d.department_name GROUP BY d.department_name, d.budget HAVING SUM(e.salary)> d.budget;

--======================================================================================================================================================================
--task B1:variables,%type,%rowtype and dbms_output
--Student:[Umuhire Kevine]|[28877]

set serveroutput on;

DECLARE
v_course  VARCHAR2(100) := 'Database Management Systems';
v_credits NUMBER(1)     := 4;
v_start   DATE          := DATE '2024-09-01';
v_heavy   BOOLEAN;
BEGIN
v_heavy := v_credits >= 3;
dbms_output.put_line('Course: ' || v_course);
dbms_output.put_line('Credits: ' || v_credits);
dbms_output.put_line('Semester Start: ' || TO_CHAR(v_start, 'DD-MON-YY'));
--BOOLEAN cannot be concatenated, so convert it with CASE
dbms_output.put_line('Heavy Course: ' || CASE WHEN v_heavy THEN 'TRUE' ELSE 'FALSE' END);
END;
/

--==================================================================================================================
--task B2:declare variable with %type this is for the declared variable to tale the datatype that the certain column name have
          --in simple words we gonna use implicit cursor
--Student:[Umuhire Kevine]|[28877]
DECLARE
v_coursename  courses.course_name%TYPE;
v_instructor  courses.instructor%TYPE;
v_credits  courses.credits%TYPE;
v_max_students  courses.max_students%TYPE;
BEGIN
SELECT course_name, instructor, credits, max_students
INTO v_coursename,v_instructor,v_credits,v_max_students FROM courses WHERE course_id=110;
dbms_output.put_line('name of course:'|| v_coursename);
dbms_output.put_line('the instructor:' || v_instructor);
dbms_output.put_line('Credits:' || v_credits);
dbms_output.put_line('maximum students:' || v_max_students);
IF v_max_students<=25 THEN 
dbms_output.put_line('limited seats available');
END IF;
END;
/
--================================================================================================================
--task B3:declare a variable of type employees%ROWTYPE and fetch the full row into that declared variable
--Student:[Umuhire Kevine]|[28877]
-- i declared the variable that will hold all details needed to be displayed 
--
DECLARE
v_emp employees%ROWTYPE;
BEGIN
SELECT * INTO v_emp FROM employees WHERE employee_id=22;
dbms_output.put_line('Name: ' || v_emp.first_name || ' ' || v_emp.last_name);
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Salary: RWF ' || v_emp.salary);
dbms_output.put_line('Year hired: ' || EXTRACT(YEAR FROM v_emp.hire_date));
dbms_output.put_line('Complete years of service: ' || TRUNC(MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12));
END;
/
--====================================================================================================================
--task C1:employee checker
--Student:[Umuhire Kevine]|[28877]
--to be able to print one message, i declared variables including v_commission_category that will be equal to the message that 
--will be printed according to the condition met and the calculation of employee's total potential earnings is inside the brackets
--of dbms_output.put_line that's where the formula is written

DECLARE
v_empid NUMBER:=1;
v_commission_pct NUMBER(2,2);
v_salary NUMBER;
v_commision_category VARCHAR2(70);
BEGIN

SELECT employee_id, commission_pct, salary into v_empid, v_commission_pct, v_salary FROM employees WHERE employee_id=v_empid;
IF v_commission_pct IS NOT NULL AND v_salary>80000 THEN
v_commision_category:='High-value manager with commission';
ELSIF v_commission_pct IS NOT NULL AND v_salary<=80000 THEN
v_commision_category:='Manager with commission, standard tier';
ELSIF v_commission_pct IS NULL AND v_salary>90000 THEN
v_commision_category:='Senior employee, consider adding a commission incentive';
ELSE 
v_commision_category:='Standard employee profile';
END IF;
dbms_output.put_line(v_commision_category);
dbms_output.put_line('employees total potential earning is equal to:'|| (v_salary+(v_salary*NVL(v_commission_pct,0))));
END;
/
--====================================================================================================================
--task C2:Checking availability of courses
--Student:[Umuhire Kevine]|[28877]
-- to be able to knoe the enrolled number of students  include the fetch from enrollments where both course_id is the same(=103),it will be put or recorded
--into v_enrolled that will be displaying the number of students enrolled.v_status  for displaying the message if it meets a condition listed or the ones 
--we have

DECLARE
v_course   courses%ROWTYPE;
v_enrolled NUMBER;                 
v_status   VARCHAR2(70);
BEGIN
SELECT * INTO v_course FROM courses WHERE course_id = 103;
SELECT COUNT(*) INTO v_enrolled FROM enrollments WHERE course_id = v_course.course_id;
IF v_enrolled < v_course.max_students * 0.5 THEN
v_status := 'Open, plenty of seats available';
ELSIF v_enrolled <= v_course.max_students * 0.8 THEN
v_status := 'Filling up, limited seats';
ELSIF v_enrolled < v_course.max_students THEN
v_status := 'Almost full, enroll soon';
ELSE
v_status := 'FULL, enrollment closed';
END IF;
dbms_output.put_line('Course: ' || v_course.course_name);
dbms_output.put_line('Maximum capacity: ' || v_course.max_students);
dbms_output.put_line('Current enrollment: ' || v_enrolled);
dbms_output.put_line('Status: ' || v_status);
END;
/
-- ===========================================
-- TASK C3: check student age
-- Student: [Your Name] | ID: [Your ID]
--trunc help us to remove decimals if not needed or include the number of decimal points you want
-- in this question we need his age in whole year no months involved, without decimal points
--also check his enrollment to see the year he enrolled
DECLARE
v_student students%ROWTYPE;   
v_age NUMBER;
BEGIN
SELECT * INTO v_student FROM students WHERE student_id = 1020;
v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_student.date_of_birth) / 12);
dbms_output.put_line('Student: ' || v_student.first_name || ' ' || v_student.last_name);
dbms_output.put_line('Age: ' || v_age);
IF v_age < 18 THEN
dbms_output.put_line('Minor student, parental consent required');
ELSIF v_age <= 25 THEN
dbms_output.put_line('Traditional student age');
ELSE
dbms_output.put_line('Mature student, eligible for the evening program');
END IF;
IF EXTRACT(YEAR FROM v_student.enrollment_date) = 2023 THEN
dbms_output.put_line('First-year cohort (2023)');
ELSE
dbms_output.put_line('Joined in ' || EXTRACT(YEAR FROM v_student.enrollment_date));
END IF;
END;
/
--=======================================================================================================================
--task D1:score to grade conversion
--Student:[Umuhire Kevine]|[28877]
-- fetched data and then made comparison so that to see what we computed and the one stored are the same or not how do we compare them
--NVL(v_enr.grade, 'Not yet graded') = v_computed

DECLARE
v_enr enrollments%ROWTYPE;      
v_computed VARCHAR2(20);             
BEGIN
SELECT * INTO v_enr FROM enrollments WHERE enrollment_id = 5;
CASE
WHEN v_enr.score >= 90   THEN v_computed := 'A';
WHEN v_enr.score >= 80   THEN v_computed := 'B';
WHEN v_enr.score >= 70   THEN v_computed := 'C';
WHEN v_enr.score >= 60   THEN v_computed := 'D';
WHEN v_enr.score IS NULL THEN v_computed := 'Not yet graded';
ELSE                          
v_computed := 'F';
END CASE;
dbms_output.put_line('Score: ' || NVL(TO_CHAR(v_enr.score), 'NULL'));
dbms_output.put_line('Stored grade: ' || NVL(v_enr.grade, 'NULL'));
dbms_output.put_line('Computed grade: ' || v_computed);
IF NVL(v_enr.grade, 'Not yet graded') = v_computed THEN
dbms_output.put_line('Grade match: YES');
ELSE
dbms_output.put_line('Grade match: NO (stored ' || NVL(v_enr.grade, 'NULL') || ', computed ' || v_computed || ')');
END IF;
END;
/
--=========================================================================================================================
--task D2:department building codes
--Student:[Umuhire Kevine]|[28877]
--simple case compares one expression to exact values while case expression returns a value used(for casee expression the case keyword comes after := )
DECLARE
v_dept   departments%ROWTYPE;     
v_code   VARCHAR2(50);            
v_status VARCHAR2(30);            
BEGIN
SELECT * INTO v_dept FROM departments WHERE department_name = 'Computer Science';
CASE v_dept.department_name
WHEN 'Computer Science' THEN v_code := 'BLD-CS | ICT Wing';
WHEN 'Mathematics' THEN v_code := 'BLD-MT | Science Wing';
WHEN 'Business' THEN v_code := 'BLD-BS | Commerce Wing';
WHEN 'Engineering' THEN v_code := 'BLD-EN | Technical Wing';
WHEN 'Psychology' THEN v_code := 'BLD-PS | Humanities Wing';
ELSE                         
v_code := 'BLD-GN | General Wing';
END CASE;
v_status := CASE
WHEN v_dept.budget > 600000  THEN 'Well Funded'
WHEN v_dept.budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END;
dbms_output.put_line('Department: ' || v_dept.department_name);
dbms_output.put_line('Building: ' || v_code);
dbms_output.put_line('Budget: RWF ' || TO_CHAR(v_dept.budget, 'FM999,999,999'));
dbms_output.put_line('Budget status: ' || v_status);
END;
/
--=========================================================================================================================
--task D3:job title rank
--Student:[Umuhire Kevine]|[28877]
-- use search case to assign rank number and the title as seen below, also print if eligible for promotion or not

DECLARE
v_emp  employees%ROWTYPE;   
v_rank NUMBER;              
v_rank_title VARCHAR2(30);        
BEGIN
SELECT * INTO v_emp FROM employees WHERE employee_id = 14;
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
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Rank: ' || v_rank || ' - ' || v_rank_title);
dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999,999'));
IF v_rank <= 2 AND v_emp.salary < 100000 THEN
dbms_output.put_line('Promotion eligible');
ELSE
dbms_output.put_line('Not eligible for promotion yet');
END IF;
END;
/
--===========================================================================================================================
--task E1:basic loop for tuition fee calculator
--Student:[Umuhire Kevine]|[28877]
--
DECLARE
c_rate CONSTANT NUMBER := 150000;   
v_id courses.course_id%TYPE := 101;
v_name courses.course_name%TYPE;
v_credits courses.credits%TYPE;
v_tot_cred NUMBER := 0;
v_tot_fee NUMBER := 0;
BEGIN
LOOP
SELECT course_name, credits INTO v_name, v_credits FROM courses WHERE course_id = v_id;
v_tot_cred := v_tot_cred + v_credits;
v_tot_fee  := v_tot_cred * c_rate;
dbms_output.put_line('Added: ' || v_name || ' (' || v_credits || ') | Total: '|| v_tot_cred || ' credits | RWF ' || TO_CHAR(v_tot_fee, 'FM999,999,999'));
EXIT WHEN v_tot_cred >= 15;   
v_id := v_id + 1;            
END LOOP;
dbms_output.put_line('Final total: ' || v_tot_cred || ' credits | RWF '|| TO_CHAR(v_tot_fee, 'FM999,999,999'));
dbms_output.put_line('Average cost per credit: RWF '|| TO_CHAR(v_tot_fee / v_tot_cred, 'FM999,999,999'));
END;
/

--===========================================================================================================================
--task E2:while loop department salary report
--Student:[Umuhire Kevine]|[28877]

DECLARE
CURSOR cs_cur IS
SELECT * FROM employees WHERE department = 'Computer Science';
v_emp      cs_cur%ROWTYPE;
v_count    NUMBER := 0;
v_total    NUMBER := 0;
v_high     NUMBER := 0;
v_low      NUMBER := 0;
v_top_sal  NUMBER := -1;
v_top_name VARCHAR2(100);
BEGIN
OPEN cs_cur;
FETCH cs_cur INTO v_emp;            
WHILE cs_cur%FOUND LOOP
v_count := v_count + 1;
v_total := v_total + v_emp.salary;
IF v_emp.salary > 75000 THEN v_high := v_high + 1; END IF;
IF v_emp.salary < 65000 THEN v_low  := v_low  + 1; END IF;
IF v_emp.salary > v_top_sal THEN
v_top_sal  := v_emp.salary;
v_top_name := v_emp.first_name || ' ' || v_emp.last_name;
END IF;
FETCH cs_cur INTO v_emp;          
END LOOP;
CLOSE cs_cur;
dbms_output.put_line('===== Computer Science Salary Report =====');
dbms_output.put_line('Total Employees: ' || v_count);
dbms_output.put_line('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
dbms_output.put_line('Average Salary: RWF ' || TO_CHAR(ROUND(v_total / v_count, 2), 'FM999,999,999.00'));
dbms_output.put_line('High Earners (>75k): ' || v_high);
dbms_output.put_line('Low Earners (<65k): ' || v_low);
dbms_output.put_line('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,999'));
dbms_output.put_line('==========================================');
END;
/
--===========================================================================================================================
--task E3:
--Student:[Umuhire Kevine]|[28877]

DECLARE
v_name VARCHAR2(100);
v_gpa students.gpa%TYPE;
v_enr NUMBER;
v_label VARCHAR2(20);
v_load VARCHAR2(20);
v_printed NUMBER := 0;
v_summa NUMBER := 0; v_magna NUMBER := 0; v_cum NUMBER := 0;
v_sat NUMBER := 0; v_prob  NUMBER := 0;
BEGIN
FOR i IN 1001..1010 LOOP
BEGIN   
SELECT first_name || ' ' || last_name, gpa INTO v_name, v_gpa FROM students WHERE student_id = i;
SELECT COUNT(*) INTO v_enr FROM enrollments WHERE student_id = i;
v_label := CASE
WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
WHEN v_gpa >= 3.5 THEN 'Cum Laude'
WHEN v_gpa >= 3.0 THEN 'Satisfactory'
ELSE 'Probation' END;
v_load  := CASE
WHEN v_enr <= 1 THEN 'Under-enrolled'
WHEN v_enr <= 3 THEN 'Normal Load'
ELSE 
'Full Load' END;
v_printed := v_printed + 1;
IF v_label = 'Summa Cum Laude' THEN v_summa:= v_summa + 1;
ELSIF v_label = 'Magna Cum Laude' THEN v_magna:= v_magna + 1;
ELSIF v_label = 'Cum Laude' THEN v_cum:= v_cum + 1;
ELSIF v_label = 'Satisfactory' THEN v_sat:= v_sat + 1;
ELSE 
v_prob  := v_prob + 1;
END IF;

dbms_output.put_line('ID:' || i || ' | ' || v_name || ' | GPA:' || v_gpa || ' | ' || v_label || ' | ' || v_load);
EXCEPTION
WHEN NO_DATA_FOUND THEN NULL;
END;
END LOOP;
dbms_output.put_line('Students printed: ' || v_printed);
dbms_output.put_line('Summa Cum Laude: ' || v_summa);
dbms_output.put_line('Magna Cum Laude: ' || v_magna);
dbms_output.put_line('Cum Laude: ' || v_cum);
dbms_output.put_line('Satisfactory: ' || v_sat);
dbms_output.put_line('Probation: ' || v_prob);
END;
/

--===========================================================================================================================
--task F:
--Student:[Umuhire Kevine]|[28877]

DECLARE
v_emp employees%ROWTYPE;
v_years NUMBER;
v_status VARCHAR2(20);
v_grade NUMBER;
v_raise_txt VARCHAR2(30);
v_proposed VARCHAR2(30);
v_colleagues NUMBER := 0;
v_max_sal NUMBER := 0;
v_earn_more NUMBER := 0;
BEGIN
  -- STEP 1: profile
SELECT * INTO v_emp FROM employees WHERE employee_id = 5;
v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;
IF v_years < 2 THEN v_status := 'Probationary';
ELSIF v_years <= 5 THEN v_status := 'Confirmed';
ELSE v_status := 'Senior Staff';
END IF;
  --STEP 2: pay grade ranges (my design):
  --Grade 1: < 55,000 | 2: 55,000-64,999 | 3: 65,000-74,999
  --Grade 4: 75,000-89,999 | 5: 90,000 and above
v_grade := CASE
WHEN v_emp.salary < 55000 THEN 1
WHEN v_emp.salary < 65000 THEN 2
WHEN v_emp.salary < 75000 THEN 3
WHEN v_emp.salary < 90000 THEN 4
ELSE 5 END;
IF v_years > 3 AND v_emp.salary < 85000 THEN
v_raise_txt := 'Raise recommended';
v_proposed  := 'RWF ' || TO_CHAR(v_emp.salary * 1.10, 'FM999,999');
ELSE
v_raise_txt := 'No raise due';
v_proposed  := 'N/A';
END IF;
 --STEP 3: department summary with a FOR loop
FOR r IN (SELECT employee_id, salary FROM employees
WHERE department = v_emp.department) LOOP
IF r.salary > v_max_sal THEN v_max_sal := r.salary; END IF;
IF r.employee_id <> v_emp.employee_id THEN      -- exclude Tom himself
v_colleagues := v_colleagues + 1;
IF r.salary > v_emp.salary THEN v_earn_more := v_earn_more + 1; END IF;
END IF;
END LOOP;
  --STEP 4: report
dbms_output.put_line('========================================');
dbms_output.put_line('        EMPLOYEE PROFILE REPORT');
dbms_output.put_line('        AUCA Staff Records System');
dbms_output.put_line('========================================');
dbms_output.put_line('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name|| ' (ID: ' || v_emp.employee_id || ')');
dbms_output.put_line('Department: ' || v_emp.department);
dbms_output.put_line('Job Title: ' || v_emp.job_title);
dbms_output.put_line('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY')|| ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
dbms_output.put_line('Service Status: ' || v_status);
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999')|| ' | Pay Grade: ' || v_grade);
dbms_output.put_line('Raise Status: ' || v_raise_txt);
dbms_output.put_line('Proposed Salary: ' || v_proposed);
dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Dept. Colleagues: ' || v_colleagues);
dbms_output.put_line('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
dbms_output.put_line('Colleagues Earning More: ' || v_earn_more);
dbms_output.put_line('========================================');
END;
/

--===========================================================================================================================

--task G1:
--Student:[Umuhire Kevine]|[28877]

SELECT COUNT(*) , SUM(salary) AS total_salary_bill, ROUND(AVG(salary),2) AS avg_salary, 
COUNT(CASE WHEN salary>75000 THEN 1 END) AS highest_earners , COUNT(CASE WHEN salary<65000 THEN 1 END) AS low_earners, 
MAX(first_name||'  '||last_name) KEEP(DENSE_RANK LAST ORDER BY salary) AS highest_paid ,MAX(salary) AS highest_salary 
FROM employees WHERE department='Computer Science';

--===========================================================================================================================



