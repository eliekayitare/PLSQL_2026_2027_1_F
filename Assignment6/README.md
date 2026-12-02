# INSY 8311 – Database Development with PL/SQL: Assignment 6

**Student Name:** MARARA Ishimwe
**Student ID:** 20251SEN045
**Group:** F

## 1. How the triggers work together

All triggers use **trg_support_pkg** for their error messages and the maintenance mode, and reuse `round_score` and `letter_grade` from Assignment 5.

* **trg_students_validate** cleans student names and e-mails and rejects an invalid e-mail or status (R1).
* **trg_students_status_cascade** sets a student's Active enrollments to 'Dropped' when he stops being Active (R8).
* **trg_enrollments_maintenance** blocks all changes on ENROLLMENTS in maintenance mode (R10).
* **trg_enrollments_before_insert** fills the date and status and checks the student and GPA (R2, R3, R11).
* **trg_enrollments_score** checks and rounds the score and sets the grade (R5, R6).
* **trg_enrollments_audit** records every change in ENROLLMENT_AUDIT (R7).
* **trg_enrollments_capacity** checks that no course is over capacity (R4).
* **trg_courses_protect** protects courses that still have enrollments (R9).

They also work in a chain: when a student is suspended, the cascade trigger updates his enrollments, and that update fires the audit and capacity triggers.

## 2. Order for an INSERT on ENROLLMENTS

1. trg_enrollments_maintenance (before the statement)
2. trg_enrollments_before_insert (before each row)
3. trg_enrollments_score (before each row, set to run after step 2 with FOLLOWS)
4. The row is inserted
5. trg_enrollments_audit (after each row)
6. trg_enrollments_capacity (after the statement)

## 3. Design decisions

* Every error goes through `trg_support_pkg.raise_error`, so all messages have the same format and no trigger contains an error number.
* The maintenance flag is private in the package body, so it can only be changed with `set_maintenance_mode`.
* The capacity and maintenance checks are statement-level: they run once per statement, and the capacity check can query ENROLLMENTS without the mutating-table error.
* The audit trigger is AFTER row, so it records the final values.
* The WHEN clause uses 'Active' as text, because a WHEN clause cannot read package constants.

## 4. README questions

**Question 1 (Phase 3):** Putting the capacity check in the row-level trigger and running an INSERT ... SELECT gave **ORA-04091: table ENROLLMENTS is mutating**. A row-level trigger cannot read its own table while the statement is still changing it. The statement-level trigger runs after the statement has finished, so it is allowed to query the table.

**Question 2 (Phase 5):** ALTER TRIGGER is DDL, and DDL commits the open transaction automatically. If it ran inside the go-live test, the test changes would be saved and the ROLLBACK at the end would undo nothing. That is why trigger management is in a separate script.

**Question 3 (Phase 5):** The checks for 'STUDENT NOT ACTIVE' (R3), 'COURSE FULL' (R4) and 'GPA TOO LOW' (R11) in `registrar_pkg.can_enroll` are now repeated by the triggers. I would keep them, because the package gives a clear message, logs the rejection and updates its counters, while the triggers are the safety net for people who bypass the package.

## 5. Baseline results (Phase 0)

* Grade mismatches: 15 rows (13 grades one letter too high, e.g. 88 stored as A instead of B, and 2 stored in lower case, 'b' instead of 'B'). After G1 in the go-live test this query returned 0 rows.
* Capacity check: [number] rows
* Formatting check: [number] rows

## 6. Lessons Learned

* Triggers protect the data even when someone changes it with plain SQL.
* When to use BEFORE or AFTER, and row-level or statement-level triggers.
* How to use :NEW, :OLD, the WHEN clause and INSERTING / UPDATING / DELETING.
* Why the mutating-table error happens and how to avoid it.

## 7. Challenges Faced

* Test data left from Assignment 5 caused a unique-constraint error (ORA-00001) in test G5, so I had to restore the original data first.
* My ENROLLMENTS table has 70 rows instead of 75, so some counts differ from the expected results.
* The extra ORA-06512 and ORA-04088 lines in the error output were confusing at first; they only show where the error came from.
