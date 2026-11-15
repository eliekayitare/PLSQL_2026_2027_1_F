

All project files are saved inside the `Assignment4/` folder. They should be executed in the following order:

1. **01_setup_and_baseline.sql** – Creates the `REGISTRAR_LOG` table and `REGISTRAR_LOG_SEQ` sequence. It also runs the three baseline SQL queries.

2. **02_functions.sql** – Creates five helper functions:
   - `fn_letter_grade`
   - `fn_student_name`
   - `fn_seats_left`
   - `fn_student_average`
   - `fn_can_enroll`

   It also includes SELECT statements to test the functions.

3. **03_procedures.sql** – Creates five main procedures:
   - `pr_log_action`
   - `pr_round_score`
   - `pr_enroll_student`
   - `pr_record_score`
   - `pr_recalculate_gpa`

   Each procedure includes a short test block.

4. **04_batch_and_reports.sql** – Creates `pr_recalculate_all_gpas` and `pr_course_report`. These procedures demonstrate the use of explicit and parameterized cursors.

5. **05_registration_day_test.sql** – Runs all 15 integration tests (T1–T15) within one transaction. The script ends with a `ROLLBACK` to prevent the test changes from being permanently saved.

6. **29078_uwase_cathy_assignment4.pdf** – Contains the project report, SQL code, screenshots, and completed testing table.

# 2. Design Decisions

### Why fn_can_enroll Returns VARCHAR2 Instead of BOOLEAN

I decided to use `VARCHAR2` instead of `BOOLEAN` for the following reasons:

- **To identify the exact reason for failure:** The function checks six enrollment rules in order: STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, and GPA TOO LOW.

  Returning a message helps `pr_enroll_student` identify the exact reason why a student cannot register. It can then record that reason in `REGISTRAR_LOG` without repeating all the checks.

- **To allow testing through SQL SELECT statements:** Oracle SQL does not support the PL/SQL BOOLEAN data type in standard SELECT statements. For example, calling `SELECT fn_can_enroll(1010, 103) FROM dual;` would result in a datatype error.

  Using `VARCHAR2` allows the function to return a readable message that can easily be displayed and tested using SQL.

### Reusing Functions and Procedures

Instead of writing the same SQL statements multiple times, I reused existing functions and procedures to make the code easier to maintain.

- `fn_can_enroll` uses `fn_seats_left` to check Rule R3 rather than writing another `COUNT(*)` query.
- `pr_record_score` calls `pr_round_score` (R5) and `fn_letter_grade` (R6) to handle score rounding and grade calculation.
- All procedures that modify data call `pr_log_action` (R8). This ensures that logging is handled consistently using `REGISTRAR_LOG_SEQ`, `USER`, and `SYSDATE`.
- None of the functions or procedures contain `COMMIT` or `ROLLBACK` statements (R9). This allows the Phase 4 test script to roll back all its changes at the end.

# 3. Comparing the Phase 0 GPA Check with Phase 3 pr_recalculate_all_gpas

### Phase 0 GPA Check

In `01_setup_and_baseline.sql`, I used a query to identify students whose stored GPA differed from the calculated GPA by more than 0.5.

The calculation used was:

`LEAST(ROUND(AVG(score) / 25, 2), 4.00)`

The query returned 12 students from my database.

For example:
- Student 1046 had a stored GPA of 3.9, while the calculated GPA was 3.00.
- Student 1045 had a stored GPA of 2.8, while the calculated GPA was 3.66.

### Phase 3: pr_recalculate_all_gpas

The Phase 3 procedure works differently from the Phase 0 query.

- When called with the default value `p_min_graded => 1`, it checks all Active students who have at least one graded course. It updates their GPA whenever the stored value is different from the newly calculated value, even when the difference is less than 0.5.
- When called with `p_min_graded => 3`, it only processes students who have at least three graded courses. Students with fewer graded courses are skipped.

This explains why Phase 3 can update more students than the 12 identified in Phase 0. The first query only identified differences greater than 0.5, while the procedure updates any GPA that is different.

# 4. Lessons Learned and Challenges Faced

### Challenges Faced

**1. Handling NULL values in fn_letter_grade**

One challenge I faced was handling NULL scores. Initially, when a NULL value was passed into the CASE statement, it went to the ELSE section and returned an 'F'.

I solved this by adding the following condition at the beginning of the function:

`IF p_score IS NULL THEN RETURN NULL; END IF;`

This ensures that a NULL score returns NULL instead of an incorrect grade.

**2. Checking enrollment rules in the correct order**

Another challenge was making sure that `fn_can_enroll` checks the enrollment rules in the required order.

I used separate `BEGIN ... EXCEPTION WHEN NO_DATA_FOUND` blocks for checking students and courses.

This helped ensure that:
- The function returns STUDENT NOT FOUND before checking the student's status.
- It returns COURSE NOT FOUND before checking course availability or GPA requirements.

**3. Managing AUTOCOMMIT in SQL Developer**

During testing, I had to make sure that AUTOCOMMIT was disabled before running `05_registration_day_test.sql` using the F5 (Run Script) option.

If AUTOCOMMIT was enabled, the changes made during testing could be permanently saved instead of being removed by the final ROLLBACK.

### Lessons Learned

While working on this project, I learned several important PL/SQL concepts.

- Using `IN OUT` parameters in `pr_round_score` helped me understand how a procedure can modify a variable and pass the updated value to another operation.
- Working with explicit cursors helped me understand how to use `OPEN`, `FETCH`, and `CLOSE` to retrieve and process records.
- Using a parameterized cursor inside `pr_course_report` helped me understand how to retrieve grade information for different courses.
- I also learned how to calculate and maintain a running total for a department using cursor processing.

Overall, this project helped me improve my understanding of PL/SQL functions, procedures, exception handling, cursors, transaction management, and database business rules.