Assignment 6: Guarding the Registrar Data – Triggers
Student Name: Uwizeye Olga
Student ID: 29586
Branch:29586_olga_uwizeye_assignment6


Overview of the Solution
This project moves the data integrity rules of the Registrar Module from the application layer (PL/SQL packages) directly into the database layer using triggers. The solution is supported by a new package, `trg_support_pkg`, which centralizes error codes and handles the maintenance mode flag. Reusable logic from Assignment 5 (`reg_util_pkg`) is utilized for grade calculations.


 Trigger Firing Order for an INSERT on ENROLLMENTS

When a new enrollment is inserted, the database fires the triggers in the following specific order:
1. `trg_enrollments_maintenance` (BEFORE STATEMENT): Checks if maintenance mode is active. If true, the whole statement is rejected.
2. `trg_enrollments_before_insert`(BEFORE ROW): Validates that the student is Active and checks the GPA requirement for 500-level courses. It also sets default values for date and status.
3. `trg_enrollments_score` (BEFORE ROW): Checks if a score is provided, rounds it to the nearest 0.5, and dynamically derives the correct letter grade.
4. `trg_enrollments_audit` (AFTER ROW): Writes the insert action and the new values to the `ENROLLMENT_AUDIT` table.
5. `trg_enrollments_capacity`(AFTER STATEMENT): Finally, this statement-level trigger checks if the new inserts caused any course to exceed its maximum capacity.

Design Decisions

Centralized Error Handling: Instead of hardcoding error numbers (like `-20103`) inside the triggers, I routed all errors through `trg_support_pkg.raise_error`. This ensures every error message follows the exact same format and makes future maintenance easier.

Row vs. Statement Level: I used row-level triggers for validations that affect specific rows (like cleaning student names or calculating scores). I used statement-level triggers for rules that require looking at the whole table (like the capacity check and maintenance mode) to avoid mutating table errors.

Audit Table:The `ENROLLMENT_AUDIT` table captures both `:OLD` and `:NEW` values. The `action` column ('I', 'U', 'D') makes it easy for the `audit_report` procedure to count the exact number of changes.


Phase 0: Setup and SQL Baseline


Before writing any triggers, I ran the three baseline queries to measure the current state of the data.

Query 1 (Grade mismatches):Got 13. This shows the number of enrollments where the stored grade does not match the score.

Query 2 (Capacity check):0 rows returned. This means there are currently no courses where the number of Active enrollments exceeds the `max\_students` limit. An empty result is valid, as the data currently respects the capacity rules.

Query 3 (Formatting check):0 rows returned.This indicates that all existing student data is already clean; all emails are in lowercase, and all first/last names are in proper case (INITCAP). 

Note for Phase 5 Testing:

Because Query 3 returned 0 rows, I know that the existing data is already clean. To prove that the `trg\_students\_validate` trigger works during the Phase 5 Go-Live test, I will need to rely on Test G2, which deliberately inserts messy data (e.g., 'jane', 'DOE', 'Jane.Doe@Email.com') to verify that the trigger successfully cleans it up to 'Jane', 'Doe', 'jane.doe@email.com'.

README Questions

Question 1: The Mutating Table Error


As instructed, I attempted to put the R4 capacity check inside the row-level trigger trg\_enrollments\_before\_insert and tested it by running an INSERT ... SELECT statement.



The Error: The insert failed and returned ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it 

What it means: A row-level trigger (FOR EACH ROW) fires once for every single row being inserted. When using an INSERT ... SELECT statement, Oracle is actively modifying the ENROLLMENTS table. Because my trigger tried to run a SELECT COUNT(\*) on the exact same ENROLLMENTS table while it was still in the middle of being updated, Oracle blocked it. Oracle prevents this to avoid reading inconsistent, half-finished data.

Question 2 (ALTER TRIGGER is DDL): ALTER TRIGGER ... DISABLE/ENABLE performs an implicit COMMIT on the session's pending transaction. That's why trigger management is kept out of the Go-Live test script — the whole Go-Live test must run in one transaction and end with ROLLBACK. If you disabled a trigger mid-test, the ROLLBACK would not undo anything, breaking the G18 verification.


Question 3 (redundant checks): Rules R3 (active student), R4 (capacity), R11 (GPA) are now enforced by triggers. The registrar_pkg procedures that duplicate these checks are now redundant for data integrity, but you should keep them to provide friendly error messages, keep business logic centralized for PL/SQL clients, and avoid a round-trip to the trigger failure. Remove only if you want minimal code and rely solely on trigger errors.

Challenges and Lessons Learned

Challenge: Handling the `PLS-00103` error in Phase 5 when trying to print `SELECT` queries directly in `DBMS_OUTPUT.PUT_LINE`. 
  Lesson:I learned that in PL/SQL, I must first fetch the query result into a variable using `SELECT INTO`, and then print that variable.
Challenge:Understanding how cascading updates affect triggers. When `trg_students_status_cascade` updates enrollments, it fires the audit trigger.
  Lesson:This taught me that triggers can chain-react. I had to ensure that the cascading update to 'Dropped' still logged an audit trail, which my `trg_enrollments_audit` successfully did.
Challenge:The Mutating Table error (ORA-04091) during testing.
  Lesson:I learned the critical architectural difference between row-level and statement-level triggers, and how to use the `HAVING` clause properly in a statement-level trigger to check constraints across the whole table.



