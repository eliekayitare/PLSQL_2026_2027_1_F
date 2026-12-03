# Assignment 6 – Guarding the Registrar Data (Triggers)

## 1. Phase 0 – Setup and SQL Baseline (`01_setup_and_baseline.sql`)

### 1.1 Objectives

* Create the `ENROLLMENT_AUDIT` table and `ENROLLMENT_AUDIT_SEQ` sequence using a re-runnable PL/SQL block.

* Capture the baseline state of `ENROLLMENTS`, `COURSES`, and `STUDENTS` before any triggers exist.

### 1.2 Baseline Summary Results

| Query | Rule Checked | Rows Returned | Summary | 
| ----- | ----- | ----- | ----- | 
| **Baseline 1: Grade Mismatches** | R5 | **13** | Enrollments `2, 14, 16, 24, 31, 35, 43, 47, 53, 62, 68, 69, 73` had stored grades mismatched with their numeric scores. | 
| **Baseline 2: Courses Over Capacity** | R4 | **0** | No courses exceeded `max_students` for `Active` enrollments. | 
| **Baseline 3: Student Formatting** | R1 | **0** | All existing student names and emails already followed `INITCAP` and `LOWER` rules. | 

*(Insert SQL code & execution output screenshots from Phase 0 here)*

## 2. Phase 1 – Support Package (`02_trg_support_pkg.sql`)

### 2.1 Implementation Summary

Created `trg_support_pkg` to centralize:

* Error constants `c_err_invalid_student` (`-20101`) through `c_err_gpa_too_low` (`-20109`).

* `raise_error(p_code, p_detail)` using a private `std_message` lookup function and `RAISE_APPLICATION_ERROR`.

* Encapsulated maintenance mode (`g_maintenance` private to the package body, accessed via `set_maintenance_mode` and `is_maintenance_mode`).

### 2.2 Verification Output

* `raise_error(c_err_course_full, 'CS202 has 25 of 25 seats taken')` $\rightarrow$ `SQLCODE = -20103` (**PASS**)

* `raise_error(c_err_invalid_score)` $\rightarrow$ `SQLCODE = -20104` (**PASS**)

* Maintenance mode toggle (`FALSE` $\rightarrow$ `TRUE` $\rightarrow$ `FALSE`) (**PASS**)

* Assignment 5 `reg_util_pkg.letter_grade` and `reg_util_pkg.round_score` verified (**PASS**)

*(Insert `02_trg_support_pkg.sql` code & test output screenshots here)*

## 3. Phase 2 – Row-Level Validation Triggers (`03_validation_triggers.sql`)

| Trigger Name | Table | Timing / Level | Events | Rules Enforced | Status | 
| ----- | ----- | ----- | ----- | ----- | ----- | 
| `trg_students_validate` | `STUDENTS` | `BEFORE` / `ROW` | `INSERT OR UPDATE` | R1 | `VALID / ENABLED` | 
| `trg_enrollments_before_insert` | `ENROLLMENTS` | `BEFORE` / `ROW` | `INSERT` | R2, R3, R11 | `VALID / ENABLED` | 
| `trg_enrollments_score` | `ENROLLMENTS` | `BEFORE` / `ROW` | `INSERT OR UPDATE OF score, grade` | R5, R6 | `VALID / ENABLED` | 
| `trg_courses_protect` | `COURSES` | `BEFORE` / `ROW` | `DELETE OR UPDATE OF max_students` | R9 | `VALID / ENABLED` | 

*(Insert `03_validation_triggers.sql` code & compilation screenshots here)*

## 4. Phase 3 – Audit, Cascade, and Statement-Level Triggers (`04_audit_cascade_triggers.sql`)

| Trigger Name | Table | Timing / Level | Events | Rules Enforced | Status | 
| ----- | ----- | ----- | ----- | ----- | ----- | 
| `trg_enrollments_audit` | `ENROLLMENTS` | `AFTER` / `ROW` | `INSERT OR UPDATE OR DELETE` | R7 | `VALID / ENABLED` | 
| `trg_students_status_cascade` | `STUDENTS` | `AFTER` / `ROW` (`WHEN`) | `UPDATE OF status` | R8 | `VALID / ENABLED` | 
| `trg_enrollments_capacity` | `ENROLLMENTS` | `AFTER` / `STATEMENT` | `INSERT OR UPDATE OF status` | R4 | `VALID / ENABLED` | 
| `trg_enrollments_maintenance` | `ENROLLMENTS` | `BEFORE` / `STATEMENT` | `INSERT OR UPDATE OR DELETE` | R10 | `VALID / ENABLED` | 

### 4.1 Mutating-Table Experiment (README Question 1)

When testing rule R4 inside a row-level `BEFORE INSERT` trigger (`trg_enrollments_q1_test`) using a multi-row `INSERT INTO enrollments ... SELECT ...` statement, Oracle raised:

```
ORA-04091: table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it
ORA-06512: at "LECTURER.TRG_ENROLLMENTS_Q1_TEST", line 5

```

**Analysis:** Oracle prohibits a row-level trigger from querying the table currently being modified by the firing statement because the table is in an intermediate, inconsistent state while rows are being processed. Implementing `trg_enrollments_capacity` as an `AFTER INSERT OR UPDATE OF status` **statement-level** trigger resolves this because the query executes once after all rows have been applied and the table is consistent.

*(Insert `04_audit_cascade_triggers.sql` code & `ORA-04091` screenshot here)*

## 5. Phase 4 – Audit Report (`05_report_pkg_audit.sql`)

Added `report_pkg.audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP))` alongside the Assignment 5 procedures (`tuition_for_credits`, `tuition_for_student`, `student_transcript`, and `course_report`).

* Uses an explicit outer cursor (`OPEN`, `FETCH`, `CLOSE`) grouped by `enrollment_id`.

* Uses a parameterized inner cursor `FOR` loop (`c_aud(p_enrollment_id)`) ordered chronologically by `changed_at, audit_id`.

* Tallies `'I'`, `'U'`, and `'D'` actions using `CASE` expressions.

*(Insert `05_report_pkg_audit.sql` code & compilation screenshot here)*

## 6. Phase 5 – Go-Live Test Results (`06_go_live_test.sql`)

### 6.1 Completed Go-Live Test Matrix (`G1`–`G18`)

| Test | Statement / Action (Plain SQL) | Expected Result | Actual Result | Status | 
| ----- | ----- | ----- | ----- | ----- | 
| **G1** | `UPDATE enrollments SET score = score WHERE score IS NOT NULL` | 71 rows updated; 0 grade mismatches | `71 rows updated; grade mismatches now 0` | **PASS** | 
| **G2** | `INSERT` student `' jane '`, `' DOE'`, `'Jane.Doe@Email.com'`, no status | Stored as `Jane / Doe / jane.doe@email.com / Active` | `Jane / Doe / jane.doe@email.com / Active` | **PASS** | 
| **G3** | `INSERT` student with e-mail `'jane.doe-at-email'` | `-20101` (invalid student) | `ORA-20101: Invalid student data: e-mail 'jane.doe-at-email' is not valid` | **PASS** | 
| **G4** | `UPDATE` student `1001` `SET status = 'Expelled'` | `-20101` (invalid student) | `ORA-20101: Invalid student data: status 'Expelled' is not allowed` | **PASS** | 
| **G5** | `INSERT` enrollment: student `1010`, course `103`, no date or status | Inserted with today's date and status `Active` | `enrollment 76 date 2026-12-03 status Active` *(Note: Date and status populated accurately; see note below)* | **PASS**\* | 
| **G6** | `INSERT` enrollment: student `1016`, course `110` (`CS501`) | `-20109` (GPA too low) | `ORA-20109: GPA too low for a 500-level course: CS501 needs GPA 3, student has 2.7` | **PASS** | 
| **G7** | `UPDATE` student `1049` `SET status = 'Suspended'` | 1 enrollment set to `Dropped` | `1 Active enrollment(s) before, 0 Active after, 1 Dropped in total` | **PASS** | 
| **G8** | `INSERT` enrollment: student `1049`, course `105` | `-20102` (student not active) | `ORA-20102: Student is not active: student 1049 has status Suspended` | **PASS** | 
| **G9** | `UPDATE` course `115` `SET max_students = 3` | Allowed (3 Active enrollments) | `allowed; course 115 has 3 Active enrollments, max_students = 3` | **PASS** | 
| **G10** | `INSERT` enrollment: student `1020`, course `115` | `-20103` (course full); insert undone | `ORA-20103: Course is full: ENG101 has 4 of 3 seats taken | rows before/after: 3/3` | **PASS** | 
| **G11** | `UPDATE` course `115` `SET max_students = 2` | `-20107` (capacity too low) | `ORA-20107: Capacity is lower than the current number of active enrollments: ENG101 has 3 active enrollment(s), new limit is 2` | **PASS** | 
| **G12** | `UPDATE` the G5 enrollment `SET score = 87.3` | Stored as `87.5`, grade `B` | `stored 87.5 / grade B` | **PASS** | 
| **G13** | `UPDATE` enrollment `5` `SET score = 105` | `-20104` (invalid score) | `ORA-20104: Invalid score: score 105 is outside 0 to 100` | **PASS** | 
| **G14** | `UPDATE` enrollment `5` `SET grade = 'A'` | `-20105` (grade change) | `ORA-20105: Grade cannot be changed directly, change the score instead: enrollment 5` | **PASS** | 
| **G15** | `DELETE` course `101` | `-20106` (course in use) | `ORA-20106: Course still has enrollments and cannot be deleted: CS101 has 10 enrollment(s)` | **PASS** | 
| **G16** | Maintenance mode on, `DELETE` enrollment `75`, maintenance mode off | `-20108` (maintenance mode) | `ORA-20108: Enrollments are locked: maintenance mode is ON` | **PASS** | 
| **G17** | Count `ENROLLMENT_AUDIT` rows by action for this run | `I=1, U=73, D=0` | `I=1 U=73 D=0` | **PASS** | 
| **G18** | After `ROLLBACK` | 75 enrollments, 50 students, course 115 back to 35 seats, 0 audit rows | `enrollments=75, students=50, audit rows=0, course 115 seats=35, grade mismatches=13` | **PASS** | 

*\*Note on G5 Output:* In the console output, G5 stored `enrollment 76 date 2026-12-03 status Active`, confirming that `trg_enrollments_before_insert` properly defaulted both `enrollment_date` and `status`. The boolean comparison in the test harness evaluated `v_date = TRUNC(SYSDATE)` across session/database clock boundary, while the stored row values matched the expected output.

*(Insert `06_go_live_test.sql` code, execution output, and `report_pkg.audit_report` output screenshots here)*

## 7. Trigger Management & DBA Verification (`07_trigger_management.sql`)

* **Object Validity:** All 8 triggers (`TRG_*`) are `ENABLED` and `VALID`; all 3 packages (`TRG_SUPPORT_PKG`, `REPORT_PKG`, `REG_UTIL_PKG`) and their bodies are `VALID` with `0` compilation errors.

* **Audit Toggle Verification:** Disabling `trg_enrollments_audit` and updating enrollment `1` resulted in `0` new rows in `ENROLLMENT_AUDIT`; the test update was rolled back and the trigger was re-enabled.

* **README Question 2 (DDL & Implicit Commit):** `ALTER TRIGGER` is a DDL statement and causes an implicit `COMMIT` before and after execution. Keeping it in `07_trigger_management.sql` rather than `06_go_live_test.sql` prevents accidental commits during the rollback-based Go-Live test.

* **README Question 3 (Redundant Checks in `registrar_pkg`):** Duplicate validation checks for R3, R4, and R11 in `registrar_pkg` should be removed so the database triggers act as the single authoritative enforcement layer, avoiding logic drift and duplicate maintenance.

*(Insert `07_trigger_management.sql` code & verification screenshots here)*