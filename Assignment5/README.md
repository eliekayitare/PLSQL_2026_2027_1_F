# Registrar Module 2.0 (INSY 8311, Assignment 5)

Name: Munana Leslie | ID: 29638
Database: Oracle XE 21c, XEPDB1, user `lecturer`

## What this project is

In Assignment 4 I wrote separate functions and procedures. In this project I rebuilt the same module as four packages. Now every fixed value is kept in one place, and the routines that are only for internal use are hidden.

## Files and run order

Run the scripts in order, from 01 to 07. Script 07 deletes the old Assignment 4 routines, so I run it last.

| Script | Phase | What it does |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | Makes `REGISTRAR_LOG` and its sequence if they are missing. Runs three baseline queries. |
| `02_reg_constants_pkg.sql` | 1 | `reg_constants_pkg` (specification only) |
| `03_reg_util_pkg.sql` | 2 | `reg_util_pkg` (shared functions, overloading) |
| `04_registrar_pkg.sql` | 3 | `registrar_pkg` (enrollment, scores, GPA, session counters) |
| `05_report_pkg.sql` | 4 | `report_pkg` (tuition and reports) |
| `06_integration_test.sql` | 5 | The test P1 to P15. It ends with a rollback. |
| `07_package_management.sql` | 5 | The administrator script: status, dependencies, recompile, remove old routines |

## How the four packages depend on each other

```
reg_constants_pkg    (depends on nothing, it only holds constants)
      ^
      |  all the other packages use its constants
      |
reg_util_pkg         (uses reg_constants_pkg)
      ^
      |  registrar_pkg and report_pkg call its functions
      |
registrar_pkg    report_pkg
(each one uses reg_constants_pkg and reg_util_pkg;
 they do not use each other)
```

All the packages read the tables STUDENTS, COURSES and ENROLLMENTS. Only `registrar_pkg` changes data: it writes to ENROLLMENTS, STUDENTS (the GPA) and REGISTRAR_LOG. `reg_util_pkg` and `report_pkg` never change data.

## Public and private elements

**Public** means it is in the specification, because other programs need it.

| Package | Public elements |
|---|---|
| `reg_constants_pkg` | All the constants. Every other package needs them. |
| `reg_util_pkg` | `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), `format_rwf` |
| `registrar_pkg` | `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` |
| `report_pkg` | `tuition_for_credits`, `tuition_for_student`, `student_transcript`, `course_report` |

**Private** means it is only in the body of `registrar_pkg`. This is why each one is private:

| Private element | Why it is private |
|---|---|
| `can_enroll` | It must only run inside `enroll_student`. If it were public, someone could get an 'OK' and then add an enrollment without the log and the counters. |
| `log_action` | Only procedures that check the rules should write to REGISTRAR_LOG. If it were public, anyone could write false log rows. |
| `c_ok` | A small constant for the text 'OK'. Only `can_enroll` and `enroll_student` use it. |
| The five counters (`g_enrolled`, `g_enroll_rejected`, `g_scores_saved`, `g_scores_rejected`, `g_gpas_updated`) | They can only change through the public procedures, so the summary can be trusted. |
| `g_session_start` and `g_semester` | The initialization section sets them once. Only the package reads them. |

`reg_util_pkg` and `report_pkg` have nothing private, because everything in them is needed from outside.

## Main design choices

- **All fixed values are in `reg_constants_pkg`.** This covers the grade limits, the score range, the rounding step, the GPA divisor and maximum, the GPA needed for 500-level courses, the tuition rate, the status values and the five log action names. I also added the letters A to F and the digit 5 for 500-level course codes, so no other package types a value from the rules.
- **Overloading.** `student_name` and `seats_left` each have two versions. `enroll_student` has a version for the course ID and a version for the course code. The code version only finds the course ID and then calls the ID version, so the enrollment logic is written once.
- **Session counters** are private package variables. They write nothing to the database.
- **Initialization section.** It saves the start time, reads the semester from COURSES and prints `registrar_pkg loaded for [semester]`. All courses in my database are in one semester, so I read it with `MAX(semester)`.
- **No COMMIT or rollback inside any package (R9).** The caller decides. Public functions never change data, so I can call them from a SELECT.
- **Order in the integration test.** The table changes (P1 to P12) are in one transaction that ends with a rollback. I run `reset_session` (P13) after the rollback, so I can first show the counters after the rollback (question 3). For P14 I used dynamic SQL, so the PLS-00302 error is shown without stopping the script.

## Answers to the README questions

**Question 1: Why does `reg_constants_pkg` have no body? What must be recompiled if the tuition rate changes next year?**

A package body is for code. This package only holds constants, and a constant is fully written in the specification, with its value. So there is nothing to put in a body.

If the tuition rate changes, I change `c_tuition_per_credit` in the specification and recompile it. Then everything that uses `reg_constants_pkg` becomes invalid and must be recompiled. That means the bodies of `reg_util_pkg`, `registrar_pkg` and `report_pkg`. Oracle can copy a constant's value into the code that uses it, so those bodies must be recompiled to get the new value. Oracle does this by itself the next time they are called, or I can do it with `ALTER PACKAGE ... COMPILE BODY`. Only `report_pkg` really uses the tuition rate. No table data has to change.

**Question 2: When does the initialization section run? What happened when I called the package a second time in the same session, and then in a new session?**

The initialization section runs once for each session, the first time the package is used. The first call printed `registrar_pkg loaded for Fall 2024`. The second call in the same session did not print it again. The package was already loaded, so the counters and the start time stayed the same. In a new session the section ran again. The message was printed again, the start time was new and the counters started at 0.

**Question 3: After the rollback, what did `print_session_summary` show, and why?**

The counters did not go back to their earlier values. After the rollback the summary still showed `Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1`. A rollback only undoes changes to table data. The counters are package variables in the memory of my session, not table data, so the rollback does not touch them. They only change when the package code changes them, or when I call `reset_session`.

**Question 4: Why does changing a package body not force the callers to be recompiled, but changing the specification can?**

The callers depend on the specification, because that is the interface they were compiled against. If I only change the body and the specification stays the same, the callers still work, so they stay valid. If I change the specification, the interface changes, so the callers become invalid and must be recompiled. This is why `ALTER PACKAGE registrar_pkg COMPILE BODY` in script 07 left everything valid.

## Lessons I learned

- If every fixed value is in one place, a rule change is a change in one place.
- Other code depends on the specification, not on the body. I can change a body safely as long as the specification stays the same.
- Package variables belong to the session, not to the transaction. This is why a rollback does not reset them.
- Private routines protect the rules. People can only reach the data through the public procedures.

## Challenges I faced

- Making sure each overloaded call runs the right version (course ID or course code).
- Making the test script safe to run many times. The rollback undoes the table changes but not the counters, so I needed `reset_session`.
- Showing the PLS-00302 error for the private `can_enroll` without stopping the whole script.
- Writing the course-code version of `enroll_student` so it calls the ID version and the logic is not repeated.
