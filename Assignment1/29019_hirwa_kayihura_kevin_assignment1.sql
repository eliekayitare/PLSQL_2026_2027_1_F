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