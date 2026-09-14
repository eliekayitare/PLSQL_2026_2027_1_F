-- ================================================================================================================================

--                                                         SECTION A

-- ================================================================================================================================

-- A1) List the first name, last name, and email of all students with a GPA of 3.5 or higher, ordered from highest to lowest GPA
select first_name, last_name, email from students where gpa >= 3.5 ORDER BY gpa desc;


-- A2) List all courses in the "Computer Science" department that carry 4 credits, showing course name, course code, and instructor.
select course_name, course_code, instructor from courses where department = 'Computer Science' and credits = 4;

-- A3) Using CASE, produce a report of every student's name and a new column standing that
-- shows 'Honors' for GPA ≥ 3.7, 'Good' for GPA between 3.0 and 3.69, and 'Probation' for anything
-- below 3.0.

select first_name || ' ' || last_name as student_name, 
    CASE 
        when gpa >= 3.7 THEN 'Honors' 
        when gpa <=3.69 and gpa >=3.0  THEN 'Good'
        when gpa <3.0 then 'Probation'
        else 'Error'
    end as Standing
from students;

-- A4) List all students whose email domain is email.com and who enrolled on or after 1-
-- JAN-2024, showing name and enrollment date, sorted by enrollment date. (Use enrollment_date
-- from STUDENTS, not ENROLLMENTS.)

select first_name || ' ' || last_name as name, enrollment_date from STUDENTS where ENROLLMENT_DATE >= '1-JAN-2024' and email like '%email.com' order by ENROLLMENT_DATE;

-- ================================================================================================================================

--                                                         SECTION B

-- ================================================================================================================================

-- B1) For each department, show the department name and the average salary of its
-- employees, rounded to 2 decimal places. Order by average salary descending.
-- Round method is outside because we're rounding off the avg salary

select department, round(AVG(salary),2) as avg_salary from EMPLOYEES group by DEPARTMENT order by avg_salary desc;


-- B2) Show each course's course name and how many students are enrolled in it (count of
-- rows in ENROLLMENTS per course_id), including courses with zero enrollments. Order by
-- enrollment count descending.

-- select * from COURSES;

select courses.course_name, count(enrollments.enrollment_id) as enrolled_students from courses  left join ENROLLMENTS
    on courses.course_id = enrollments.course_id group by courses.COURSE_NAME order by enrolled_students desc;


-- B3) Using HAVING, list only the courses that have more than 5 enrollments.

select courses.course_name  from courses left join ENROLLMENTS
    on courses.course_id = enrollments.course_id  group by courses.COURSE_NAME having count(enrollments.enrollment_id) >5 order by count(enrollments.enrollment_id) desc;

-- B4) For each student, show their full name and their average score across all their enrollments, but only include students who have at least one enrollment with a non-NULL score.
-- Round the average to 1 decimal place.

-- select * from students;
-- select * from ENROLLMENTS;

select students.first_name || ' ' || students.last_name as full_name, round(avg(enrollments.score),1) as avg_score from students  inner join enrollments on students.student_id = enrollments.student_id where enrollments.score is not null group by students.first_name,students.last_name;


-- B5) Find the highest, lowest, and average GPA across all students in a single query, each
-- in its own labeled column.

-- select * from students;
select max(gpa) as highest, min(gpa) as lowest, avg(gpa) as avg_gpa from students;