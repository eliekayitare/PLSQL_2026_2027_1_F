-- SECTION A
-- A) Selecting students with GPA>=3.5 ORDERED IN DESCENDING GPA
select first_name, last_name, email 
from STUDENTS 
where gpa>=3.5 
ORDER BY gpa DESC;
