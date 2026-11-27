# Assignment 5 (Project): Registrar Module 2.0 - Packages

- **Student:** Hirwa Elysee
- **Student ID:** 29058
- **Branch:** `29058_HIRWA_Elysee_assignment5`
- **Course:** INSY 8311 - Database Development with PL/SQL

## Prerequisites

Before running anything, make sure you have:

- Oracle Database 21c XE installed and running locally.
- The pluggable database XEPDB1 mounted and accessible.
- Oracle SQL Developer or VS Code (with the Oracle SQL Developer extension).
- Starter tables created and populated using the script from the course starter PDF:
  - STUDENTS
  - COURSES
  - ENROLLMENTS (75 rows)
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

1. Open your SQL worksheet and navigate to the `Assignment5/` directory.
2. Make sure the active connection points to `XEPDB1` as the `lecturer` user.
3. Enable server output:

   ```sql
   SET SERVEROUTPUT ON SIZE UNLIMITED;
   ```

4. Run the scripts in this order:

   - `01_setup_and_baseline.sql`
   - `02_reg_constants_pkg.sql`
   - `03_reg_util_pkg.sql`
   - `04_registrar_pkg.sql`
   - `05_report_pkg.sql`
   - `06_integration_test.sql`
   - `07_package_management.sql`

**Important:** The order matters. Each package uses the packages created before it (see "Package Dependencies" below).

If you are using SQL Developer, open each script and execute it using **Run Script (F5)**.

**Note on test P14:** the call to the private function `registrar_pkg.can_enroll` is commented out in `06_integration_test.sql`. To see the PLS-00302 error, uncomment that block and run it on its own, then comment it out again.

---

## Module Organisation

### 01_setup_and_baseline.sql (Phase 0)

- Checks `USER_TABLES` and `USER_SEQUENCES` first, and creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` with `EXECUTE IMMEDIATE` only when they are missing. The script works whether or not the Assignment 4 log table already exists.
- Contains three SQL baseline queries:
  1. **Tuition baseline:** for students 1001 to 1010, the number of Active enrollments, total credits and tuition (credits * 150,000). Students with no enrollments show 0.
  2. **Grade distribution:** for every Computer Science course, the number of A, B, C, D and F scores. The letters are calculated from the score with `CASE` (rule R6), not taken from the stored grade. The query also counts the ungraded enrollments.
  3. **Current objects:** every FUNCTION and PROCEDURE in `USER_OBJECTS` with its status. These are the objects the packages replace.

### 02_reg_constants_pkg.sql (Phase 1)

A package **specification only** that holds every fixed value of the module as a `CONSTANT`:

- grade boundaries (`c_grade_a` .. `c_grade_d`), the pass mark and the letters `A`-`F` (R6)
- score range and rounding step (`c_min_score`, `c_max_score`, `c_score_step`) (R5)
- GPA divisor, maximum and decimals (`c_gpa_divisor`, `c_max_gpa`, `c_gpa_decimals`) (R7)
- the restricted course level and its minimum GPA (`c_restricted_level`, `c_min_gpa_restricted`) (R4)
- tuition per credit and currency (`c_tuition_per_credit`, `c_currency`) (R10)
- status values (`c_student_active`, `c_enroll_active`) (R1, R3)
- the five log action names (`c_act_enroll`, `c_act_enroll_rejected`, `c_act_score`, `c_act_score_rejected`, `c_act_gpa_update`) (R8)

### 03_reg_util_pkg.sql (Phase 2)

Read-only helper functions that can all be called inside a `SELECT`:

- **letter_grade(p_score):** score to letter (R6), NULL for a NULL score.
- **round_score(p_score):** rounds to the nearest 0.5 (R5).
- **student_name(p_student_id)** and **student_name(p_first_name, p_last_name):** overloaded. Version 1 finds the student and calls version 2 to build the name in proper case.
- **seats_left(p_course_id)** and **seats_left(p_course_code):** overloaded. Version 2 finds the course_id and calls version 1, so the calculation is written only once.
- **format_rwf(p_amount):** formats an amount as `RWF 1,500,000`.

The script ends with one query that calls every function on real rows, plus an edge-case query (unknown student, unknown course, NULL score).

### 04_registrar_pkg.sql (Phase 3)

The main package. Public routines:

- **enroll_student** (by course ID and by course code). The code version finds the course_id (`COURSE NOT FOUND` if there is none) and calls the ID version.
- **record_score:** checks the range (R5), rounds, sets the letter (R6), updates ENROLLMENTS and logs the change.
- **recalculate_gpa:** GPA = average / 25, 2 decimals, max 4.00, only when at least one course is graded (R7).
- **print_session_summary** and **reset_session:** show and reset the session counters.

Private elements (body only):

- **can_enroll:** returns `OK` or the first failing rule in this order: STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, GPA TOO LOW.
- **log_action:** inserts one row into REGISTRAR_LOG (R8).
- **Session variables:** `g_enrolled`, `g_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpa_updates`, `g_session_start`, `g_semester`.
- **Initialization section:** stores `SYSTIMESTAMP`, reads the semester from COURSES and prints `registrar_pkg loaded for [semester]`.

### 05_report_pkg.sql (Phase 4)

- **tuition_for_credits(p_credits):** credits * tuition rate constant (R10).
- **tuition_for_student(p_student_id):** sums the credits of the Active enrollments and calls `tuition_for_credits`.
- **student_transcript(p_student_id):** cursor FOR loop, one line per course (code, name, credits, score or `Not graded`, grade), followed by GPA, total credits and tuition.
- **course_report(p_department DEFAULT NULL):** explicit outer cursor (OPEN / FETCH / CLOSE) over courses and an inner cursor with a parameter over enrollments. It prints seats left and the A-F distribution using `reg_util_pkg.letter_grade`.

The script also runs a SELECT that puts `tuition_for_student` next to the Phase 0 baseline calculation for students 1001 to 1010.

### 06_integration_test.sql (Phase 5.1)

One anonymous block, in a single transaction:

- Prepares the test conditions (student 1049 `Suspended`, course 115 `max_students = 3`).
- Runs tests P1 to P12. The P1 enrollment_id is found with SQL, not typed.
- Runs `ROLLBACK`.
- Proves P15: ENROLLMENTS is back to the count before the test (75), and no REGISTRAR_LOG rows were added after the last log_id recorded at the start.
- Prints the session summary again before `reset_session` (README question 3), then runs P13.
- Contains the P14 call (commented out) and plain SQL checks after the block.

### 07_package_management.sql (Phase 5.2)

- Lists the four packages (spec and body) from `USER_OBJECTS` with their status and number of lines from `USER_SOURCE`.
- Shows from `USER_DEPENDENCIES` which packages depend on `reg_constants_pkg` and `reg_util_pkg`.
- Runs `ALTER PACKAGE registrar_pkg COMPILE BODY` and shows that it is still VALID.
- Retires the 12 standalone Assignment 4 objects: first shows that no package depends on them, then drops them in a loop over `USER_OBJECTS` (so the script does not fail if one is missing), then lists `USER_OBJECTS` again.

---

## Package Dependencies

```
reg_constants_pkg   (spec only, depends on nothing)
        ^
        |
reg_util_pkg        (body uses reg_constants_pkg)
        ^
        |-------------------------------+
        |                               |
registrar_pkg                       report_pkg
(body uses reg_constants_pkg        (body uses reg_constants_pkg
 and reg_util_pkg)                   and reg_util_pkg)
```

- `registrar_pkg` and `report_pkg` do not depend on each other.
- All dependencies are from package **bodies**. No specification references another package, so recompiling a body never invalidates the other packages' specifications.

---

## Public and Private Elements

| Package | Public | Private | Why private |
| :--- | :--- | :--- | :--- |
| reg_constants_pkg | all constants | - | Every program needs to read them. |
| reg_util_pkg | all 7 functions | - | They are shared by registrar_pkg and report_pkg, and they must be callable from SQL. |
| registrar_pkg | enroll_student (x2), record_score, recalculate_gpa, print_session_summary, reset_session | can_enroll | It is only a check used before enrolling. If it were public, someone could call it and skip the logging and counters. |
| | | log_action | Only the package should write to REGISTRAR_LOG, so every log row comes from a real action. |
| | | g_enrolled, g_rejected, g_scores_saved, g_scores_rejected, g_gpa_updates | If they were public, any program could change the counters. Only the procedures that do the work should update them. |
| | | g_session_start, g_semester | They are set once by the initialization section and only read inside the package. |
| report_pkg | tuition_for_student, tuition_for_credits, student_transcript, course_report | - | All four are needed by the Finance Office and other programs. |

---

## Design Decisions

### 1. No Fixed Values Inside the Packages

`reg_util_pkg`, `registrar_pkg` and `report_pkg` only use `reg_constants_pkg.c_...` for the values in the rules table. Even the 500-level check uses a constant. The level is calculated from the number in the course code (`TRUNC(501, -2) = 500`) and compared with `c_restricted_level`.

### 2. Rule R9 (No COMMIT or ROLLBACK in Packages)

No package contains `COMMIT` or `ROLLBACK`. The only `ROLLBACK` is in the test script, so the caller decides.

### 3. Enrollment Logic Written Once

The course-code version of `enroll_student` only finds the course_id and calls the ID version. `seats_left(p_course_code)` calls `seats_left(p_course_id)` in the same way.

### 4. Public Functions Do Not Change Data

All public functions only run `SELECT`s, so they can be used inside SQL queries (proved in `03_reg_util_pkg.sql` and `05_report_pkg.sql`). Everything that changes data is a procedure.

---

## README Questions

### Question 1: Why reg_constants_pkg Has No Body, and What Must Be Recompiled If the Tuition Rate Changes

reg_constants_pkg has no body because it only declares CONSTANTs there is no executable logic or cursor/variable state to implement. If the tuition rate constant changes next year, only reg_constants_pkg (specification) is modified, and any package or stored object that directly references that constant (report_pkg and any dependent objects) will be marked invalid and recompiled by Oracle on next use or explicitly via ALTER ... COMPILE.

### Question 2: When the Initialization Section Runs (Same Session vs New Session)

A package initialization section runs once per session the first time a public element of that package is referenced. Calling it a second time in the same session reuses the already-initialized private state (g_session_start, g_current_semester, and counters) without re-running the initialization block; opening a new database session runs the initialization section fresh again.

### Question 3: Session Summary After ROLLBACK

Running print_session_summary after ROLLBACK (before reset_session) shows the same counter values accumulated prior to ROLLBACK, because ROLLBACK undoes SQL DML changes (INSERT/UPDATE/DELETE) on tables/sequences, whereas PL/SQL package variables live in PGA session memory and are unaffected by transaction rollback.

### Question 4: Why Changing a Package Body Does Not Force Callers to Recompile, but Changing the Specification Can

Changing a package body leaves the package specification signature unchanged, so callers that only depend on the specification remain VALID without forced recompilation; changing a package specification alters the public interface/offsets/types, which can invalidate dependent objects and require recompilation.



