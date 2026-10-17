PL/SQL Assignment 2
Project Overview
This project contains PL/SQL work completed using Oracle Database 21c XE. The instructions below explain the software needed, how to connect to the database, and how to execute the SQL script to check each task's output.

Group Members :

UWASE CATHY 29078
MANIRARORA IZABAYO REMY 28949

Software and Database Setup:

Make sure the following are available before running the assignment:

Oracle Database 21c Express Edition (XE)
The XEPDB1 pluggable database
One of the following SQL tools:
Visual Studio Code with the Oracle Developer Tools for VS Code extension
Oracle SQL Developer (desktop application)
Database Connection
Use the following settings when creating a connection:

Setting Value

Host localhost Port 1521 Service name XEPDB1 Username lecturer Password Use the password provided for your class database

Keep passwords out of shared repositories. Enter the database password directly in your SQL client when you create or edit the connection.

Executing the SQL Script
Before running any statements, connect to XEPDB1 with the lecturer account and open the assignment's .sql file.

Method 1: Visual Studio Code
Open the assignment folder in VS Code.
Confirm that the Oracle extension is installed and the connection to XEPDB1 is active.
Open the SQL script for this assignment.
Select the statement or block you want to test.
Press Ctrl + Enter on Windows or Linux, or Cmd + Enter on macOS.
Review the output in the results panel and check for any errors.


Method 2: Oracle SQL Developer
Start SQL Developer and connect using the saved profile for lecturer on XEPDB1.
Open the assignment's SQL file.
To test one statement, place the cursor in it or select the relevant SQL block, then press Ctrl + Enter.
To run the file as a script, press F5.
Check the Script Output or query results to confirm that the statements ran as expected.
Note: Use the actual .sql filename and folder in your project. Update the path above if your file is stored somewhere else.

Task A2: Explanation of the Loop Approach
The loop processes the course records one at a time. During each iteration, one SELECT statement retrieves the details of a course from COURSES, and another statement counts the related records in ENROLLMENTS. Therefore, the program runs separate queries repeatedly instead of obtaining the information in one combined operation.

For a larger number of courses, this approach can require extra SQL executions and switching between the PL/SQL engine and the SQL engine. A query that joins the course data with enrollment data and groups the results can calculate the enrollment count for all courses together. This can make the code shorter and may improve efficiency.

Verification Checklist
Connected to the correct service, XEPDB1.
Opened the correct assignment SQL file.
Executed each task and reviewed its output.
Checked error messages and corrected any issues.
Confirmed that the script filename and task labels match the submitted assignment.
Submission
Submit the SQL script together with this README if required by the lecturer. Make sure the script runs under the intended database account and that the outputs included in the report correspond to the final version of the code.