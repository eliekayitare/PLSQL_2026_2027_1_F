I created a small student registration system in PL/SQL on Oracle. It works on the existing students, courses and enrollments tables. It checks whether a student can join a course, enrolls them, saves scores and letter grades, updates GPAs, prints course reports, and logs every action.

Phase 0: Setup
I created registrar_log with a sequence. Its action column allows only ENROLL, ENROLL_REJECTED, SCORE, SCORE_REJECTED and GPA_UPDATE. The enrollment sequence is created only if it is missing. Three baseline queries showed course fill levels (15 courses), 17 students whose stored GPA differs a lot from their calculated GPA, and one student (Bob Smith) with an ungraded course.

Phase 1: Functions
I created 5 read-only functions: letter grade, student name, seats left, student average, and fn_can_enroll, which checks the rules in a fixed order and returns the first failure or OK. Testing them in SELECT queries also showed some enrollments belong to students who don’t exist.

Phase 2: Procedures
I made procedures that reuse the functions: round a score to the nearest 0.5, write a log entry, enroll a student (only after fn_can_enroll returns OK), save a score from 0 to 100 with its letter grade, and recalculate a GPA (average divided by 25, capped at 4.00, saved only if changed). Every one logs its outcome, including rejections.

Phase 3: Batch work and reports
With cursors, one procedure recalculates GPAs for active students: it changed 37 by default and 1 with a minimum of 3 graded courses, with a rollback after each test. The course report shows instructor, seats left, graded count, average and the A to F distribution, plus a total. Results:

Computer Science: 10 courses, 50 enrollments, 46 graded.
English: 1 course, 0 enrollments.
All departments: 15 courses, 62 enrollments, 50 graded.


Challenges

GPAs didn’t match scores, some enrollments had no matching student, and several rules can fail at once, so I fixed an order for the checks.
The course level is only inside the code (CS501), so I read the first digit with REGEXP_SUBSTR.
NULLs broke comparisons, so I used NVL and IS NULL.
Rounding to 0.5 was done by dividing by 0.5, rounding, and multiplying back.
I used OUT parameters (and IN OUT for pr_round_score) to return several values.
ROLLBACK kept the real data safe, and I created the special test cases myself.

Lessons
Small reusable pieces are easier to fix. NULL always needs care. Exceptions give clear messages. Cursors loop over many rows. A log shows what happened. ROLLBACK makes testing safe. Look at the data before writing logic