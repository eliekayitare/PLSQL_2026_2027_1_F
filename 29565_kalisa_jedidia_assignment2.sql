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



