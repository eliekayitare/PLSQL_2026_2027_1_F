Oracle Database Project

About the project

This is my database project for the Database Development with PL/SQL course.

I used Oracle Database and Oracle SQL Developer to create the database, add the sample data, and work on the SQL questions from the assignment.

The main tables in the project are:

STUDENTS

COURSES

ENROLLMENTS

EMPLOYEES

DEPARTMENTS

I also used sequences, primary keys, foreign keys, joins, subqueries, aggregate functions, a view, and a window function.

What is needed

To use this project, you need:

Oracle Database

Oracle SQL Developer

A database user that can create tables and run SQL commands

How to start

First, connect to the database using Oracle SQL Developer.

Open a new SQL Workspace and run the database setup SQL file first. This creates the tables and inserts the sample data.

After that, I normally check if the tables were created by running:

SELECT table_name
FROM user_tables
ORDER BY table_name;

The tables should include:

COURSES
DEPARTMENTS
EMPLOYEES
ENROLLMENTS
STUDENTS

Checking the data

I used these queries to check the number of records:

SELECT COUNT(*) FROM students;
SELECT COUNT(*) FROM courses;
SELECT COUNT(*) FROM enrollments;
SELECT COUNT(*) FROM employees;
SELECT COUNT(*) FROM departments;

The database guide I worked from contains 50 students, 15 courses, 40 employees, 6 departments, and the enrollment data.

SQL questions

The assignment is divided into different sections.

A : A1 to A4 mainly deal with selecting and filtering data.

They include:

Finding students with a GPA of 3.5 or higher

Finding four-credit Computer Science courses

Using CASE to classify students according to GPA

Finding students using their email and enrollment date

B : B1 to B5 use aggregate functions and grouping.

I worked with:

Average salary by department

Number of enrollments for each course

Courses with more than five enrollments

Average score for students

Highest, lowest, and average GPA

C : C1 to C5 use joins.

These queries connect students, courses, enrollments, employees, and departments to get information from more than one table.

There is also a self join in C3 to show employees and their managers.

D : D1 to D4 use subqueries.

For example, D1 finds students taking PL/SQL Programming without directly joining the student and course tables.

D2 and D3 use correlated subqueries, and D4 checks for courses that have not been enrolled in.

E : E1 to E4 change or add things to the database.

E1 adds the advisor relationship to STUDENTS.

E2 increases the salary of Engineering employees by 5%.

E3 first checks the records that need to be deleted and then deletes the matching active C-grade enrollments with a score below 73.

E4 creates the HONOR_ROLL view for students with a GPA of 3.7 or higher.

F : F1 is the bonus question.

I used the RANK() window function to rank students by GPA within each enrollment date.

About E1

One problem I got while working on E1 was:

ORA-02275: such a referential constraint already exists in the table

This happened because the foreign key had already been created in the database.

So before creating the constraint again, I can check it with:

SELECT constraint_name, constraint_type
FROM user_constraints
WHERE table_name = 'STUDENTS'
AND constraint_type = 'R';

If the foreign key is already there, I don't need to create it again.

E2 and E3

These two queries change the data, so I check the results before making the final change.

For E2:

SELECT employee_id, first_name, last_name, department, salary
FROM employees
WHERE department = 'Engineering';

For E3, I first run:

SELECT *
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;

After checking the records, I can run the DELETE query from the assignment.

Checking the honor roll

After creating the view, I can check it using:

SELECT *
FROM honor_roll
ORDER BY gpa DESC;

Checking F1

The ranking query can be tested with:

SELECT first_name || ' ' || last_name AS student_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;

If someone is using my branch

If the project is on GitHub, clone the repository first:

git clone <https://github.com/eliekayitare/PLSQL_2026_2027_1_F>
cd <C:\Users\manzi\PLSQL_2026_2027_1_F\Assignment1>

If the branch already exists locally:

git checkout <git checkout -b 20251SEN186_munyurangabo_manzi_sonny_assignment1>
git pull

After getting the project, open the SQL files in Oracle SQL Developer.

I recommend running the database setup first before running the assignment queries.

My project folder

A simple way I can organise the project is:

project/
        Assignment1/
                    20251SEN186_munyurangabo_manzi_sonny_assignment1.pdf
                     20251SEN186_munyurangabo_manzi_sonny_assignment1.sql
                     readme.md

Some common problems

If Oracle says that an object already exists, I first check whether I already created it before running the same command again.

If I get an error saying that a table does not exist, I check that I am connected to the correct Oracle user/schema.

For changes such as UPDATE or DELETE, I use:

COMMIT;

when I am ready to save the changes.

Final check

Before I consider the project finished, I check that all the tables are there and that the queries run without errors.

I also check the HONOR_ROLL view and the F1 ranking query.

That is basically how I set up and use this database project.
