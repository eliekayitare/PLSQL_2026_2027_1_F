Name: Melissa Fred
Student ID: 20251sen184

What is in this folder

- 20251sen184_melissa_fred_assignment1.sql - all the queries, labeled A1 to F1
- 20251sen184_melissa_fred_assignment1.pdf - the report
- README.md - this file

 Requirements

- Oracle Database XE with the XEPDB1 pluggable database running
- The `lecturer` user with the STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES and DEPARTMENTS tables already created and filled (from the install/config guide)
- SQL*Plus, SQL Developer or SQLcl

Steps to run the queries

1. Clone the class repository and switch to my branch:
   git clone <class-repo-url>
   cd <repo-folder>
   git checkout 20251sen184_melissa_fred_assignment1

2. Go into the Assignment1 folder.

3. Connect to the database as the lecturer user:

   sqlplus lecturer/<your_password>@localhost:1521/XEPDB1

   In SQL Developer, create a connection with user `lecturer`, host `localhost`, port `1521` and service name `XEPDB1`.

4. Check the tables exist and note the column names:

   DESC students
   DESC courses
   DESC enrollments
   DESC employees
   DESC departments

5. Run the whole file:

   @20251sen184_melissa_fred_assignment1.sql

   Or open it in SQL Developer and run the queries one at a time. This is better, because you can check the output of each query against its label (A1, A2, and so on).

