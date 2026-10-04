-- PL/SQL Assignment: Sections A to G

-- [Kamikazi Carmen Mignonne]
-- [28848]

Tool used Oracle SQL Developer.
SET SERVEROUTPUT ON is used before running PL/SQL blocks.

-- Approach

-- TASK A

A1 (a) I used a LEFT JOIN from DEPARTMENTS to EMPLOYEES. 
I used a left join because I wanted departments with no employees to still appear in the results. I used COUNT(e.ROWID) and NVL so that an empty department would show 0 instead of NULL. 
I used a correlated subquery to count the courses separately.

A1 (b) I used GROUP BY and HAVING SUM(salary) > budget. 
I used HAVING because the condition depends on the total salary, which is an aggregate value.

One problem I had to be careful about was joining both EMPLOYEES and COURSES to DEPARTMENTS in the same query. 
Since employees and courses are not directly related to each other, their rows can get multiplied. For example, if a department has 5 employees and 3 courses, the join can produce 15 rows. 
This would make the employee count and salary total incorrect. 
I avoided this by counting the courses separately with a correlated subquery.

-- TASK B

B1, I declared variables using VARCHAR2, NUMBER, DATE, and BOOLEAN. 
I used the BOOLEAN value to check the credits and then used CASE to convert the result into text that could be printed.

B2, I used SELECT INTO to get data from the database. I also used %TYPE so that the variables use the same data type as the table columns. 
An IF statement is then used to display a warning when there are limited seats.

For B3, I used %ROWTYPE to store a complete employee row. I also used EXTRACT(YEAR ...) to get the year and TRUNC(MONTHS_BETWEEN(...)/12) to calculate the number of years of service.

-- TASK C

C1, I checked the commission first and then the salary. This makes sure that only one message is printed.

C2, I counted the enrollments using SQL. I then calculated the 50%, 80%, and 100% limits using the max_students value.

C3, I used one IF chain to determine the age group. I used another IF statement to display the note about the enrollment year.

-- TASK D

D1, I used a searched CASE and checked for NULL first.

D2, I used a simple CASE to determine the building code. I also used another CASE expression inside PUT_LINE to display the budget status.

D3, I used a searched CASE. I checked the exact matches first and then used UPPER(...) LIKE for the patterns. I also used an IF statement to determine whether an employee qualifies for promotion.

-- TASK E

E1, I used a basic LOOP with a cursor ordered by course_id. The loop stops when the credits reach 15.

E2, I used a WHILE loop with the priming-fetch method. I then compared the totals with the Computer Science result from A1(a).

E3, I used a numeric FOR loop from 1001 to 1010. I used two CASE expressions and a nested exception block to handle possible errors.

-- TASK F

F1, I combined several concepts in one block. I used %ROWTYPE for the employee profile and an IF/ELSIF/ELSE structure to determine the service class.

I used CASE to determine the pay grade and documented the salary ranges in a comment. I also used a FOR loop to display the department summary and then formatted the final report.

-- TASK G

G1, I used one aggregate SQL query. I used COUNT(CASE ...) for the conditional counts and MAX(...) KEEP (DENSE_RANK FIRST ORDER BY salary DESC, employee_id) to find the highest-paid employee.

While working on this task, I understood that SQL is more convenient when I only need calculations or summary information. PL/SQL is more useful when I need procedural logic, loops, individual actions, or formatted output.



-- LESSON LEARNED

I learned that %TYPE and %ROWTYPE can make variables easier to maintain because they are connected to the table definitions.
I learned that comparing something directly with NULL does not return TRUE. I need to use IS NULL or IS NOT NULL.
I learned that the order of ELSIF and CASE conditions is important, especially when working with ranges.
I learned that a CASE statement without a matching condition or an ELSE can cause ORA-06592, so adding an ELSE is safer.
I learned that when using a WHILE loop with a cursor, the final FETCH is important because it allows the loop to eventually stop.
I also learned that sometimes an aggregate SQL query can give the same information as a cursor loop with much less code.
Comparing the results of different tasks helped me notice inconsistencies before finishing the assignment.
When the task did not clearly specify what should happen at a boundary, such as exactly 80% enrollment or a GPA of 3.7, I chose an interpretation and documented it in a comment.



-- CHALLENGES FACED

Some of the challenges I faced while working on the assignment were:

Avoiding multiplied rows when working with two child tables in A1.
Finding a way to print a BOOLEAN value because it cannot be printed directly with PUT_LINE.
Making sure that the ranges in my IF and CASE statements did not overlap or leave gaps.
Handling departments or groups that did not have any matching records.
Making sure that NULL values were handled correctly.
Deciding what to display for Proposed Salary when an employee did not qualify for a raise.

I also had to check some of my queries more than once because the result was not always what I expected on the first run.



-- TESTING PROCESS

I tested my code step by step instead of running everything at once.

First, I enabled server output using:


SET SERVEROUTPUT ON


I then ran each PL/SQL block in Oracle SQL Developer using script run and checked the results in the Script Output.

After running a block, I compared its result with direct SELECT queries on the related tables. This helped me check whether the values printed by my PL/SQL code matched the actual data in the database.

For E2, I specifically compared the totals with the Computer Science result from A1(a). I also compared the results from G1 with the results I got from E2.

I also tested different situations where possible, such as NULL values, boundary values, different IDs, and departments with no matching records. After testing, I made sure that the original data was restored.


-- CONCLUSION

Working through the assignment helped me understand how SQL and PL/SQL work together. 
I practiced variables, conditions, CASE statements, loops, cursors, exceptions, aggregate queries, and different ways of testing my results. 
Testing each section separately also helped me find and correct problems before putting all the work together.
