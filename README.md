# Assignment 5: Registrar Module(Packages)
Umunyehirwe Jehovah Jireh Amina
20251SEN247
INSY 8311 Database Development with PL/SQL

## What is in this folder

| File | Phase | What it does |
|------|-------|--------------|
| `01_setup_and_baseline.sql` | 0 | Keeps or creates `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ`, then runs the three baseline queries |
| `02_reg_constants_pkg.sql` | 1 | Specification only, every fixed value of the module as a `c_` constant |
| `03_reg_util_pkg.sql` | 2 | Shared functions with overloading and one SELECT that uses all of them |
| `04_registrar_pkg.sql` | 3 | The main package: private routines, session counters and an initialization section |
| `05_report_pkg.sql` | 4 | Tuition functions, student transcript and course report with cursors |
| `06_integration_test.sql` | 5.1 | Tests P1 to P15 in one transaction that ends with ROLLBACK |
| `07_package_management.sql` | 5.2 | Status and size of the packages, dependencies, recompile, and removal of the old Assignment 4 objects |
| `20251SEN247_Umunyehirwe_Jehovah_Jireh_Amina_assignment5.pdf` | | Report with the code, the screenshots and the test table |

## How to run

Run the files in order, from 01 to 07, with F5 in SQL Developer.

- `01` can be run again, it only creates the log table and the sequence when they are missing.
- `02` to `05` use `create or replace`, so they can be run again.
- `06` ends with ROLLBACK, so it can be run again with the same results.
- `07` drops the old Assignment 4 functions and procedures, so run it only once. If it is run a second time the drops fail because the objects are already gone.

No packaged routine commits or rolls back (rule R9). The caller decides. Only the test script uses ROLLBACK.

## The four packages

| Package | Specification lines | Body lines | Public routines |
|---------|--------------------|-----------|-----------------|
| `reg_constants_pkg` | 28 | no body | 20 constants |
| `reg_util_pkg` | 9 | 125 | `letter_grade`, `round_score`, `student_name` (2 versions), `seats_left` (2 versions), `format_rwf` |
| `registrar_pkg` | 16 | 279 | `enroll_student` (2 versions), `record_score`, `recalculate_gpa`, `print_session_summary`, `reset_session` |
| `report_pkg` | 6 | 171 | `tuition_for_student`, `tuition_for_credits`, `student_transcript`, `course_report` |

## Package dependencies

```
reg_constants_pkg   (constants only)
        ^
        |  used by
reg_util_pkg        (shared functions)
        ^
        |  used by
registrar_pkg       (enrolling, scores, GPA)
report_pkg          (tuition and reports)
```

`registrar_pkg` and `report_pkg` both use `reg_util_pkg` and `reg_constants_pkg`, and `reg_util_pkg` also uses `reg_constants_pkg`. `registrar_pkg` and `report_pkg` do not use each other. USER_DEPENDENCIES in `07_package_management.sql` confirms this: the package bodies `registrar_pkg`, `reg_util_pkg` and `report_pkg` depend on `reg_constants_pkg`, and the bodies of `registrar_pkg` and `report_pkg` depend on `reg_util_pkg`. Only bodies show up, because the specifications do not use the other packages.

## Public and private, and why

`reg_constants_pkg`, `reg_util_pkg` and `report_pkg` have nothing private. Their routines are meant to be used by other code, so everything is in the specification.

`registrar_pkg` has these private elements, in the body only:

| Private element | Why it is private |
|-----------------|-------------------|
| `can_enroll` | It is the checking logic behind both versions of `enroll_student`. Outside code should call `enroll_student`, which checks and logs. If `can_enroll` was public, someone could use its answer and skip the logging. The call from outside gives PLS-00302 (test P14). |
| `log_action` | Only the package should write to `REGISTRAR_LOG`, so that every log row comes from a real enrollment, score or GPA action (rule R8). |
| `v_enrolled`, `v_rejected`, `v_scores_saved`, `v_scores_rejected`, `v_gpa_updates` | The session counters. If they were public variables, any code could change them and the summary would no longer be true. They can only be read through `print_session_summary` and set to 0 through `reset_session`. |
| `v_session_start` | The start time of the session, set once in the initialization section. Nobody outside needs to change it. |
| `v_semester` | The semester found in the initialization section and used in the enrollment message. It is internal state, not an interface. |

## Answers to the README questions

**Question 1: why `reg_constants_pkg` has no body, and what must be recompiled if the tuition rate changes**

A body is only needed for code, which means procedures, functions, cursors and an initialization section. This package has only constants, and a constant gets its value in the specification (`c_tuition_per_credit constant number := 150000;`). There is nothing left to write in a body, so Oracle does not need one.

If the tuition rate changes next year, only one line in the specification is edited, and the specification is compiled again. Every package that uses the constants then becomes INVALID and must be recompiled: the bodies of `reg_util_pkg`, `registrar_pkg` and `report_pkg`. In practice only `report_pkg` really uses the rate (`tuition_for_credits`), but Oracle marks all dependent bodies INVALID, because it only looks at what depends on what and not at which constant is used. Oracle recompiles them automatically on the next call, or they can be recompiled by hand. No other code has to be edited.

**Question 2: when the initialization section runs, and what I observed**

The initialization section of `registrar_pkg` runs once per session, the first time anything from the package is used (a public routine or a public variable). It does not run again in the same session.

What I saw: in the first run it printed `registrar_pkg loaded for Fall 2024` and the session start time was fixed at that moment. When I ran the package again in the same session, there was no loaded message and the start time did not change. I tried to get a new session by disconnecting and reconnecting and with an unshared worksheet, but SQL Developer reused the same session and the start time stayed the same (11:56:59). Only after I closed SQL Developer completely and opened it again did I get a new session: the loaded message came back and the start time was new (12:04:03).

**Question 3: the counters after the ROLLBACK**

After the ROLLBACK the summary still showed Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1. The counters did not go back.

The reason is that the counters are package variables, and package variables live in the memory of the session. ROLLBACK only undoes changes made to the data in the database (the enrollment, the score, the GPA, the log rows). It does not touch memory. So the table `ENROLLMENTS` went back to 75 rows and the log had no test rows, but the package still remembered that it had done one enrollment. The counters only go back to 0 with `reset_session` or in a new session.

**Question 4: why a body change does not recompile the callers but a specification change can**

Code that calls a package depends on its specification, which is its public interface (the names, the parameters and the types). It does not depend on the body. When the body is changed or recompiled, the interface stays exactly the same, so nothing that calls the package has to change and it stays VALID. I saw this in `07_package_management.sql`: after `alter package registrar_pkg compile body` both the specification and the body were still VALID.

When the specification changes (a new parameter, a different type, a routine removed or added), the interface is different, so the objects that depend on it can break. Oracle marks them INVALID and they must be recompiled, and if the change is not compatible the recompile gives an error. That is also why the body of a package is the safe place to fix bugs.

## What I learned

- A package gives one place for related code, with a clear list of what is public and what is hidden. The constants package was the simplest and the most useful, because the numbers like 150,000 and 25 are now written only once.
- Overloading is decided by the number and types of the arguments, so `student_name(1010)` and `student_name('lucifer', 'akwikwi')` are two different routines with the same name. The same for `seats_left` with an id or a course code.
- Package variables keep their value for the whole session, and that is different from the data in the tables. ROLLBACK does not undo them.
- A private routine cannot be called from outside, and Oracle says it at compile time (PLS-00302).
- Dropping the old standalone objects is safe only after checking USER_DEPENDENCIES, so I checked first that no package used them.

## Challenges

- Testing the initialization section: SQL Developer reused the same session after reconnecting, so I only saw a new session after closing the program completely.
- `can_enroll` has to return text, not BOOLEAN, so that the same reasons (`ALREADY ENROLLED`, `COURSE FULL`, and so on) can be used in the message and in the log.
- The enrollment created in test P1 has an id that depends on the sequence, so the test finds it with a SELECT and never types it.
- Both versions of `enroll_student` needed the same checks. The version that takes a course code looks up the course id and calls the id version, so the rules are written only once.
- SQL Developer printed the headings again every 14 lines until I set `pagesize` in the same script.

## Notes

- In test P1 the message says `CS202`, because course id 103 has the course code CS202. The course id and the course code are different things.
- Rule R4 uses the first digit of the number in the course code (CS501 has a 5, so it is a 500-level course). A student with a GPA below 3.0 is refused.
- `FN_SQUARE` and the other functions and procedures from earlier exercises are still in the schema. Only the 5 `fn_` functions and 7 `pr_` procedures of Assignment 4 were dropped (26 objects before, 14 after).
- Every accepted or rejected enrollment, score and GPA change is written to `REGISTRAR_LOG` through the private `log_action`. The ROLLBACK in the integration test removed all of those test rows.
