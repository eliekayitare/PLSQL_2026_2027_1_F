This repository contains the SQL for Sections A-F of Assignment 1 (filtering, aggregation, joins, subqueries, DDL/DML, and a window function), plus the written report. This README explains how to get the SQL file and run it.

Prerequisites
Oracle Database with the XEPDB1 pluggable database running
Oracle SQL Developer installed
Git installed (only needed if you are cloning the repository)
The lecturer-provided schema loaded in XEPDB1 (the tables the queries use: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS)
The username and password for the schema account
Step 1: Get the SQL file

Option A - Clone the repository and switch to the branch

bash
git clone <repository-url>
cd <repository-folder>
git checkout [your-branch-name]

Option B - Download it

Open the repository on the hosting site (e.g. GitHub).
Switch to the branch [your-branch-name].
Click the SQL file, then choose Download raw file (or Code > Download ZIP and extract it).
Step 2: Connect to the database in SQL Developer
Open Oracle SQL Developer.
In the Connections panel, click the green + (New Connection).
Fill in the connection details:
Name: any name, e.g. XEPDB1_Assignment1
Username / Password: your schema credentials
Hostname: localhost (or your server's address)
Port: 1521
Service name: XEPDB1 (select Service name, not SID)
Click Test. When the status shows Success, click Connect.
Step 3: Open the SQL file
Go to File > Open.
Browse to the downloaded or cloned SQL file and open it.
When SQL Developer asks which connection to use, choose the one you created in Step 2.
Step 4: Run the script

To run everything at once

Click Run Script (the page icon with a green arrow) or press F5.
Check the Script Output tab for messages.

To run one query at a time (recommended for reviewing results)

Click inside a query and press Ctrl + Enter. Results appear in the Query Result tab.
Use this for the SELECT queries in Sections A-D and F.
Step 5: Check the results

The results recorded in the report were:

Query	Expected result
A1	25 rows, highest GPA first
A2	5 courses
A4	25 rows
B1	5 departments
B2	15 courses
B3	5 courses
B4	50 students
B5	Highest 3.9, lowest 2.7, average 3.39
C1	75 enrollments
C2	15 courses
C3	40 employees
C4	0 rows
C5	6 departments
D1	10 students
D2	9 courses
D3	6 employees
D4	0 rows
E1	Table STUDENTS altered.
E2	4 rows updated
E3	Preview returns 5 rows, then 5 rows deleted
E4	honor_roll view returns 17 rows
F1	50 rows ranked within each enrollment-date cohort
Important notes before you run it
Section E changes the database. E1 alters the STUDENTS table, E2 updates salaries, E3 deletes rows, and E4 creates a view.
Do not run Section E twice on the same schema. Running E1 again will fail because advisor_id already exists. Running E2 again will raise salaries by another 5%. Running E3 again will find no rows to delete, because they are already gone. Because of this, later re-runs of some queries may return different numbers from the table above.
Run E3's preview SELECT first. Confirm it shows the rows you expect before running the DELETE.
If a table or column is not found, check that you are connected to the correct schema in XEPDB1.

If you make a mistake in the DML statements, use ROLLBACK; before committing. Once you COMMIT, the change is permanent.
Troubleshooting
Problem	What to try
ORA-12514 or the connection cannot be made	Confirm the service name is XEPDB1, the listener is running, and port 1521 is correct.
ORA-01017: invalid username/password	Re-enter the credentials for the schema account.
ORA-00942: table or view does not exist	You are connected to the wrong schema, or the lecturer-provided tables have not been loaded.
ORA-01430: column being added already exists	E1 has already been ru