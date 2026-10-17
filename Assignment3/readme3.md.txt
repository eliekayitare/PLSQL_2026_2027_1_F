# Assignment 3: Cursors and Advanced Data Processing (INSY 8311)

Group members: UWIZEYE OLGA 29586
               UWINEZA NARADA ALICE 29591
Branch: 29586_29591_Assignment3

 Files
- 29586_29591_Assignment3.sql: all blocks, each with a task header
- 29586_29591_Assignment3.pdf: report with outputs

 Prerequisites
- Oracle XE, XEPDB1, user `lecturer`
- Tables STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, DEPARTMENTS loaded with the lab data
- Run `SET SERVEROUTPUT ON` first

 How to run
1. [How you connected, e.g. SQL Developer worksheet]
2. [How you ran the file or each block, and what `/` does]
3. [B2: how you changed v_course_id for the two runs]
4. [E1: how you changed v_report for the four runs]
5. [How you confirmed the data was unchanged after B1, B2, F1]

 Required answers
- A1: our query returned 26 students.
- A2: SELECT INTO can return only a single row, so the loop has to ask the database again for each course. With 15 courses that is about 30 separate SQL statements. 
Each one is a switch between the PL/SQL engine and the SQL engine, which adds overhead and is the same pattern as querying inside a loop.
Which cursor would be more efficient?
a cursor FOR loop (or an explicit cursor), could fetch all the data in a single query that joins the two tables and counts per course:

PDF report

For EACH task below:
  1. Code (pasted from the .sql file)
  2. Screenshot of the output
  3. Approach: [what you did and why, 2-4 sentences]
  4. How I verified it: [the check you ran]

A1  Plain SQL: join, GROUP BY, HAVING, RANK()
    Verified by: [e.g. checked a student's average by hand]
   Approach: One SQL query with JOIN, WHERE score IS NOT NULL, GROUP BY, HAVING AVG >= 85, RANK() OVER
A2  FOR loop + SELECT INTO + %TYPE, CASE, IF counters
    Verified by: [e.g. compared counts with a manual query]
   Approach: Numeric FOR loop, SELECT INTO with %TYPE, CASE for the label, IF counters
B1  Implicit cursor: SQL%FOUND, SQL%ROWCOUNT, ROLLBACK
   Approach: One UPDATE with a subquery, then SQL%FOUND and SQL%ROWCOUNT
B2  SQL%NOTFOUND (two runs: 1050/999 and 1050/105)  -> 2 screenshots
   Approach: DELETE with two variables, SQL%NOTFOUND, run twice
C1  Explicit cursor, %ROWTYPE, OPEN/FETCH/CLOSE
    Verified by: [e.g. compared total and GPA average with a query]
C2  Cursor attributes %ISOPEN, %ROWCOUNT
   Approach: Explicit cursor with %ISOPEN before and after OPEN and after CLOSE; %ROWCOUNT to number lines and stop at 5
D1  Parameterised cursor + cursor FOR loop (courses 101, 103, 110)
   Approach: Cursor with parameter p_course_id, cursor FOR loop per course, NULLS LAST, counters for graded and average
D2  Nested cursors, two parameters
     Approach: Outer cursor FOR loop over departments, inner cursor with two parameters 
E1  SYS_REFCURSOR, four cases  -> 4 screenshots
     Approach: SYS_REFCURSOR, OPEN ... FOR inside IF/ELSIF, one shared fetch loop
F1  FOR UPDATE OF + WHERE CURRENT OF, ROLLBACK
    Approach: FOR UPDATE OF score, grade, cursor FOR loop, UPDATE ... WHERE CURRENT OF, LEAST and CASE
G1  Outer explicit cursor + inner parameterised cursor FOR loop
     Approach: Outer explicit cursor, inner parameterised cursor FOR loop used in two passes, CASE label
Lessons learned:
  
 -We learned that we should check the table structure with DESC before writing code, because when we ran [task], 
we got [error message] since [what was actually different in our tables].”

  -We learned that an empty result does not always mean the query is wrong. 
  - “we learned that tasks which change data must end with ROLLBACK, and we confirmed it worked in [B1 / B2 / F1]
Challenges faced:
  - D2 compile error (PLS-00302). The block failed because EMPLOYEES has no DEPARTMENT_ID. It stores the department name in DEPARTMENT. 
We  found the cause by running DESC EMPLOYEES; and DESC DEPARTMENTS;.
  - A1 returned no rows. We investigated with COUNT, AVG and a query without the 85 cutoff. 
That showed students with averages above 85, so the data was not the problem
 - Data not matching the brief. Our ENROLLMENTS table had 66 rows, not 75, and your editor showed a SYS connection, and after we updated our enrollment table.



