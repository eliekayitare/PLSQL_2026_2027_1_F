Name: MUGISHA Ismael  
ID: 20251SEN180


Assignment 4

This project is about developing a Registrar Module using Oracle PL/SQL for AUCA. The main purpose is to manage student course registration, 
check enrollment requirements, record scores, assign grades, and calculate student GPAs. The project uses the existing university database tables, 
including STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS.

The assignment is organized into five SQL files. The first file contains the database setup and baseline queries,
the second contains functions, and the third contains procedures. The fourth file focuses on batch processing and course reports, 
while the fifth contains registration-day testing. During implementation, I worked on business rules such as preventing duplicate enrollments, 
checking student status and course capacity, validating GPA requirements, rounding scores, calculating grades, and recording actions in the audit log.

Testing was performed to make sure the functions and procedures worked correctly. 
All seven enrollment scenarios and four score scenarios produced the expected results. The GPA recalculations also matched the expected values, 
and the course reports displayed the correct information. Finally, all 12 assignment functions and procedures were VALID. After the final rollback, 
the database returned to its original state with 75 enrollments and zero registrar log records.
