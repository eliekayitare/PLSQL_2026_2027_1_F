

Names: Uwamariya Henriette

ID: 29585

Branch Name: 29585_Henriette_Uwamariya_assignment1

Database System:Oracle Database 21c XE (‘XEPDB1’)


1.About My Project

For this assignment I worked on the SQL exercises from Section A to Section F. 
The main tables I worked with were:
* STUDENTS
* COURSES
* ENROLLMENTS
* EMPLOYEES
* DEPARTMENTS

 2. How I Set Up My Environment

Step 1: Oracle Database 21c XE

First, I installed Oracle Database 21c Express Edition (XE) on my computer. During the installation, I created the password that I later used to connect to the database.
After the installation was completed successfully, I had my Oracle database ready to use.

Step 2:  Oracle SQL Developer
After installing Oracle XE, I installed Oracle SQL Developer so that I could work with my database and run my SQL queries.
In SQL Developer, I created a new database connection. I entered the required connection information, including:
•	Username: LECTURER
•	Password: AUCA2025
•	Service Name: XEPDB1
I then tested the connection, and it connected successfully.

Step 3: Creating and Inserting the Tables
After connecting successfully in SQL Developer, I created and inserted the required tables and data for the assignment.
The tables I used were:
-STUDENTS
-COURSES
-ENROLLMENTS
-EMPLOYEES
-DEPARTMENTS
I also checked the tables in SQL Developer to make sure the data had been inserted correctly before starting the assignment queries.


 ii.Visual Studio Code

I used Visual Studio Code to write my SQL queries and organize my assignment files. I also used the Run option in VS Code to test my queries.
I could run one query at a time when I wanted to check a specific question. I could also run the whole SQL script when I wanted to test all the sections together.
After running the queries, I checked the results to make sure they were correct and matched what I expected.
My main SQL file is:”29585_Henriette_Uwamariya_assignment1.sql”

iv. Git and GitHub

I cloned the class repository. Created my own branch: “29585_Henriette_Uwamariya_assignment1”
saved my work using Git commits and added commit messages to show the progress I made. After completing my work, I pushed my branch to GitHub


3.Files in My Assignment Folder

My ‘Assignment1’folder contains the following files:

29585_Henriette_Uwamariya_assignment1.sql
29585_Henriette_Uwamariya_assignment1.pdf
README.md



4.File Description


29585_Henriette_Uwamariya_assignment1.sql – Contains all my SQL queries and comments for Sections A to F.
29585_Henriette_Uwamariya_assignment1.pdf – Contains my assignment report 

README.md – Contains information about my project, setup creating and inserting the table and summary of my SQL work.



 5.Summary of My SQL Work

 Section A – Filtering, Sorting and Expressions

In Section A, I used 
* WHERE
* ORDER BY
* AND
* CASE 
* LIKE


Section B – Aggregation and Grouping

In Section B, I worked with functions such as:
* AVG ()
* COUNT ()
* MAX ()
* MIN ()
* GROUP BY
* HAVING
* LEFT JOIN



Section C – Joins

In Section C, I practiced types of joins.

I used:

* ‘INNER JOIN to connect records.
* ‘LEFT JOIN’ to keep records when there was no matching record.
* A self-join to connect employees with their managers.
* ‘NVL()’to display `No Manager` when there was no manager.


Section D – Subqueries

Single-row, multi-row, and correlated subqueries,NOT IN



Section E – Data Definition and Manipulation


In Section E, 
I used:
* ‘ALTER TABLE’ to add a column and a foreign key.
* ‘UPDATE’ to increase salaries.
* ‘DELETE’ after checking the records
* ‘CREATE OR REPLACE VIEW’ to create the ‘honor_roll’ view.


 Section F – Bonus


For the bonus question I used the ‘DENSE_RANK()’ window function.
DENSE_RANK() OVER (
PARTITION BY enrollment_date
ORDER BY gpa DESC
)



