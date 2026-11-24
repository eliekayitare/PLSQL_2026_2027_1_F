INSY 8311 - Assignment 5: Registrar Module 2.0 (Packages)

Student: Guy Nkubana  
Student ID: 29056  
Branch: `29056_guy_nkubana_assignment5`

1) What This Is

The Registrar Module from Assignment 4 rebuilt as four packages:
`reg_constants_pkg`, `reg_util_pkg`, `registrar_pkg` and `report_pkg`. Every
fixed value is defined once, the internal routines are hidden in the package
body, staff can enroll a student by course ID or by course code, and a session
summary shows what happened in the current session without writing anything to
the database. The old standalone functions and procedures are removed at the
end (script 07).

2) Prerequisites

- Oracle Database (XEPDB1) with the class schema from the install/config guide,
  connected as the `lecturer` user in SQL Developer or SQL*Plus.
- The columns the packages use: `students.status`, `students.gpa`,
  `courses.semester`, `courses.max_students`, `enrollments.enrollment_date`,
  `enrollments.status`, `enrollments.score`, `enrollments.grade`, and the
  sequence `enrollment_seq`. `REGISTRAR_LOG` and `REGISTRAR_LOG_SEQ` are created
  by script 01 only if they are missing.

3) How to Run

1. Clone the class repository and check out this branch:

   ```
   git clone <class-repo-url>
   cd <class-repo>
   git checkout 29056_guy_nkubana_assignment5
   ```

2. Navigate to the project folder:

   ```
   cd Assignment5
   ```

3. Connect as the `lecturer` user to `XEPDB1`:

   ```
   sqlplus lecturer/<password>@localhost:1521/XEPDB1
   ```

   or open the connection in SQL Developer.

4. Run the scripts in the order of their numbers:

   ```
   @01_setup_and_baseline.sql
   @02_reg_constants_pkg.sql
   @03_reg_util_pkg.sql
   @04_registrar_pkg.sql
   @05_report_pkg.sql
   @06_integration_test.sql
   @07_package_management.sql
   ```

5. Check each script for compile errors before running the next one, because
   the packages depend on each other:

   ```
   select name, type, line, text from user_errors order by name, sequence;
   ```

6. Script 06 ends with `ROLLBACK`, so it can be run again and again. Script 07
   drops the twelve old Assignment 4 objects, so its DROP section can only run
   once. Scripts 02 to 05 use `CREATE OR REPLACE` and can be rerun.

4) How the Four Packages Depend on Each Other

- `reg_constants_pkg` (specification only) depends on nothing. Every other
  package reads its constants.
- `reg_util_pkg` uses `reg_constants_pkg`.
- `registrar_pkg` uses `reg_constants_pkg` and `reg_util_pkg` (names, seats left,
  rounding and letter grades).
- `report_pkg` uses `reg_constants_pkg` and `reg_util_pkg`. It does not call
  `registrar_pkg`.

Order of creation: constants, then util, then registrar and report.

5) Public and Private Elements

Public (in the specifications):
- `reg_constants_pkg`: all `c_` constants, because every package needs to read
  them and a constant cannot do harm.
- `reg_util_pkg`: `letter_grade`, `round_score`, both `student_name`, both
  `seats_left`, `format_rwf`. They only read data and are useful in SELECT
  statements, so they are public.
- `registrar_pkg`: both `enroll_student`, `record_score`, `recalculate_gpa`,
  `print_session_summary`, `reset_session`. These are the actions the
  Registrar's Office needs.
- `report_pkg`: `tuition_for_credits`, `tuition_for_student`,
  `student_transcript`, `course_report`.

Private (in the body of `registrar_pkg` only):
- `can_enroll`: it is one step of `enroll_student`. If it were public, someone
  could ask whether a student can enroll and then enroll them by hand, skipping
  the logging and the counters.
- `log_action`: only the package should decide what goes into `REGISTRAR_LOG`,
  so nobody can write rows by hand and the log can be trusted (rule R8).
- The five counters (`g_enrolled`, `g_rejected`, `g_scores_saved`,
  `g_scores_rejected`, `g_gpa_updates`): they can only be changed by the public
  procedures, so a counter cannot be set to a wrong value from outside.
- `g_session_start` and `g_semester`: values read once when the package loads;
  there is no reason for other code to change them.

6) Testing Process

I ran the seven scripts in order and checked each one for errors before moving
on. For script 06 I compared every line with the expected table in the
assignment, checked the log with SQL (rows per action for this run), printed
the session summary before and after the ROLLBACK, and counted the rows in
`enrollments` and the test rows in `registrar_log` after the ROLLBACK. For
script 07 I checked that the dependency query returned no rows before dropping
the old objects.

Results (full table with screenshots is in the PDF):

- P1 to P6, P8, P9, P12 and P13 matched the expected results exactly.
- The log rows per action for the run were ENROLL 1, ENROLL_REJECTED 5,
  GPA_UPDATE 1, SCORE 1, SCORE_REJECTED 1.
- P7, P10, P11 and P15 gave different numbers from the assignment because my
  `enrollments` table has 70 rows and not 75 (see Challenges).
- P14: calling `registrar_pkg.can_enroll(1010, 103)` from outside the package
  failed at compile time with `PLS-00302: component 'CAN_ENROLL' must be
  declared`, because `can_enroll` is only in the package body and not in the
  specification, so it is private. The block stays commented out at the end of
  `06_integration_test.sql`, and I ran the same call on its own in a new
  worksheet for the screenshot, so the script runs without error.

7) README Questions

Question 1 (Phase 1): why does `reg_constants_pkg` have no body, and what would
have to be recompiled if the tuition rate changed next year?

A package body holds the code of the procedures and functions declared in the
specification. `reg_constants_pkg` only declares constants, and a constant gets
its value in the specification itself (`c_tuition_per_credit constant number :=
150000`), so there is no code to put in a body and Oracle does not need one. If
the tuition rate changed next year, I would edit that one value in the
specification and recompile the specification. Every package that refers to
`reg_constants_pkg` (`reg_util_pkg`, `registrar_pkg` and `report_pkg`) is then
marked INVALID, because Oracle tracks the dependency at package level, and they
have to be recompiled. Oracle does this automatically the next time they are
used, or I can do it with `alter package ... compile`. Only `report_pkg` really
uses the tuition rate, but the others are recompiled too because they use other
constants of the same package. No code has to be edited anywhere else, which is
the point of having the value in one place.

Question 2 (Phase 3): when does the initialization section run, and what did you
observe when you called the package a second time in the same session and then
in a new session?

The initialization section (the `begin ... end` at the end of the package body)
runs once per session, the first time anything in `registrar_pkg` is used in
that session. At that moment Oracle loads the package into the session's memory
and runs the section, which records the start time, reads the semester and
prints the loaded message. I observed this in script 06: the line `registrar_pkg
loaded for Fall 2024` appeared once, right before P1, which was the first call
to the package in that session. When I called the package again in the same
session, the message was not printed again, because the package was already in
memory, and the counters kept adding up. In a new session (after disconnecting
and reconnecting) the package was loaded again, the message was printed again,
the counters started at zero and the session start time was new.

Question 3 (Phase 5): after the ROLLBACK, `print_session_summary` was run again
before `reset_session`. Why did the counters go back or not?

The counters did not go back. After the ROLLBACK the summary still showed
Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1 and GPA updates 1, and
the session start time was the same. The counters are private package variables
(`g_enrolled`, `g_rejected`, and so on), and package variables live in the
session's memory, not in a database table. ROLLBACK only undoes the changes made
to the database in the current transaction, here the new enrollment, the saved
score, the GPA update and the log rows, which is why `enrollments` and
`registrar_log` were back to their earlier state (70 rows and 0 test rows).
The counters only go back to zero when `reset_session` is called, as in P13, or
when a new session starts.

Question 4 (Phase 5): why does changing a package body not force the objects
that call the package to be recompiled, while changing its specification can?

Other objects are compiled against the specification only: it is the public
interface, with the names, parameters, datatypes and constants they can see. They
never depend on the code inside the body. So when I change or recompile a body,
as with `alter package registrar_pkg compile body` in script 07, the interface
that callers rely on is the same, the callers stay VALID and nothing else has to
be recompiled; script 07 showed `registrar_pkg` still VALID afterwards. When the
specification changes (a parameter, a function name, a constant), the callers
may no longer match it, so Oracle marks the objects that depend on it INVALID
and they have to be recompiled, and they can fail to compile if the change broke
something they used. The `user_dependencies` query in script 07 shows which
packages depend on `reg_constants_pkg` and `reg_util_pkg` and would be affected
by a specification change.

8) Lessons Learned

- Constants in one specification mean a value like the tuition rate is changed
  in one place, and no other package contains a hard-coded copy.
- Private routines keep the package in control: the logging and the eligibility
  check cannot be used on their own, which was proved by the compile error when
  `can_enroll` is called from outside.
- Overloading lets the same name work with a course ID or a course code, and
  because the code version calls the ID version, the enrollment logic exists
  only once.
- Package variables belong to the session, not to the transaction, so a
  ROLLBACK does not reset them.
- When a result differs from the expected one, check the data first. The
  differences in P7, P10, P11 and P15 come from my data and not from the code.

9) Challenges

- My `enrollments` table has 70 rows, not 75. The IDs 8, 20, 26, 50 and 70 are
  missing; they were most likely deleted during practice sessions in class, but
  I cannot see deleted rows, so I cannot prove it. This is why P15 shows 70, and
  it most likely explains the other differences:
  - P7: both versions of `seats_left` return 15 and not 14, so the two versions
    agree with each other; the course probably has one fewer Active enrollment
    than in the original data.
  - P10: student 1010 got 2.80 -> 3.50 and not 3.05. Student 1010 has no other
    enrollments, so the only graded score is the 87.5 from P8, and 87.5 / 25 is
    exactly 3.50.
  - P11: tuition for student 1010 is RWF 450,000, which is 3 credits (the new
    CS202 enrollment only), where the assignment expects RWF 1,500,000. The
    tuition for 1001 matches the expected RWF 2,100,000.
- Extra `OLD GPA` / `NEW GPA` lines appear in the output when a GPA is updated.
  They are not in my scripts: they come from a trigger on the students table
  that I created earlier in class. It is not part of the module and does not
  change any result.
- P14 is a compile-time error, so it cannot be inside the test block and had to
  be a separate block that stays commented out in the script.

10) File Structure

```
Assignment5/
├── 01_setup_and_baseline.sql          # Phase 0
├── 02_reg_constants_pkg.sql           # Phase 1
├── 03_reg_util_pkg.sql                # Phase 2
├── 04_registrar_pkg.sql               # Phase 3
├── 05_report_pkg.sql                  # Phase 4
├── 06_integration_test.sql            # Phase 5
├── 07_package_management.sql          # Phase 5
├── README.md                          # this file
└── 29056_guy_nkubana_assignment5.pdf  # report: code, screenshots, test table
```
