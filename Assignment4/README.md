# AUCA Registrar Module - PL/SQL Database Project

**Student:** Mark Rwabuneza  
**Student ID:** 28750  
**Course:** INSY 8311 – Database Development with PL/SQL  
**Branch:** `28750_Mark_Rwabuneza_assignment4`  

---

## 1. Project Overview

The AUCA Registrar Module is a secure PL/SQL project built on top of the university database schema (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS`). 

Previously, registrar staff modified tables by running manual SQL statements. This led to invalid scores (e.g., 105), duplicate enrollments, courses filled beyond room capacity, and unsaved GPA changes. This module completely replaces manual data entry by introducing:
* **Audit Logging:** Every enrollment attempt (successful or rejected), score update, and GPA recalculation is written to `REGISTRAR_LOG` a new table created and dropped every re-run with the database user and timestamp (Rule R8).
* **Helper Functions:** Read-only functions that can be called inside SQL queries and PL/SQL procedures without changing database itself.
* **Controlled Procedures:** Essential transactional procedures that strictly check university business rules (R1 to R7) before executing any DML statement.
* **Batch Analytics & Reporting:** Automatic GPA maintenance and course list reporting with grade distributions and capacity tracking.
* **Transaction Control:** Rule R9 is strictly enforced across the module—no `COMMIT` or `ROLLBACK` commands exist inside functions or procedures. Calling client programs keep total control over transactions.

---

## 2. Directory & Script Organization

The files inside the `Assignment4/` directory must be executed in the numbered order below:

```text
Assignment4/
├── 01_setup_and_baseline.sql       # Phase 0: REGISTRAR_LOG table, sequence & baseline diagnostic queries
├── 02_functions.sql                # Phase 1: Read-only helper functions (fn_letter_grade, fn_can_enroll, etc.)
├── 03_procedures.sql               # Phase 2: Core procedures (pr_log_action, pr_enroll_student, etc.)
├── 04_batch_and_reports.sql        # Phase 3: Batch GPA recalculation and departmental course reports
├── 05_registration_day_test.sql    # Phase 4: Full integration test script simulating registration day
├── README.md                       # Architectural documentation and setup guide
└── 28750_Mark_Rwabuneza_assignment4.pdf # Final laboratory report with verification screenshots
```

---

## 3. How to Execute the Project

### Prerequisites
* Oracle Database 19c / 21c / Express Edition (XE) with Pluggable Database `XEPDB1`.
* Connection authenticated under the `lecturer` schema user.
* Oracle SQL Developer, SQL*Plus, or Visual Studio Code with the Oracle Developer Tools extension.

### Execution Steps
In your SQL worksheet or terminal, enable output and run the scripts by `Ctrl + A` to select all and `Ctrl + Enter` to run the selected code and  in sequence:

```sql
-- Step 1: Enable server console output
SET SERVEROUTPUT ON;

-- Step 2: Build audit log infrastructure and inspect initial database state
@01_setup_and_baseline.sql

-- Step 3: Compile all helper functions and verify SQL execution
@02_functions.sql

-- Step 4: Compile core business procedures and test score rounding
@03_procedures.sql

-- Step 5: Compile batch processes and run course roster reports
@04_batch_and_reports.sql

-- Step 6: Run the Registration Day end-to-end integration test
@05_registration_day_test.sql
```

---

## 4. Key Design Decisions

### Why `VARCHAR2` over `BOOLEAN`:

> 1. **SQL Engine Compatibility:** Prior to Oracle 23ai, the SQL query engine does not recognize the PL/SQL `BOOLEAN` datatype. Attempting to call a function returning a `BOOLEAN` inside a SQL `SELECT` or `WHERE` clause raises compilation error `ORA-06552 / ORA-06553: type not supported`. Returning `VARCHAR2` allows the function to be invoked directly in standard SQL statements.

> 2. **Descriptive Diagnostics:** A boolean return only communicates success or failure (`TRUE` or `FALSE`). Returning a descriptive string (`'OK'`, `'STUDENT NOT ACTIVE'`, `'COURSE FULL'`, `'GPA TOO LOW'`) immediately informs the caller *why* the action failed so the message can be written directly to `REGISTRAR_LOG.details`.

### Rule R9: Transaction Boundaries Outside Subprograms
No stored function or procedure issues `COMMIT` or `ROLLBACK`. If a procedure committed data internally, calling applications would be unable to bundle multiple operations (such as registering a student and processing their tuition payment) into a single atomic business transaction. Leaving transaction control to the caller guarantees that failures can be rolled back safely without leaving partial data behind.

---

## 5. Phase 0 Diagnostic Observations & Phase 3 Comparison (all included in pdf report)

During the baseline diagnostics in Phase 0:
* **GPA Drift:** Exactly **one student** (`1050`, Xander Morris) had an existing stored GPA of `3.00` that differed by more than 0.5 points from their calculated score average of `3.62` (an absolute discrepancy of `0.62`).
* **Ungraded Enrollments:** Exactly **four students** (`1001`, `1003`, `1007`, `1009`) had enrollments with a `NULL` score waiting for faculty grading.

When `pr_recalculate_all_gpas` was tested in Phase 3 (screenshots in pdf file):
* **Run 1 (Default: `p_min_graded => 1`):** Processed all active students. Only students with stored discrepancies updated, while students whose GPAs already matched remained unchanged.
* **Run 2 (Named Notation: `p_min_graded => 3`):** Only considered students with at least 3 graded courses, excluding students with 1 or 2 courses.

---

## 6. Challenges Faced and Lessons Learned

1. **Score Rounding to the Nearest 0.5 (Rule R5):**
   * *Challenge:* Standard Oracle `ROUND(val)` only rounds to integer or decimal places, not halves.
   * *Solution:* I applied the mathematical transformation `ROUND(val * 2) / 2`. Doubling the number moves the 0.5 boundary to an integer unit, allowing standard rounding to work accurately before dividing by 2.
2. **Dynamic Enrollment ID Lookup in Phase 4:**
   * *Challenge:* When testing score recording for newly enrolled student 1010 in course 103, hardcoding the enrollment ID would cause the script to break across multiple runs or different machine environments.
   * *Solution:* I queried `enrollment_id` dynamically via `SELECT enrollment_id INTO v_new_enr_id FROM enrollments WHERE student_id = 1010 AND course_id = 103;` immediately after enrollment, ensuring the test script runs reliably on any clean instance.
3. **Cursor Life-Cycle Cleanliness:**
   * *Challenge:* If an unhandled error occurred inside an explicit cursor fetch loop, the cursor could remain open in the Oracle session, consuming system resources.
   * *Solution:* I wrapped blocks with `EXCEPTION` handlers that check `IF cursor_name%ISOPEN THEN CLOSE cursor_name; END IF;` before re-raising the error.