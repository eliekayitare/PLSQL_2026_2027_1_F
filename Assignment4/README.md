# INSY 8311 – Database Development with PL/SQL: Assignment 4

**Student Name:** MARARA Ishimwe
**Student ID:** 20251SEN045
**Group:** F

## Accessing files



A) **Repository Structure**

PLSQL\_2026\_2027\_1\_F/20251SEN045\_MARARA\_ISHIMWE\_PLSQL\_F\_Assignment4/Assignment4

The repository contains the following files:

Assignment4/01\_setup\_and\_baseline.sql

Assignment4/02\_functions.sql

Assignment4/03\_procedures.sql

Assignment4/04\_batch\_and\_reports.sql

Assignment4/05\_registration\_day\_test.sql

Assignment4/Readme.md

Assignment4/20251SEN045\_MARARA\_ISHIMWE\_PLSQL\_F\_Assignment4.pdf



B) **Database / Environment**

The assignment was completed using the following database environment:

Database Management System: Oracle Database

SQL Tool: Oracle SQL Developer

Language: SQL



C) **How to Run the SQL File**

To run the SQL queries in this assignment:

1). Open Oracle SQL Developer.

2). Go to the connections.

3). Connect to the Lecture connection.

4). Click on file in the Oracle SQl developer toolbar.

5). Click on open file.

6). Open the file(01\_setup\_and\_baseline.sql,02\_functions.sql,03\_procedures.sql,04\_batch\_and\_reports.sql,05\_registration\_day\_test.sql).

7). Review the SQL statements.

8). Execute the required queries in SQL Developer.



**Tables used**



The column names are assumed to be `students(student\_id, first\_name, last\_name, status, gpa)`, `courses(course\_id, course\_code, course\_name, department, instructor, max\_students)` and `enrollments(enrollment\_id, student\_id, course\_id, enrollment\_date, status, grade, score)`.



## Approach

**Setup and SQL baseline (Phase 0).** `REGISTRAR\_LOG` has `log\_id` as primary key, `logged\_by` defaulting to USER and `logged\_at` defaulting to SYSDATE, so R8 needs no extra code. A CHECK constraint allows only the five action names. The capacity query uses a LEFT JOIN from COURSES to Active enrollments so empty courses still appear. The GPA check compares the stored GPA with `LEAST(ROUND(AVG(score)/25, 2), 4)` (R7) in a HAVING clause. The "waiting for grades" query uses EXISTS and a scalar subquery, with no join.



**Helper functions (Phase 1).** None of them changes data, so all can be called from SQL.

* `fn\_letter\_grade` returns NULL for a NULL score, then an IF / ELSIF ladder from the highest band down (R6).
* `fn\_student\_name` uses SELECT INTO; a NO\_DATA\_FOUND handler returns 'Unknown student'.
* `fn\_seats\_left` reads `max\_students` (NO\_DATA\_FOUND returns NULL), counts Active enrollments and returns the difference.
* `fn\_student\_average` uses `ROUND(AVG(score), 2)` over non-NULL scores. AVG over zero rows is NULL, which is the required result, so no handler is needed.
* `fn\_can\_enroll` checks in the required order and returns at the first failure: student found, Active (R1), course found, not already enrolled (R2), seats left from `fn\_seats\_left` (R3), then R4 (first digit of the number in `course\_code` is 5 and GPA below 3.0). Otherwise it returns 'OK'.



**Why `fn\_can\_enroll` returns VARCHAR2 instead of BOOLEAN.**

SQL has no BOOLEAN data type, and the helper functions must work inside SQL statements. A BOOLEAN function can only be used in PL/SQL. If it is used in a SELECT, for example `SELECT fn\_can\_enroll(1010, 103) FROM dual;`, it fails with errors such as ORA-00902 (invalid datatype) or PLS-00382 (expression is of wrong type). A string also tells the caller which rule failed, so the reason can be logged and shown in the message without repeating any check.



**Core procedures (Phase 2).**

* `pr\_log\_action` is one INSERT using `REGISTRAR\_LOG\_SEQ.NEXTVAL`. The last two parameters default to NULL, and every other procedure logs through it.
* `pr\_round\_score` has an IN OUT parameter and sets `p\_score := ROUND(p\_score \* 2) / 2` (R5). The test block shows 87.3 becoming 87.5.
* `pr\_enroll\_student` calls `fn\_can\_enroll` once. On 'OK' it inserts the enrollment, logs ENROLL and returns 'Enrolled: name in code'. Otherwise it inserts nothing, logs ENROLL\_REJECTED with the reason and returns 'Rejected: reason'.
* `pr\_record\_score` copies the IN score to a local variable, reads the old values with aggregate functions (they never raise NO\_DATA\_FOUND), rejects scores outside 0 to 100, rounds with `pr\_round\_score`, updates score and grade, and uses SQL%ROWCOUNT = 0 to detect a missing enrollment. It logs SCORE or SCORE\_REJECTED.
* `pr\_recalculate\_gpa` returns the current GPA in both OUT parameters when nothing is graded. Otherwise it computes the R7 value, and if it changed it updates STUDENTS and logs GPA\_UPDATE with the old and new values.



**Batch and reports (Phase 3).**

* `pr\_recalculate\_all\_gpas` uses a cursor FOR loop over Active students, with a subquery counting graded courses, and calls `pr\_recalculate\_gpa` for students who reach `p\_min\_graded`. It counts changed and unchanged GPAs. The test calls it once with the default and once with named notation (`p\_min\_graded => 3`), each followed by ROLLBACK.
* `pr\_course\_report` uses an explicit outer cursor (OPEN, FETCH, CLOSE) over the department's courses and an inner cursor with the parameter `p\_course\_id`. A CASE inside the inner loop counts A to F. It prints seats left (from `fn\_seats\_left`), graded count and average per course, and ends with a department total. It is called with positional notation, named notation and no argument.



**Comparing the batch run with the Phase 0 GPA check.**

|Measure|Result|
|-|-|
|Phase 0 GPA check: students differing from R7 by more than 0.5|0|
|Default run: changed / unchanged|0 / 46|
|`p\\\\\\\_min\\\\\\\_graded => 3`: changed / unchanged|0 / 4|



**Explanation**

The Phase 0 check found 0 students whose stored GPA differs from R7 by more than 0.5. The default batch run agrees: it processed 46 students (the number of Active students with graded courses) and changed 0, so every stored GPA already matches the R7 formula. With p\_min\_graded => 3, only 4 students had three or more graded courses, so only 4 were processed (0 changed) and the other 42 were skipped.



**Registration Day test (Phase 4).**

One anonymous block sets the test conditions, runs the seven requests through a cursor FOR loop over a `SELECT ... FROM dual UNION ALL ...` query, records the four scores (the new enrollment's ID is found with SQL, not typed), recalculates two GPAs and runs the Computer Science report. It then counts this run's log rows (log\_id above the maximum seen before the test), checks that all objects are VALID, and ends with ROLLBACK and a re-count of ENROLLMENTS and REGISTRAR\_LOG.



## Lessons Learned

* How to reuse objects instead of repeating logic: `fn\_can\_enroll` calls `fn\_seats\_left`, `pr\_enroll\_student` calls `fn\_can\_enroll`, and every procedure logs through `pr\_log\_action`, so each rule lives in one place.
* Why functions must not change data (they run inside SELECT statements) and why logging therefore belongs in procedures.
* How IN, OUT and IN OUT parameters differ, and how named and positional notation are used when calling procedures.

## Challenges Faced

* Detecting a missing enrollment in `pr\_record\_score` while still logging the old score: a plain SELECT INTO raises NO\_DATA\_FOUND, so I used aggregate functions, which always return one row, and left the detection to `SQL%ROWCOUNT`.
* Modifying a score that arrives as an IN parameter, which is not allowed, so I copied it into a local variable before rounding.
* Putting the checks of `fn\_can\_enroll` in the exact required order so each test case returns the right reason.

