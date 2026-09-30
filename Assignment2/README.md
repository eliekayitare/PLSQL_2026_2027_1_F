

Course Name: Database Development with PL/SQL (INSY 8311)

Assignment: Assignment 2 – PL/SQL Fundamentals

Student Name: Umuhire Sangwa Thania

Student ID: 29314





1\. Introduction



This assignment focuses on the fundamentals of PL/SQL, including anonymous blocks, variables, %TYPE, %ROWTYPE, SELECT INTO, conditional statements, CASE statements, and loops.



The assignment was completed using the Oracle database schema provided for the course. The main tables used were:



\* STUDENTS

\* COURSES

\* ENROLLMENTS

\* EMPLOYEES

\* DEPARTMENTS



The work was developed and tested in the XEPDB1 database using the lecturer user.





2\. Approach Used



The assignment was completed section by section, following the order provided in the assignment instructions.



Section A – SQL Recap



I first completed the required SQL queries using:



\* SELECT

\* LEFT JOIN

\* Correlated subqueries

\* GROUP BY

\* HAVING

\* Aggregate functions such as COUNT, SUM, and AVG



The results from this section were also used to verify the salary calculations in the later PL/SQL tasks.



Section B – Variables and DBMS\_OUTPUT



I created anonymous PL/SQL blocks using different variable types. I practiced:



\* Declaring variables

\* Initializing variables

\* Using %TYPE

\* Using %ROWTYPE

\* Using SELECT INTO

\* Displaying results with DBMS\_OUTPUT.PUT\_LINE



I also converted Boolean values to text because DBMS\_OUTPUT.PUT\_LINE cannot directly print a Boolean value.



Section C – IF / ELSIF / ELSE



I used conditional statements to make decisions based on database values.



The tasks included:



\* Checking employee commission and salary

\* Checking course availability

\* Classifying a student’s age

\* Checking the student’s enrollment year



The conditions were evaluated using IF, ELSIF, and ELSE.



Section D – CASE Statements



I used both searched and simple CASE statements.



The tasks included:



\* Converting enrollment scores into letter grades

\* Assigning department building codes

\* Assigning employee job ranks



The results were then displayed using DBMS\_OUTPUT.PUT\_LINE.



Section E – Loops



I practiced the three main PL/SQL loop types:



1\. Basic LOOP

2\. WHILE loop

3\. Numeric FOR loop



The loops were used for tasks such as calculating tuition, generating a department salary report, and displaying student academic performance.



Section F – Combined Challenge



I combined several PL/SQL concepts into one anonymous block.



The block used:



\* %ROWTYPE

\* IF / ELSIF / ELSE

\* CASE

\* FOR loop

\* Salary calculations

\* Department analysis

\* DBMS\_OUTPUT.PUT\_LINE



This section helped demonstrate how different PL/SQL concepts can work together in one program.



Section G – SQL Comparison



Finally, I wrote a plain SQL query that produces the same type of results as the E2 PL/SQL salary report.



The SQL result was compared with the PL/SQL result to verify that the calculations were correct.





3\. Lessons Learned



Through this assignment, I learned how PL/SQL can be used to combine SQL statements with programming logic.



Some of the main lessons I learned were:



\* How to create and execute anonymous PL/SQL blocks.

\* How to declare and initialize PL/SQL variables.

\* How %TYPE can be used to make a variable use the same data type as a database column.

\* How %ROWTYPE can store an entire row from a table.

\* How SELECT INTO retrieves database values into PL/SQL variables.

\* How to use IF, ELSIF, and ELSE for decision making.

\* How to use CASE statements for different conditions.

\* How LOOP, WHILE, and FOR loops work in PL/SQL.

\* How DBMS\_OUTPUT.PUT\_LINE can be used to display results.

\* How SQL and PL/SQL can work together when developing database applications.

\* How to compare PL/SQL results with SQL results to verify calculations.





4\. Challenges Faced



During the assignment, some challenges were encountered while writing and testing the PL/SQL blocks.



One challenge was understanding the difference between normal SQL statements and PL/SQL anonymous blocks. I had to make sure that the required PL/SQL tasks were written inside DECLARE, BEGIN, and END sections.



Another challenge was using %TYPE and %ROWTYPE correctly. These concepts required understanding how PL/SQL variables can obtain their data types directly from database columns and rows.



Handling Boolean values was also a challenge because DBMS\_OUTPUT.PUT\_LINE cannot directly display a Boolean value. Therefore, the Boolean value had to be converted into text such as TRUE or FALSE before printing.



The conditional and loop tasks also required careful attention to the conditions specified in the assignment. I had to ensure that the correct condition was evaluated and that the required message was displayed.



Finally, checking the PL/SQL results against SQL results was important to make sure that the calculations and database values were correct.





5\. Testing



Before testing the PL/SQL blocks, SERVEROUTPUT was enabled so that the results produced by DBMS\_OUTPUT.PUT\_LINE could be displayed.



Each query and PL/SQL block was tested against the provided database schema. Errors were corrected before recording the final outputs.



The PDF report contains the queries and PL/SQL blocks together with screenshots of their outputs as required by the assignment.





6\. Conclusion



This assignment provided practical experience with the fundamental features of PL/SQL. It demonstrated how SQL queries can be combined with variables, conditions, CASE statements, and loops to process database information.



The assignment also improved my understanding of how to retrieve data from tables, perform calculations, make decisions, repeat operations, and display results using PL/SQL.



Overall, the exercises provided a foundation for writing more advanced PL/SQL programs and database applications.



