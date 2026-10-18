Course Code and Name: INSY 8311 – Database Development with PL/SQL
Assignment 3: Cursors and Advanced Data Processing (Group Assignment)
NAME: 
   1.HABYARIMANA NSHUTI REMY 20252SEN075
   2.NKINGI WELLDONE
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
    
###A1.The query returns students whose average score is 85 or greater for all their graded enrollments.
 It shows the full name of each student, the number of graded courses, the average score 
(rounded to one decimal place), the highest score, and the rank by average score.
 The query returned [enter number of students] students.

####A2.we ran courses from ID 101 to 115 by a numeric FOR loop. For each course, 
we used SELECT INTO to get its information, calculated the enrollment fill rate, 
and used a CASE statement to classify demand as Low, Moderate, or High.
 IF statements tallied the number of courses in each category.
 
####B1.This block updates enrolled Mathematics grades to Completed. SQL%FOUND tells you if 
any rows have been updated SQL%ROWCOUNT tells you how many rows have been updated. ROLLBACK undoes the changes..

####B2.this block deletes an enrollment SQL%NOTFOUND checks if any record
 was deleted and displays the appropriate message. Implicit cursors are always FALSE
 for SQL%ISOPEN because Oracle automatically closes them after execution
. ROLLBACK undoes the deletion and the original data remains.

####C1:this block gets students from the cohort of 1st September 2024,
 ordered by GPA descending. It processes records one by one using OPEN, FETCH and CLOSE. 
Each student's information is stored in the %ROWTYPEvariable. The loop prints a numbered list, 
and  also calculates the total students and the average GPA.

####C2:Here, the block presents the five highest paid employees through explicit cursors.
 The `%ISOPEN` function tests the state of the cursor, whereas the `%ROWCOUNT` 
function helps to count the number of employees that have been printed and also governs the loop.

####D1:The PL/SQL block below creates an explicit cursor with parameters that shows
 the roster of students from course 101, 103, and 110. Using the cursor for loop, the name, score, and grade 
of the student will be printed out as well as the number of total, graded students, and average of their grades.

####D2:An outer cursor FOR loop was implemented to go through the departments and compute their average salary.
 Another inner cursor with parameters was used to pull out the records of those employees who earned
 more than the average salary of their respective department.

####E1:In this PL/SQL program, `SYS_REFCURSOR` is utilized for fetching HONOURS, PROBATION, 
and NEW_INTAKE reports. Different queries have been used for all these three reports
and one cursor loop has been used to fetch student details. This PL/SQL code gives
the output in terms of record count fetched from table and error messages for 
invalid report types.


####F1:This PL/SQL code adds three points to scores less than 80 in course 101 but never exceeds 100.
 It computes new letter grades based on the indicated grade scale.`FOR UPDATE` locks chosen rows
, and `WHERE CURRENT OF` performs the update on the current row.


####G1.The above PL/SQL code snippet is used to generate performance reports for Computer 
Science courses with an explicit outer loop cursor and a parameterized inner loop cursor. 
The number of enrollments, graded points, min points, max points,and avg points
 are calculated in the loop. The course performance is classified using a CASE statement.




