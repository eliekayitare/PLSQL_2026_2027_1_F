# AUCA Registrar Module: Procedures and Functions

**Course:** Database Development with PL/SQL
**Assignment 4
Author:** MUNEZERO SANDRA | **ID:** 28759
**Database:** Oracle XEPDB1, schema user `lecturer`

\---

## 1\. What this project does

The Registrar's Office used to change enrollments and grades with hand-written `INSERT` and `UPDATE` statements. That caused double enrollments, over-full courses, impossible scores and GPA changes nobody could trace. This module replaces manual edits with stored functions and procedures that enforce the business rules R1 to R9 every time and record every change in `REGISTRAR\_LOG`.

## 2\. Folder layout and run order

```
Assignment4/
  01\_setup\_and\_baseline.sql      Phase 0: REGISTRAR\_LOG, REGISTRAR\_LOG\_SEQ, 3 baseline queries
  02\_functions.sql               Phase 1: 5 helper functions + proof SELECTs
  03\_procedures.sql              Phase 2: 5 core procedures + pr\_round\_score test
  04\_batch\_and\_reports.sql       Phase 3: pr\_recalculate\_all\_gpas, pr\_course\_report + tests
  05\_registration\_day\_test.sql   Phase 4: integration test, ends with ROLLBACK
  README.md
  <branch name>.pdf              Report with code and screenshots
```

The scripts must be run in numeric order. Script 01 drops and recreates the log table and sequence, so it can be re-run safely.

## 3\. How the module is organised

|Object|Type|Uses|Rules|
|-|-|-|-|
|`fn\_letter\_grade`|function|none|R6|
|`fn\_student\_name`|function|none|helper|
|`fn\_seats\_left`|function|none|R3|
|`fn\_student\_average`|function|none|R7|
|`fn\_can\_enroll`|function|`fn\_seats\_left`|R1 to R4|
|`pr\_log\_action`|procedure|`registrar\_log\_seq`|R8|
|`pr\_round\_score`|procedure|none|R5|
|`pr\_enroll\_student`|procedure|`fn\_can\_enroll`, `fn\_student\_name`, `pr\_log\_action`|R1 to R4, R8, R9|
|`pr\_record\_score`|procedure|`pr\_round\_score`, `fn\_letter\_grade`, `pr\_log\_action`|R5, R6, R8, R9|
|`pr\_recalculate\_gpa`|procedure|`fn\_student\_average`, `pr\_log\_action`|R7, R8, R9|
|`pr\_recalculate\_all\_gpas`|procedure|`pr\_recalculate\_gpa`|R7, R8, R9|
|`pr\_course\_report`|procedure|`fn\_seats\_left`, `fn\_letter\_grade`|R3, R6|

The objects form layers. Functions only read data. `pr\_log\_action` is the single place that writes to the log. The other procedures call the functions to decide and call `pr\_log\_action` to record. The batch and report procedures sit on top of the core ones. No rule is written twice: for example, `pr\_enroll\_student` never re-checks capacity, it only asks `fn\_can\_enroll`.

## 4\. Design decisions

**Why `fn\_can\_enroll` returns VARCHAR2 and not BOOLEAN.**

&#x20;A BOOLEAN can only say yes or no. The Registrar also needs to know *why* an enrollment failed. The returned text (`'COURSE FULL'`, `'GPA TOO LOW'`, and so on) is used directly as the reason in `REGISTRAR\_LOG.details` and in the `Rejected: ...` message, so one return value serves both purposes.



**No COMMIT or ROLLBACK inside any function or procedure (R9).**
The caller owns the transaction. This is what lets script 05 run the whole registration day and undo it with one `ROLLBACK`. The only `ROLLBACK` statements in the project are in the test blocks of scripts 04 and 05, never inside a stored object.

**Functions never change data.**
They only use `SELECT`, so they can be used inside SQL statements, and all the writing is done in procedures.

**Reuse instead of repetition.**
`fn\_can\_enroll` calls `fn\_seats\_left`, `pr\_enroll\_student` calls `fn\_can\_enroll`, `pr\_recalculate\_gpa` calls `fn\_student\_average`, and every procedure logs through `pr\_log\_action`. If a rule changes, it changes in one place.

**Rejections are logged too.**
A rejected enrollment inserts nothing into `ENROLLMENTS` but still writes an `ENROLL\_REJECTED` row with the reason, so the log shows attempts and not only successes.

**NULL handling.**
`fn\_letter\_grade` checks for NULL first, because a `CASE` with a NULL score would fall through to `ELSE` and wrongly return `'F'`. `fn\_student\_average` relies on `AVG` returning NULL when there are no graded rows, which is exactly the "nothing graded" answer required.

**R2 checks any status.**
`fn\_can\_enroll` counts an existing row for the student and course whatever its status, because `UNIQUE(student\_id, course\_id)` would block a second row anyway. `pr\_enroll\_student` also has a `DUP\_VAL\_ON\_INDEX` handler as a safety net.

**Error handling.**
Handlers are limited to `NO\_DATA\_FOUND`, `DUP\_VAL\_ON\_INDEX` and `OTHERS`, as allowed by the assignment. In `WHEN OTHERS`, `SQLERRM` is copied into a variable first because its value changes after any other call. `pr\_course\_report` closes its cursor and re-raises on error, so nothing is hidden.

**`SQL%ROWCOUNT` in `pr\_record\_score`.**
A missing enrollment is detected by checking `SQL%ROWCOUNT` right after the `UPDATE`, before any other statement can reset it.

**Named notation in Phase 3.**
`pr\_recalculate\_all\_gpas` has a defaulted parameter before two OUT parameters. To use the default, the OUT parameters must be passed by name (`p\_changed => ...`), which is why the first test call uses named notation even though it skips `p\_min\_graded`.

**Baseline query choices.**
In the capacity query the `Active` filter is in the `ON` clause, not in `WHERE`, otherwise courses with no Active enrollments would disappear and the `LEFT JOIN` would behave like an `INNER JOIN`. The "waiting for grades" query uses `EXISTS` plus a scalar subquery, with no join, as required.

**`%TYPE` and constants.**
Parameters and variables that hold column values use `%TYPE`. Limits such as the 3.0 GPA, the divisor 25 and the maximum GPA 4 are named constants.

## 5\. Testing

Every test output is shown as a screenshot in the PDF report. Summary:

* **Phase 1:** each function is called inside a `SELECT` on real rows, plus edge cases (unknown student, unknown course, NULL score).
* **Phase 2:** `pr\_round\_score` is tested with 87.3 which becomes 87.5. The other procedures are exercised in Phase 4.
* **Phase 3:** `pr\_recalculate\_all\_gpas` is called twice, then rolled back each time so the stored GPAs stay unchanged. `pr\_course\_report` is called for 'Computer Science', for 'English' and with no argument.
* **Phase 4:** the Registration Day script runs tests T1 to T15 in one transaction and ends with `ROLLBACK`.

### 5.1 Phase 3 results compared with the Phase 0 GPA check

* **Phase 0 GPA check:** only 1 student has a stored GPA more than 0.5 away from the R7 value: student 1050, Xander Morris, stored 3.00 against a calculated 3.62 (difference 0.62).
* **Call 1** (`p\_min\_graded` default = 1): changed = 50, unchanged = 0.
* **Call 2** (`p\_min\_graded => 3`): changed = 6, unchanged = 0.

How these fit together:

* The Phase 0 check only lists differences **larger than 0.5**, while `pr\_recalculate\_gpa` updates a GPA whenever the new value is **different at all**. So student 1050 is the one big gap, but the other 49 stored GPAs also differ from the R7 value by smaller amounts. This is why Call 1 changed all 50 students and none stayed the same.
* Call 2 is much smaller because only 6 students have at least 3 graded courses. All 6 of their GPAs changed.
* Only Active students are processed by the batch, while the Phase 0 check looks at all students.
* Each call was followed by a `ROLLBACK`, so the stored GPAs are still the original values for the Phase 4 test.

### 5.2 Phase 4 results

All 15 tests (T1 to T15) gave the expected result, with no differences:

* T1 enrolled Jack Anderson in CS202, and T2 to T7 were rejected for the right reasons (ALREADY ENROLLED, GPA TOO LOW, STUDENT NOT ACTIVE, COURSE FULL, STUDENT NOT FOUND, COURSE NOT FOUND).
* T8 gave `Score saved: 87.5 (B)` and T9 gave `Score saved: 91 (A)`. T10 (score 105) and T11 (enrollment 9999) were rejected.
* T12 gave GPA 3.80 -> 3.57 for student 1001 and T13 gave 2.80 -> 3.05 for student 1010.
* T14: the log held ENROLL 1, ENROLL\_REJECTED 6, SCORE 2, SCORE\_REJECTED 2 and GPA\_UPDATE 2.
* T15: after the `ROLLBACK` there were 75 enrollments and 0 log rows. Student 1049 was Active again and course 115 had max\_students 35 again.

## 6\. Lessons learned

* Once `fn\_can\_enroll` held the enrollment rules, the procedure above it became very short and easy to test
* `CASE` treats NULL as "not matched", so a missing score would become an `F` without an explicit check
* Sequences are not rolled back. After a `ROLLBACK` the log and enrollment sequences keep their advanced values, so IDs can have gaps
* Choosing a return type is a design decision. VARCHAR2 carries more information than BOOLEAN and works in SQL.

## 7\. Challenges faced

* Making pr\_recalculate\_all\_gpas callable with the default value while still returning two OUT parameters (solved with named notation)
* Keeping Phase 3 tests from changing the data that Phase 4 expects (solved with ROLLBACK after each call)
* Making sure ENROLLMENT\_SEQ starts above the highest existing enrollment\_id so the new enrollment in T1 does not collide with existing rows (checked in script 01).
* Detecting a non-existent enrollment ID without raising an error (solved with SQL%ROWCOUNT).

