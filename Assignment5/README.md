# AUCA Registrar Module 2.0 – INSY 8311 Assignment 5

Name: Musabwa Kagisha Jemuel  
Student ID: 20251SEN172  
Course: INSY 8311 - Database Development with PL/SQL, Assignment 5


## phase 0 - setup and sql baseline

`01_setup_and_baseline.sql` keeps `registrar_log` and `registrar_log_seq` when they exist from assignment 4 and creates them (through `execute immediate`) only when `user_tables` / `user_sequences` show they are missing. It then runs the three baseline queries: tuition for students 1001 to 1010, the grade distribution of the cs courses calculated with `case`, and the standalone functions and procedures from `user_objects`. The output of the first two queries is what `report_pkg` is compared with in phase 4.

## how to run

run the scripts in order as the `lecturer` user in `xepdb1`:

```sql
@01_setup_and_baseline.sql
@02_reg_constants_pkg.sql
@03_reg_util_pkg.sql
@04_registrar_pkg.sql
@05_report_pkg.sql
@06_integration_test.sql
@07_package_management.sql
```

## schema assumptions

these are the table and column names used in the scripts. if one differs in your schema, change it in the scripts before running.

| table | columns used |
|---|---|
| students | student_id, first_name, last_name, status, gpa |
| courses | course_id, course_code, course_name, credits, max_students, department, semester |
| enrollments | enrollment_id, student_id, course_id, score, grade, status |

check them with:

```sql
select table_name, column_name
from   user_tab_columns
where  table_name in ('STUDENTS', 'COURSES', 'ENROLLMENTS')
order  by table_name, column_id;
```

two more assumptions: new enrollment ids are taken as `max(enrollment_id) + 1` (replace this with your sequence if the table has one, and remove it if the id is an identity column), and the "current semester" is `max(semester)` from `courses`.

## integration test results (script 06)

script 06 runs 15 tests (p1 to p15) in one transaction and ends with `rollback`, so the data is the same after the run. p1 to p12 are printed by the `show` helper (expected value, actual value, pass or fail); p13, p14 and p15 have their own `prompt` headings. all 15 passed.

| test | call | expected | actual |
|---|---|---|---|
| p1 | enroll_student(1010, 103) | Enrolled | Enrolled: Jack Anderson in CS202 (Fall 2024) |
| p2 | enroll_student(1001, 'CS101') | Rejected: ALREADY ENROLLED | Rejected: ALREADY ENROLLED |
| p3 | enroll_student(1016, 'CS501') | Rejected: GPA TOO LOW | Rejected: GPA TOO LOW |
| p4 | enroll_student(1049, 104) | Rejected: STUDENT NOT ACTIVE | Rejected: STUDENT NOT ACTIVE |
| p5 | enroll_student(1020, 'ENG101') | Rejected: COURSE FULL | Rejected: COURSE FULL |
| p6 | enroll_student(1030, 'XX999') | Rejected: COURSE NOT FOUND | Rejected: COURSE NOT FOUND |
| p7 | seats_left(103) and seats_left('CS202') | 14 and 14 | 14 and 14 |
| p8 | record_score(enrollment of p1, 87.3) | Score saved: 87.5 (B) | Score saved: 87.5 (B) |
| p9 | record_score(5, 105) | Rejected, score unchanged | Rejected: score must be between 0 and 100; unchanged: yes |
| p10 | recalculate_gpa(1010) | 2.80 -> 3.05 | 2.80 -> 3.05 |
| p11 | tuition_for_student(1001) and (1010) | RWF 2,100,000 and RWF 1,500,000 | RWF 2,100,000 and RWF 1,500,000 |
| p12 | print_session_summary | enrolled 1, rejected 5, scores saved 1, scores rejected 1, gpa updates 1 | enrolled 1, rejected 5, scores saved 1, scores rejected 1, gpa updates 1 |
| p13 | reset_session, then print_session_summary | all counters 0 | all five counters 0 (start time unchanged) |
| p14 | registrar_pkg.can_enroll(1010, 103) from outside | PLS-00302 | PLS-00302: component 'CAN_ENROLL' must be declared |
| p15 | after rollback | 75 enrollments, 0 registrar_log rows | 75 and 0, both pass (student 1049 Active, course 115 max_students 35 again) |

## how the four packages depend on each other

```
reg_constants_pkg   (specification only, no dependencies)
      ^
      |-- reg_util_pkg    (uses the constants and the tables)
      |        ^
      |        |-- registrar_pkg   (uses constants + reg_util_pkg)
      |        |-- report_pkg      (uses constants + reg_util_pkg)
      |
      |-- registrar_pkg, report_pkg also use the constants directly
```

`registrar_pkg` and `report_pkg` do not depend on each other. the integration test is the only script that uses all four.

## public and private elements, and why

| package | public | private (body only) | why private |
|---|---|---|---|
| reg_constants_pkg | every `c_` constant | none | the other packages need all of them |
| reg_util_pkg | letter_grade, round_score, student_name (2), seats_left (2), format_rwf | c_unknown_student | only a text for the not-found case; no other program needs it |
| registrar_pkg | enroll_student (2), record_score, recalculate_gpa, print_session_summary, reset_session | can_enroll, log_action, reject_enrollment, c_ok and the six reason constants, the five counters, g_session_start, g_semester | can_enroll and log_action are internal helpers: if anyone could call them they could skip the rules or write false log rows. reject_enrollment keeps the log, the counter and the message in one place. the counters can only change through the public procedures, so the summary cannot be falsified. the reasons are module text, not business values |
| report_pkg | tuition_for_student, tuition_for_credits, student_transcript, course_report | active_credits | helper that tuition_for_student and the transcript share; nobody outside needs it |

## lessons learned

- a constants package removes repeated values: 90, 25 and 150000 now exist in one place only.
- overloading lets staff use a course id or a course code, and the code version calls the id version so the rules exist once.
- package state (the counters) belongs to the session, not to the transaction.
- a public function that only reads data can be called from `select`, which made the proof queries easy.

## challenges faced

- keeping the rejection order of `can_enroll` exactly as required (student, active, course, already enrolled, full, gpa).
- making the code-version of `enroll_student` handle an unknown code and still count it as a rejection.
- package constants cannot be used directly in a plain sql statement, so the sql test queries use literals while the packages use the constants.
- the schema column names had to be assumed (see above).

## answers to the readme questions

**question 1 (phase 1): why does `reg_constants_pkg` have no body, and what must be recompiled if the tuition rate changes?**

a body only holds the code of subprograms and an optional initialization section. this package declares only constants, and a constant is fully defined in the specification, so there is nothing to implement and a body would be empty. if the tuition rate changes next year, only the value of `c_tuition_per_credit` is edited in the specification and the specification is recompiled. every object that depends on the specification becomes invalid. the dependency list from script 07 shows three such bodies: `reg_util_pkg`, `registrar_pkg` and `report_pkg`. `report_pkg` is the one that uses the rate (in `tuition_for_credits`); the other two use other constants from the same specification. oracle recompiles invalid objects automatically at their next call, or they can be recompiled with `alter package ... compile body`. no code has to be changed.

**question 2 (phase 3): when does the initialization section run, and what happens on a second call and in a new session?**

it runs once per session, the first time any public element of `registrar_pkg` is referenced. at that moment it stores the start time, reads the semester from `courses` and prints `registrar_pkg loaded for Fall 2024`. a second call in the same session does not run it again: no message appears, the start time stays the same and the counters keep their values. the test run shows this: the start time `2026-11-20 11:52:49` is the same in the p12 summary, in the summary after the rollback and in the p13 summary after `reset_session`. a new session loads its own copy of the package, so the message appears again, the start time is new and the counters start at zero.

**question 3 (phase 5): why did the counters not go back after the `rollback`?**

`rollback` undoes only changes made to database tables (the enrollment, the score, the gpa and the log rows). the counters are package variables kept in the session memory, outside the transaction, so oracle does not undo them. in the test run, after the rollback the tables were back to 75 enrollments and 0 log rows (p15), but `print_session_summary` still showed enrolled 1, rejected 5, scores saved 1, scores rejected 1 and gpa updates 1, even though the data was gone. only `reset_session` (or a new session) sets them back to zero, as p13 shows.

**question 4 (phase 5): why does changing a package body not force the callers to be recompiled, while changing the specification can?**

callers are compiled against the specification only: the names, parameters and types of the public elements. the body depends on the specification, but the specification does not depend on the body. so when a body is replaced and the specification stays the same, the interface is identical and the callers stay valid (script 07 shows `registrar_pkg` still valid after `alter package registrar_pkg compile body`). when the specification changes, the body and every object that references it are invalidated, because the interface they were compiled against is different, and they must be recompiled (they may fail if an element they use was removed or changed). note that recompiling a body also resets the package state of sessions that already loaded it (ora-04068 on their next call).


