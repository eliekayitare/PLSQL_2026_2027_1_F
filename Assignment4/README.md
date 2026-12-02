
 in this assignment,I built a small student registration system in PL/SQL on an Oracle database. It works with the students, courses and enrollments tables that were already there. The system checks if a student is allowed to join a course, enrolls the student, saves a score and gives a letter grade, updates the student’s GPA, prints a report for each course, and writes every action into a log table.

Phase 0: Setup and first look at the data

I made a table called registrar_log and a sequence for its numbers. The log saves the action, the student, the course, a short message, who did it and when. I limited the action to five types: ENROLL, ENROLL_REJECTED, SCORE, SCORE_REJECTED and GPA_UPDATE. I also wrote a small block that creates the enrollment sequence only if it is missing, starting after the biggest enrollment number in the table. Then I ran three queries before changing anything. The first showed how full each of the 15 courses is. The second compared each saved GPA with the GPA worked out from the scores, and it found 17 students whose values were far apart. The third found one student, Bob Smith, with a course that still had no score.

Phase 1: Functions

I made five functions that only read data. One gives a letter grade from a score. One gives a student’s full name, or says Unknown student. One gives how many seats are left in a course. One gives a student’s average score. The last one, fn_can_enroll, checks the rules in a fixed order and gives the first problem it finds, or OK. I proved they work by using them inside normal SELECT queries on real rows. During this test I also saw that some enrollments belong to students who are not in the students table.

Phase 2: Procedures

I made procedures that use the functions. One rounds a score to the nearest 0.5, so 87.3 becomes 87.5. One writes a line into the log. One enrolls a student, but only after fn_can_enroll says OK. One saves a score, but only if it is between 0 and 100, and it also saves the letter grade. The last one recalculates a student’s GPA from the average score divided by 25, with a top limit of 4.00, and it saves the new GPA only if it changed. All of them log what they did, including the rejected cases.

Phase 3: Batch work and reports

I used cursors to go through many rows. The first procedure recalculates the GPA of every active student who has enough graded courses. With the default setting it changed 37 GPAs. When you asked for at least 3 graded courses, it changed 1. I rolled back after each test so both started from the same data. The second procedure prints a course report with the instructor, seats left, number graded, average and the count of each grade from A to F, followed by a total. I tested it with a department written in order (Computer Science: 10 courses, 50 enrollments, 46 graded), with a department written by name (English: 1 course, 0 enrollments), and with nothing written, which shows all departments (15 courses, 62 enrollments, 50 graded).

Phase 4: The registration day test
I wrote one big test that uses everything together and ends with a rollback. At the start you made two special cases: a suspended student and a course with only 3 seats. Then I tried seven enrollments. Two worked, and five were rejected for these reasons: student not found (twice), student not active, course full and course not found. I also tried four scores. Two were saved, 87.3 as 87.5 and 91.2 as 91. Two were rejected, a score of 105 and a score for an enrollment that does not exist. At the end the log showed ENROLL 2, ENROLL_REJECTED 5, SCORE 2 and SCORE_REJECTED 2. All my functions and procedures showed the status VALID. After the rollback, the enrollments were back to 62 and the log was empty.

How I approached the work
I looked at the data before writing code. I made small functions that do one job and reused them inside bigger procedures. I put the enrollment checks in a fixed order and kept important values in named constants. I used %TYPE so my code follows the table columns. I handled missing data with exceptions and NULL checks. I logged every action and made my scripts safe to run again.

Main challenges i faced:
The saved GPAs did not match the scores. Some enrollments belonged to students who do not exist. Several rules can fail at the same time, so i had to choose an order.
I had to find out which courses are advanced. The level is part of the course code, like CS501. I used REGEXP_SUBSTR to take the number from the code and then looked at its first digit.
Empty values (NULL) caused trouble in comparisons. I solved this with NVL and IS NULL checks, and by making fn_student_average give NULL when there are no scores.
Rounding to the nearest 0.5 was not direct, because ROUND works on whole numbers or decimals. I solved it by dividing the score by 0.5, rounding it, and multiplying by 0.5 again.
I needed to get several values back from one procedure. I solved this with OUT parameters, and with IN OUT for pr_round_score.
I did not want my tests to damage the real data. I solved this with ROLLBACK. I used it after each batch test and again at the end of the registration day test.
Some situations, like a suspended student or a full course, were not in the data. I created them myself at the start of the test.

Main lessons I learned:
Small reusable pieces make code shorter and easier to fix. NULL always needs special care. Exceptions give clear messages instead of crashes. Cursors are a simple way to go through many rows. A log table helps you see what happened. ROLLBACK makes testing safe. And it is always good to look at the data before writing the logic.