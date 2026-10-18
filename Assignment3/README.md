In this assignment we wrote PL/SQL blocks that work with a student database. The tables we used are students, courses, enrollments, employees and departments. The tasks were grouped from A to G. Each group tested a different idea, like loops, cursors, cursor attributes, and updating data safely.

1 Approaches we used
Task A1 - High-scoring students

We joined students and enrollments, grouped the rows by student, and used HAVING AVG(score) >= 85 to keep only the high scorers. We used RANK() OVER (ORDER BY AVG(score) DESC) to give each student a rank. We removed rows with no score using score IS NOT NULL so empty scores would not spoil the average.

Task A2 - Course demand labels

We used a numeric FOR loop from course 101 to 115. For each course we used SELECT INTO to get the credits, the maximum students, and the number enrolled. Then we calculated the fill rate (enrolled divided by max students times 100). A CASE gave the label: Low Demand (below 20), Moderate Demand (below 50), or High Demand. We counted each label with IF / ELSIF and printed the totals at the end.

Task B1 - Update with SQL%FOUND and SQL%ROWCOUNT

We wrote an UPDATE that sets the status to "Completed" for Mathematics enrollments that have a score. After that we used SQL%FOUND and SQL%ROWCOUNT to show how many rows changed (7 rows). We ended with ROLLBACK so the data stays the same.

Task B2 - Delete with SQL%NOTFOUND

We made a small procedure inside the block called run_delete. It deletes one enrollment and uses SQL%NOTFOUND to say if a row was removed or not. We ran it two times: once for a real enrollment (student 1050, course 105) and once for a course that does not exist (999). The procedure ends with ROLLBACK.

Task C1 - Explicit cursor

We used the full cursor steps: OPEN, FETCH, and CLOSE. The cursor reads students from the 2024-09-01 group, ordered by GPA from highest to lowest. We stored each row in a %ROWTYPE variable, printed a numbered list, and then printed the total students (12) and the average GPA (3.71). We also added an EXCEPTION part that closes the cursor if something goes wrong.

Task C2 - Cursor attributes

We printed %ISOPEN before OPEN, after OPEN, and after CLOSE. We also used %ROWCOUNT to stop the loop after the top 5 earners.

Task D1 - Cursor with a parameter

We made a cursor that takes a course id. A cursor FOR loop calls it for courses 101, 103 and 110. It prints each student's score and grade, then the number of students, how many were graded, and the average.

Task D2 - Two cursors together

The first cursor goes through the departments. The second cursor takes two parameters (department and minimum salary) and lists the staff earning more than the department average. We also handled the case where a department has no staff (English).

Task E1 - REF CURSOR

We used one SYS_REFCURSOR and opened it with a different query depending on a variable called v_report (HONOURS, PROBATION or NEW_INTAKE). One loop prints the rows for any of them. If the report name is unknown, it prints a message instead.

Task F1 - FOR UPDATE and WHERE CURRENT OF

We added +3 marks (but never more than 100, using LEAST) to graded scores below 80 in course 101. We then worked out the new letter grade with CASE. We used FOR UPDATE and WHERE CURRENT OF so we update exactly the row the cursor is on. We rolled back at the end.

Task G1 - Computer Science course report

This was the biggest task. An outer cursor goes through the Computer Science courses. For each course, an inner cursor with a parameter runs two times. The first time it counts students and finds the min, max and average. The second time it collects the names of the students who are below the average. A CASE gives each course a label: Strong, Satisfactory, Needs Attention, or No results yet. At the end we print a summary.

2 Challenges we faced
Dividing by zero. In A2 a course could have 0 max students, which would crash the code. We fixed it with NULLIF(v_max, 0).
Courses that do not exist. Course 102 was not in the table, so SELECT INTO raised NO_DATA_FOUND. We put a small BEGIN ... EXCEPTION ... END block inside the loop so the loop could continue.
NULL scores. Some students did not have a score yet. This changed averages and counts, so we had to check IS NOT NULL many times and use NVL when printing.
Printing a BOOLEAN. In C2 we could not print %ISOPEN directly because it is a BOOLEAN. We wrote a small function that returns the text 'OPEN' or 'CLOSED'.
Understanding %ROWCOUNT. We were confused why %ROWCOUNT showed 5 and not the number of all employees. We learned that it only counts the rows fetched so far, and we stopped early.
SQL%ISOPEN. It is always FALSE for implicit cursors, because Oracle closes them automatically.
Errors while running. In F1 we got an error (ORA-01481: invalid number format model) on one run. We checked the line it pointed to, fixed the format, and ran it again. It then worked and curved 2 enrollments.
Long code in G1. With two cursors and many variables, it was easy to mix things up. We reset the counters at the start of each course and tested one part at a time.
Keeping the data safe. We did not want to damage the database while testing UPDATE and DELETE, so we used ROLLBACK.
3ks Lessons we learned
A cursor lets us handle query results one row at a time inside PL/SQL.
Always remember to CLOSE a cursor, or close it in the EXCEPTION part if an error happens.
%ROWTYPE saves time because one variable can hold a whole row.
Cursor FOR loops are shorter and safer than writing OPEN, FETCH and CLOSE by hand.
Parameters make a cursor reusable for many courses or departments.
Implicit cursor attributes (SQL%FOUND, SQL%NOTFOUND, SQL%ROWCOUNT) tell us what happened after an INSERT, UPDATE or DELETE.
FOR UPDATE and WHERE CURRENT OF stop other users from changing the same rows while we work.
ROLLBACK is very useful when testing, and COMMIT makes changes permanent.
NULL values can cause hidden problems, so we should always think about them.
Window functions like RANK() are very handy for rankings.
Adding comments to the code helps us (and the lecturer) understand it later.
Testing small parts first makes it easier to find mistakes.