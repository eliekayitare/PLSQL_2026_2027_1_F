Course: INSY 8311 - Database Development with PL/SQL
Name: Olga Uwizeye
ID: 29586
Branch: 29586_olga_uwizeye_assignment2
Database: XEPDB1, connected as the lecture user

This README explains how I approached Assignment 2, the lesson I learned while writing and testing the PL/SQL blocks, and the challenges I ran into along the way.


The assignment covers:
-A sql recap (Section A)
-Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT (SECTION B)
-IF / ELSEIF / conditionals (SECTION C)
-CASE statement and expressions (SECTION D)
- The three loop types: basic LOOP, WHILE, FOR (SECTION E)
-A combined challenge(SECTION F)
-A plain SQL equivalent of the E2 REPORT (SECTION)

All blocks were tested in oracle SQL DEVELOPER against the schema from the install guide(50 students, 15 courses, 75 enrollments, 40 employees, 6 departments)


Files and repository structure

I worked on my own branch only, following the naming convection. The ASSIGNMENT2 folder contains:


_29586_olga_uwizeye_assignment2.sql        #all SQL and PL/SQL blocks
-29586_olga_uwizeye_assignment2.pdf         # report with screenshots 
_README.md                                  # this file 



Each block in the .sql file is preceded by a comment header(eg, --TASK B2: ---Student:--|--
) and inline comments explaining what the code does.


How I worked

1. I cloned the class repository and created my branch.
2. I created the three required files in Assignment2 before writting code.
3. I ran SET SEVEROUTPUT ON; at the top of every session.
4. I wrote each task as a separate anonymous block, ran it, and captured the script output.
5. I pasted both the code and its screenshot into my PDF report.
6. I commited and pushed after every section (A,B,C,D,E,F,G)


Construct used per task

What I used;
A1(a) LEFT JOIN + correlated subquery
A1(B) GROUP BY + HAVING
B1 variables, %TYPE, BOOLEAN
B2 SELECT INTO with %TYPE
B3  %ROWTYPE
C1-C3 IF / ELSEIF / ELSEIFD1 
D1 searched CASE
D2 simple CASE +CASE expression 
D3 searched CASE with LIKE 
E1 basic LOOP ...EXIT WHEN
E2 WHILE loop over a cursor
Numeric FOR loop + CASE
F1 combined(all of the above)
G1 Plain SQL, NO PL/SQL



Lessons learned

%TYPE and %ROWTYPE keep code in sync with the schema. If the column type changes later, my block does not need edditing.
DBMS_OUTPUT cannot print BOOLEAN directly. I convert it to VARCHAR2('TRUE', 'FALSE') first.
SELECT INTO fetches exactly one row. Without a NO_DATA_FOUND exception handler, the block aborts if the the row is missing. 
searched Case vs simple CASE  : searched handles ranges and LIKE; simple only matches equality against one value.
LEFT JOIN + correlated subquery is the correct way to combine one_to_many tables in a single report -joining both directly multiplies rows and inflates the counts.
WHILE loops and cursor works well together: the fetch 0rder matters- check %FOUND before processing the row.
TO_CHAR(...,'999,999') adds thousand separators for readable salary figures.
NVL protects arithmetic when a column like commission_pct may be NULL.


Challenges faced

- **ORA-00904 "D"."BUDGET: INVALID IDENTIFIER" on A1(b)
Cause: my DEPARTMENTS table had BUDGET column named as BUGDET 
Fix: I renamed the column to fix the error.

-**ORA-00923 'FROM KEYWORD NOT FOUND WHERE EXPECTED' on A1(b)
Cause: When I wrote the query into SQL Developer, a hidden character replaced the newline before 'FROM'(so the parser saw over_budget')
Fix: I retyped the query in the SQL Developer and the error was fixed.

-Also faced a challenge of not saving the SQL file under the correct name.
The 'lecture' tab in SQL Developer is a connection-bound worksheet that cannot be saved to disk.
Fix: I created a proper SQL file via (New, SQL File-backed tab).


Matching E2 totals against A1(a).
 I compared the Computer Science row from A1(a) with the E2 report to confirm my loop aggregated the same values. They matched, which gave me confidence in both as shown in my PDF file  screenshots.
 
 Understanding which tables to join.
 Joining 'EMPLOYEES' and 'COURSES' to 'DEPARTMENT' in one statement produces wrong counts because every employee row pairs with every course row for that department. Using a 'LEFT JOIN' for employees and a correlated subquery for courses avoids the multiplication.
 
 
 How to Run
 1. Connect to XEPDB1 as the lecturer user.
 2. Open 29586_olga_uwizeye_assignment2.sql in oracle SQL Developer.
 3. At the top, run:
 '''sql
 SET SEVEROUTPUT ON;
 '''
 4. Execute each block individually(select it, press **F5**).
 5. The output appears in the **Script output** tab.
 
 References
 -INSY 8311 lecture notes on PL/SQL fundamentals.
 -Peer discussion with my classmates.