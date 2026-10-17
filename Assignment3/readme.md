PL/SQL Cursors Assignment

Team members

Name	Student ID
Nkubana Guy	29056
Kalisa Jedidia	29565
Files in this submission
29056_29565_assignment.sql has all our queries and blocks (tasks A1 to G1). Each one starts with the required comment header, followed by a short explanation.
29056_29565_assignment.pdf has every query and block with a screenshot of its output.
README.md is this file: how to run things, our approach, the lessons we learned and the challenges we faced.
How to run
Connect to the Oracle database using the setup script from the lecturer's install/config guide (50 students, 15 courses, 75 enrollments, 40 employees, 6 departments). Make sure you use the right credentials.
Run SET SERVEROUTPUT ON once per session so the DBMS_OUTPUT.PUT_LINE results show up.
Run the script block by block with F5 (Run Script). Each anonymous block ends with /.
Don't commit. B1, B2 and F1 end with ROLLBACK so the data stays the same for the other tasks. If you commit by accident, rerun the setup script.
B2 needs two runs (student 1050 with course 999, then with course 105), and E1 needs four runs (HONOURS, PROBATION, NEW_INTAKE and an invalid value).
Approach
Section A: Recap

A1: One plain SQL query. We joined students to enrollments, kept only graded rows with WHERE score IS NOT NULL, and grouped by the student ID plus the name columns, so two students with the same name can never merge. COUNT(score) gives the graded courses, MAX(score) the highest score, and ROUND(AVG(score), 1) is only for display. The HAVING AVG(score) >= 85 filter uses the real average, not the rounded one, so a 84.96 can't sneak in as 85.0. RANK() OVER (ORDER BY AVG(score) DESC) gives the ranking and the final ORDER BY uses its alias. Our query returned [ N ] students.

A2: A numeric FOR loop over course IDs 101 to 115, with %TYPE variables and two SELECT INTO statements per course: one on courses for the code, credits and capacity, and one COUNT(*) on enrollments. The fill rate is ROUND(enrolled / max_students * 100, 1), guarded with an IF so a capacity of 0 can't cause a divide-by-zero. A CASE labels each course (below 20 is Low, below 50 is Moderate, otherwise High), and IF statements keep a counter per label that we print after the loop. An inner BEGIN ... EXCEPTION WHEN NO_DATA_FOUND block keeps the loop going if an ID doesn't exist.

Why does this run one query per course? The loop handles one course ID at a time, and each pass runs its own SELECT INTO plus a COUNT(*). That is about 30 queries, each a separate trip between PL/SQL and the SQL engine. An explicit cursor over a single query (courses joined to enrollments with a LEFT JOIN and GROUP BY) would read everything in one pass and let us fetch rows one by one, which is much more efficient.

Section B: Implicit cursors

B1: One UPDATE on enrollments where score IS NOT NULL and course_id IN (SELECT course_id FROM courses WHERE department = 'Mathematics'), so we never type course IDs. Straight after it, SQL%FOUND decides which message to print and SQL%ROWCOUNT gives the number. It updated 8 enrollments. Then ROLLBACK and the "Changes rolled back" message. A COMMIT would have made the change permanent for everyone.

B2: Two variables, v_student_id and v_course_id, declared with %TYPE and given their values in the declaration. A DELETE matches both, and SQL%NOTFOUND picks the message. We ran it twice (course 999, then course 105), each ending in ROLLBACK. The comment in the code explains that SQL%ISOPEN is always FALSE because Oracle closes an implicit cursor automatically as soon as the statement finishes.

Section C: Explicit cursors

C1: A cursor over the 2024-09-01 cohort, ordered by GPA from highest to lowest, with the first and last name joined into one aliased column. One %ROWTYPE record, OPEN, a basic LOOP with FETCH, EXIT WHEN %NOTFOUND right after the fetch, and CLOSE. A count and a running GPA sum are updated inside the loop, so the average comes out without AVG. TO_CHAR(gpa, 'FM990.0') forces one decimal on every GPA.

C2: A cursor over employees ordered by salary, highest first. We print the cursor state with %ISOPEN before OPEN, after OPEN and after CLOSE, using a CASE because PUT_LINE can't print a boolean. %ROWCOUNT numbers each line and stops the loop at 5, so there is no counter variable. The print comes before the exit check, so the count stops at exactly 5. The comment in the code explains that %ROWCOUNT only counts rows this cursor fetched, not the rows in the table.

Section D: Cursor FOR loops and parameters

D1: A cursor with the parameter p_course_id, used in a cursor FOR loop for courses 101, 103 and 110. Each course gets a heading, one line per student (with 'Not graded' for a NULL score), and then the number of students, the number graded and the average of the graded scores. A course with no students prints 'No students enrolled'.

D2: An outer cursor FOR loop over departments. For each department we calculate the average salary, then use a second cursor with p_department and p_min_salary, passing the average in. It lists the employees above that average and how far above they are. Empty departments print 'No staff in this department', and we print the total number of employees listed at the end.

Section E: Cursor variables

E1: One SYS_REFCURSOR and a v_report variable. An IF / ELSIF opens the cursor FOR a different query per report (honours, probation, new intake), all returning the same four columns. Any other value prints 'Unknown report type' and opens nothing. One shared loop fetches and prints the rows, then we print %ROWCOUNT and close the cursor. We ran it for all four cases.

Section F: FOR UPDATE

F1: A cursor over graded enrollments of course 101 with a score below 80, declared FOR UPDATE OF score, grade. A cursor FOR loop adds 3 points (capped at 100 with LEAST), recalculates the letter grade with a CASE, and applies it with UPDATE ... WHERE CURRENT OF. We print each change, then the number of rows curved, then ROLLBACK. The comment explains that FOR UPDATE locks the rows so nobody else can change them while we work, and the locks are released when the transaction ends with COMMIT or ROLLBACK.

Section G: Combined challenge

G1: An explicit outer cursor over the Computer Science courses in course_code order, and an inner parameterised cursor (p_course_id) used in a cursor FOR loop over that course's enrollments. Inside the loops we calculate the graded count, minimum, maximum and average, so there is no separate aggregate query. A CASE gives the label (Strong, Satisfactory, Needs Attention, or No results yet). The names of students below the course average are collected as we go. At the end we print the number of courses, the course with the highest average and the total number of below-average students.
