# Assignment 4: Registrar Module

**Author:** Kamikazi Carmen Mignonne | **ID:** 28848
**Course:** INSY 8311 Database Development with PL/SQL

## 1. What this project is

A set of stored functions and procedures that the Registrar's Office calls
instead of editing tables by hand. They apply the business rules R1 to R9
every time and record every change in REGISTRAR_LOG.

## 2. How the module is organised

| File | Phase | Content |
|---|---|---|
| 01_setup_and_baseline.sql | 0 | REGISTRAR_LOG table and sequence, three baseline SQL queries |
| 02_functions.sql | 1 | fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, fn_can_enroll |
| 03_procedures.sql | 2 | pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, pr_recalculate_gpa |
| 04_batch_and_reports.sql | 3 | pr_recalculate_all_gpas, pr_course_report |
| 05_registration_day_test.sql | 4 | Integration test in one transaction, ends with ROLLBACK |

Scripts are run in the order of their numbers. Each object has a header
comment with its purpose, parameters (with modes), return value and the
rules it applies.

How the objects depend on each other:

- fn_can_enroll calls fn_seats_left (R3).
- pr_enroll_student calls fn_can_enroll, fn_student_name and pr_log_action.
- pr_record_score calls pr_round_score, fn_letter_grade and pr_log_action.
- pr_recalculate_gpa calls fn_student_average and pr_log_action.
- pr_recalculate_all_gpas calls pr_recalculate_gpa.
- pr_course_report calls fn_seats_left and fn_letter_grade.

## 3. Design decisions

### Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN

BOOLEAN is a PL/SQL type, not an SQL type. The SQL engine cannot receive a
BOOLEAN from a function, so calling a BOOLEAN function in a SELECT fails with
an error (for example ORA-00902 invalid datatype, or PLS-00382 expression is
of wrong type). A VARCHAR2 return value works in both PL/SQL and SQL, so
fn_can_enroll can be tested directly with a SELECT. It also tells the caller
why enrollment is refused ('GPA TOO LOW', 'COURSE FULL'), which a simple
TRUE/FALSE cannot do. pr_enroll_student reuses that text for the log and for
the message.

### Other decisions

- **No COMMIT or ROLLBACK inside any function or procedure (R9).** The caller
  decides whether to keep or undo the work. This is why the Phase 4 test can
  run everything and finish with a ROLLBACK.
- **Functions never change data**, so they can be used inside SELECT statements.
- **Reuse instead of repeating logic.** Logging always goes through
  pr_log_action, seats through fn_seats_left, grades through fn_letter_grade.
- **fn_can_enroll checks the rules in the required order** and returns the
  first one that fails.
- **pr_round_score** doubles the value, rounds to a whole number and halves it
  (87.3 -> 174.6 -> 175 -> 87.5). It uses a single IN OUT parameter.
- **pr_record_score reads the old values with MAX(...)** so that a missing
  enrollment returns NULLs instead of raising NO_DATA_FOUND. SQL%ROWCOUNT
  after the UPDATE is then what detects an unknown enrollment ID, as the
  task asks.
- **pr_recalculate_gpa only updates and logs when the GPA really changes.**
  A second call with the same data does not add a log row.
- **GPA is capped with LEAST(..., 4.00)** and only recalculated when the
  student has at least one graded course (R7).
- **pr_course_report** uses an explicit outer cursor (OPEN, FETCH, CLOSE) and
  an inner cursor with a parameter. Grade counts use a CASE on
  fn_letter_grade.
- **%TYPE** is used for parameters and variables that hold column values.

## 4. Phase 3: batch GPA recalculation compared with the Phase 0 GPA check

- The Phase 0 GPA check listed only students whose stored GPA differed by more
  than 0.5 from the R7 value. It found 1 student (1050: stored 3.00,
  calculated 3.62).
- pr_recalculate_all_gpas with the default p_min_graded = 1 changed 50 GPAs
  and left 0 unchanged. It updates any difference, however small, and all 50
  Active students have at least one graded course. So the stored GPAs in the
  original data did not follow R7 for any student. The Phase 0 check only
  showed the largest gap.
- With named notation p_min_graded => 3, only 6 students qualified (at least 3
  graded courses), and all 6 changed.
- Both runs were rolled back so the data stayed the same for the next test.

## 5. Test results

The Registration Day script (05_registration_day_test.sql) processes 7
enrollment requests, 4 score requests and 2 GPA recalculations, prints the
Computer Science report, checks the log counts and the status of every
object, and ends with ROLLBACK. All 15 tests (T1 to T15) gave the expected
result. It was run twice with identical results, so it can be repeated.

## 6. Challenges and lessons learned

- **An object became invalid.** fn_student_name became INVALID because a test
  SELECT was run together with the function without the "/" terminator, so it
  became part of the function body (PLS-00103). Lesson: run a function block
  alone, or run the whole file with F5, and always put "/" on its own line.
- **ORA-00904 in the Phase 4 cursor loop.** ORDER BY req_no directly after the
  UNION ALL list was rejected inside a PL/SQL cursor FOR loop. Fix: wrap the
  list in a subquery and put the ORDER BY on the outer query.
- **A stray ROLLBACK hid the test conditions.** A ROLLBACK placed after Step 1
  undid the suspension of student 1049 and the capacity change on course 115,
  so T4 and T5 gave the wrong results. Lesson: the test script must contain
  exactly one ROLLBACK, at the end.
- **Stored grades do not always follow R6.** For example 89.5 is stored as A
  but R6 gives B. fn_letter_grade follows R6, so computed and stored grades
  can differ.
- **Student 1049 is already enrolled in course 104**, so fn_can_enroll returns
  ALREADY ENROLLED for that pair until the student is suspended, because
  STUDENT NOT ACTIVE is checked before ALREADY ENROLLED.
- **Sequences are not rolled back.** REGISTRAR_LOG ids and enrollment ids
  continue after a ROLLBACK, so there are gaps (for example the test
  enrollment was id 87 in one run and 89 in another). The test finds the id
  with SQL, so it does not depend on it.
- **Wide text output hid columns.** Using the result grid (Ctrl+Enter) instead
  of Script Output (F5), or SET LINESIZE and COLUMN ... FORMAT, fixed it.
- **Lesson:** build and test one object at a time, and always finish a test
  with ROLLBACK so the data stays the same.

## 7. How to run

Run the scripts in order on a freshly installed lab database (user LECTURER,
XEPDB1):

1. 01_setup_and_baseline.sql
2. 02_functions.sql
3. 03_procedures.sql
4. 04_batch_and_reports.sql
5. 05_registration_day_test.sql