Assignment 4 (Project): The AUCA Registrar Module – Procedures and Functions

Name :SHEJA SANDRA 29549

Branch :29549_sheja_sandra_assignment4

Files
01_setup_and_baseline.sql -- Phase 0
 02_functions.sql
 03_procedures.sql 
 04_batch_and_reports.sql 
 05_registration_day_test.sql
 README.md
 29549_sheja_sandra_assignment4.pdf

Prerequisites
- Oracle XE, XEPDB1, user `lecturer`
- Tables STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS loaded with the lab data

Description of the project
It focuses on creating a Registrar Module with Oracle PL/SQL. The module oversees student enrollments, course capacities, scores, letter grades, and GPA calculations.
Its objective is to implement the university's business regulations and document significant changes in the REGISTRAR_LOG table.

 How to run
1.You connect to the environment SQL Developer in the schema called lecturer  in a database called XEPDB1 
2. to run click f5 or the green triangle like icon
3.Run each of the following individually according to their order
01_setup_and_baseline.sql -- Phase 0
 02_functions.sql
 03_procedures.sql 
 04_batch_and_reports.sql 
 05_registration_day_test.sql

Design decisions made and lessons learnt
1.why a function returns VARCHAR2 instead of BOOLEAN
We used varchar2 because oracle pl/sql does not support Boolean  as a return value and varchar2 can allow the return of readable messages like true, false, yes

2.Why are COMMIT and ROLLBACK not included inside the procedures?
By leaving them outside the procedures, the user or calling program can decide whether to save or undo the changes depending on the situation which also follows R9 in the assignment
3.what would happen if you tried to use a BOOLEAN function in a SELECT statement.
it will raise errors
4.compare the numbers in phase3 with your Phase 0 GPA check 
i compared phase 3 and phase 0 to see if results are consistent or they were affected

Creating and calling stored functions.
Using IN, OUT and IN OUT parameters.
Using procedures to manage database operations.
positional and name notations and what they do


PDF report

For EACH task below:
  1. Code (pasted from the .sql file)
  2. Screenshot of the output
  3.completed Actual result column of the test table in Phase 4

conclusion 
i learnt how to create and use functions and procedures, work with different parameter modes, how to apply the rules and the importance of having them and i got to gain practical experience of how to develop database systems

