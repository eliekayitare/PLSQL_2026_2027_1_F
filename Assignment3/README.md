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
### Section C    
#### Task C1:
We declared an explicit cursor to retroeve student details for the 2024 cohort, ordered by GPA in descending order. We used a %ROWTYPE record variable, an explicit OPEN, a loop with FETCH and EXIT when %NOTFOUND, and a close then we printed a numbered student lsit. We calculated the total student count and cohort average GPA inside the loop manually.     
#### Task C2:
We created an explicit cursor on employees ordered by salary in descending. We checked and printed %ISOPEN before opening(we got false), after opening(we got true) and after closing(we got fales). We also used %ROWCOUNT both to number each line and to stop the loop after printing the top 5 earners.     
We realised that %ROWCOUNT after the loop is 6 and his is because it strictly tracks the number of fetches successfully attempted by the active cursor before exit, rather than scanning the entire table.     
### Section D
#### Task D1:
We built a parameterized cursor that joins enrollments and students to list student rosters ordered by their score in descending with NULL LAST. Using for loop we processed courses 101,103 and 110. We printed scores or Not grade for NUll and displayed the summary (total students, number graded and average score). We also handled empty rosters with No students enrolled.     
#### Task D2     
We used an outer cursor for loop over departments to calculate each department average salary. We then open another cursor with 2 parameters to find employees earning above that average.We printed qualifying employees  with their salary difference, handled empty departments with 'No staff in this department' and printed the total number of listed employees at the end.     
### Section E     
We declared a SYS_REFCURSOR variable and a v_report selector variable holding 'HONOURS', 'PROBATION', or 'NEW_INTAKE'. Using an IF/ELSIF structure, we opened the cursor for different queries sharing the same column structure. Unrecognized values printed 'Unknown report type' without opening the cursor. We processed rows using a fetch loop, displayed the total count using %ROWCOUNT, and closed the cursor.      
### Section F:
We declared a cursor over graded enrollments in course 101 with scores below 80, using FOR UPDATE OF score, grade. Inside a cursor FOR loop, we added 3 extra points and recalculated letter grades based on the Assignment 2 scale. We updated records using WHERE CURRENT OF, printed each change, outputted the total curved count, and concluded with a ROLLBACK to dismiss the changes.     
FOR UPDATE locks selected rows upon cursor opening to protect against concurrent modification conflicts, and those row locks are released only when the transaction ends by commit or ROLLBACK. 
### Section G:
 We wrote an anonymous block using an explicit outer cursor (OPEN, FETCH, CLOSE) over Computer Science courses sorted by course_code. An inner parameterized cursor processed each course's enrollments using a cursor FOR loop. A CASE statement labeled each course as 'Strong', 'Satisfactory', 'Needs Attention', or 'No results yet'. We calculated minimum, maximum, and average scores entirely inside the loops without separate aggregate queries, listed students scoring below the course average, and printed a final summary detailing total courses processed, the highest-average course, and total below-average students found.     
 