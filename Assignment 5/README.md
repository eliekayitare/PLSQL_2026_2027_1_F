Assignment 5: Registrar Module with PL/SQL Packages

Name: Isaro Kelly 
20251SEN153

 What this assignment is about

In Assignment 4 I had many standalone functions and procedures.
In this assignment I moved them into 4 packages, tested them, and
then removed the old standalone object.

Approaches I used

Phase 0: Setup and baseline
- I first checked the column names of ENROLLMENTS so my scripts
  would not fail later.
- I created the log table and the sequence only if they did not
  already exist. I checked user_tables and user_sequences first,
  then used EXECUTE IMMEDIATE.
- For the enrollment sequence, I started it at MAX(enrollment_id) + 1.
- For the tuition baseline, I used a LEFT JOIN so students with no
  enrollments still show up with 0. Tuition = total credits x 150000.
- For the grade counts, I used COUNT(CASE WHEN ...) for each grade.
- I listed the old functions and procedures from user_objects. These
  are the ones the packages replace.

Phase 1: reg_constants_pkg
- I put every fixed value in one package: grade limits, pass mark,
  score range, rounding step, GPA divisor, tuition per credit, status
  words and log action names.
- Now if a rule changes, I change it in one place only.

Phase 2: reg_util_pkg
- letter_grade uses a CASE with the constants.
- round_score rounds to the nearest 0.5.
- student_name has 2 versions (by id, and by first and last name).
  This is overloading.
- seats_left has 2 versions too (by course id, and by course code).
  The code version finds the id, then calls the id version, so I
  did not repeat the calculation.
- format_rwf turns 1500000 into RWF 1,500,000.
- I tested all the functions inside one SELECT on real rows.

Phase 3: registrar_pkg
- The spec shows only the public procedures. The helper procedures
  (log_action and can_enroll) are private and only live in the body.
- can_enroll checks the rules in order and returns the first problem,
  or 'OK'.
- enroll_student has 2 versions (by course id and by course code).
- record_score checks the range, rounds the score, saves the score
  and grade, and writes to the log.
- recalculate_gpa = average of graded scores / 25, with 2 decimals.
- I kept counters (enrolled, rejected, and so on) as package
  variables for the session summary.
- The initialization block at the bottom runs once when the package
  loads.

Phase 4: report_pkg
- tuition_for_student calls tuition_for_credits.
- student_transcript uses a cursor FOR loop.
- course_report uses an outer cursor, and an inner cursor that takes
  a parameter. If the department is NULL, it shows all departments.
- I compared the course report with my Phase 0 grade counts to make
  sure they match.

Phase 5: Integration test
- I wrote one script with numbered tests (P1 to P15).
- I changed some test data first (suspended one student, lowered one
  course's max students) so the reject cases would happen.
- At the end I used ROLLBACK, then checked with plain SQL that the
  enrollment count and log count went back to the start.
- I also tried calling the private can_enroll from outside, to prove
  it cannot be reached.

Phase 6: Package management
- I checked the status of all packages and their line counts.
- I used user_dependencies to see which packages depend on others.
- I recompiled registrar_pkg and checked it was still VALID.
- Only after that, I dropped the old standalone functions and
  procedures.

Challenges I faced

1. PLS-00323 error. My reg_util_pkg body did not compile because
   I declared seats_left and format_rwf in the spec but had not
   written them in the body yet. Every function in the spec must
   also be in the body.
2. Overloading rules.I had to understand why two seats_left
   functions with one NUMBER parameter each would not work. Oracle
   could not tell which one to call.
3. PLS-00302 error.** When I called the private can_enroll from
   outside, it failed. At first this looked like a mistake, but it
   was the correct result.
4. ROLLBACK and counters.After ROLLBACK, the database rows went
   back, but the package counters did not. This confused me at first.
5. Matching results.The report output had to match my Phase 0
   grade counts, so I had to be careful with the department text.
6. Order of compiling. The packages depend on each other, so I
   had to compile them in the right order.
7. Dropping old objects. I was afraid to drop things that other
   code still used, so I checked the dependencies first.

 Lessons I learned

- A package has a spec (what people can see) and a body (the real
  code). Anything not in the spec is private.
- Putting constants in one package makes the code easier to change.
- Overloading means same name, different parameters. Oracle picks
  using the number, the type and the order of the arguments.
- Package variables live as long as the session. ROLLBACK does not
  undo them.
- The initialization block runs one time when the package is first
  used.
- Always test on real data, and use ROLLBACK so tests do not leave
  extra rows behind.
- Check user_objects, user_source and user_dependencies before
  dropping or changing anything.
- Small functions that call each other are better than repeating
  the same code.
