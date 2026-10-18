\# **SQL and PL/SQL Assignment**



**Students Names:** 1)MARARA Ishimwe 20251SEN045

&#x20;               2)KAMIKAZI Anne Dorcas 29568



**Group:** F



**Course: Database Development with PL/SQL**



This project contains one SQL query (A1) and a set of PL/SQL anonymous blocks (A2 to G1) on a student, course, enrollment and employee database. Below are the approach used for each question and the steps to open and run the code.



\---



\## **1. How to open and run the SQL**



\### **Requirements**



\- An Oracle Database (11g or later) with the assignment tables loaded: `students`, `courses`, `enrollments`, `employees`, `departments`.

\- Tools: Oracle SQL Developer.



\### **Oracle SQL Developer**



1\. Open SQL Developer and connect to the database (green plus icon in the Connections panel).

2\. Open a worksheet: right-click the connection, then \*\*Open SQL Worksheet\*\*.

3\. Enable output: \*\*View > Dbms Output\*\*, click the green plus, and select your connection.

4\. Paste or open a task, select all, and press \*\*F5\*\* (Run Script). Use F5, not Ctrl+Enter, so the whole block runs.

5\. Read the results in the \*\*Script Output\*\* and \*\*Dbms Output\*\* tabs.



\## **2. Approach for each question**



\### **A1: Plain SQL, graded students with average 85 or above**



\- Joined `students` to `enrollments` and filtered `score is not null` so only graded enrollments count.

\- Grouped by student and used `count`, `round(avg(score), 1)` and `max`.

\- Used `having avg(score) >= 85` on the unrounded average so rounding cannot let a student in by mistake.

\- Added `rank() over (order by avg(score) desc)` and ordered the result by that rank.



\*\*Number of students returned:\*\* N (run the query and replace N with the row count).



\### **A2: PL/SQL fundamentals, course demand report (no cursors)**



\- Numeric `for` loop over course\_id 101 to 115.

\- One `select into` per pass into `%type` variables, with a `left join` so empty courses count as 0.

\- Fill rate = enrolled / max\_students \* 100, rounded to 1 decimal.

\- `case` for the label (below 20 Low, 20 to below 50 Moderate, 50 or more High) and `if` statements to count each label, printed after the loop.



\*\*Why one query per course:\*\* the numeric FOR loop runs a separate SELECT INTO on each pass, so 15 courses means 15 round trips between the PL/SQL and SQL engines. A cursor FOR loop over one query that joins `courses` to `enrollments` and groups by course would fetch all the courses in a single query and do the same work more efficiently.



\### **B1: SQL%FOUND and SQL%ROWCOUNT**



\- One `update` setting status to 'Completed' for graded enrollments whose course\_id is in a subquery on `courses.department = 'Mathematics'` (no typed course ids).

\- Checked `sql%found` and `sql%rowcount` straight after the update, then `rollback`.



\### **B2: SQL%NOTFOUND**



\- Two variables, `v\_student\_id` and `v\_course\_id`, used in one `delete`.

\- `sql%notfound` chooses between 'No enrollment found...' and 'Enrollment removed'.

\- Run twice (student 1050 with course 999, then student 1050 with course 105), each ending with `rollback`.

\- `SQL%ISOPEN` is always FALSE because Oracle opens an implicit cursor for each DML statement and closes it as soon as the statement finishes.



\### **C1: Explicit cursor with OPEN, FETCH, CLOSE and %ROWTYPE**



\- Cursor over the 2024-09-01 cohort ordered by GPA descending, one `%rowtype` record.

\- Basic loop with `exit when %notfound` right after the fetch, so the last row is not processed twice.

\- Total and average GPA calculated inside the loop with a counter and a running sum (no `avg`).



\### **C2: Cursor attributes**



\- Printed `%isopen` before opening, after opening and after closing.

\- Used `%rowcount` to number each line and to stop the loop at 5 (`exit when c\_top%rowcount = 5`).

\- `%rowcount` after the loop is 5, the rows fetched so far, not the number of employees in the table.



\### **D1: Course roster with a parameterized cursor**



\- One cursor with parameter `p\_course\_id`, ordered by score descending with `nulls last`.

\- Cursor FOR loop for courses 101, 103 and 110, showing 'Not graded' for null scores.

\- Counted students and graded students, and computed the average of graded scores in the loop. Printed 'No students enrolled' for empty courses.



\### **D2: Staff above their department average**



\- Outer cursor FOR loop over `departments`.

\- Per department, a `select count(\*), avg(salary) into` gives the headcount and average.

\- Second cursor with two parameters (`p\_department`, `p\_min\_salary`) receives the average and returns employees earning more, with the difference printed.

\- Printed 'No staff in this department' when empty and a grand total at the end.



\### **E1: One cursor variable, three reports**



\- One `sys\_refcursor` opened `for` a different query with `if / elsif` per report type (HONOURS, PROBATION, NEW\_INTAKE).

\- Unknown type prints 'Unknown report type' and never opens the cursor, so the loop is guarded by `%isopen`.

\- One common loop prints the rows, then `%rowcount` is read before `close`.

\- To run the four cases, change only `v\_report` to `'HONOURS'`, `'PROBATION'`, `'NEW\_INTAKE'` and `'TEST'`, and run the block each time.



\### **F1: Score curve with FOR UPDATE**



\- Cursor over graded course 101 enrollments with score below 80, declared `for update of score, grade`.

\- In a cursor FOR loop, `least(score + 3, 100)` applies the curve, a `case` recalculates the grade, and `update ... where current of` changes the fetched row.

\- Printed each change and the number curved, then `rollback`.

\- `FOR UPDATE` locks the rows so no other session can change them during the curve, which prevents lost updates. The locks are released by the commit or rollback, not by closing the cursor.



\### **G1: Computer Science course performance report**



\- Explicit outer cursor (OPEN, FETCH, CLOSE) over Computer Science courses in course\_code order.

\- Inner cursor with parameter `p\_course\_id`, run in a cursor FOR loop.

\- First pass computes enrolled, graded, sum, min and max; the average is derived from them and a `case` gives the label (Strong, Satisfactory, Needs Attention, No results yet).

\- Second pass of the same inner cursor lists students scoring below the average, because the average is only known after every score has been read.

\- Tracked the highest average course and total below-average students, and printed the summary at the end. No aggregate query is used.



