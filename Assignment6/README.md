# Guarding the Registrar Data – PL/SQL Triggers (INSY 8311)

**Author:** Mark Rwabuneza | **ID:** 28750 | **Branch:** `28750_mark_rwabuneza_assignment6`

---

## 1. How the System Works

In Assignment 5, rules only ran if someone used `registrar_pkg`. This project puts rules R1–R11 directly onto the database tables using triggers so that even direct SQL edits are checked automatically:

* **`trg_support_pkg`:** Stores error codes (`-20101` to `-20109`), formats error messages, and controls the maintenance mode switch.
* **`STUDENTS` Triggers:** Cleans names and emails (`trg_students_validate`) and automatically drops active courses if a student stops being `'Active'` (`trg_students_status_cascade`).
* **`COURSES` Trigger:** Stops anyone from deleting a course with students or lowering `max_students` below current active enrollments (`trg_courses_protect`).
* **`ENROLLMENTS` Triggers:** Blocks edits during maintenance mode, sets default dates/statuses, checks active status and 500-level GPA requirements, rounds scores to `0.5`, locks direct grade changes, logs all edits to `ENROLLMENT_AUDIT`, and checks class capacity.
* **`report_pkg.audit_report`:** Prints a clean history of every change recorded in `ENROLLMENT_AUDIT`.

---

## 2. Firing Order for an `INSERT` on `ENROLLMENTS`

When a new row is inserted into `ENROLLMENTS`, Oracle runs the triggers in this exact order:

1. **`trg_enrollments_maintenance` (`BEFORE STATEMENT`):** Stops the insert immediately if maintenance mode is ON (`-20108`).
2. **`trg_enrollments_before_insert` (`BEFORE EACH ROW`):** Fills in today's date and `'Active'` status if blank, checks that the student is `'Active'` (`-20102`), and checks that GPA is at least `3.0` for 500-level courses (`-20109`).
3. **`trg_enrollments_score` (`BEFORE EACH ROW`):** Checks that any score is between `0` and `100`, rounds it to `0.5`, and sets the letter grade.
4. **`trg_enrollments_audit` (`AFTER EACH ROW`):** Saves an `'I'` (Insert) record into `ENROLLMENT_AUDIT`.
5. **`trg_enrollments_capacity` (`AFTER STATEMENT`):** Counts active students per course and rolls back the insert if any class is over `max_students` (`-20103`).

---

## 3. Phase 0 Baseline Row Counts

* **Grade Mismatches:** `13` rows (stored letter grades did not match the numeric score).
* **Capacity Check:** `0` rows (no course exceeded `max_students`).
* **Formatting Check:** `0` rows (all student names and emails were already formatted properly).

---

## 4. Answers to Assignment Questions

1. **Why did checking capacity inside `trg_enrollments_before_insert` cause `ORA-04091`, and how does a statement-level trigger fix it?**
   During a multi-row `INSERT ... SELECT`, `ENROLLMENTS` is still in the middle of changing, so Oracle blocks row-level triggers from querying the same table (`ORA-04091: table is mutating`). Moving the check to an `AFTER STATEMENT` trigger (`trg_enrollments_capacity`) lets all rows finish inserting first, then safely counts total enrollments once at the end.
2. **Why is `ALTER TRIGGER` kept out of the Go-Live test script?**
   `ALTER TRIGGER` is a DDL command, which triggers an automatic `COMMIT` in Oracle. Putting it inside `06_go_live_test.sql` would permanently save the test data before the final `ROLLBACK` could undo it.
3. **Which checks in `registrar_pkg` are now redundant, and should we keep or remove them?**
   Checks for inactive students (R3), full courses (R4), and low GPA on 500-level courses (R11) inside `registrar_pkg.can_enroll` are now also handled by triggers. I would **keep** them in `registrar_pkg` so the application can return clean rejection messages and log failed attempts nicely, while the triggers protect the tables from raw SQL edits.

---

## 5. How to Run

Connect as `lecturer` in `XEPDB1` and run the scripts in order:
1. `01_setup_and_baseline.sql` – Creates `ENROLLMENT_AUDIT` and runs Phase 0 checks.
2. `02_trg_support_pkg.sql` – Creates `trg_support_pkg` and tests error codes.
3. `03_validation_triggers.sql` – Creates `BEFORE` row validation triggers.
4. `04_audit_cascade_triggers.sql` – Creates audit, cascade, capacity, and maintenance triggers.
5. `05_report_pkg_audit.sql` – Adds `audit_report` to `report_pkg`.
6. `06_go_live_test.sql` – Runs tests `G1`–`G18` and rolls back all test changes.
7. `07_trigger_management.sql` – Checks trigger status, tests disabling/enabling audit logging, and re-runs baseline queries.

---

## 6. Challenges Faced & Lessons Learned

* **Challenge:** Writing `%TYPE` inside `CREATE TABLE enrollment_audit` caused a syntax error because `%TYPE` only works in PL/SQL, not SQL `CREATE TABLE` statements. Switching to standard SQL data types (`NUMBER`, `VARCHAR2(20)`, `NUMBER(5,2)`, `VARCHAR2(2)`) fixed it.
* **Lesson Learned:** Packages keep application workflows organized, while triggers guarantee that no direct SQL change can ever break database rules.