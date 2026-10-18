

# INSY 8311 - Assignment 3: Cursors and Advanced Data Processing

**Course:** INSY 8311 - Database Development with PL/SQL
**Students:** MICO SHINGIRO Abou Nasaire (20251SEN235) and Nsabimana Gervais (29193)
**Script:** `20251SEN235_29193_assignment3.sql`

## Steps to run the script

1. Start an Oracle database that has the INSY 8311 schema installed
   (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, `DEPARTMENTS`).
2. Open **Oracle SQL Developer** (SQL*Plus also works).
3. Create/open a connection to the database (host `localhost`, port `1521`, the
   XEPDB1 service and the lab user from the install guide) and connect.
4. Open `20251SEN235_29193_assignment3.sql` (**File > Open**).
5. Turn on output with `SET SERVEROUTPUT ON;` (each block already sets it, but
   run it yourself if you execute statements one by one).
6. Run everything with **Run Script (F5)**, or run one question at a time by
   selecting from the `-- TASK` header down to the `/` and pressing
   **Run Statement (Ctrl+Enter)**.
7. Read the results in the **Script Output** pane.
8. For **E1**, run the block four times, changing `v_report` to `'HONOURS'`,
   `'PROBATION'`, `'NEW_INTAKE'` and an unknown value such as `'OTHER'`.
9. `B1`, `B2` and `F1` change data and end with `ROLLBACK` so the tables return
   to their original state for the other questions.

---

## How each question was written (steps and challenges)

# A1 - Plain SQL ranked list
**Steps we took**
1. We needed one row per student with an average score, so we started from
   `STUDENTS` and joined `ENROLLMENTS` on `student_id`.
2. Only graded rows count, so we added `WHERE e.score IS NOT NULL`.
3. We grouped by the student (`GROUP BY s.student_id, s.first_name, s.last_name`)
   so the averages are per student.
4. We selected `COUNT(e.score)` (number of graded courses), `ROUND(AVG(e.score),1)`
   and `MAX(e.score)`.
5. To keep only strong students we used `HAVING AVG(e.score) >= 85` (HAVING,
   because the condition is on the aggregated average).
6. We added `RANK() OVER (ORDER BY AVG(e.score) DESC)` as the position and
   ordered by it.

**Result:** the query returned 28 students with an average score of 85 or above.

**Challenges and how we solved them**
- *Filter before or after grouping?* Putting `score IS NOT NULL` in `WHERE`
  keeps only graded rows before the average is taken; using `HAVING` for the
  same thing gave wrong counts, so we kept the null filter in `WHERE` and the
  average filter in `HAVING`.
- *RANK over a grouped result.* We first tried `RANK() OVER (ORDER BY avg_score)`
  with the alias, which failed; the fix was to rank on the aggregate itself,
  `AVG(e.score)`, inside the window.

# A2 - Fill rate for courses 101 to 115
**Steps we took**
1. This question forbids cursors, so we used a numeric `FOR v_course_id IN 101..115`
   loop (the Chapter 2 method).
2. Inside the loop we used `SELECT ... INTO` to fetch each course, declaring the
   variables with `%TYPE` so their types always match the table columns.
3. The number of enrolled students came from a scalar subquery
   `(SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id)`.
4. We computed `v_fill_rate := ROUND(v_enrolled / v_max_students * 100, 1)`.
5. A `CASE` turned the fill rate into `Low Demand`, `Moderate Demand` or
   `High Demand`, and three `IF` statements counted each label.
6. We printed one line per course and the three totals after the loop.
7. We wrapped the `SELECT INTO` in a small `BEGIN ... EXCEPTION` so a missing
   course id prints `not found` instead of stopping the whole loop.

--Challenges and how we solved them--
- *`NO_DATA_FOUND` stops the loop.* If a course id does not exist, `SELECT INTO`
  raises `NO_DATA_FOUND` and the block aborts. We fixed it with the inner
  `EXCEPTION WHEN NO_DATA_FOUND` handler.
- *Division by zero.* Fill rate divides by `max_students`; since every course has
  a positive capacity here it is safe, but we noted that a zero would raise
  `ZERO_DIVIDE` and a `NVL`/`CASE` guard would be needed in general.
- *This runs one query per course* because `SELECT INTO` executes once per loop
  pass (15 queries). A parameterized cursor or a cursor FOR loop over the courses
  would return all courses in one query instead.

# B1 - Bulk UPDATE with SQL%ROWCOUNT and SQL%FOUND
**Steps we took**
1. We wrote a single `UPDATE enrollments SET status = 'Completed'` so the whole
   change is one implicit cursor.
2. Instead of typing Mathematics course ids we filtered with a subquery on
   `COURSES.department = 'Mathematics'`, and kept `score IS NOT NULL` so only
   graded enrollments change.
3. Right after the UPDATE we tested `SQL%FOUND` (did any row match?) and printed
   `SQL%ROWCOUNT || ' enrollment(s) marked as Completed'`.
4. We ended with `ROLLBACK` and printed `Changes rolled back`.

**Challenges and how we solved them**
- *Attribute values must be read immediately.* `SQL%ROWCOUNT` and `SQL%FOUND`
  refer to the most recent statement, so we read them straight after the UPDATE
  (before any other statement). Reading them later gave unexpected values.
- *Keeping the database identical.* The assignment requires the lab data to stay
  unchanged, so we ended with `ROLLBACK`; we added a comment saying that `COMMIT`
  would have made the `Completed` status permanent.

# B2 - DELETE with SQL%NOTFOUND (run twice)
**Steps we took**
1. We declared `v_student_id` and `v_course_id` with `%TYPE`.
2. We wrote `DELETE FROM enrollments WHERE student_id = v_student_id AND
   course_id = v_course_id`.
3. We tested `SQL%NOTFOUND`: if true we printed
   `No enrollment found for student X in course Y`, otherwise `Enrollment removed`.
4. We ended each run with `ROLLBACK`.
5. We ran the block twice: student 1050 / course 999 (nothing deleted) and
   student 1050 / course 105 (one row deleted).

**Challenges and how we solved them**
- *`%NOTFOUND` meaning.* It is true when the DELETE matched zero rows. We verified
  it by running the two cases on purpose and confirming the two different messages.
- *Why `SQL%ISOPEN` is always false.* For implicit cursors Oracle opens and closes
  the cursor automatically around the statement, so by the time the block can read
  `SQL%ISOPEN` the cursor is already closed - it can never be seen as open.

# C1 - Explicit cursor with OPEN, FETCH, CLOSE and %ROWTYPE
**Steps we took**
1. We declared cursor `c_cohort` selecting `student_id`, the full name, `email`
   and `gpa` for `enrollment_date = DATE '2024-09-01'`, ordered by GPA descending.
2. We declared a `%ROWTYPE` record `r_student c_cohort%ROWTYPE` so one variable
   holds the whole fetched row.
3. We used the manual pattern: `OPEN`, then `LOOP` with `FETCH ... INTO`,
   `EXIT WHEN c_cohort%NOTFOUND`, and `CLOSE` after the loop.
4. Inside the loop we numbered each line, added `gpa` to a running sum and counted
   only the non-null GPAs (the average must be computed in the loop, not with AVG).
5. After closing we printed the total students and the cohort average GPA.

**Challenges and how we solved them**
- *Missing the exit test.* Forgetting `EXIT WHEN ...%NOTFOUND` gives an infinite
  loop or repeated garbage rows, so every FETCH loop here ends with that test right
  after the FETCH (before using the row).
- *Formatting the GPA.* `to_char(gpa, 'FM990.0')` prints one decimal without a
  leading space; plain concatenation printed too many decimals, so we used FM
  format models.
- *NULL GPAs.* Adding a null to the sum would ruin the average, so we guarded with
  `if r_student.gpa is not null`.

# C2 - Cursor attributes %ISOPEN and %ROWCOUNT
**Steps we took**
1. We declared cursor `c_emp` over `EMPLOYEES` ordered by `salary DESC NULLS LAST`.
2. Before opening, we used `IF c_emp%ISOPEN` to print the state (CLOSED), then
   `OPEN c_emp` and printed the state again (OPEN).
3. We fetched in a loop and used `c_emp%ROWCOUNT` (not a separate counter) both to
   number each line and to stop after 5 rows: `EXIT WHEN c_emp%ROWCOUNT >= 5`.
4. After the loop we printed `%ROWCOUNT`, `CLOSE`d the cursor and printed the state
   a third time.

**Challenges and how we solved them**
- *Stopping at five.* We first tried a manual counter; the assignment wants
  `%ROWCOUNT`, so we moved the `EXIT WHEN ...%ROWCOUNT >= 5` after printing the row.
- *Why `%ROWCOUNT` is 5, not 40.* `%ROWCOUNT` counts the rows fetched from this
  cursor so far, not the rows in the table. Because we stop after five fetches it
  prints 5.
# D1 - Parameterized cursor over courses 101, 103 and 110
**Steps we took**
1. We declared `c_roster (p_course_id NUMBER)` returning the student name, score
   and grade, ordered by score (highest first, ungraded last via `NULLS LAST`).
2. We put the three course ids in a `SYS.ODCINUMBERLIST` collection and looped over
   it with `FOR i IN 1..v_ids.COUNT`.
3. For each id we printed the course name and used a cursor FOR loop
   `FOR r IN c_roster(v_ids(i))` to list each student, printing `Not graded` for a
   null score.
4. We counted students and graded students, summed the graded scores and printed
   the average of the graded scores.

**Challenges and how we solved them**
- *Cursor with a parameter.* The parameter is passed with the cursor FOR loop
  (`c_roster(v_ids(i))`), and it is only used inside the cursor's `WHERE` clause.
- *Averaging correctly.* We averaged only graded scores (`v_sum / v_graded`), not
  all students, otherwise the null scores would break the result.
- *Ordering ungraded last.* `ORDER BY e.score DESC NULLS LAST` keeps the markless
  students at the bottom instead of at the top.

# D2 - Staff above their department average (nested cursors)
**Steps we took**
1. We used an outer cursor FOR loop over `DEPARTMENTS` (`FOR d IN (SELECT ...)`).
2. For each department we computed its average salary with a `SELECT AVG(salary) INTO`
   (scalar, one row, so it is safe).
3. We declared an inner cursor `c_above (p_department, p_min_salary)` that returns
   the employees of that department earning more than `p_min_salary`, ordered by salary.
4. We passed the department name and its average as the parameters and printed each
   employee with the distance above the average (`salary - v_avg`).
5. Departments with no staff printed `No staff in this department`, and we kept a
   running total printed at the end.

**Challenges and how we solved them**
- *Nested loops.* The inner cursor is opened and closed once per department by its
  own cursor FOR loop, so the outer loop keeps running correctly.
- *Empty departments.* `AVG` over no rows returns NULL, which would make the inner
  cursor return nothing; we tested `IF v_avg IS NULL` first and printed the special
  message.
- *Passing the average.* The average is only known inside the outer loop, so it had
  to be passed to the inner cursor as a parameter rather than hardcoded.

# E1 - One SYS_REFCURSOR, three reports
**Steps we took**
1. We declared `v_cursor SYS_REFCURSOR` and a `v_report` string.
2. With `IF/ELSIF` we `OPEN v_cursor FOR` a different query in each branch, all
   returning the same four columns (`student_id`, full name, `gpa`, `enrollment_date`).
3. The final `ELSE` prints `Unknown report type` and does not open the cursor.
4. We read the rows with one common fetch loop and printed the count with
   `v_cursor%ROWCOUNT`, then closed the cursor.
5. We ran the block four times, once per value of `v_report`.

**Challenges and how we solved them**
- *Guard before fetching.* If an unknown value is used, the cursor is never opened,
  so fetching would fail. We used `IF v_cursor%ISOPEN` before the fetch loop.
- *Same columns in every branch.* The single fetch loop requires every query to
  return the same number and types of columns, so we kept the select lists identical.
# F1 - Score curve with FOR UPDATE and WHERE CURRENT OF
**Steps we took**
1. We declared `c_curve` over the graded course 101 rows scored below 80, with
   `FOR UPDATE OF score, grade` to lock those rows.
2. In a cursor FOR loop we added 3 points but capped at 100 using
   `LEAST(r.score + 3, 100)`.
3. We recalculated the letter grade with the Assignment 2 scale using a `CASE`.
4. We updated the row with `UPDATE enrollments ... WHERE CURRENT OF c_curve`, so
   only the row we just fetched changes.
5. We printed each change, then the count, then `ROLLBACK`.

**Challenges and how we solved them**
- *`WHERE CURRENT OF` needs `FOR UPDATE`.* Using `WHERE CURRENT OF` without
  `FOR UPDATE OF` in the cursor raises `ORA-02014`; adding `FOR UPDATE OF score,
  grade` fixed it.
- *Capping at 100.* `r.score + 3` alone could exceed 100, so we used `LEAST`.
- *What FOR UPDATE protects.* It locks the selected rows so no other session can
  change them between the read and the write (avoiding lost updates); the locks
  are released on `COMMIT` or `ROLLBACK`.
# G1 - Combined Computer Science report
**Steps we took**
1. We declared an explicit outer cursor `c_cs` over the Computer Science courses in
   `course_code` order and fetched it manually with `OPEN`/`FETCH`/`EXIT WHEN`/`CLOSE`.
2. We declared an inner parameterized cursor `c_enr (p_course_id)` over the enrollments
   of one course.
3. In pass 1 over the inner cursor we counted enrolled and graded students and
   tracked the sum, minimum and maximum of the graded scores.
4. We computed the average and used a `CASE` to label the course `Strong`,
   `Satisfactory`, `Needs Attention` or `No results yet`.
5. We printed the course header and stats, then in pass 2 we listed the students
   scoring below the course average.
6. We updated the running totals (courses processed, best average, below-average
   students) and printed the summary after the outer loop closed.

**Challenges and how we solved them**
- *Resetting variables each iteration.* We reset `v_enrolled`, `v_graded`, `v_sum`,
  `v_min`, `v_max`, `v_avg` and `v_below` at the top of every course; forgetting
  this made the totals from the previous course leak into the next.
- *Min and max with nulls.* We only touched `v_min`/`v_max` for non-null scores and
  initialised them to NULL, checking `IS NULL` before comparing.
- *Two passes over the same cursor.* A cursor can be re-opened by its FOR loop, so
  we ran the inner cursor once for the totals and once for the below-average names.
- *Wrapped output.* Long values such as the instructor name wrap in the output pane;
  this is only display wrapping and does not affect the data.

