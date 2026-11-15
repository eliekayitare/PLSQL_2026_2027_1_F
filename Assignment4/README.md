
# Assignment 4: The AUCA Registrar Module – Procedures and Functions

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Mpano Benjamin (20251SEN283)
**Branch:** `20251SEN283_benjamin_mpano_assignment4` 

## 1. What is in this folder

| File | Phase | Purpose |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | Creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, then runs the three baseline queries |
| `02_functions.sql` | 1 | The five helper functions and the `SELECT` statements that test them |
| `03_procedures.sql` | 2 | The five core procedures and their test blocks |
| `04_batch_and_reports.sql` | 3 | `pr_recalculate_all_gpas` and `pr_course_report`, with their test calls |
| `05_registration_day_test.sql` | 4 | The Registration Day integration test (one transaction, ends with `ROLLBACK`) |
| `README.md` | | This file |
| `20251SEN283_benjamin_mpano_assignment4.pdf` | | Report: the code of every object, a screenshot of every test output, the completed test table |

## 2. Environment

- Database: Oracle Database XE.
- Client: SQL Developer.
- Schema: the lab schema in `XEPDB1`, user `lecturer` (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, `DEPARTMENTS`) plus the log table created in Phase 0.

## 3. How to run the scripts

1. Connect to `XEPDB1` as `lecturer`. Password: AUCA2025
2. Turn on output once per session, before running anything:
   ```sql
   SET SERVEROUTPUT ON;
   ```
3. Run the scripts in the order of their numbers: `01`, `02`, `03`, `04`, `05`.
   - Later scripts use objects created by the earlier ones, so the order matters.
4. Every function and procedure is created with `CREATE OR REPLACE`, so scripts `02` to `04` can be run again.
5. `01` drops and re-creates `REGISTRAR_LOG` and its sequence before creating them, so it can be run again too. 
6. The test blocks end with `ROLLBACK`, so the lab data is the same after they run. No function or procedure in the module commits or rolls back (rule R9). 

## 4. How the module is organised

The modul is organizaed in files containing setup, functins, procedures, reports and tests. It can be used by an application with a user interface that connects to it or the registrar when they have knowledge of how to use use PL/SQL to call these funcctions

| Object | Type | Phase | Rules it applies |
|---|---|---|---|
| `fn_letter_grade` | Function | 1 | R6 |
| `fn_student_name` | Function | 1 | |
| `fn_seats_left` | Function | 1 | R3 |
| `fn_student_average` | Function | 1 | R7 |
| `fn_can_enroll` | Function | 1 | R1, R2, R3, R4 |
| `pr_log_action` | Procedure | 2 | R8 |
| `pr_round_score` | Procedure | 2 | R5 |
| `pr_enroll_student` | Procedure | 2 | R1 to R4, R8 |
| `pr_record_score` | Procedure | 2 | R5, R6, R8 |
| `pr_recalculate_gpa` | Procedure | 2 | R7, R8 |
| `pr_recalculate_all_gpas` | Procedure | 3 | R7, R8 |
| `pr_course_report` | Procedure | 3 | R3, R6 |

### This table shows how the functions call each other

| OBJECT_NAME | OBJECT_TYPE | REFERENCED_NAME | REFERENCED_TYPE |
|---|---|---|---|
| FN_CAN_ENROLL | FUNCTION | FN_SEATS_LEFT | FUNCTION |
| PR_COURSE_REPORT | PROCEDURE | FN_LETTER_GRADE | FUNCTION |
| PR_COURSE_REPORT | PROCEDURE | FN_SEATS_LEFT | FUNCTION |
| PR_ENROLL_STUDENT | PROCEDURE | FN_CAN_ENROLL | FUNCTION |
| PR_ENROLL_STUDENT | PROCEDURE | FN_STUDENT_NAME | FUNCTION |
| PR_ENROLL_STUDENT | PROCEDURE | PR_LOG_ACTION | PROCEDURE |
| PR_RECALCULATE_ALL_GPAS | PROCEDURE | PR_RECALCULATE_GPA | PROCEDURE |
| PR_RECALCULATE_GPA | PROCEDURE | FN_STUDENT_AVERAGE | FUNCTION |
| PR_RECALCULATE_GPA | PROCEDURE | PR_LOG_ACTION | PROCEDURE |
| PR_RECORD_SCORE | PROCEDURE | FN_LETTER_GRADE | FUNCTION |
| PR_RECORD_SCORE | PROCEDURE | PR_LOG_ACTION | PROCEDURE |
| PR_RECORD_SCORE | PROCEDURE | PR_ROUND_SCORE | PROCEDURE |

## 5. Design decisions

### 5.1 Why `fn_can_enroll` returns VARCHAR2 and not BOOLEAN 

`fn_can_enroll` returns `VARCHAR2` because its result needs to be usable in SQL, and it returns useful messages such as `'OK'` or `'COURSE FULL'`. A PL/SQL `BOOLEAN` can be used inside PL/SQL, but my `SELECT` test showed that Oracle could not use the Boolean function as a SQL value. The function compiled, but `SELECT fn_test_bool() FROM dual` failed with `ORA-00902: invalid datatype`.

### 5.2 Decisions of my own

- **Score rounding:** I used `ROUND(score * 2) / 2` to round to the nearest 0.5. This block checks values below, at, and above quarter-point boundaries, as well as the minimum and maximum scores:
  ```sql
  set serveroutput on;

  declare
      type score_list_t is table of number;
      v_scores score_list_t := score_list_t(
          0, 0.24, 0.25, 87.24, 87.25, 87.74, 87.75, 99.75, 100
      );
      v_score number;
  begin
      for i in 1 .. v_scores.count loop
          v_score := v_scores(i);
          pr_round_score(v_score);
          dbms_output.put_line(
              to_char(v_scores(i), 'FM990.00') || ' -> ' ||
              to_char(v_score, 'FM990.00')
          );
      end loop;
  end;
  /
  ```
- **GPA rounding:** `fn_student_average` rounds the average to two decimals. `pr_recalculate_gpa` rounds again after dividing by 25 so the GPA is also stored to two decimals.
- **Missing enrollment:** `pr_record_score` logs `SCORE_REJECTED` with `Enrollment <id>not found` and returns `Rejected: enrollment not found`.
- **Old and new scores:** The log records the enrollment ID, old score (or `none`), and new score, formatted like `Enrollment3: 91.2->91.5`.
- **500-level course:** `fn_can_enroll` extracts the digits from the course code and checks whether the first digit is `5`:
  ```sql
  substr(regexp_substr(v_code, '[0-9]+'), 1, 1) = c_advanced_level
  ```
  Here, `c_advanced_level` is set to `'5'`.
- **Two failed enrollment rules:** `fn_can_enroll` checks rules in order and returns the first failure. `pr_enroll_student` reports and logs that reason.
- **Grade distribution:** `pr_course_report` recomputes grades from scores with `fn_letter_grade`; it doesn’t use the stored grade.
- **Avoiding duplicated logic:** Enrollment checks, score rounding, grade calculation, GPA averages, and logging are handled by shared functions or procedures that other module objects call.

## 6. How I tested

I ran the scripts in phase order and used the final Registration Day output to check the integrated behavior.

- **Phase 0:** I created `REGISTRAR_LOG` and its sequence, then ran the capacity, GPA-check, and ungraded-course queries. At the start of the Registration Day test, there were 70 enrollments and 0 log rows. The pasted final-day output does not include the individual Phase 0 query results.
- **Phase 1:** I created the five helper functions and ran their proof queries. The final-day validity query showed all five project functions as `VALID`. The separate Boolean test function was also `VALID`; its attempted SQL call produced `ORA-00902: invalid datatype` (described in Section 5.1).
- **Phase 2:** I created the core procedures and ran their tests. The integrated test confirmed enrollment success and rejection cases, score rounding (`87.3` to `87.5`), score rejection for `105`, rejection of a missing enrollment, and GPA recalculation. These results matched the procedure rules.
- **Phase 3:** I created and tested the batch GPA recalculation and course report procedures. The final-day Computer Science report listed 10 courses, 55 enrollments, 52 graded scores, and an overall average of `85.98`. The pasted output does not include the batch runs' changed/unchanged counts.
- **Phase 4:** The Registration Day test started with 70 enrollments and 0 log rows. It enrolled one student, rejected six requests for the expected reasons, saved two scores, rejected two score requests, and updated two GPAs. The report ran successfully and all 13 project functions and procedures shown by the validity query were `VALID`. After `ROLLBACK`, enrollments returned to 70, log rows to 0, student 1049 to `Active`, and course 115 capacity to 35. These results matched the test's expected behavior.

### 6.1 Phase 3 numbers compared with the Phase 0 GPA check (required by the assignment)

The pasted output does not include the Phase 3 `pr_recalculate_all_gpas` counts or the Phase 0 GPA-check rows, so I cannot report their numerical comparison from this test record. The Phase 0 query flags stored GPAs that differ from the calculated GPA by more than `0.5`; the Phase 3 procedure recalculates GPAs for active students with at least the selected number of graded courses. The Phase 3 calls use a default minimum of 1 and then `p_min_graded => 3`, so students with fewer than three graded courses are excluded from the second run. I need the output from `04_batch_and_reports.sql` and the Phase 0 GPA query to record the actual counts and compare them.

### 6.2 Differences from the expected results in the Phase 4 table

There were no differences from the expected results in T1–T15. T1 enrolled Jack Anderson in CS202; T2–T7 returned the expected rejection reasons. T8 saved `87.3` as `87.5 (B)`, T9 saved `91 (A)`, T10 rejected `105` without changing the existing score, and T11 rejected the missing enrollment. T12 and T13 recalculated the GPAs to `3.57` and `3.50`. T14 showed the expected action counts (1 `ENROLL`, 6 `ENROLL_REJECTED`, 2 `SCORE`, 2 `SCORE_REJECTED`, and 2 `GPA_UPDATE`); T15 confirmed that rollback restored the original data and log counts.

## 7. Lessons learned

Apart for gaining more experiencee on more real world applications of functions and procedures I also learned testing syntax and how to eefficiently handle business rules in requirements and how to reuse functions.

## 8. Challenges

Challenges were handling new terms sfor certain business rules that required to learn new built in functions and also the testing methods of SQL which were new.
