--Section A
--A1(a).Matching table departments,courses and employees showing the dept name location total and average salary
select d.department_name,d.location,COUNT(e.employee_id) AS number_of_employees ,
NVL(SUM(e.salary),0) AS total_salary ,NVL(ROUND(AVG(e.salary),2),0) AS average_salary ,
(select count(*) from courses c where c.department = d.department_name) AS num_courses
from departments d left join employees e on e.department = d.department_name 
GROUP BY d.department_name ,d.location
ORDER BY total_salary DESC;
--A1(b).list only the departments whose total salary bill is greater than their budget
select d.department_name,d.budget, SUM(e.salary) AS total_salary, 
SUM(e.salary)-d.budget AS amount_over_budget
from departments d JOIN employees e on e.department = d.department_name
GROUP BY d.department_name,d.budget HAVING SUM(e.salary) > d.budget;

--Section B
--B1. an anonymous block that declares and initializes variables, then prints all four values.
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
--B2.fetch the course name, instructor, credits and max_students of course_id 110 (Machine Learning).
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
--B3. fetch the full row for employee_id 22 Print her full name, department, salary and hire year Then calculate and print how many complete years she has worked at the university.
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
--C1. Fetch employee_id 1 (John Manager). Using IF/ELSIF/ELSE, print  messages according to commission_pct.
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
--C2.Fetch course_id 103 (PL/SQL Programming) and count the students enrolled in it using the ENROLLMENTS table. Then use IF/ELSIF to decide its availability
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
--C3. Fetch student_id 1020 (Tom Clark) and calculate his age in whole years 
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
--D1. Fetch the score and stored grade of enrollment_id 5. Use a searched CASE statement to convert the score to a letter grade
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
--D2.Fetch the Computer Science row from DEPARTMENTS. Use a simple CASE on department_name to assign a building code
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
--D3.Fetch employee_id 14 (Nina, Assistant Professor). Use a searched CASE on job_title to assign a rank number and rank title.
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



 



