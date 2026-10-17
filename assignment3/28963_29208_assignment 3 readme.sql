Assignment 3: Cursors and Advanced Data Processing

Course: INSY 8311. Database Development with PL/SQL

Group Members: Umwali Karima Belyse (ID: 28963) & Uwase Quesie (ID: 29208)

 Getting Started in VS Code & Environment Setup

Our work began directly inside Visual Studio Code, where we created our workspace and organized our PL/SQL scripts. Because writing
 procedural blocks requires clean syntax highlighting we ensured our editor language mode was explicitly set to SQL so keywords 
 (DECLARE, CURSOR BEGIN, SELECT, etc.) were easily readable.

 All blocks were written to interface with our local Oracle XEPDB1 instance utilizing the pre-configured schema tables
  (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES and DEPARTMENTS). Prior to executing any script we ran SET SERVEROUTPUT ON; to 
  capture and view all DBMS_OUTPUT.PUT_LINE logs.
  For tasks modifying database records ( Tasks B1, B2 and F1) we incorporated explicit ROLLBACK instructions at the end of the
  blocks to restore the original lab database state while documenting what a COMMIT statement would have done.


Section A: Recap of Previous Chapters

Task A1 (SQL): We wrote a standard SQL query to list students having at least one graded enrollment (score IS NOT NULL). We computed
 their graded courses, rounded average scores and highest scores using aggregate functions, filtered for averages of 85 or above and
  ranked them using the RANK() analytical function. When executed against our database this query successfully returned 28 students.

Task A2 (PL/SQL Fundamentals): Using a FOR loop iterating from course ID 101 to 115 we combined SELECT INTO and %TYPE declarations
 (strictly avoiding explicit cursors for this specific recap task). Within the loop we calculated fill rates 
  (enrolled / max_students * 100). We categorized each course using a CASE statement into 'Low Demand' 'Moderate Demand' or
  'High Demand' tallied the results using IF statements and printed the summary counts.



Section B: Implicit Cursors

Task B1 (SQL%ROWCOUNT & SQL%FOUND): 
We performed an UPDATE statement targeting enrollments in Mathematics department courses using a
 subquery on COURSES.department to set their status to 'Completed'. After we leveraged SQL%FOUND 
 and SQL%ROWCOUNT to verify execution and print the exact number of updated rows before rolling 
 back the transaction.

Task B2 (SQL%NOTFOUND): 
We declared v_student_id and v_course_id variables to execute test deletions. By running the 
operation twice (first with a non-existent combination of student 1050 and course 999 then with 
an existing combination of student 1050 and course 105) we used SQL%NOTFOUND to dynamically print
 either a missing-record message or an 'Enrollment removed' confirmation.

Commentary Note: In our comments we explained that SQL%ISOPEN always evaluates to FALSE for
 cursors because Oracle automatically opens, executes fetches and closes implicit statements 
 immediately behind the scenes.

Section C: Cursors and Cursor Attributes

Task C1 (OPEN-FETCH-CLOSE with %ROWTYPE): 
We declared a cursor targeting the September 1 2024 
student cohort (STUDENTS.enrollment_date = DATE '2024-09-01') ordered by GPA in descending order.
 Using a record variable defined with %ROWTYPE we explicitly opened the cursor looped through 
 rows using FETCH and EXIT WHEN c_students%NOTFOUND and closed the cursor. Inside the loop we 
 formatted a numbered student list. Accumulated the aggregate statistics to calculate the cohorts
  average GPA manually.

Task C2 (Cursor Attributes): 
We declared a cursor over EMPLOYEES ordered by salary from highest to lowest. We. Printed the 
cursor state using %ISOPEN before opening after opening and after closing. We used %ROWCOUNT 
both as the line-numbering index and as the loop exit condition to display the 5 earners.

Approach Insight: We documented why %ROWCOUNT evaluated after loop termination reflects the 
number of fetches processed (6 fetches to exit) than the total row count of the underlying EMPLOYEES table.


Section D: Cursor FOR Loops and Cursors with Parameters

Task D1 (Course Roster):
 We declared an explicit cursor taking p_course_id to fetch student names, scores
 and grades ordered by score descending (with ungraded records last). Using a cursor FOR loop we generated
  formatted rosters for courses 101, 103 and 110 handled NULL scores by displaying 'Not graded' and 
  calculated the enrollment, graded count and average score for each course.

Task D2 (Staff Above Department Average):
 We implemented a cursor FOR loop iterating over DEPARTMENTS. For each department we dynamically calculated
  the employee count and average salary passed both the department name string and the average salary
   threshold into a second parameterized cursor (c_above_avg). We printed employees exceeding their 
   department average alongside their salary variance, handled departments with the required 
   'No staff in this department' message and concluded by printing the grand total of listed employees.

Section E: Cursor Variables

Task E1 (One Cursor, Three Reports):
 We declared a variable (v_ref_cursor) and a report selector string (v_report). Using IF/ELSIF logic we
  dynamically opened the ref cursor query based on the selected criteria ('HONOURS' for GPAs $\ge 3.7$ 
  'PROBATION' for GPAs $< 3.0$ and 'NEW_INTAKE' for enrollments on or after September 1 2024) while 
  handling unknown types gracefully. We processed all variants through a shared fetch loop, outputted 
  row counts using %ROWCOUNT and safely closed the cursor.

Section F: FOR UPDATE and WHERE OF

Task F1 (Score Curve):
 We declared an explicit cursor over course 101 enrollments with scores below 80 using the FOR UPDATE OF
  score, grade clause. Inside a cursor FOR loop we computed a 3-point grade curve (capped at a maximum of 
  100 using LEAST) reassigned letter grades based on the grading scale and updated records via UPDATE...
   WHERE CURRENT OF c_curved. We printed each modification tallied the count and issued a final ROLLBACK.

Explanation of Locks: Our comments explained that FOR UPDATE establishes row-level locks upon opening to
 prevent concurrent sessions from introducing lost updates or dirty reads and these locks persist until the
  transaction ends via COMMIT or ROLLBACK.

Section G: Combined Challenge

Task G1 (Computer Science Course Performance Report): 
We constructed an anonymous block to generate a complete performance report for all Computer Science
 department courses.

Architecture: The block utilized an outer cursor (OPEN, FETCH, CLOSE) ordered by course_code, paired with 
an inner parameterized cursor (p_course_id) processed via a cursor FOR loop.

Metrics & Labels: All calculations—such as enrollment tallies, graded counts, minimum scores, maximum scores
 and average scores—were computed inside the loops without relying on auxiliary aggregate queries.
  We utilized a CASE statement to assign performance labels ('Strong' for averages $\ge 85$ 'Satisfactory'
   for $75$ to $84.99$ 'Needs Attention' for $< 75$ and 'No results yet' if un-graded).

Below-Average Identification: During an internal pass we listed individual student names 
scoring below their respective course average.

After processing all courses we printed a summary detailing the total courses processed the course
 holding the highest average score and the cumulative count of, below-average students identified across
  the department.