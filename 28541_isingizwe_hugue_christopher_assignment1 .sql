--SECTION A: Filtering, Sorting, and Expressions
--==============================================

--A1. A query to return, first_name, last_name, and email of students whose GPA is 3.5 or higher ordered in descending order based GPA
select first_name, last_name, email from students where gpa >=3.5 order by gpa desc;


--A2. A query to return course_name, course_code, and instructor_name of courses that have 4 credits and belong to the Computer Science department
select course_name, course_code, instructor from courses where credits = 4 and department = 'Computer Science';


--A3. Case logic to produce a report of every student's name and a new column standing thatshows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything below 3.0
select first_name, last_name,
case
    when gpa >= 3.7 then 'Honors'
    when gpa >= 3.0 then 'Good'
    else 'Probation'
end as standing from students;



--A4. A query to List all students whose email domain is email.com and who enrolled on or after 1-JAN-2024, showing name and enrollment date, sorted by enrollment date
select first_name, last_name AS student_name, enrollment_date from students where email like '%@email.com' and enrollment_date >= date'2024-01-01' order by enrollment_date;



--SECTION B: Aggregation and Grouping
--===================================

--B1. Join employees to departments by name, average salary per department, rounded to 2 decimals, highest first

select d.department_name, 
round(avg(e.salary), 2) as Avg_salary 
from departments d
join employees e on e.department = d.department_name
group by d.department_name order by avg(e.salary) desc;


--B2. A query to show course names with number of students enrolled in it, grouped by their course_id in enrollments table and ordered by number of students enrolled in descending order

select c.course_name, count(e.student_id) as Total_enrollments
from courses c
left join enrollments e on c.course_id = e.course_id
group by c.course_name
order by Total_enrollments desc;


--B3. A query to select and display courses with more than 5 enrollments

select c.course_name, count(e.student_id) as Total_enrollments from courses c 
join enrollments e on e.course_id = c.course_id 
group by c.course_name
having count(e.student_id) > 5;



--B4. A query to display student full name with the average of score rounded to 1 decimal across their enrolled courses and having at least non-null score

select s.first_name ||' '|| s.last_name as Student_name, 
round(avg(e.score), 1) as Avg_score 
from enrollments e
join students s on e.student_id = s.student_id
where e.score is Not NULL
group by s.student_id, s.first_name, s.last_name;

--B5. A query to find highest, lowest and average gpa  of students in the students table

select max(gpa) as Highest_GPA, 
min(gpa) as Lowest_GPA, 
avg(gpa) as Avg_GPA from students;



--SECTION C:  Joins       
--==================


--C1: A query to find enrolled students and marks they got in their courses

select s.first_name ||' '|| s.last_name as Student_name,
c.course_name, e.grade from enrollments e
inner join students s on s.student_id = e.student_id
inner join courses c on c.course_id = e.course_id;


--C2: A query to list all courses with their department budget

select c.course_name, c.department, d.budget as Department_budget
from courses c
left join departments d on c.department = d.department_name;


--C3: A query to list every employee's name next to their manager's name. For employees with no manager, show 'No Manager' instead of NULL

select e.first_name AS employee_name, 
NVL2(m.employee_id, m.first_name, 'No Manager') AS manager_name
from employees e
LEFT JOIN employees m ON e.manager_id = m.employee_id;

--C4: A query to display all students with no enrollments at all

select s.first_name ||' '|| s.last_name as student_name
from students s
left join enrollments e on e.student_id = s.student_id
where e.student_id is null;


--C5: A query to list every department along with the name of its manager

select d.department_name, m.first_name ||' '|| m.last_name as Manager_name, 
count(e.employee_id) as Total_employees
from departments d
left join employees m on d.manager_id = m.employee_id
left join employees e on e.department = d.department_name
group by d.department_name, m.first_name, m.last_name;

--SECTION D: SUBQUERIES
--=====================


--D1: A query to list the names of students who are enrolled in "PL/SQL Programming

select first_name || ' ' || last_name as student_name from students
where student_id 
IN (select student_id from enrollments where course_id = (select course_id from courses where course_code = 'CS202'));


--D2: A query to list every course whose average enrollment score is above the overall average score across all enrollments

select c.course_name from courses c
where (select avg(e.score) from enrollments e where e.course_id = c.course_id) > (select avg(e.score) from enrollments e);


--D3: A query to find the employee(s) with the highest salary in their own department, using a correlated subquery

select e.first_name || ' ' || e.last_name AS employee_name from employees e
where e.salary = (select max(e2.salary) from employees e2
where e2.department = e.department);



--D4: A query to list the names of courses that have never had a single enrollment

select course_name from courses
where course_id not in 
(select course_id from enrollments where course_id is Not NULL);


--SECTION E: DATA DEFINITION & MANIPULATION
--=========================================

--E1: Add the column together with a foreign key to employees
alter TABLE students ADD advisor_id NUMBER CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);
commit;


-- E2: Raise Engineering salaries by 5% (we multiply by 1.05)
update employees SET salary = salary * 1.05
where department = 'Engineering';
commit;

 
-- E3a: Preview the rows that would be deleted
select * from enrollments where status = 'Active' AND grade = 'C' AND score < 73;
 
-- E3b: Same where clause as the select above, now as a DELETE
delete from enrollments where status = 'Active' AND grade = 'C' AND score < 73;
commit;

 
-- E4: View with full name, GPA and enrollment date for GPA >= 3.7
create OR REPLACE VIEW honor_roll AS select first_name || ' ' || last_name AS full_name, gpa, enrollment_date
from students
where gpa >= 3.7
order BY gpa DESC;


-- E4 check: query the view
select * from honor_roll;
 
--SECTION F: Bonus 
--================
 
-- F1: RANK() with PARTITION BY enrollment_date makes each distinct date its own cohort, order by gpa desc ranks best GPA first (ties share a rank)
select first_name || ' ' || last_name AS student_name, enrollment_date, gpa,
RANK() OVER (PARTITION BY enrollment_date order BY gpa DESC) AS gpa_rank
from students;
 