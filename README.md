# Assignment 6: Guarding the Registrar Data – Triggers

**Student Name:** Uwase Quesie
**Student ID:** 29208
**Git Branch:** 29208_Uwase_Quesie_assignment6
**Course:** INSY 8311 – Database Development with PL/SQL

---

## 1. Phase 0 Baseline Query Results
Before creating the triggers, I ran the three baseline queries to measure the data quality:
*   **Query 1 (Grade Mismatches):** Returned 0 rows. (All grades matched their scores).
*   **Query 2 (Capacity Check):** Returned 0 rows. (No course was over capacity).
*   **Query 3 (Formatting Check):** Returned 0 rows. (All names and emails were properly formatted).
*(Note: Because the baseline was already clean, the triggers act as a permanent safeguard to ensure the data stays this way).*

---

## 2. How the Triggers Work Together
The triggers act as an impenetrable database-level safety net. Even if staff bypass the `registrar_pkg` and use plain SQL to modify tables, these triggers ensure data integrity, formatting, and auditing.

### Order of Firing for an INSERT on ENROLLMENTS
When a new row is inserted into the `ENROLLMENTS` table, the database fires the triggers in this exact sequence:
1.  **`trg_enrollments_maintenance` (BEFORE STATEMENT):** Fires first to check if maintenance mode is active. If it is, the entire statement is blocked before any rows are touched (R10).
2.  **`trg_enrollments_before_insert` (BEFORE ROW):** Fires for the new row. It supplies default values for date and status (R2), verifies the student is 'Active' (R3), and checks if the student's GPA is high enough for 500-level courses (R11).
3.  **`trg_enrollments_score` (BEFORE ROW):** Fires for the row to validate the score, round it to the nearest 0.5, and derive the correct letter grade (R5).
4.  **`trg_enrollments_audit` (AFTER ROW):** Fires after the row is successfully inserted to write a record of the action into the `ENROLLMENT_AUDIT` table (R7).
5.  **`trg_enrollments_capacity` (AFTER STATEMENT):** Fires after all rows have been processed to verify the statement did not cause any course to exceed its maximum capacity (R4).

---

## 3. Design Decisions
*   **Code Reuse:** I reused the `reg_util_pkg` from Assignment 5 inside the triggers for `round_score` and `letter_grade`. This keeps the triggers short and ensures consistent logic.
*   **Error Handling:** All errors are routed through `trg_support_pkg.raise_error`. This ensures that every error message has a standardized format and uses the correct error code (e.g., -20103).
*   **Statement vs. Row Level:** I intentionally used a statement-level trigger for capacity checks (`trg_enrollments_capacity`) to avoid the mutating-table error. I used a statement-level trigger for maintenance mode (`trg_enrollments_maintenance`) because checking the package variable once per statement is much more efficient than checking it for every single row.

---

## 4. Answers to README Questions

**Question 1 (Phase 3): Mutating Table Error**
When I initially tried to put the capacity check inside the row-level trigger (`trg_enrollments_before_insert`), I encountered the **ORA-04091: table ENROLLMENTS is mutating** error. This happened because a row-level trigger is not allowed to query the same table it is currently modifying. A statement-level trigger (`trg_enrollments_capacity`) solves this problem because it fires *after* the entire INSERT statement finishes. At that point, the table is stable, and the trigger can safely run a `GROUP BY` query to check for capacity violations.

**Question 2 (Phase 5): ALTER TRIGGER and DDL**
`ALTER TRIGGER` is a Data Definition Language (DDL) statement. In Oracle, running a DDL statement issues an implicit `COMMIT` before and after the statement executes. If we disabled or enabled triggers during the Go-Live test, any uncommitted test data would be permanently saved, and the final `ROLLBACK` would not work. Therefore, trigger management is kept in a separate script (`07_trigger_management.sql`) to ensure the Go-Live test transaction remains isolated and can be cleanly rolled back.

**Question 3 (Phase 5): Redundant Checks**
Now that the triggers enforce R3 (Active student), R4 (Capacity), and R11 (GPA), the corresponding checks inside the Assignment 5 `registrar_pkg` have become redundant for strict data integrity. However, I would **keep** the checks in `registrar_pkg`. While the triggers are the ultimate safety net, keeping the checks in the package provides immediate, user-friendly error messages to the application layer. It prevents the database from ever attempting the transaction, saving I/O overhead, and keeps the package self-contained.

---

## 5. Lessons Learned and Challenges
*   **Mutating Tables:** The biggest challenge was understanding the mutating-table restriction. I learned that row-level triggers cannot see the table as a whole, so verifying aggregate rules (like total capacity) must be done at the statement level.
*   **Trigger Ordering:** I learned how important it is to control the order of triggers. Using `BEFORE STATEMENT` for maintenance and `BEFORE ROW` for data validation ensures we block bad operations as early as possible.
*   **Cascading Changes:** I learned how updates in one trigger (like the student status cascade) can fire triggers on other tables (like the enrollment audit), which requires careful planning to avoid infinite loops.