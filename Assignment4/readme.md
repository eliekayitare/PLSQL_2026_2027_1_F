# Assignment 4 (Project): The AUCA Registrar Module - Procedures and Functions

- **Student:** Hirwa Elysee
- **Student ID:** 29058
- **Branch:** `29058_Hirwa_Elysee_assignment4`
- **Course:** INSY 8311 - Database Development with PL/SQL

## Prerequisites

Before running anything, make sure you have:

- Oracle Database 21c XE installed and running locally.
- The pluggable database XEPDB1 mounted and accessible.
- Oracle SQL Developer or VS Code (with the Oracle SQL Developer extension).
- Starter tables created and populated using the script from the course starter PDF:
  - STUDENTS
  - COURSES
  - ENROLLMENTS
  - EMPLOYEES
  - DEPARTMENTS

## Database Connection

Open SQL Developer or VS Code and connect using these details:

| Field | Value |
| :--- | :--- |
| Host | localhost |
| Port | 1521 |
| Service Name | XEPDB1 |
| Username | lecturer |
| Password | AUCA2025 |

Test the connection first, then connect.

## How to Run

1. Open your terminal or SQL worksheet and navigate to your `Assignment4/` directory.
2. Ensure your active database connection is pointing to `XEPDB1` under the `lecturer` user.
3. Make sure server output is enabled by running:

   ```sql
   SET SERVEROUTPUT ON SIZE UNLIMITED;
   ```

4. Run the scripts in the following numerical order:

   - `01_setup_and_baseline.sql`
   - `02_functions.sql`
   - `03_procedures.sql`
   - `04_batch_and_reports.sql`
   - `05_registration_day_test.sql`

**Important:** Run the scripts in numerical order because each phase depends on objects created in the previous phase.

If you are using SQL Developer, open each script and execute it using **Run Script (F5)**.

---

## Module Organisation

The module is structured across five sequential SQL and PL/SQL scripts to maintain separation of concerns.

### 01_setup_and_baseline.sql (Phase 0)

Sets up the audit infrastructure and provides baseline diagnostic queries.

- Creates the `REGISTRAR_LOG` table with a CHECK constraint restricting the allowed actions (Rule R8).
- Creates the `REGISTRAR_LOG_SEQ` sequence starting at 1.
- Contains three SQL baseline queries for diagnostic review:

  1. **Course Capacity Overview:** Displays available seats and fill rate percentages, including courses with no enrollments.
  2. **GPA Check:** Identifies active students whose stored GPA differs from the GPA calculated under Rule R7 by more than 0.5.
  3. **Ungraded Courses Report:** Uses `EXISTS` to identify students who are awaiting grades.

### 02_functions.sql (Phase 1)

Contains five standalone read-only functions that enforce business rules without modifying database records.

- **fn_letter_grade(p_score):** Converts a numeric score into a letter grade (A–F) according to Rule R6.
- **fn_student_name(p_student_id):** Retrieves a student's full name and returns `'Unknown student'` if the student does not exist.
- **fn_seats_left(p_course_id):** Calculates the remaining course capacity using the maximum number of students minus active enrollments (Rule R3).
- **fn_student_average(p_student_id):** Calculates the rounded average of graded scores according to Rule R7.
- **fn_can_enroll(p_student_id, p_course_id):** Checks student enrollment eligibility in the following order:
  1. Student existence.
  2. Student active status (R1).
  3. Course existence.
  4. Duplicate enrollment (R2).
  5. Course capacity (R3).
  6. GPA requirement for 500-level courses (R4).

Also includes a verification SELECT query that calls all five functions directly from SQL.

### 03_procedures.sql (Phase 2)

Implements the main business logic procedures used by registrar staff.

- **pr_log_action:** Central logging procedure that records events in `REGISTRAR_LOG`.
- **pr_round_score:** Modifies a score using an IN OUT parameter, rounding it to the nearest 0.5 according to Rule R5.
- **pr_enroll_student:** Calls `fn_can_enroll`, inserts eligible students into active enrollments, and logs successful or failed enrollment attempts.
- **pr_record_score:** Validates that scores are between 0 and 100, rounds scores using `pr_round_score`, calculates letter grades using `fn_letter_grade`, updates ENROLLMENTS, and logs the changes.
- **pr_recalculate_gpa:** Recalculates a student's GPA using `fn_student_average` (average score divided by 25), updates the STUDENTS table, and records the GPA_UPDATE action in the audit log.

### 04_batch_and_reports.sql (Phase 3)

Implements batch operations and reporting procedures.

- **pr_recalculate_all_gpas:** Uses a cursor FOR loop to process active students and recalculate GPAs for students who meet the minimum graded-course requirement (`p_min_graded`).
- **pr_course_report:** Uses an explicit outer cursor over courses and a parameterized inner cursor over enrollments to display grade distribution counts (A–F) and department totals.

### 05_registration_day_test.sql (Phase 4)

Contains an anonymous PL/SQL integration test block that tests the complete registrar module.

The script:

- Sets up test conditions.
- Simulates seven enrollment requests.
- Records test scores.
- Recalculates student GPAs.
- Runs the departmental course report.
- Checks object compilation and audit log counts.
- Ends with `ROLLBACK` to restore the baseline table data after testing.

---

## Design Decisions

### 1. Why fn_can_enroll Returns VARCHAR2 Instead of BOOLEAN

Oracle PL/SQL supports BOOLEAN as an internal data type, but SQL queries cannot directly consume PL/SQL BOOLEAN return values in the same way they consume SQL-compatible types.

For example, returning BOOLEAN would prevent direct use in a SQL query such as:

```sql
SELECT course_code,
       fn_can_enroll(1001, course_id)
FROM courses;
```

Using `VARCHAR2` allows the function to be called directly from SQL and return meaningful diagnostic messages, such as:

- `STUDENT NOT ACTIVE`
- `ALREADY ENROLLED`
- `COURSE FULL`
- `GPA TOO LOW`

This provides more useful information than returning only TRUE or FALSE.

### 2. Strict Adherence to Rule R9 (No COMMIT or ROLLBACK Inside Objects)

None of the stored functions or procedures execute `COMMIT` or `ROLLBACK`.

Transaction boundaries remain entirely under the caller's control.

This allows multiple procedures and batch operations to execute within one transaction. The integration test script (`05_registration_day_test.sql`) can therefore perform several operations and undo the test changes using a final `ROLLBACK`.

### 3. String Buffer Sizing

In `fn_student_name` and `pr_enroll_student`, full-name variables are declared as `VARCHAR2(105)` instead of using `students.first_name%TYPE` (50 characters).

This provides sufficient space for concatenating first and last names and helps prevent string buffer overflow errors such as `ORA-06502`.

### 4. Simplified Pattern Matching for Course Levels

Identifying 500-level courses for Rule R4 is implemented using standard SQL pattern matching:

```sql
course_code LIKE '%5__'
```

This keeps the implementation readable and avoids unnecessary complexity from regular expression functions.

---

## Comparison: Phase 0 Baseline vs Phase 3 Batch Results

### Phase 0: Baseline GPA Check

The baseline query identified active students whose stored GPAs in the STUDENTS table differed by more than 0.5 from the GPA calculated under Rule R7 (average graded score divided by 25).

These differences indicated that some stored GPA values were out of sync due to earlier manual updates.

### Phase 3: Batch GPA Recalculation

The `pr_recalculate_all_gpas` procedure was used to synchronize stored GPAs with the values calculated under Rule R7.

Two executions were evaluated:

**1. Default parameter (p_min_graded => 1)**

Recalculated GPAs for all active students who had at least one graded course, bringing eligible records into alignment with Rule R7.

**2. Minimum graded courses (p_min_graded => 3)**

Recalculated GPAs only for active students who had completed three or more graded courses. Students with fewer than three graded courses were left unchanged.

This demonstrates how the batch procedure supports different GPA recalculation requirements through its configurable minimum graded-course parameter.

---