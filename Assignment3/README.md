## ASSIGNMENT 3:CURSORS AND ADVANCED DATA PROCESSING    
### Names:IRIBAGIZA Benitha Laura Id: 29594     
### Names: UMULISA RUGIRA Cynthia   Id:29581     
### Branch:29594_29581_Assignment3     
### DATABASE DEVELOPMENT WITH PL/SQL     
     
#### THe assignment is about     
The Recap of SQL ranking and PL/SQL loops without cursors.
Implicit cursors and their attributes (SQL%ROWCOUNT, SQL%FOUND, SQL%NOTFOUND).
Explicit cursors with OPEN, FETCH, and CLOSE statements.
%ROWTYPE records and cursor attributes like %ISOPEN.
Cursor FOR loops and parameters.
Cursor variables (SYS_REFCURSOR) for multiple reports.
FOR UPDATE and WHERE CURRENT OF for row-level locking.     
#### How to run the sql file     
Open your dedicated assignment SQL file.
Make sure the correct database connection is selected.
Run SET SERVEROUTPUT ON; first, otherwise the PL/SQL blocks will not show any output.
Run the queries and blocks individually or run the complete script. Each PL/SQL block ends with a forward slash (/).
Check the output after each section.     

### Section A:
#### Task A1 (SQL Query):
We used plain sql query to get students with at least one graded enrollment. The query calculated the total using count, the average usin AVG and rounded it using ROUND. The results were filtered to keep students with an average of 85 and above and ranked them using RANK(), and ordered them by that rank. 
This query returned 13 students in total.     
#### Task A2(PL/SQL Fundamentals):    
We used a for loop to go through courses of ID from 101 to 115. We calculated the fill rate for each case and used a CASE statement to label them as 'Low demand', 'Moderate demand' or 'High demand'. We used IF statement to count each label and outputed the totals respectively.     
This approach runs one query per course because SELECT INTO can only handle a single record at a time per itteration.      
A parameterized explicit cursor or cursor for loop would do be more efficient.     
### SECTION B:
#### Task B1:    
We updated all graded enrollments in Mathematics courses to 'completed' using one update statement with help of a subquery. We used SQL%FOUND and SQL%ROWCOUNT to print how many rows were updated. We used ROLLBACK at the end to remove all the changes we had made so that the update would not affect the other queries we had to run in the continuation of the assignment.     
#### Task B2:
We used SQL%NOTFOUND to print whether an enrollment was removed or if none was found. We tested this twice, once with course that didn't exist and once with a valid course that existed in our database. ending each time with ROLLBACK to dismiss the changes.     
SQL%ISOPEN always returns FALSE for implicit cursors because they are automattically opened, executed and closed by the Oracle within the same exact fraction of a second before any code can inspect it.     
###