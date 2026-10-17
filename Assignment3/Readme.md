## Database Development with PL/SQL ASSIGNMENT 3
### Assignment 3 about Cursors and Advanced Data Processing

This folder contains the submission for Assignment 3 for
- Niyokwizigirwa Carmel 29559
- Ineza Ange Promise 29803
- The assignment is focusing on implicit cursors, explicit cursors, cursor attribu tes, cursor parameters, cursor variables (`SYS_REFCURSOR`), `FOR UPDATE` with `WHERE CURRENT OF`, and advanced data processing anonymous blocks 

### Execution Instructions & Environment Setup
1. Database Connection: We connect our Oracle Database instance (`XEPDB1`) as the ‘lecturer’ user. Verify that the core tables (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS`) are populated with the standard lab dataset (50 students, 15 courses, 75 enrollments, 40 employees, 6 departments).

2. Running the Script: We opened our .sql script in the Visual Studio Code with Oracle developer extension and execute the tasks. Note that tasks modifying data (B1, B2, and F1) automatically conclude with a ROLLBACK statement to preserve the pristine database state for subsequent tasks. To maintain data integrity and consistency throughout the evaluation process, tasks B1, B2, and F1 are designed to execute within managed transactional boundaries that automatically conclude with a ROLLBACK statement. Because these specific tasks involve data-modifying operations such as insertions, updates, or deletions. The transaction rollback ensures that any temporary modifications are immediately discarded. This design pattern preserves the pristine baseline state of the database, effectively preventing test pollution or cross-task interference. As a result, each evaluation step operates independently against a clean, predictable environment without requiring manual database re-seeding between tests.

### Task-Specific Analysis & README Answers
#### Task A1: Graded Student Rankings (Plain SQL)
•	Query Summary: Lists every student with at least one graded enrollment, showing full name, number of graded courses, rounded average score, highest score, and a rank assigned via RANK(). The number of students returned are 28 students.

#### Task A2: PL/SQL Fundamentals Fill Rate Analysis
The Chapter 2 approach utilizes a numeric FOR loop iterating from course ID 101 to 115, where a separate SELECT INTO statement is executed independently inside each iteration. Because the database engine executes a distinct dynamic query for every single loop cycle rather than fetching a unified dataset in one batch, it incurs 15 individual context switches and round-trips against the database schema. An explicit cursor or a cursor FOR loop joining courses and enrollments would handle this work much more efficiently by retrieving the required dataset in a single optimized execution context.

### Conclusion

This project wos fully done by us '29559_29803_Assignment3' respecting the work intergrity. we did no direct commits,pushes, or pull requests to the main branch. 