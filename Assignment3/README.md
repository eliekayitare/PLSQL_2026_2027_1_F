Assignment 3 - How to run this

Names: Ishimwe Ghislain (20251SEN170) and Munyurangabo Manzi Sonny (20251SEN186)
INSY 8311 - Database Development with PL/SQL

This folder has 3 things in it, the .sql file with all our queries and blocks, this README, and a pdf report. The pdf has the screenshots of every output plus our approach, what we learned and the challenges we had. If you want to run the .sql yourself, here are the steps.

What you need before running anything

You need Oracle Database XE running and SQL Developer connected to it. You also need the same 5 tables from the install guide (students, courses, enrollments, employees, departments) inside the lecturer user in the XEPDB1 database, with the original data, so 50 students, 15 courses, 75 enrollments, 40 employees and 6 departments. If your data was changed before, for example by an old assignment that ran COMMIT after an update or delete, some outputs will be different from ours.

Steps to run the sql file

1. Open SQL Developer and connect as lecturer, with hostname localhost, port 1521 and service name XEPDB1 (service name, not SID).
2. Open a new SQL Worksheet on that connection.
3. Open the .sql file with File then Open, or just copy the blocks you want into the worksheet.
4. The file starts with set serveroutput on. Run that first, otherwise the dbms_output lines will not show anything.
5. Every task starts with a comment header (TASK A1, TASK A2 and so on), so go one task at a time and read the comments above the code before running it.
6. Run each PL/SQL block as a script with F5 (or the run script button), not with F9. The blocks end with a / and F9 can stop at the wrong place. Task A1 is plain sql so Ctrl+Enter also works for it.
7. The output shows in the Script Output tab at the bottom.

Things to know before running

Tasks B1, B2 and F1 change data (an update, a delete and another update), but each one ends with ROLLBACK so nothing stays changed. The data is exactly the same after running them. If you replace the ROLLBACK with COMMIT the changes would become permanent and later tasks will give different results.

Task B2 is in the file two times, once with course 999 (nothing is deleted) and once with course 105 (a real enrollment is deleted), because the task asks for both runs.

Task E1 is in the file four times, once for each report type (HONOURS, PROBATION, NEW_INTAKE) and once with a wrong value (XYZ) to show the Unknown report type message. It is the same block each time, only the v_report line changes.

A1 answer: how many students the query returned

Our A1 query returned 28 students (the students with at least one graded enrollment and an average score of 85 or above).

A2 answer: why the approach runs one query per course

In A2 the loop asks the database a new question on every pass, one select into to get the course details and another one to count its enrollments, so for 15 courses that is 30 separate trips to the database. A cursor would do the same work better, for example a cursor FOR loop over one query that joins courses to enrollments and groups by course, because the database answers it once and the loop only reads the rows, with no query inside the loop.
