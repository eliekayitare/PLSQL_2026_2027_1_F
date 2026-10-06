--names: atete simbi aliyah samuella 
--id:29538
--assignement2 

--a1 
select d.department_name,d.location,COUNT(e.department)AS num_employees,COALESCE(SUM(e.salary), 0)AS total_salary_bill,ROUND(COALESCE(AVG(e.salary), 0), 2)AS avg_salary,(select COUNT(*)FROM   courses c WHERE  c.department = d.department_name)AS num_courses FROM   departments d
LEFT JOIN employees e ON e.department = d.department_name GROUP BY d.department_name, d.location ORDER BY total_salary_bill DESC;

--a2)
select e.department AS department_name,MAX(d.budget)AS budget,SUM(e.salary)AS total_salary_bill,SUM(e.salary) - MAX(d.budget)AS max_budget
from employees e JOIN departments d ON d.department_name = e.department GROUP BY e.department HAVING SUM(e.salary) > MAX(d.budget) ORDER BY max_budget DESC;


--b1)
set serveroutput on
declare 
v_course VARCHAR2(50) :='Database Management System';
v_credits number := 4;
v_semester_start date := date '2024-09-01';
v_heavy_course boolean;
begin 
if v_credits >=3 then
v_heavy_course := true;
else
v_heavy_course := false;
end if;
dbms_output.put_line('the course:' || v_course);
dbms_output.put_line('course credit:' || v_credits);
dbms_output.put_line('semester starting date:' || to_char(v_semester_start, 'dd-mm-yy'));
if v_heavy_course then
   dbms_output.put_line('The heavy course: TRUE');
else
   dbms_output.put_line('The heavy course: FALSE');
end if;
end;
/


--b2)
set serveroutput on

DECLARE
c_name     courses.course_name%TYPE;
c_instructor   courses.instructor%TYPE;
c_credits    courses.credits%TYPE;
c_capacity  courses.max_students%TYPE;
BEGIN
select course_name, instructor, credits, max_students
into c_name, c_instructor, c_credits, c_capacity
from courses
where course_id =110;
DBMS_OUTPUT.PUT_LINE('--- Course Details ---');
DBMS_OUTPUT.PUT_LINE('name : ' || c_name);
DBMS_OUTPUT.PUT_LINE('instructor: ' || c_instructor);
DBMS_OUTPUT.PUT_LINE('Credit  : ' || c_credits);
DBMS_OUTPUT.PUT_LINE('Seat capacity : ' || c_capacity);
IF c_capacity <= 25 THEN
DBMS_OUTPUT.PUT_LINE('Note: Limited seats available');
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('Course 110 does not exist in the table');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('Multiple courses matched, expected only one');
END;
/

--b3)
SET SERVEROUTPUT ON;

DECLARE
emp_rec employees%ROWTYPE;
v_hire_year NUMBER;
v_years NUMBER;
BEGIN
select *into   emp_rec
from  employees
where employee_id = 22;
v_hire_year := EXTRACT(YEAR FROM emp_rec.hire_date);
v_years := TRUNC(MONTHS_BETWEEN(SYSDATE, emp_rec.hire_date) / 12);
DBMS_OUTPUT.PUT_LINE('--- Employee Details ---');
DBMS_OUTPUT.PUT_LINE('Full Name  : ' || emp_rec.first_name || ' ' || emp_rec.last_name);
DBMS_OUTPUT.PUT_LINE('Department : ' || emp_rec.department);
DBMS_OUTPUT.PUT_LINE('Salary     : ' || emp_rec.salary);
DBMS_OUTPUT.PUT_LINE('Hire Year  : ' || v_hire_year);
DBMS_OUTPUT.PUT_LINE('Years worked at the university: ' || v_years);
EXCEPTION
WHEN NO_DATA_FOUND THEN
DBMS_OUTPUT.PUT_LINE('No employee found with ID 22');
WHEN TOO_MANY_ROWS THEN
DBMS_OUTPUT.PUT_LINE('More than one row returned');
END;
/


--c1)
SET SERVEROUTPUT ON;

DECLARE
emp_rec employees%ROWTYPE;
v_total NUMBER;
BEGIN
SELECT * INTO emp_rec
FROM employees
WHERE employee_id = 1;
DBMS_OUTPUT.PUT_LINE('Employee: ' || emp_rec.first_name || ' ' || emp_rec.last_name);

IF emp_rec.commission_pct IS NOT NULL AND emp_rec.salary > 80000 THEN
 DBMS_OUTPUT.PUT_LINE('High-value manager with commission');
 ELSIF emp_rec.commission_pct IS NOT NULL AND emp_rec.salary <= 80000 THEN
DBMS_OUTPUT.PUT_LINE('Manager with commission, standard tier');
ELSIF emp_rec.commission_pct IS NULL AND emp_rec.salary > 90000 THEN
 DBMS_OUTPUT.PUT_LINE('Senior employee, consider adding a commission incentive');ELSE
 DBMS_OUTPUT.PUT_LINE('Standard employee profile');
END IF;
v_total := emp_rec.salary + (emp_rec.salary * NVL(emp_rec.commission_pct, 0));
DBMS_OUTPUT.PUT_LINE('Total potential earnings: ' || v_total);
EXCEPTION
 WHEN NO_DATA_FOUND THEN
 DBMS_OUTPUT.PUT_LINE('No employee found with ID 1');
END;
/
--c2)
SET SERVEROUTPUT ON;
DECLARE
v_course_name  courses.course_name%TYPE;
v_max_students courses.max_students%TYPE;
v_enrolled NUMBER;
v_status VARCHAR2(50);
BEGIN
SELECT course_name, max_students
INTO v_course_name, v_max_students
FROM courses
WHERE course_id = 103;
SELECT COUNT(*)
INTO v_enrolled
FROM enrollments
WHERE course_id = 103;
IF v_enrolled < v_max_students * 0.5 THEN
v_status := 'Open, plenty of seats available';
ELSIF v_enrolled >= v_max_students * 0.5
AND v_enrolled <= v_max_students * 0.8 THEN
v_status := 'Filling up, limited seats';
ELSIF v_enrolled > v_max_students * 0.8
AND v_enrolled < v_max_students THEN
v_status := 'Almost full, enroll soon';
ELSIF v_enrolled >= v_max_students THEN
v_status := 'FULL, enrollment closed';
END IF;
DBMS_OUTPUT.PUT_LINE('Course Name      : ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Maximum Capacity : ' || v_max_students);
DBMS_OUTPUT.PUT_LINE('Current Enrolled : ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Availability     : ' || v_status);
END;
/

--c3

SET SERVEROUTPUT ON;

DECLARE
v_name VARCHAR2(100);
v_dob students.date_of_birth%TYPE;
v_enroll_dt students.enrollment_date%TYPE;
v_age NUMBER;
v_year NUMBER;
BEGIN
SELECT first_name || ' ' || last_name, date_of_birth, enrollment_date
INTO v_name, v_dob, v_enroll_dt
FROM students
WHERE student_id = 1020;
v_age := TRUNC(MONTHS_BETWEEN(SYSDATE, v_dob) / 12);
DBMS_OUTPUT.PUT_LINE('Student Name : ' || v_name);
DBMS_OUTPUT.PUT_LINE('Age          : ' || v_age);
IF v_age < 18 THEN
 DBMS_OUTPUT.PUT_LINE('Minor student, parental consent required');
ELSIF v_age >= 18 AND v_age <= 25 THEN
DBMS_OUTPUT.PUT_LINE('Traditional student age');
ELSE
DBMS_OUTPUT.PUT_LINE('Mature student, eligible for the evening program');
END IF;
v_year := EXTRACT(YEAR FROM v_enroll_dt);
IF v_year = 2023 THEN
DBMS_OUTPUT.PUT_LINE('First-year cohort (2023)');
ELSE
DBMS_OUTPUT.PUT_LINE('Joined in ' || v_year);
END IF;
END;
/

--d1)
SET SERVEROUTPUT ON;

DECLARE
v_score enrollments.score%TYPE;
v_stored enrollments.grade%TYPE;
v_computed VARCHAR2(20);
BEGIN
SELECT score, grade
INTO v_score, v_stored
FROM enrollments
WHERE enrollment_id = 5;
v_computed := CASE
WHEN v_score IS NULL THEN 'Not yet graded'
WHEN v_score >= 90 THEN 'A'
WHEN v_score >= 80 THEN 'B'
WHEN v_score >= 70 THEN 'C'
WHEN v_score >= 60 THEN 'D'
ELSE 'F'
END;
IF v_computed = v_stored THEN
DBMS_OUTPUT.PUT_LINE('Grade match: YES');
ELSE
DBMS_OUTPUT.PUT_LINE('Grade match: NO (stored ' || v_stored || ', computed ' || v_computed || ')');
END IF;
END;
/

--d2
SET SERVEROUTPUT ON;
DECLARE
v_name departments.department_name%TYPE;
v_budget departments.budget%TYPE;
v_building VARCHAR2(50);
BEGIN
SELECT department_name, budget
INTO v_name, v_budget
FROM departments
WHERE department_name = 'Computer Science';
v_building := CASE v_name
WHEN 'Computer Science' THEN 'BLD-CS | ICT Wing'
WHEN 'Mathematics'THEN 'BLD-MT | Science Wing'
WHEN 'Business'THEN 'BLD-BS | Commerce Wing'
WHEN 'Engineering'THEN 'BLD-EN | Technical Wing'
WHEN 'Psychology'THEN 'BLD-PS | Humanities Wing'
ELSE 'BLD-GN | General Wing'
END;
DBMS_OUTPUT.PUT_LINE('Department    : ' || v_name);
DBMS_OUTPUT.PUT_LINE('Building Code : ' || v_building);
DBMS_OUTPUT.PUT_LINE('Budget Status : ' ||
CASE
WHEN v_budget > 600000 THEN 'Well Funded'
WHEN v_budget >= 400000 THEN 'Adequately Funded'
ELSE 'Underfunded'
END);
END;
/

--d3

SET SERVEROUTPUT ON;

DECLARE
v_name VARCHAR2(100);
v_job_title employees.job_title%TYPE;
v_salary employees.salary%TYPE;
v_rank_no NUMBER;
v_rank_title VARCHAR2(30);
BEGIN
SELECT first_name || ' ' || last_name, job_title, salary
INTO v_name, v_job_title, v_salary
FROM employees
WHERE employee_id = 14;
v_rank_no := CASE
 WHEN v_job_title = 'Full Professor'THEN 1
WHEN v_job_title = 'Associate Professor' THEN 2
WHEN v_job_title = 'Assistant Professor' THEN 3
WHEN v_job_title LIKE '%Developer%'
OR v_job_title LIKE '%Engineer%'THEN 4
WHEN v_job_title LIKE '%Admin%'
OR v_job_title LIKE '%Coordinator%'THEN 5
ELSE 6
END;
v_rank_title := CASE
WHEN v_job_title = 'Full Professor'THEN 'Senior Academic'
WHEN v_job_title = 'Associate Professor' THEN 'Mid Academic'
WHEN v_job_title = 'Assistant Professor' THEN 'Junior Academic'
WHEN v_job_title LIKE '%Developer%'
OR v_job_title LIKE '%Engineer%'THEN 'Technical Staff'
WHEN v_job_title LIKE '%Admin%'
OR v_job_title LIKE '%Coordinator%'THEN 'Administrative Staff'
ELSE 'General Staff'
END;
DBMS_OUTPUT.PUT_LINE('Employee   : ' || v_name);
DBMS_OUTPUT.PUT_LINE('Job Title  : ' || v_job_title);
DBMS_OUTPUT.PUT_LINE('Rank No    : ' || v_rank_no);
DBMS_OUTPUT.PUT_LINE('Rank Title : ' || v_rank_title);
DBMS_OUTPUT.PUT_LINE('Salary     : ' || v_salary);
IF v_rank_no <= 2 AND v_salary < 100000 THEN
DBMS_OUTPUT.PUT_LINE('Promotion eligible');
ELSE
DBMS_OUTPUT.PUT_LINE('Not eligible for promotion yet');
END IF;
END;
/


--e1
SET SERVEROUTPUT ON;

DECLARE
v_id NUMBER := 101;
v_name courses.course_name%TYPE;
v_credits courses.credits%TYPE;
v_total NUMBER := 0;
v_rate CONSTANT NUMBER := 150000;
BEGIN
LOOP
SELECT course_name, credits
INTO v_name, v_credits
FROM courses
WHERE course_id = v_id;
v_total := v_total + v_credits;
DBMS_OUTPUT.PUT_LINE('Added: ' || v_name || ' (' || v_credits || ') | Total: '
|| v_total || ' credits | RWF ' || TO_CHAR(v_total * v_rate, 'FM999,999,999'));
EXIT WHEN v_total >= 15;
v_id := v_id + 1;
END LOOP;
DBMS_OUTPUT.PUT_LINE('Final total: ' || v_total || ' credits | RWF '
|| TO_CHAR(v_total * v_rate, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average cost per credit: RWF '
|| TO_CHAR(v_total * v_rate / v_total, 'FM999,999,999'));
END;
/

--e2
SET SERVEROUTPUT ON;
DECLARE
CURSOR c_emp IS
SELECT first_name || ' ' || last_name AS emp_name, salary
FROM employees
WHERE department = 'Computer Science';
v_name VARCHAR2(100);
v_salary NUMBER;
v_count NUMBER := 0;
v_total NUMBER := 0;
v_high NUMBER := 0;
v_low NUMBER := 0;
v_top_name VARCHAR2(100);
v_top_sal NUMBER := 0;
BEGIN
OPEN c_emp;
FETCH c_emp INTO v_name, v_salary;
WHILE c_emp%FOUND LOOP
v_count := v_count + 1;
v_total := v_total + v_salary;
IF v_salary > 75000 THEN
v_high := v_high + 1;
ELSIF v_salary < 65000 THEN
v_low := v_low + 1;
END IF;
IF v_salary > v_top_sal THEN
v_top_sal  := v_salary;
v_top_name := v_name;
END IF;
FETCH c_emp INTO v_name, v_salary;
END LOOP;
CLOSE c_emp;
DBMS_OUTPUT.PUT_LINE('===== Computer Science Salary Report =====');
DBMS_OUTPUT.PUT_LINE('Total Employees: ' || v_count);
DBMS_OUTPUT.PUT_LINE('Total Salary Bill: RWF ' || TO_CHAR(v_total, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('Average Salary: RWF ' || TO_CHAR(v_total / v_count, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('High Earners (>75k): ' || v_high);
DBMS_OUTPUT.PUT_LINE('Low Earners (<65k): ' || v_low);
DBMS_OUTPUT.PUT_LINE('Highest Paid: ' || v_top_name || ' - RWF ' || TO_CHAR(v_top_sal, 'FM999,999,999'));
DBMS_OUTPUT.PUT_LINE('=======');
END;
/


--e3

SET SERVEROUTPUT ON;
DECLARE
v_name VARCHAR2(100);
v_gpa NUMBER;
v_enrolled NUMBER;
v_label VARCHAR2(20);
v_load VARCHAR2(20);
v_printed NUMBER := 0;
v_summa NUMBER := 0;
v_magna NUMBER := 0;
v_cum NUMBER := 0;
v_satis NUMBER := 0;
v_prob NUMBER := 0;
BEGIN
FOR i IN 1001..1010 LOOP
SELECT first_name || ' ' || last_name, gpa
INTO v_name, v_gpa
FROM students
WHERE student_id = i;
SELECT COUNT(*)
INTO v_enrolled
FROM enrollments
WHERE student_id = i;
v_label := CASE
WHEN v_gpa >= 3.9 THEN 'Summa Cum Laude'
WHEN v_gpa >= 3.7 THEN 'Magna Cum Laude'
WHEN v_gpa >= 3.5 THEN 'Cum Laude'
WHEN v_gpa >= 3.0 THEN 'Satisfactory'
ELSE 'Probation'
END;
v_load := CASE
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
v_satis := v_satis + 1;
ELSE
v_prob := v_prob + 1;
END IF;
v_printed := v_printed + 1;
DBMS_OUTPUT.PUT_LINE('ID:' || i || ' | ' || v_name || ' | GPA:' || v_gpa|| ' | ' || v_label || ' | ' || v_load);
END LOOP;
DBMS_OUTPUT.PUT_LINE('Students printed: ' || v_printed);
DBMS_OUTPUT.PUT_LINE('Summa Cum Laude : ' || v_summa);
DBMS_OUTPUT.PUT_LINE('Magna Cum Laude : ' || v_magna);
DBMS_OUTPUT.PUT_LINE('Cum Laude       : ' || v_cum);
DBMS_OUTPUT.PUT_LINE('Satisfactory    : ' || v_satis);
DBMS_OUTPUT.PUT_LINE('Probation       : ' || v_prob);
END;



--f1

SET SERVEROUTPUT ON;
DECLARE
v_emp employees%ROWTYPE;
v_years NUMBER;
v_status VARCHAR2(20);
v_grade NUMBER;
v_raise VARCHAR2(30);
v_proposed NUMBER;
v_colleagues NUMBER := 0;
v_max_sal NUMBER := 0;
v_earn_more NUMBER := 0;
BEGIN
SELECT *
INTO v_emp
FROM employees
WHERE employee_id = 5;
v_years := MONTHS_BETWEEN(SYSDATE, v_emp.hire_date) / 12;
IF v_years < 2 THEN
v_status := 'Probationary';
ELSIF v_years <= 5 THEN
v_status := 'Confirmed';
ELSE
v_status := 'Senior Staff';
END IF;
v_grade := CASE
WHEN v_emp.salary < 50000  THEN 1
WHEN v_emp.salary < 65000  THEN 2
WHEN v_emp.salary < 80000  THEN 3
WHEN v_emp.salary < 100000 THEN 4
ELSE 5
END;
IF v_years > 3 AND v_emp.salary < 85000 THEN
v_raise:= 'Raise recommended';
v_proposed:= v_emp.salary * 1.10;
ELSE
v_raise:= 'No raise due';
v_proposed := v_emp.salary;
END IF;
FOR r IN (SELECT employee_id, salary
FROM employees
WHERE department = v_emp.department) LOOP
IF r.employee_id <> v_emp.employee_id THEN
v_colleagues := v_colleagues + 1;
IF r.salary > v_emp.salary THEN
v_earn_more := v_earn_more + 1;
END IF;
END IF;
IF r.salary > v_max_sal THEN
v_max_sal := r.salary;
END IF;
END LOOP;
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('EMPLOYEE PROFILE REPORT');
DBMS_OUTPUT.PUT_LINE('AUCA Staff Records System');
DBMS_OUTPUT.PUT_LINE('========================================');
DBMS_OUTPUT.PUT_LINE('Employee: ' || v_emp.first_name || ' ' || v_emp.last_name|| ' (ID: ' || v_emp.employee_id || ')');
DBMS_OUTPUT.PUT_LINE('Department: ' || v_emp.department);
DBMS_OUTPUT.PUT_LINE('Job Title: ' || v_emp.job_title);
DBMS_OUTPUT.PUT_LINE('Hire Date: ' || TO_CHAR(v_emp.hire_date, 'DD-MON-YY')|| ' | Years of Service: ' || TO_CHAR(v_years, 'FM990.0'));
DBMS_OUTPUT.PUT_LINE('Service Status: ' || v_status);
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Salary: RWF ' || TO_CHAR(v_emp.salary, 'FM999,999')|| ' | Pay Grade: ' || v_grade);
DBMS_OUTPUT.PUT_LINE('Raise Status: ' || v_raise);
DBMS_OUTPUT.PUT_LINE('Proposed Salary: RWF ' || TO_CHAR(v_proposed, 'FM999,999'));
DBMS_OUTPUT.PUT_LINE('----------------------------------------');
DBMS_OUTPUT.PUT_LINE('Dept. Colleagues: ' || v_colleagues);
DBMS_OUTPUT.PUT_LINE('Dept. Highest Salary: RWF ' || TO_CHAR(v_max_sal, 'FM999,999'));
DBMS_OUTPUT.PUT_LINE('Colleagues Earning More: ' || v_earn_more);
DBMS_OUTPUT.PUT_LINE('========================================');
END;
/

G1)
SELECT s.total_employees,s.total_salary_bill,s.average_salary,s.high_earners,s.low_earners,e.first_name || ' ' || e.last_name AS top_name,e.salary AS high_salary FROM (SELECT COUNT(*)AS total_employees,
SUM(salary)AS total_salary_bill,ROUND(AVG(salary), 2)AS average_salary,SUM(CASE WHEN salary > 75000 THEN 1 ELSE 0 END) AS high_earners,
SUM(CASE WHEN salary < 65000 THEN 1 ELSE 0 END) AS low_earners,MAX(salary)AS max_salary FROM employees WHERE department = 'Computer Science') s
JOIN employees e ON e.department = 'Computer Science' AND e.salary = s.max_salary;











