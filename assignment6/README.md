# Assignment 6: Guarding the Registrar Data — Triggers

**Author:** Kamikazi Carmen Mignonne
**Student ID:** 28848

## 1. Overview and Project Structure

In this assignment, I worked on improving the registrar database by using PL/SQL triggers and a supporting package called `trg_support_pkg`.

The main goal was to make sure that important database rules are followed whenever data is inserted, updated, or deleted. These rules include checking student eligibility, managing course capacity, validating scores, maintaining correct data formats, and keeping records of changes through an audit table.

I used triggers because they execute automatically when certain database operations take place. This means the rules are still applied whether changes are made through `registrar_pkg` or directly using SQL statements in Oracle SQL Developer.

The project also uses the packages from Assignment 5 (`reg_util_pkg` and `report_pkg`).

### Project Structure

```text
Assignment6/
├── 01_setup_and_baseline.sql
├── 02_trg_support_pkg.sql
├── 03_validation_triggers.sql
├── 04_audit_cascade_triggers.sql
├── 05_report_pkg_audit.sql
├── 06_go_live_test.sql
├── 07_trigger_management.sql
├── README.md
└── 28848_carmen_kamikazi_assignment6.pdf
```

The SQL files are organized into different phases, starting with the initial database checks, followed by package creation, trigger implementation, testing, and trigger management.

## 2. Phase 0: Baseline Results

Before creating the triggers, I checked the existing data to understand its condition. At that point, the database contained 75 enrollments and 50 students. I also checked course 115 (ENG101), which had a maximum capacity of 35 students.

I performed three checks in `01_setup_and_baseline.sql`.

| Baseline Check | Rows Returned | Results |
|---|---:|---|
| Grade mismatches | 13 | Some stored letter grades did not match the grades calculated from the scores. |
| Course capacity | 0 | No course had more active enrollments than its maximum capacity. |
| Data formatting | 0 | All student names and email addresses followed the required format. |

For example, I found cases where a score of 78.5 was stored with grade B instead of C, and a score of 88 was stored with grade A instead of B.

The formatting check did not find any problems with email addresses or student names.

**Note:** When I ran the baseline checks again at the end of `07_trigger_management.sql`, the grade mismatch query still returned 13 rows. This happened because the Go-Live testing script ends with a `ROLLBACK`, which reverses the 13 grade corrections made during test G1.

## 3. How the Triggers Work Together

The triggers and supporting package each have a specific responsibility. Together, they help maintain the correctness of the enrollment data.

### Responsibilities of the Triggers and Package

**1. `trg_support_pkg` (Phase 1)**

I created this package to keep error handling in one place. It contains error code constants ranging from -20101 to -20109 and uses the `raise_error` procedure to display consistent error messages.

It also manages maintenance mode through `set_maintenance_mode` and `is_maintenance_mode`.

**2. BEFORE Statement Trigger — R10**

The `trg_enrollments_maintenance` trigger checks whether maintenance mode is enabled.

If it is enabled, INSERT, UPDATE, and DELETE operations on ENROLLMENTS are blocked using error -20108.

**3. BEFORE Row Trigger — R2, R3, R11**

The `trg_enrollments_before_insert` trigger handles some checks before a new enrollment is inserted.

It:
- Sets the enrollment date to the current date if no date is provided.
- Sets the status to `Active` if no status is provided.
- Checks whether the student is active.
- Checks whether the student has a GPA of at least 3.0 when enrolling in a 500-level course.

If any of these requirements are not met, the appropriate error is raised.

**4. BEFORE Row Trigger — R5, R6**

The `trg_enrollments_score` trigger handles score and grade validation.

I used `FOLLOWS trg_enrollments_before_insert` to make sure the student and course checks happen first.

This trigger:
- Prevents users from changing the letter grade directly.
- Makes sure scores are between 0 and 100.
- Uses `reg_util_pkg.round_score` to round the score.
- Uses `reg_util_pkg.letter_grade` to calculate the correct letter grade.
- Sets the grade to NULL when the score is NULL.

**5. AFTER Row Trigger — R7**

The `trg_enrollments_audit` trigger records changes made to the ENROLLMENTS table.

It stores whether the operation was an INSERT, UPDATE, or DELETE using the values I, U, and D.

The audit table also stores the old and new enrollment details, including status, score, and grade, together with the database username and timestamp.

**6. AFTER Statement Trigger — R4**

The `trg_enrollments_capacity` trigger checks course capacity after a statement has finished executing.

It counts active enrollments for each course and checks whether the number exceeds the allowed maximum.

If a course exceeds its capacity, error -20103 is raised and the changes made by that statement are rolled back.

### Execution Order for a Single-Row INSERT

When a new enrollment is inserted, the triggers execute in the following order:

1. `trg_enrollments_maintenance` runs first and checks whether maintenance mode is enabled.
2. `trg_enrollments_before_insert` sets default values and checks the student's status and GPA requirements.
3. `trg_enrollments_score` checks the score and calculates the correct grade.
4. Oracle applies the row change and checks the table and foreign key constraints.
5. `trg_enrollments_audit` records the insertion in the audit table.
6. `trg_enrollments_capacity` checks whether the course has exceeded its maximum capacity.

For a statement that inserts multiple rows, the row-level triggers execute for each row. The AFTER STATEMENT trigger runs once after all rows have been processed.

## 4. Design Decisions

During implementation, I made a few decisions to make the triggers easier to manage and understand.

### Centralized Error Handling

Instead of writing error numbers directly inside every trigger, I used the constants defined in `trg_support_pkg`.

This makes error handling more consistent and also makes it easier to update error messages when needed.

### Explicit Trigger Ordering (FOLLOWS)

I used the `FOLLOWS` keyword when creating `trg_enrollments_score`.

This ensures that `trg_enrollments_before_insert` executes before the score validation trigger. It also makes the execution order easier to understand when reading the code.

### Cascade Trigger Filtering (WHEN Clause)

For the student status cascade, I used a `WHEN` condition:

`OLD.status = 'Active' AND NEW.status <> 'Active'`

This means the trigger only performs its work when a student changes from Active to another status.

When this happens, the student's active enrollments are automatically changed to Dropped. I also used `SQL%ROWCOUNT` to check how many enrollment records were updated.

### Protecting Courses Before Deletion or Capacity Reduction

I created `trg_courses_protect` to prevent two situations:

- Deleting a course that still has enrollments. This raises error -20106.
- Reducing the maximum course capacity below the current number of active enrollments. This raises error -20107.

This helps prevent invalid changes and provides clearer error messages instead of relying only on Oracle's default constraint errors.

### Audit Report Cursor Design

`report_pkg` was re-created in `05_report_pkg_audit.sql` with all four routines from Assignment 5 (`tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report`) plus the new `audit_report`, so nothing from Assignment 5 is lost.

For `report_pkg.audit_report`, I used two cursors.

The outer cursor retrieves distinct enrollment IDs that have audit records since the specified date.

The inner parameterized cursor retrieves the audit records for each enrollment.

I used a cursor FOR loop and CASE expressions to count the number of INSERT, UPDATE, and DELETE operations.

## 5. Answers to README Questions and Challenges Faced

### Question 1: Why Can't We Check Course Capacity Inside a Row-Level Trigger?

**What I Tried**

I first tried checking the number of active enrollments inside a BEFORE INSERT row-level trigger called `trg_exp_capacity`.

When I tested it using a multi-row `INSERT ... SELECT` statement, Oracle returned:

`ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it`

**What I Learned**

The screenshot of this error is in the PDF report (README question 1 section). This error occurs because Oracle does not allow a row-level trigger to query the same table that is currently being modified.

When several rows are being inserted or updated, the table is still being processed. Reading it at that moment could produce incomplete or inconsistent results.

**How I Solved It**

I moved the capacity check to an AFTER STATEMENT trigger called `trg_enrollments_capacity`.

At this stage, Oracle has finished processing the rows in the statement, so the trigger can safely check the total number of active enrollments.

I used a `GROUP BY` and `HAVING COUNT(*) > max_students` query to identify courses that exceed their capacity.

If a course exceeds the limit, the trigger raises error -20103, which prevents the statement from completing successfully.

### Question 2: Why Was ALTER TRIGGER Kept Outside the Go-Live Testing Script?

**What DDL Means for My Session**

`ALTER TRIGGER ... ENABLE` and `ALTER TRIGGER ... DISABLE` are DDL statements. Oracle issues an implicit COMMIT before and after every DDL statement, so all uncommitted changes in my session are saved permanently at that moment. A later `ROLLBACK` can no longer undo them.

**Why I Separated the Scripts**

`06_go_live_test.sql` changes data with INSERT, UPDATE and DELETE statements inside one transaction and ends with a `ROLLBACK` (test G18), so the tables return to their original state. If an `ALTER TRIGGER` ran in the middle of it, everything done so far would be committed and the final `ROLLBACK` would undo nothing.

For this reason enabling, disabling and checking the triggers is in `07_trigger_management.sql`. There, the `DISABLE` comes before the test `UPDATE`, so nothing is committed by accident, and the `ROLLBACK` only undoes that one update.

### Question 3: Are Some Checks in registrar_pkg Still Necessary After Adding Triggers?

After implementing triggers R3, R4, and R11, I noticed that some checks already performed by `registrar_pkg` were now also handled automatically by the database.

These include:

| Requirement | What Is Checked | Trigger |
|---|---|---|
| R3 | Student must have Active status before enrollment. | `trg_enrollments_before_insert` |
| R4 | Course must not exceed its maximum capacity. | `trg_enrollments_capacity` |
| R11 | Student must have a GPA of at least 3.0 for 500-level courses. | `trg_enrollments_before_insert` |

**Which Checks Became Redundant?**

The three checks in the table above are done by `can_enroll` in `registrar_pkg` and now also by the triggers. The other checks of `can_enroll` (student not found, course not found, already enrolled) are not repeated by these triggers.

**Would I Remove or Keep Them?**

I would keep them, for three reasons:

1. The package gives a readable message (`Rejected: COURSE FULL`) and writes an `ENROLL_REJECTED` row in `REGISTRAR_LOG`. A trigger only raises an error.
2. The package checks stop a bad request before any INSERT is tried.
3. The triggers still protect the tables when someone bypasses the package, so the two layers work together. If a trigger rejects a row that the package let through, the `WHEN OTHERS` handler of `enroll_student` turns the error into a `Rejected:` message.

The only cost is that the same rule exists in two places, so a change to a rule has to be made in both.

## 6. Challenges Faced During Implementation

### Testing Course Capacity and Rollback

One of the challenges was making sure the capacity trigger worked correctly when multiple rows were involved.

During test G9, I temporarily reduced the maximum capacity of ENG101 to 3. In test G10, I attempted to add a fourth active enrollment.

The trigger correctly raised error -20103.

I also checked that the failed statement did not leave a partial enrollment record in the table.

### Managing Audit Records During Go-Live Testing

Another challenge was keeping track of the audit records generated during the different tests.

In tests G1 to G16, I needed to verify the number of INSERT, UPDATE, and DELETE operations.

I used a start timestamp (`v_start`) to identify the audit records created during the testing period.

I then called `report_pkg.audit_report(v_start)` to review the results.

Finally, I used G18 to perform a ROLLBACK and check that the database had returned to its original state.

This helped me understand how triggers, audit records, and transaction management work together in Oracle.

---

**Conclusion**

Through this assignment, I learned how PL/SQL triggers can be used to enforce database rules automatically. I also gained more experience with error handling, trigger execution order, audit records, cursors, and transaction management.

One of the most important things I learned was that choosing the correct trigger type matters. For example, the course capacity check could not work properly as a row-level trigger because of the mutating table error. Moving it to an AFTER STATEMENT trigger solved the problem.

Overall, this assignment helped me understand how database triggers can protect data and maintain consistency even when users interact with the database in different ways.
