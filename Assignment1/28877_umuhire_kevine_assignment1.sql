--Question A1:
--SELECT first_name, last_name, email FROM STUDENTS WHERE GPA>=3.5
--ORDER BY GPA desc;

--Question A2:
--SELECT course_name, course_code, instructor FROM COURSES WHERE department='Computer Science'
--AND credits=4;

--Question A3:
--SELECT first_name|| ' '||last_name AS student_name,GPA,
--CASE
--WHEN GPA>=3.7 THEN 'Honors'
--WHEN GPA<=3.69 AND GPA>=3.0 THEN 'Good'
--ELSE 'Probation'
--END AS GPA_category
--FROM STUDENTS;

--Question A4:
--SELECT first_name||' '||last_name, enrollment_date FROM STUDENTS 
--WHERE email LIKE'%.com' AND enrollment_date>=DATE '2024-01-01' ORDER BY enrollment_date;

--QUESTION B1:
--SELECT d.department_name,ROUND(AVG(e.salary),2) AS average_salary
--FROM DEPARTMENTS d JOIN EMPLOYEES e ON e.department=d.department_name
--GROUP BY d.department_name ORDER BY average_salary desc;

--Question B2:

--SELECT c.course_name,COUNT(e.enrollment_id) AS students_enrolled FROM courses c LEFT JOIN enrollments e 
--ON c.course_id=e.course_id GROUP BY c.course_name ORDER BY students_enrolled desc;

--Question B3:

--SELECT co.course_name, COUNT(en.enrollment_id) AS number_of_enrollment FROM COURSES co JOIN ENROLLMENTS en ON co.course_id=en.course_id
--GROUP BY co.course_name HAVING COUNT(en.enrollment_id)>5;

--Question B4:
--SELECT s.first_name||' '||s.last_name AS full_name, COUNT(e.enrollment_id), ROUND(AVG(e.score),1) AS average_score FROM STUDENTS s 
--LEFT JOIN ENROLLMENTS e ON e.student_id=s.student_id WHERE e.score is NOT NULL
--GROUP BY s.student_id,s.first_name,s.last_name;

--Question B5:
--SELECT MAX(gpa) AS highest_gpa, MIN(gpa) AS lowest_gpa, AVG(gpa) AS average_gpa FROM students;

--Question C1:
--SELECT s.first_name||' '||s.last_name AS student_fullname, c.course_name, e.grade FROM ENROLLMENTS e INNER JOIN STUDENTS s ON e.student_id=s.student_id
--INNER JOIN COURSES c ON e.course_id=c.course_id;

--Question C2:
--SELECT c.course_name, d.budget FROM DEPARTMENTS d LEFT JOIN COURSES c ON c.department=d.department_name;

--QUESTION C3:
--SELECT e.first_name||' ' ||e.last_name AS employee_name,
--CASE
--WHEN m.employee_id IS NULL THEN 'No manager'
--ELSE m.first_name||' '||m.last_name
--END AS Manager_name
--FROM EMPLOYEES e LEFT JOIN EMPLOYEES m ON e.manager_id=m.employee_id;

--Question C4:
--SELECT s.first_name||' '||s.last_name AS studentname FROM STUDENTS s LEFT JOIN ENROLLMENTS e ON e.student_id=s.student_id WHERE e.enrollment_id IS NULL;

--Question C5:
--SELECT d.department_name,
--CASE
--WHEN m.employee_id IS NULL THEN 'No manager'
--ELSE m.first_name||' '||m.last_name
--END AS manager_name,
--COUNT (e.employee_id) AS number_of_employee FROM DEPARTMENTS d LEFT JOIN EMPLOYEES m ON d.manager_id=m.employee_id 
--ON LEFT JOIN EMPLOYEES e ON e.department=d.department_name GROUP BY d.department_name,m.first_name,m.last_name,m.employee_id;

--Qustion D1:
--SELECT first_name||' '||last_name AS student_name FROM STUDENTS
--WHERE student_id IN(SELECT en.student_id FROM ENROLLMENTS en JOIN COURSES c ON c.course_id=en.course_id WHERE course_code='CS202');

--Question D2:
--SELECT c.course_name FROM COURSES c WHERE(SELECT AVG(en.score) FROM ENROLLMENTS en WHERE en.course_id=c.course_id)>(SELECT AVG(score) FROM ENROLLMENTS);

--Question D3:
--SELECT e.first_name||' '||e.last_name AS full_name,e.department,e.salary FROM EMPLOYEES e
--WHERE e.salary=(SELECT MAX(e1.salary) FROM EMPLOYEES e1 WHERE e1.department=e.department);

--Question D4:
--SELECT course_name FROM COURSES WHERE course_id NOT IN(SELECT course_id FROM ENROLLMENTS WHERE course_id IS NOT NULL); 

--Question E1:
--ALTER TABLE students ADD advisor_id NUMBER CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);

-- Question E2:
--UPDATE employees SET salary = salary * 1.05 WHERE department = 'Engineering';

--Question E3:
--SELECT * FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;
--Delete
--DELETE FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;

--Question E4:
--CREATE VIEW honor_roll AS SELECT first_name || ' ' || last_name AS full_name, gpa, enrollment_date FROM students WHERE gpa >= 3.7;
--SELECT * FROM honor_roll ORDER BY gpa DESC;
--Question F1:
--SELECT first_name || ' ' || last_name AS student_name, enrollment_date, gpa, RANK() OVER (PARTITION BY enrollment_date 
--ORDER BY gpa DESC) AS gpa_rank FROM students;

