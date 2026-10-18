# Assignment 3 - PL/SQL Cursors

Students: Nyange Arnold (ID: 23094) Aisha Niyodusaba (ID: 29557)
Branch: 23094_29557_assignment3

## Steps we used to write the .sql file

### Before starting
1. We opened Oracle SQL Developer and connected to XEPDB1 as the lecturer user.
2. We ran `SET SERVEROUTPUT ON;` before any PL/SQL block so the printed messages would appear.
3. Each block ends with `/` so SQL Developer knows where the block finishes.
4. We ran every block and checked its output before moving to the next task.

### Section A - Recap
1. A1 is plain SQL, no PL/SQL. We joined students to enrollments, kept only graded rows, grouped by student, and used RANK() to rank students by average score.
2. A2 uses a numeric FOR loop over course ids 101 to 115. Inside the loop, two SELECT INTO statements load the course details and count the enrollments. The fill rate is calculated and labelled with IF/ELSIF, and three counters keep the label totals.

### Section B - Implicit Cursors
1. B1 writes one UPDATE with a subquery on COURSES to find the Mathematics course ids automatically. Right after the UPDATE we check SQL%FOUND and SQL%ROWCOUNT, then ROLLBACK.
2. B2 writes a DELETE matching a student and a course. SQL%NOTFOUND picks the right message, then ROLLBACK. We ran it twice, changing v_course_id from 999 to 105.

### Section C - Explicit Cursors
1. C1 declares a cursor, OPENs it, FETCHes rows one by one in a LOOP with EXIT WHEN %NOTFOUND, and CLOSEs it at the end. The average GPA is built by adding each GPA inside the loop.
2. C2 declares a cursor over employees ordered by salary. We check %ISOPEN before and after OPEN. Five rows are fetched using %ROWCOUNT to number and stop the loop, then the cursor is closed and %ISOPEN checked again.

### Section D - Cursor FOR Loops and Parameters
1. D1 declares a cursor with one parameter (p_course_id). A cursor FOR loop runs inside a small outer loop over course ids 101, 103 and 110, printing a roster and summary for each course.
2. D2 uses an outer cursor FOR loop over departments. For each department the average salary is calculated with SELECT INTO, then a second cursor with two parameters is opened. The inner cursor FOR loop prints every employee earning above that average.

### Section E - Cursor Variables
1. E1 declares a SYS_REFCURSOR variable. IF/ELSIF chooses which query to attach with OPEN v_cursor FOR. The same FETCH loop prints rows for all three reports. %ROWCOUNT is printed after the loop and the cursor is closed. We ran it four times with HONOURS, PROBATION, NEW_INTAKE and an invalid value.

### Section F - FOR UPDATE
1. F1 declares a cursor with FOR UPDATE OF score, grade over course 101 enrollments with score below 80. Inside a cursor FOR loop, the new score and grade are calculated, then UPDATE ... WHERE CURRENT OF changes the exact row. Each change is printed, then we ROLLBACK.

### Section G - Combined Challenge
1. G1 declares an explicit outer cursor over Computer Science courses, opened and closed by hand. An inner cursor with a parameter processes each course's enrollments with a cursor FOR loop. A first pass builds the min, max, average and graded count. A second pass finds students below the course average. An IF chain assigns the label. After the last course, the summary is printed.

## Challenges we faced
- Forgetting to CLOSE a cursor: at first we left the cursor open after the loop. We learned that every cursor we OPEN must be closed, so we added CLOSE after the loop and a check in the output to confirm the state changed to closed.
- Fetching past the end of the cursor: our first loop had no EXIT WHEN %NOTFOUND, so it ran forever until Oracle gave an error. Adding EXIT WHEN %NOTFOUND stopped the loop correctly.
- %ROWCOUNT counting the wrong thing: we first used %ROWCOUNT thinking it counted all rows in the table. We learned it only counts what the cursor has fetched so far, so after stopping at 5 rows it showed 5, not 40.
- Placement of the exit condition: in C2, putting "exit when rowcount >= 5" before the print statement skipped the 5th row. We moved the exit check after the print so all 5 rows show.
- Forgetting SET SERVEROUTPUT ON: the first time we ran a block it said "PL/SQL procedure successfully completed" but printed nothing. We added SET SERVEROUTPUT ON and the messages appeared.
- Remembering ROLLBACK: B1, B2 and F1 change data. We ended each with ROLLBACK so the database stays the same for the next task, and added a comment explaining that COMMIT would have saved the changes permanently.

## Testing
- Every block was run in SQL Developer against XEPDB1.
- The blocks that change data (B1, B2, F1) end with ROLLBACK so the database stays unchanged.
- We checked each output against the expected values, then took screenshots for the PDF report.