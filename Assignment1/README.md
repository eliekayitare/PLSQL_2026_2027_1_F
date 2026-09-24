# Assignment 1 – SQL Mastery

## Student Information

* **Student ID:** 28954
* **Course:** INSY 8311 – Database Development with PL/SQL
* **Assignment:** Assignment 1 
* **Database:** Oracle XEPDB1

## Introduction

This assignment was completed using SQL in the Oracle XEPDB1 database. The main purpose was to practice different SQL operations such as filtering, sorting, expressions, aggregation, grouping, joins, subqueries, and data manipulation.

The queries were written and tested using the tables provided in the database: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS.

## Section A – Filtering, Sorting, and Expressions

### A1

I selected students with a GPA of 3.5 or higher and ordered them from the highest GPA to the lowest GPA.

### A2

I selected courses from the Computer Science department that have 4 credits.

### A3

I used a CASE expression to classify students according to their GPA as Honors, Good, or Probation.

### A4

I selected students whose email address uses the `email.com` domain and whose enrollment date is on or after January 1, 2024.

## Section B – Aggregation and Grouping

### B1

I used `AVG()` and `ROUND()` to calculate the average salary for each department and ordered the departments by average salary.

### B2

I used a `LEFT JOIN` and `COUNT()` to count the number of enrollments for each course, including courses with no enrollments.

### B3

I used `GROUP BY` and `HAVING` to find courses with more than five enrollments.

### B4

I calculated the average enrollment score for each student and rounded the result to one decimal place.

### B5

I used `MAX()`, `MIN()`, and `AVG()` to find the highest, lowest, and average GPA among the students.

## Section C – Joins

### C1

I used INNER JOIN to connect the STUDENTS, ENROLLMENTS, and COURSES tables and display the student's full name, course name, and grade.

### C2

I used LEFT JOIN to display every course together with the budget of the department offering it. This also allows courses without a matching department to be displayed.

### C3

I used a self-join on the EMPLOYEES table to display each employee together with their manager. `NVL()` was used to display `No Manager` when an employee does not have a manager.

### C4

I used a LEFT JOIN to find students who do not have any enrollment records.

### C5

I used LEFT JOINs to display each department, its manager, and the number of employees in that department.

## Section D – Subqueries

### D1

I used a subquery to find students enrolled in PL/SQL Programming, course code CS202.

### D2

I used a correlated subquery to find courses whose average enrollment score is higher than the overall average score.

### D3

I used a correlated subquery to find employees with the highest salary within their own department.

### D4

I used `NOT IN` with a subquery to find courses that have never had an enrollment.

## Section E – Data Definition and Manipulation

### E1

I used `ALTER TABLE` to add an `advisor_id` column to the STUDENTS table and created a foreign key referencing `EMPLOYEES(employee_id)`.

### E2

I used `UPDATE` to increase the salary of every employee in the Engineering department by 5%.

### E3

Before deleting data, I used a SELECT statement with the same conditions as the DELETE statement to check which records would be affected. I then used DELETE to remove the required enrollment records.

### E4

I created the `honor_roll` view containing students with a GPA of 3.7 or above. I then used `SELECT * FROM honor_roll` to check the view.

## Section F – Bonus

### F1

I used the `RANK()` window function to rank students by GPA within each enrollment-date cohort.

`PARTITION BY enrollment_date` creates a separate ranking for each enrollment date, while `ORDER BY gpa DESC` ranks students from the highest GPA to the lowest.

## Testing Process

I tested the SQL statements in Oracle using the XEPDB1 database and the lecturer user. I ran the queries section by section and checked the output returned by Oracle.

For the SELECT queries, I checked that the filtering, sorting, grouping, joins, and conditions matched the requirements of each task.

For the data manipulation tasks, I checked the relevant data before making changes. For the DELETE task, I first used a SELECT statement to identify the records that would be affected before executing the DELETE statement.

## Challenges and Lessons Learned

This assignment helped me understand how different SQL techniques can be used to retrieve and manipulate relational data.

I practiced using filtering conditions, CASE expressions, aggregate functions, GROUP BY, HAVING, different types of joins, subqueries, and window functions.

I also learned the importance of checking data before using UPDATE or DELETE statements.

## Conclusion

This assignment strengthened my understanding of SQL and helped me prepare for working with PL/SQL. Testing the queries directly in Oracle helped me understand how SQL statements interact with the different tables in the database.
