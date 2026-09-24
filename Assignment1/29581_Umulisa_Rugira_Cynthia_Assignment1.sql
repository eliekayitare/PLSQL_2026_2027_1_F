-- SECTION A
-- A1) Selecting students with GPA>=3.5 ORDERED IN DESCENDING GPA
select first_name, last_name, email 
from STUDENTS 
where gpa>=3.5 
ORDER BY gpa DESC;


-- A2) Selecting the course name, course code and instructor
-- of all courses in Computer Science Department that has 4 credits
select course_name,course_code,instructor
from COURSES
where department='Computer Science'
and credits=4;


-- A3) Using case condition to create a report of students' name
-- for students with gpa>=3.7 (Honors)
-- for students between 3.0 and 3.69 (Good)
-- for students below 3.0 (Probation)
select first_name || ' ' || last_name as Full_name,GPA,
case
when gpa>=3.7 then 'Honors'
when gpa<=3.69 and gpa>=3.0 then 'Good'
ELSE 'Probation' 
END as STANDING
from students;


-- A4) Showing all students name and enrollment date 
-- who enrolled on or after 1-JAN-2024
-- whose email domain is email.com 
-- sorted by enrollment 
select first_name|| ' ' || last_name as Full_names,enrollment_date
from STUDENTS
where email like '%email.com'
AND enrollment_date>= DATE '2024-01-01'
ORDER BY enrollment_date asc;




-- Section B
-- B1) Department name and average salary of each department 
-- rounded to 2 decimal places ordered by average salary in descending
select d.department_name, ROUND(AVG(e.salary),2) as average_salary
from departments d left JOIN employees e
ON d.department_name=e.department
GROUP BY d.department_name
ORDER BY average_salary DESC;


--B2) Showing every course name and the number of students enrolled in it
--counting rows in enrollments per course_id
--include courses with zero enrollments
--order by enrollment count descending
select c.course_name,
COUNT(e.student_id) as students_enrolled
FROM courses c
LEFT JOIN enrollments e 
ON c.course_id=e.course_id
GROUP BY c.course_name
order by students_enrolled DESC; 


--B3)List of courses that have more then 5 enrollments
--using Having
SELECT c.course_name,
COUNT(e.student_id) AS students_enrolled
FROM courses c
JOIN enrollments e
ON c.course_id=e.course_id
GROUP BY c.course_name 
HAVING COUNT(e.student_id)>5;


--B4) Full name and their average scores across all their enrollments
-- only including students who have at least one enrollment with a non-null score
-- average rounded to 1 deciomal place
select st.first_name || ' ' || st.last_name as full_name, 
round(avg(enr.score),1) as avg_score from students st  
inner join enrollments enr on st.student_id = enr.student_id 
where enr.score is not null 
group by st.student_id, st.first_name,st.last_name;


--B5) Highest, Lowest and Average GPA across all students 
SELECT MAX(gpa) as highest_gpa,
MIN(gpa) as lowest_gpa,
ROUND(AVG(gpa),1) as average_gpa
from students;



--Section C
--C1) List of enrollment as student full name course name and grade
--Using inner join
SELECT s.first_name||' '||s.last_name as full_name,
c.course_name, e.grade
from students s 
INNER JOIN enrollments e 
ON s.student_id=e.student_id 
INNER JOIN courses c 
ON e.course_id=c.course_id;


--C2) List of course with department budget
--match on courses, deprtment to departments.department_name)
--including courses with no matching department budget
SELECT cs.course_name,
dpt.budget
FROM courses cs 
LEFT JOIN departments dpt 
ON cs.department=dpt.department_name;


--C3) List of every employees' name next to their managers name
--using self join
--show 'no manager' instead of null
select emp.first_name|| ' '|| emp.last_name as employee_name,
NVL(em.first_name || ' ' || em.last_name,'No Manager') AS manager_name
FROM employees emp 
LEFT JOIN employees em
ON emp.manager_id=em.employee_id;


--C4) List of all students who have no enrollments at all
select s.first_name|| ' '|| s.last_name AS full_name
FROM students s 
LEFT JOIN enrollments e 
ON s.student_id=e.student_id 
WHERE e.enrollment_id is NULL;


--C5) List of every department with the name of its manager
-- and the number of employees in that department
SELECT d.department_name,
m.first_name|| ' '||m.last_name as Manager_name,
COUNT(e.employee_id) AS employees_number
FROM departments d 
LEFT JOIN employees m 
ON d.manager_id=m.employee_id
LEFT JOIN employees e 
ON d.department_name=e.department
GROUP BY d.department_name,m.first_name,m.last_name;




--SECTION D
--D1) List of names of students enrolled in PL/SQL programming course code CS202 
-- using a subquery
Select first_name || ' ' || last_name AS full_name
FROM students 
where student_id IN(
    select student_id 
    FROM enrollments 
    WHERE course_id=(
        SELECT course_id 
        FROM courses 
        WHERE course_code='CS202'
    )
);


--D2) Every course whose average enrollment score is above the overall average score across all enrollments
-- Using a correlated subquery
SELECT cs.course_name 
FROM courses cs 
WHERE (
    SELECT AVG(e.score)
    FROM enrollments e
    WHERE e.course_id = cs.course_id 
)>(
    SELECT AVG(score)
    FROM enrollments
);


--D3) Employees with the highest salary in their own department
--using correlated subquery
--Employee's salary equals the max salary among employees in the same department
SELECT emp.first_name || ' ' || emp.last_name AS employee_name,
emp.salary, emp.department 
FROM employees emp 
WHERE emp.salary = (
    SELECT MAX(ep.salary)
    FROM employees ep
    WHERE ep.department = emp.department
);



--D4) List of the names of coyrses that have never had a single enrollment
--using IN with a subquery
SELECT course_name
FROM courses 
WHERE course_id NOT IN(
    SELECT course_id 
    FROM enrollments 
);



--Section E
--E1) Adding a new column advisor_id
--to students referncing employees employee_id
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);


--E2) Increase Engineering salaries by 5%
UPDATE EMPLOYEES 
SET salary=salary*1.05
WHERE department='Engineering';


-- E3) Write a DELETE statement that removes all enrollments with status = 'Active' and a
-- grade of 'C' and a score below 73. Before writing the DELETE, write the equivalent SELECT you
-- used to confirm which rows would be affected (include both in your submission).

select * from enrollments where status = 'Active' and grade = 'C' and score < 73;

delete from enrollments where status = 'Active' and grade = 'C' and score < 73;


-- E4) Create a view called honor_roll that shows the full name, GPA, and enrollment date of
-- every student with a GPA of 3.7 or above, ordered by GPA descending. Then write the single
-- SELECT * FROM honor_roll query that would be used to check it.

create view honor_roll as 
select first_name || ' ' || last_name as full_name, gpa, enrollment_date from students 
where gpa >= 3.7 order by gpa desc;

select * from honor_roll;



---Queries on Section F

-- Using a window function (RANK() or DENSE_RANK()), rank students by GPA
-- within their own enrollment cohort (group by enrollment_date, treating each distinct date as a
-- cohort). Show student name, enrollment date, GPA, and rank.

select first_name || ' ' || last_name AS student_name,
    enrollment_date,
    gpa,
    DENSE_RANK() over (
        partition by enrollment_date 
        order by gpa DESC
    ) as cohort_rank
from students
order by enrollment_date , cohort_rank;





