#Assignment 1

Section A
A1.I first selected which columns to be displayed and those are first_name,last_name,email from table students then filtered to students with gpa grater or equal to3.5  and ordered the output from the by descending order from the gpa.
A2.Selected the columns course_name,course_code,instructor from table courses who are in the Computer Science department and have exactly 4 credits.
A3.Selected the column first_name,last_name and set a case where students with gpa >= 3.7 have comment 'honors', the ones with gpa between 3.0 and 3.69 have 'Good' and the rest have 'probation' from table students.
A4.Selected first_name,last_name and enrollment date from table students where student's emails end with 'email.com' and who enrolled after 1-jan-2024 odered by enrollment date.

Section B
B1.Selected department and average salary rounded to 2 decimal places, renamed the column average salary from table employees grouped by department and ordered by average salary in descending order.
B2.Selected course name from table courses and number of rows in enrollment id from enrollments table named the column enrollment count used left join on  course id from courses table and enrollments table then group by course name  and ordered by enrollment count.
B3.Selected course name from tabble courses and number of rows in enrollment id from enrollments table named the column enrollment count used left join on course id from courses tabele and enrollments table group by course name having rows greater than 5.
B4.Selected first name and last name from table students and combined both of those names so that the appear on one line and named the column full name and selected average score from table enrollments  rounded to 1 decimal place and joined both tables on the column student id grouped by student's names having atleast one enrollment.
B5.Selected MAX gpa, MIN gpa and AVG gpa MAX command automatically find the student with the highest gpa whereas MIN finds the lowest gpa and AVG calculates the average of gpa.

Section C
C1.Selected first name and last name from table students to appear on one line and named the column full name also selected course name from courses table and grade from enrollments table join enrollments and students on student id and enrollments and courses on course id.
C2.Selected course name from courses table and department name,budget from departments and join on department name from both departments and courses.
C3.Selected first name and last name from table employees and named the column employee name if employee id is null then comment'No manager' and self joined on manager id.
C4.Selected first name and last name and combined them so that they appear on one line then named the column full name from table students and join table studentd and table enrollments on student id and filtered students whose id is null on enrollments table.
C5.Selected department name from table departments and put first name and last name on a single line named the column manager name from table employees joint department and empoloyees on column manager id and grouped by department name ,first name and last name of the employees.

Section D 
D1.Selected first name and last name to appear on one line from table students the selected students whose student id is in the enrollments table where the course id is in the courses table and the course code is C202.
D2.Selected course name from the courses table and calculated the average score from the enrollments table for each course then compared each course's average score with the overall average score of all enrollments and selected the courses whose average was higher.
D3.Selected the employee's first name and last name and put them on one line named employee name together with their department and salary from the employees table.then used the correlated subquery to find the highest salary in the employee's department and selected employees whose salary equals that highest salary.
D4.Selected the course name from the courses table where course id is not found in the enrollments table.

Section E
E1.Altered or changed the students table by adding an advisor id column with the number data type.then created a foreign key constraint that connects students advisor id to employees employee id
E2.Updated the employees table and increased the salary by multiplying it by 1.05 for employees whose department is engineering.
E3.Selected all columns from the enrollments table where the status is active,the grade is c,and the score is below 73.then deleted records with the same attributes
Created a view named honor roll from the students table.selected  the student's first name and last name on one line name full name together with gpa and enrollment date. Then selected only students whose gpa is 3.7 or above and ordered them by gpa in descending order to appear in the view
