--A1
--this query is used to display full names of students from students but with a condition to display students whose gpa is great thsn or equal 3.5 and students are ordered from highest to the lowest.
select first_name,last_name,email from students where gpa >=3.5 order by gpa desc;
--A2
-- Listing all courses in the Computer Science department with 4 credits by showing course name, course code, and instructor filtered on two conditions department and credits using AND. 
select course_name, course_code, instructor from courses where department='Computer Science'  and credits=4; 
--A3
--producing report of every student name and standing column using CASE by saying 
--'Honors' for students whose GPA >= 3.7, 'Good' for students whose GPA is 
--between 3.0 and 3.69, and 'Probation' for students whose GPA below 3.0.
select first_name, last_name, gpa, case 
when gpa>=3.7 then'Honors' when gpa>=3.0 then'Good' else 'probation' end as standing from students;
--A4
--listing all students whose email domain is email.com and 
--enrolled on  or after first january 2024 by showing their names and 
--enrollment date sorted by date also using LIKE for the domain pattern and DATE for date comparison
select first_name, last_name, enrollment_date from students
where email like '%email.com' and enrollment_date>= date '2024-01-01'
order by enrollment_date ASC;
-----------------------------------------------------------------------------------------------
SECTION B
-----------------------------------------------------------------------------------------------
--B1
-- AVG blacket salary returns each department's rows into one value so group by 
--function on department name will be mandantory.round was used
--because the task required to return two decimal places,inner join was used to retreive data 
--from two ralated tables,as was used to give salary column 
--meaningul column name as temporary in the result, order by was used inorder to sort values, 
--desc work in end with order by to sort values in descending 
--order from highest to the lowest, on was used with join show that compare data from those related table 
--while select was used to extract data from databse. 
select departments.department_name,round(avg (employees.salary),2) as average_salary from 
departments inner join employees on departments.manager_id=employees.manager_id group by departments.department_name
order by average_salary DESC;
--B2
--this query shows every course and number of students who enrolled and l use left join on courses so zero enrollments  are also appeared.
SELECT courses.course_name, 
       COUNT(enrollments.course_id) AS enrollment_count
FROM courses courses
LEFT JOIN enrollments enrollments ON courses.course_id = enrollments.course_id
GROUP BY courses.   course_id, courses.course_name
ORDER BY enrollment_count DESC;
--B3
-- this query used to shows courses that have more than 5 enrollments.
-- l used group by to count enrollments for each coures and used having to keep only courses with more than 5
SELECT courses.course_name, 
       COUNT(enrollments.course_id) AS total_enrollments
FROM courses courses
JOIN enrollments enrollments ON courses.course_id = enrollments.course_id
GROUP BY courses.course_id, courses.course_name
HAVING COUNT(enrollments.course_id) > 5;	

--B4
--this query used to show students full names and average enrollment score and l only include  
--students who have at least  one non null score the average is rounded to one decimal
SELECT students.first_name , students.last_name ,
       ROUND(AVG(enrollments.score), 1) AS avg_score
FROM students students
JOIN enrollments enrollments ON students.student_id = enrollments.student_id
WHERE enrollments.score IS NOT NULL
GROUP BY students.student_id, students.first_name, students.last_name
ORDER BY avg_score DESC;

--B5
--this used to show  the highest, lowest and average of gpa for all students  in one result.
SELECT MAX(gpa) AS highest,
       MIN(gpa) AS lowest,
       ROUND(AVG(gpa), 2) AS average_GPA
FROM students;

--Section C
--C1
-- this query used to show  each enrollment with students full names, course name,and grade  
--and l use inner join  to combine(connect) three tables
SELECT students.first_name || ' ' || students.last_name AS student_full_name,
       courses.course_name,
       enrollments.grade
FROM enrollments  enrollments
INNER JOIN students students ON  enrollments.student_id = students.student_id
INNER JOIN courses courses ON  enrollments.course_id = courses.course_id;

--C2
-- this query used to show  every course  and budget of it's department and
--l used  left join  so that courses without a matching department are stll displayed
SELECT courses.course_name, 
       departments.budget
FROM courses courses
LEFT JOIN departments departments ON courses.department = departments.department_name;	

--C3
--this query shows  each employees together with their manager.l used  self join  beacuse 
--the  manager is also an employee  and employees without  a manger shown as no 'manager'
SELECT employees.first_name || '  ' || employees.last_name AS employee_name,
       CASE 
           WHEN employees.manager_id IS NULL THEN 'No Manager'
           ELSE mgr.first_name || ' ' || mgr.last_name
       END AS manager_name
FROM employees employees
LEFT JOIN employees mgr ON employees.manager_id = mgr.employee_id;	

--C4
--this query l used to find students who don't have  any enrollment. l used inner join  to check for null on the enrollment side'
SELECT students.first_name, 
       students.last_name
FROM students students
left join enrollments enrollments ON students.student_id = enrollments.student_id
WHERE enrollments.enrollment_id is null;

--C5
-- this query used to show each  department, manager and the number of employees in that department.
SELECT departments.department_name,
       CASE 
           WHEN  departments.manager_id IS NULL OR m.employee_id IS NULL THEN 'No Manager'
           ELSE m.first_name || ' ' || m.last_name
       END AS manager_name,
       (SELECT COUNT(*) 
        FROM employees employees 
        WHERE employees.department = departments.department_name) AS total_employees
FROM departments departments
LEFT JOIN employees m ON departments.manager_id = m.employee_id;

--SECTIOND
--D1
-- l used this query to find students who enrolled in pl/sql programming. l used sub queries to first find the coursse id.
SELECT first_name, last_name FROM students
WHERE student_id IN (
    SELECT student_id 
    FROM enrollments 
    WHERE course_id = (
        SELECT course_id 
        FROM courses 
        WHERE course_code = 'CS202'
    )
);	

--D2
--l used this query to find  courses  whose average  score is higher  than  
--the avaerage  score of  al, enrollments. the inner query calculates the overall average score.
SELECT courses.course_id,
        courses.course_name
FROM courses  courses
WHERE (
    SELECT AVG(employees.score)
    FROM enrollments employees
    WHERE employees.course_id =  courses.course_id
) > (
    SELECT AVG(score)
    FROM enrollments);


--D3
--  l used this sub query to find  employees who have the highest salary  in their own department.
--l used subquery  to compare each  salary  with the  maximum salary  in that employee is departments.
SELECT employees.*,
       employees.department,
       employees.salary
FROM employees employees
WHERE employees.salary = (
    SELECT MAX(employees4.salary)
    FROM employees employees4
    WHERE employees4.department = employees.department
);

--D4
-- l used this sub query to  find courses  that  have never  been enrolled in. 
--l use in  with subquery  to find  course ids  that appear  in the  enrollments table.
SELECT course_name
FROM courses
WHERE course_id NOT IN (
    SELECT DISTINCT course_id 
    FROM enrollments
    WHERE course_id IS NOT NULL
);

--Section E
--E1
--I used this query to adds an advisor_id column to students. the column  references employee_id  in the employees table.
ALTER TABLE students 
ADD (
    advisor_id NUMBER,
    CONSTRAINT students_advisor FOREIGN KEY (advisor_id) REFERENCES employees(employee_id)
);

--E2
--I used this query to increase the salary  of employees  in the engineering department by 5%.
UPDATE employees
SET salary = salary * 0.05
WHERE department= 'Engineering';	

--E3
-- I used this query to  check the enrollments that will be deleted.l checked for  previsios data , grade c  and score below 73.
SELECT * 
FROM enrollments
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;
-- I used this query to to removes the enrollments that match  the conditions  checked in the select above.
  delete
FROM enrollments
WHERE status = 'Active' 
  AND grade = 'C' 
  AND score < 73;
  
--E4
-- I used this query to  create view  containing  students  with gpa  of 3.7  or higher.
--it aslo shows the  student is full name ,gpa  and enrollment date
CREATE OR REPLACE VIEW honor_roll AS
SELECT first_name || ' ' || last_name AS full_name,
       gpa,
       enrollment_date
FROM students
WHERE gpa >= 3.7
ORDER BY gpa DESC;
-- l used this query to display the data stored in the honor_roll view.
select * from honor_roll;

--Section F
-- l used this query  to display  ranks  students by gpa 
--within each enrollment date and aslo students with the same gpa can have the same rank.
SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC) AS cohort_rank
FROM students;



