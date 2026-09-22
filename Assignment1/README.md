# Assignment 1 – SQL Query Testing Report

*Student ID:* 29208  
*Student Name:* Quesie Uwase  
*Branch:* 29208_quesie_uwase_assignment1  
*SQL File:* 29208_Quesie_Uwase_Assignment1.sql

## Testing Environment

I used Oracle Database XE 21c and Oracle SQL Developer to work with the
assignment database. The SQL file was organized into Sections A through F,
covering filtering, aggregation, joins, subqueries, DDL/DML operations,
and an analytic function.

## Section A – Filtering, Sorting, and Expressions

### A1 – Students with GPA >= 3.5
I used a WHERE condition to select students whose GPA is at least 3.5.
The result displays first name, last name, and email, with students ordered
from the highest GPA to the lowest.

### A2 – Computer Science courses with 4 credits
I filtered the COURSES table using both department and credit conditions.
The result is limited to Computer Science courses carrying four credits and
displays the course name, course code, and instructor.

### A3 – Student standing
I used a CASE expression to classify students according to GPA:
- GPA >= 3.7: Honors
- GPA >= 3.0: Good
- GPA below 3.0: Probation

The first and last names are concatenated to display each student's full name.

### A4 – Email domain and enrollment date
I filtered students whose email address ends in @email.com and whose
enrollment date is on or after 01-JAN-2024. The result is ordered by
enrollment date.

## Section B – Aggregation and Grouping

### B1 – Average salary by department
I joined DEPARTMENTS and EMPLOYEES and calculated the average salary for
each department using AVG. ROUND was used to display the average to two
decimal places, and the departments are ordered from highest to lowest
average salary.

### B2 – Enrollment count by course
I used a LEFT JOIN so that courses with no enrollments can still appear.
COUNT(enrollment_id) calculates the number of enrollments for each course.

### B3 – Courses with more than five enrollments
I grouped enrollments by course and used HAVING COUNT(enrollment_id) > 5
to retain only courses with more than five enrollments.

### B4 – Average score by student
I calculated each student's average non-NULL score. Students without a
non-NULL score are excluded, and the average is rounded to one decimal place.

### B5 – GPA statistics
I used MAX, MIN, and AVG to produce the highest GPA, lowest GPA, and average
GPA in one result row.

## Section C – Joins

### C1 – Student enrollment details
I joined ENROLLMENTS, STUDENTS, and COURSES to display the student name,
course name, and grade for each enrollment.

### C2 – Course and department budget
I used a LEFT JOIN between COURSES and DEPARTMENTS. This allows courses to
remain in the result even when there is no matching department.

### C3 – Employees and managers
I performed a self-join on EMPLOYEES to associate employees with their
managers. NVL displays "No Manager" when an employee does not have a manager.

### C4 – Students without enrollments
I used a LEFT JOIN followed by IS NULL to identify students who have no
matching records in ENROLLMENTS.

### C5 – Department manager and employee count
I joined DEPARTMENTS to EMPLOYEES to show each department, its manager,
and the number of employees belonging to it.

## Section D – Subqueries

### D1 – Students enrolled in CS202
I used a subquery to identify student IDs associated with course code CS202.
The outer query then returns the corresponding student names.

### D2 – Courses performing above the overall average
I compared the average score for each course with the overall average score
across ENROLLMENTS. Only courses whose average is greater than the overall
average are returned.

### D3 – Highest-paid employee by department
I used a correlated subquery to determine the maximum salary within each
employee's department. Employees whose salary equals that departmental
maximum are returned.

### D4 – Courses with no enrollments
I used NOT IN to identify course IDs that do not occur in ENROLLMENTS,
thereby identifying courses that have never had an enrollment.

## Section E – DDL and DML

### E1 – Student advisor
I added an ADVISOR_ID column to STUDENTS and created a foreign-key constraint
referencing EMPLOYEES(EMPLOYEE_ID).

### E2 – Engineering salary adjustment
I used UPDATE to increase the salary of Engineering employees by 5%, followed
by COMMIT to save the changes.

### E3 – Enrollment deletion
Before deleting records, I included a SELECT statement to preview active
enrollments with grade C and a score below 73. The DELETE statement uses the
same conditions, followed by COMMIT.

### E4 – Honor roll view
I created the HONOR_ROLL view for students with GPA >= 3.7. It displays full
name, GPA, and enrollment date and orders qualifying students by GPA
descending. I included a SELECT statement to verify the view.

## Section F – Analytic Function

### F1 – GPA ranking
I used the RANK analytic function to rank students by GPA within each
enrollment-date cohort. PARTITION BY separates students according to
enrollment date, while ORDER BY GPA DESC gives the highest GPA rank 1
within each cohort.

## Final Verification

I reviewed the SQL script section by section and checked that each query
addresses its stated requirement. The assignment includes filtering and
sorting, CASE expressions, aggregate functions, GROUP BY and HAVING,
inner and outer joins, a self-join, subqueries, DDL and DML statements,
a view, and an analytic ranking function.