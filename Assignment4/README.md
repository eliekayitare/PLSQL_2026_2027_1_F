INSY 8311 - Assignment 4: The AUCA Registrar Module (Procedures and Functions)

Student: Guy Nkubana
Student ID: 29056
Branch: `29056_guy_nkubana_assignment4`

1) What This Is

A small project built inside the Oracle database: five helper functions and
seven procedures that the Registrar's Office calls instead of editing the
`STUDENTS`, `COURSES` and `ENROLLMENTS` tables by hand. The module applies the
business rules R1 to R9 every time and writes every enrollment, rejected
enrollment, score change and GPA change to a new table, `REGISTRAR_LOG`.

2) Prerequisites

- Oracle Database (XEPDB1) with the class schema from the install/config guide.
- A SQL client such as SQL Developer or SQL*Plus, connected as the `lecturer`
  user.
- The columns the module relies on: `students.status`, `students.gpa`,
  `enrollments.enrollment_date`, `enrollments.status`, `enrollments.score`,
  `enrollments.grade`, `courses.max_students`, `courses.course_code`, and the
  sequence `enrollment_seq`.

3) How to Run

1. Clone the class repository and check out this branch:

   git clone <class-repo-url>
   cd <class-repo>
   git checkout 29056_guy_nkubana_assignment4

2. Navigate to the project folder:

   cd Assignment4

3. Connect as the `lecturer` user to `XEPDB1`, for example in SQL*Plus:

   sqlplus lecturer/<password>@localhost:1521/XEPDB1

   or open the connection in SQL Developer.

4. Run the scripts in the order of their numbers (in SQL Developer use Run
   Script, F5; in SQL*Plus use `@file.sql`):

   @01_setup_and_baseline.sql
   @02_functions.sql
   @03_procedures.sql
   @04_batch_and_reports.sql
   @05_registration_day_test.sql

5. After each script, check the output for errors before moving on, because
   the later scripts call the objects created by the earlier ones. Compile
   problems can be listed with:

   select name, type, line, text from user_errors order by name, sequence;

6. `01_setup_and_baseline.sql` can only be run once, because it creates the
   table and sequence. To run it again, drop them first:

   drop table registrar_log purge;
   drop sequence registrar_log_seq;

   Scripts 02, 03 and 04 use `CREATE OR REPLACE` and can be rerun freely.
   Script 05 ends with `ROLLBACK`, so it can be run again and again.

4) How the Module Is Organised

- `01_setup_and_baseline.sql` (Phase 0): the `REGISTRAR_LOG` table with a CHECK
  constraint on `action`, the `REGISTRAR_LOG_SEQ` sequence, and three baseline
  queries (capacity overview, GPA check, waiting for grades).
- `02_functions.sql` (Phase 1): `fn_letter_grade`, `fn_student_name`,
  `fn_seats_left`, `fn_student_average`, `fn_can_enroll`, and one SELECT that
  calls all of them.
- `03_procedures.sql` (Phase 2): `pr_log_action`, `pr_round_score`,
  `pr_enroll_student`, `pr_record_score`, `pr_recalculate_gpa`.
- `04_batch_and_reports.sql` (Phase 3): `pr_recalculate_all_gpas` and
  `pr_course_report`, with their test calls.
- `05_registration_day_test.sql` (Phase 4): one anonymous block that runs the
  seven steps in one transaction and ends with `ROLLBACK`.

How the objects depend on each other: `fn_can_enroll` calls `fn_seats_left`.
`pr_enroll_student` calls `fn_can_enroll`, `fn_student_name` and
`pr_log_action`. `pr_record_score` calls `pr_round_score`, `fn_letter_grade`
and `pr_log_action`. `pr_recalculate_gpa` calls `fn_student_average` and
`pr_log_action`. `pr_recalculate_all_gpas` calls `pr_recalculate_gpa`.
`pr_course_report` calls `fn_seats_left` and `fn_letter_grade`. Nothing repeats
another object's logic.

5) Design Decisions

- Functions never change data (so they can be used inside SELECT statements),
  and no function or procedure contains COMMIT or ROLLBACK (rule R9). The
  caller decides, which is why the test scripts end with their own ROLLBACK.
- Problems are reported through the OUT message and the log, not through
  exceptions, as the assignment asks. Only basic handlers (`NO_DATA_FOUND`,
  `DUP_VAL_ON_INDEX`) are used.
- `fn_can_enroll` returns the first rule that fails, in the order the
  assignment gives. For R4, it takes the first digit found in the course code
  and requires a GPA of at least 3.0 when that digit is 5.
- "Already enrolled" counts any existing enrollment row for that student and
  course, not only Active ones, so a student cannot get a second row for the
  same course.
- "Graded courses" for the GPA means any enrollment that has a score.
- `pr_record_score` looks the enrollment up first only to get the student,
  course and old score for the log row, and then uses `SQL%ROWCOUNT` on the
  UPDATE to detect an enrollment ID that does not exist.
- `pr_course_report` takes the letter of each score from `fn_letter_grade`
  instead of repeating the grade ranges.
- In the test script, the log rows for the run are picked out with a timestamp
  taken at the start of the block, so the counts only include rows from this
  run.

Why `fn_can_enroll` returns VARCHAR2 and not BOOLEAN:

- A BOOLEAN can only say yes or no. The Registrar needs to know why an
  enrollment was refused, and the reason is what `pr_enroll_student` writes
  into the log and into the message.
- BOOLEAN is a PL/SQL type, not an SQL type, in the Oracle XE version used for
  this course (SQL only gets a BOOLEAN type in Oracle 23ai). A function that
  returns BOOLEAN cannot be called in a SELECT statement, so the query in task
  1.6 that calls all five functions could not include it. Oracle rejects it
  with an error (shown below).
- I tested this in my own schema: I created a throwaway function that returns
  BOOLEAN and called it with `select fn_test_bool from dual;`. Oracle refused
  the statement with:

  ORA-00902: invalid datatype

  That is the proof that SQL cannot handle a BOOLEAN returned by a function. I
  dropped the test function afterwards, so it is not part of the module.

6) Testing Process

For every object, I ran the scripts in order and checked the output before
moving on. I compared each line of the Registration Day test against the
expected table in the assignment. I checked the final state with SQL
(`registrar_log` rows per action, the status of every object in
`user_objects`) and I checked the ROLLBACK by counting the rows in
`enrollments` and the test rows in `registrar_log` afterwards.

Results (full table with screenshots is in the PDF):

- T1 to T12 matched the expected results exactly.
- T14 matched exactly: ENROLL 1, ENROLL_REJECTED 6, SCORE 2, SCORE_REJECTED 2,
  GPA_UPDATE 2.
- All functions and procedures show as VALID.
- T13 and T15 gave different numbers from the assignment, because my
  `enrollments` table has 70 rows and not 75 (see below).

Comparison of the Phase 3.1 results with the Phase 0 GPA check:

- The Phase 0 GPA check (stored GPA more than 0.5 away from the R7 value)
  returned 1 student.
- `pr_recalculate_all_gpas` with the default `p_min_graded` changed 47 students
  and left 0 unchanged. So most students had a stored GPA that was only a
  little different from the R7 value, and only 1 of them was off by more than
  0.5. The procedure updates any difference, not only the big ones.
- With `p_min_graded => 3` it changed 0 and left 5 unchanged. Only 5 Active
  students have three or more graded courses, and the first call had already
  fixed the GPAs inside the same transaction.
- The test block ends with `ROLLBACK`, so the original GPAs are back after the
  test.

7) Lessons Learned

- OUT and IN OUT parameters let a procedure hand back more than one value
  (the message, the old and new GPA) and change a value in place
  (`pr_round_score`).
- A function that can be called from SQL must not change data, and this forces
  a clean split: functions compute, procedures change data.
- Rule R9 means the module never decides to save. Testing it with a
  transaction that ends in `ROLLBACK` proved that nothing was committed behind
  my back.
- Default values and named notation (`p_min_graded => 3`) make the calls
  easier to read and let me skip parameters I do not need.
- `SQL%ROWCOUNT` is a simple way to find out that an UPDATE touched nothing.
- When a result differs from the expected one, check the data before
  suspecting the code. The T13 and T15 differences came from the data, not
  from a bug.

8) Challenges

- My `enrollments` table has 70 rows, not 75. The IDs 8, 20, 26, 50 and 70 are
  missing. They were most likely deleted during practice sessions in class, but
  I cannot see deleted rows, so I cannot prove it. This is why T15 shows 70 after
  the ROLLBACK: it is the same number as before the test.
- T13 gave 2.80 -> 3.50 instead of 2.80 -> 3.05. Student 1010 currently has no
  enrollments, so the only graded score at that point is the 87.5 from T8, and
  87.5 / 25 is exactly 3.50. The expected 3.05 would need an average of 76.25,
  so the student had other graded enrollments in the original data. The
  procedure applies rule R7 correctly.
- Six of the ten Computer Science instructor names contain a line-feed
  character after "Dr." (for example "Dr." then "Brown"). I found it with
  `instr(instructor, chr(10))`, which returns 4 for CS202, CS301, CS402, CS403,
  CS404 and CS501. As a result, those six instructor names print over two lines
  in the course report. I did not change the data, because other tasks use it,
  and I did not add extra code to the report for it. It is cosmetic: the
  seats left, graded counts, averages and grade distribution are not affected.
- Extra `OLD GPA` / `NEW GPA` lines appeared in my output while the module
  ran. They are not in my scripts: they come from a trigger on the students
  table that I created earlier in class while learning triggers. It is not part
  of the Registrar Module, and it does not change any result (the log counts
  and GPA values are the same).
- Keeping each piece of logic in one place (for example the seat count in
  `fn_seats_left`) took planning, because the assignment penalises duplicated
  logic.

9) File Structure

Assignment4/
|-- 01_setup_and_baseline.sql        # Phase 0
|-- 02_functions.sql                 # Phase 1
|-- 03_procedures.sql                # Phase 2
|-- 04_batch_and_reports.sql         # Phase 3
|-- 05_registration_day_test.sql     # Phase 4
|-- README.md                        # this file
|__ 29056_guy_nkubana_assignment4.pdf   # report: code, screenshots, test table
