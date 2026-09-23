# ASSIGNMENT 1   
Names: IRIBAGIZA Benitha Laura        
Student id: 29594   

## Introduction   
This assignment helped to practice sql queries like querying, joining, aggregating, filtering and manipulating relational data. I worked with students, courses, enrollments, employees and departments table.   
I tested the queries to make sure that they executed without errors and produces results that matched the requirements of each question. I corrected the queries and reran them when they got errors.   
I used Oracle Database 21cXE, lecturer as the database connection, the container was XEPDB1.    
## Testing process   
### Section A     
#### A1 - Selecting students with GPA>=3.5 ORDERED in descending GPA   
To select students with a higher GPA than 3.5 I used where and to order them I used ORDER BY and desc for ordering in descending order   
#### A2 Selecting the course name, course code and instructor of all courses in computer science that has 4 credits    
I used keyword and in order to select the names, code and instructor which have both computer science and 4 credits which means both the conditions must be satisfied    
#### A3 Using case condition I created a report of students that shows Honors Good and Probation in Standing column   
Used concatination to have full name that consists of first and last name. used case when with a condition then statement for example when gpa>=3.7 then 'Honors'    
#### A4 Selecting students name and their enrollment date whose emails have the domain of %email.com and enrolled after 1-Jan-2024 ordered by enrollment date in ascending   
I used concatination to have one full name column to combine first name and last name then used like keyword to specify how the email domain is used and so that both conditions be true for the student to be selected and used order by and asc to arrange in ascending order of enrollment date   

### Section B   
#### B1  showing the department name and the average salary of every department rounded to 2 decimal places and ordered in descending   
I used left join to ensure departments without employees are included, used AVG() to calculate mean salary and round inside to round it to 2 decimal places. Used group by to group them by department name and arranged them in descending order using Order by    
#### B2 Showing each course's course name and how many students are enrolled in it  including courses with zero enrollments. Order enrollment number in descending
I used left join to include courses with zero enrollments as well  used count to count the number of students in each course. Group by to arrange them according to their courses and ordered the number or count of students from highest to lowest.    
#### B3 Listing courses that have five courses and above using HAVING    
Here I used inner join (JOIN) in order to remove any courses that had zero enrollments. I used having count(e.student_id)>5 so that the number of students are first counted and if they are more than 5 then they are kept.    
#### B4 Showing names and average score of student across their enrollments, but, only students with at least one enrollment.    
I used concatination to have full names from first and last name, Joined to enrollment e to match students with their courses. Round to round the mean to one decimal place and having(e.score)>0 to make sure there are no null values.    
#### B5 Highest,lowest and average gpa of students across their enrollments    
I used MAX to get the highest GPA, MIN to get the lowest GPA and AVG to get average. But before avg I made sure to include round to be able to round the average to one decimal place.    
### SECTION C    
#### C1 Using an inner join to get student fullname, course name and grade for all enrollments    
I used two inner joins. The first to join to connect students to their enrollments with matching ids and the second join to get enrollment record corresponding to courses.    
#### C2 Every course with it's departments budget including those with no matching department    
I used left join to ensure that every course will appear even if it doesn't have a department.    
#### C3 listing every employees name next to their manager's name    
I used left join to perform a self join to have manager and employee. Used NVL2 to ensure that employees with no manager will display no manager.    
#### C4 Listing all students who have no enrollments at all    
I used left join in order to have students with no enrollments included and used where to get students who have null from the outer join.    
#### C5 List of every department, with the name of the manager and the employees in the department.    
Used 2 Joins as well. One for matching departments and their managers where manager id and employee id are the same. And another join to math staff members with their departments.    
### SECTION D
#### D1 Listing students enrolled in PL/SQL using subquery    
I used nested subqueries to get the course id of C202 then get the student id from those enrolled in it then the names of the owners of those student ids.    
#### D2 Listing every course whose average enrollment score is above the overall average score    
I used a correlated subquery to calculate the average score of every course then compare it with the average score of all enrollments in general and if it's greater then it is kept.     
#### D3 Employees with the highest salary in their department     
The outer query helps to pass through every employee checking whether the salary is equal to what is in the correlated subquery which is the calculated high salary in the department specific to the emploeyee.     
#### D4 Listing names of courses that have never had a single enrollment using IN     
The inner query makes sure the course
-id is not null and find the course id that is not in enrollments.   
### Section E    
#### E1 Adding a new column advisor id to the students table referencing employee id    
used alter to modify the table, add to declare the new column and references to create it as a foreign key     
#### E2 Raising the salary of engineering employees to 5%     
Used update to modify, set to be able to change and have the new salary and where to specifically chose what department.    
#### E3 Removing all enrollments with active status and a grade of C and score below 73    
I first selected to confirm the rows that would be affected they were 5. then used delete to delete them and where to specify them.    
#### E4 Creating a view called that shows students with a gpa above 3.7 ordered by ga in descending.    
Used Create view to create a view, where to specify and order by to arrange in descending order. Then I selected from honor roll to verify it was created. 
### Section F     
### We were required to use a window function to rank students by GPA within their enrollment cohort.    
I used DENSE_RANK() to calculate row's position order within a group hence why I grouped using enrollment date which also determines the students cohort.   

### Challenges    
Some of the challenges I met included spelling mistakes where instead of writing inner join I wrote iner join.    
I also met a challenge on question C3 where 'No manager' was not displaying and later I found out the good way to do it is by using NVL2    
Also in D4 I added where course_id IS NOT NULL just in case there was a NULL value because NOT IN could have failed and reurn zero rows





