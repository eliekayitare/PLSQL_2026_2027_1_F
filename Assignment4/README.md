Assignment 4: The Registrar Module

Name: Kalisa Jedidia Student ID: 29565 Branch: 29565_kalisa_jedidia_assignment4

Files in this submission
01_setup_and_baseline.sql (Phase 0) creates the log table and its sequence, then runs the three baseline queries.
02_functions.sql (Phase 1) has the five helper functions and the SELECT statements that call them on real rows.
03_procedures.sql (Phase 2) has the five core procedures and the short test block for pr_round_score.
04_batch_and_reports.sql (Phase 3) has pr_recalculate_all_gpas, pr_course_report and their test calls.
05_registration_day_test.sql (Phase 4) is the Registration Day integration test.
29565_kalisa_jedidia_assignment4.pdf has the code of every object, a screenshot of every test output and the completed "Actual result" column of the Phase 4 test table.
README.md is this file: how to run things, how the module is organised and the choices I made along the way.

Every function and procedure starts with the required comment header: purpose, parameters with their modes, return value, the business rules it applies and my name and ID.

How to run

I worked as the lecturer user in XEPDB1, using the setup script from the lecturer's install and configuration guide (50 students, 15 courses, 75 enrollments, 40 employees and 6 departments). The scripts have to run in the order of their numbers, from 01 to 05, on a database that hasn't been changed yet.

A few things that make the run smoother:

Run each file with F5 (Run Script), not Ctrl+Enter. The files hold several statements and PL/SQL blocks, and every block ends with a /.
SET SERVEROUTPUT ON is the first line of the files that print results (03, 04 and 05). If you run one block on its own, run that line first, otherwise the DBMS_OUTPUT text won't show.
None of my functions or procedures commits or rolls back (rule R9). The test scripts decide what happens to the data. The Phase 3 tests end with a ROLLBACK after each call, and the Phase 4 script ends with a ROLLBACK, so everything can be run again and gives the same results.
If you commit by accident, the enrollments table won't have its original 75 rows any more. Rerun the lecturer's setup script to get back to the starting data.
01_setup_and_baseline.sql uses a plain CREATE TABLE, because the assignment says it must run on a fresh database. To run it a second time, drop registrar_log and registrar_log_seq first.
How the module is organised

The whole idea is that the Registrar's staff stop editing tables by hand. They call procedures, and the procedures apply the university's rules and write the log. I built the module in layers so that each piece of logic lives in exactly one place.

At the bottom is registrar_log with pr_log_action. Every other procedure writes to the log by calling pr_log_action, never with its own INSERT. Above that are the five functions, which only read data. fn_can_enroll calls fn_seats_left for the capacity rule. The core procedures sit on top of the functions: pr_enroll_student uses fn_can_enroll, fn_student_name and pr_log_action, pr_record_score uses pr_round_score, fn_letter_grade and pr_log_action, and pr_recalculate_gpa uses fn_student_average and pr_log_action. At the top are the two batch and report procedures, which call the ones below them: pr_recalculate_all_gpas calls pr_recalculate_gpa for each student, and pr_course_report uses fn_seats_left and fn_letter_grade.

Nothing is in a package, as the assignment says. That comes in Assignment 5.

Approach
Phase 0: Setup and SQL baseline

0.1, the log table. registrar_log has a primary key on log_id, NOT NULL on action and a named CHECK constraint that only allows ENROLL, ENROLL_REJECTED, SCORE, SCORE_REJECTED and GPA_UPDATE. The columns logged_by and logged_at default to USER and SYSDATE, so rule R8 is met without any procedure passing those values. The sequence registrar_log_seq starts at 1. I left out foreign keys on student_id and course_id on purpose. A rejected request such as "enroll student 9999" still has to be logged, and a foreign key would refuse that row.

0.2, the three baseline queries. I wrote these as plain SQL and kept their output so I could compare it with the module later.

Capacity overview. A LEFT JOIN from courses to enrollments, with status = 'Active' in the ON clause and not in WHERE. If the filter were in WHERE, courses with no Active enrollments would disappear, and the assignment says they must appear. Seats left is max_students minus the count, the fill rate is ROUND(active * 100 / max_students, 1) and the rows are ordered from the highest fill rate down.
GPA check. I compare each stored GPA with the one rule R7 would give, LEAST(ROUND(AVG(score) / 25, 2), 4), and keep the students where ABS(stored - calculated) > 0.5. ABS makes sure a GPA that is too low is caught just like one that is too high, and LEAST is the "never above 4.00" cap.
Waiting for grades. WHERE EXISTS finds the students with at least one enrollment that has no score, and a correlated scalar subquery in the SELECT list counts how many. There is no join, as the assignment asks.
Phase 1: Helper functions

None of the five functions changes data, so all of them can be used inside a SELECT.

fn_letter_grade uses a searched CASE, because grades are ranges and a simple CASE only compares for equality. The IS NULL branch comes first, so a NULL score returns NULL and doesn't fall into F. The result is returned straight away with RETURN CASE ... END.

fn_student_name joins the first and last name and catches NO_DATA_FOUND to return Unknown student.

fn_seats_left reads max_students, counts the Active enrollments and subtracts. If the course doesn't exist, it catches NO_DATA_FOUND and returns NULL.

fn_student_average is a single ROUND(AVG(score), 2) over the graded rows. AVG ignores NULL scores and returns NULL when nothing is graded, so no extra code was needed.

fn_can_enroll checks the rules in the order the assignment gives: student not found, student not Active (R1), course not found, already enrolled (R2), course full (R3, through fn_seats_left) and GPA too low (R4). For R4 I take the first digit found in the course code with REGEXP_SUBSTR(code, '[0-9]') and compare it with 5, so CS501 counts as a 500-level course. A NULL GPA is treated as 0 with NVL. For "already enrolled" I look for any enrollment of that student in that course, whatever its status, which also fits the UNIQUE (student_id, course_id) constraint on the table.

To prove the functions work inside SQL, I wrote one SELECT per function on real rows from students, courses and enrollments. For fn_can_enroll the test pairs come from a small UNION ALL list in a subquery, so the function call is only written once.

Why fn_can_enroll returns VARCHAR2 and not BOOLEAN. BOOLEAN is a PL/SQL type. The SQL engine in the Oracle version I used (21c XE) has no BOOLEAN data type, so a function that returns one can be called from PL/SQL but not from a SELECT. If I tried SELECT fn_can_enroll(...) FROM dual with a BOOLEAN function, Oracle would refuse with an error along the lines of ORA-06552 / PLS-00382 (the expression is of the wrong type). A VARCHAR2 works in both SQL and PL/SQL, and it says more than yes or no: it gives the reason, like COURSE FULL or GPA TOO LOW. pr_enroll_student uses that text directly in the log and in the message it returns.

Phase 2: Core procedures

pr_log_action is one INSERT that takes its ID from registrar_log_seq.NEXTVAL. The parameters p_course_id and p_details default to NULL, so short calls are possible.

pr_round_score has a single IN OUT parameter and does ROUND(p_score * 2) / 2. A variable that holds 87.3 contains 87.5 after the call, and the short test block at the end of the file shows exactly that.

pr_enroll_student asks fn_can_enroll first. On OK it inserts the enrollment (enrollment_seq.NEXTVAL, today's date, status Active, no grade or score), logs ENROLL and returns Enrolled: [name] in [code]. Otherwise it inserts nothing, logs ENROLL_REJECTED with the reason in the details and returns Rejected: [reason].

pr_record_score first rejects a score outside 0 to 100. Then it rounds the score with pr_round_score, updates the score and the grade (using fn_letter_grade) and checks SQL%ROWCOUNT: if it is 0, the enrollment doesn't exist. I need the old score and the student and course IDs for the log, and a plain SELECT INTO would raise NO_DATA_FOUND for a missing enrollment before the UPDATE is even reached. So I read them with SELECT MAX(score), MAX(student_id), MAX(course_id). An aggregate returns NULLs instead of an error, which leaves the "not found" case to SQL%ROWCOUNT, as the assignment wants. The message is built with RTRIM(TO_CHAR(score, 'FM990.9'), '.'), so 91 shows as 91 and 87.5 as 87.5, matching the expected text.

pr_recalculate_gpa reads the current GPA into p_old_gpa and gets the average from fn_student_average. If the student has nothing graded, both OUT parameters return the current GPA and nothing changes. Otherwise it calculates LEAST(ROUND(average / 25, 2), 4) and only updates students and logs GPA_UPDATE when the value really changed.

Phase 3: Batch processing and reports

pr_recalculate_all_gpas is a cursor FOR loop over the Active students. A scalar subquery gives each student's number of graded courses, and pr_recalculate_gpa is called only when that number is at least p_min_graded. The old and new GPA are compared to fill p_changed and p_unchanged. Because p_min_graded is the first parameter and has a default, a positional call can't skip it. So in the first test I pass only the OUT parameters, by name (p_changed => ..., p_unchanged => ...), which uses the default of 1. The second call uses named notation with p_min_graded => 3. I put a ROLLBACK after each call, so both calls start from the same data and the second one doesn't find GPAs already updated by the first. The counts from the two calls can be compared with the Phase 0 GPA check, but they won't be equal: that query only shows differences bigger than 0.5, while the procedure counts every change, even a small one.

pr_course_report uses an explicit outer cursor (OPEN, FETCH, CLOSE) over the courses of the department. The condition p_department IS NULL OR department = p_department means that no argument gives all departments. For each course, an inner cursor with a parameter, c_enrollments(p_course_id), goes through its enrollments. Inside that loop a CASE statement on fn_letter_grade(score) counts the A, B, C, D and F grades. Since it runs statements, it is the statement form of CASE and ends with END CASE;. The report prints the course code and name, the instructor, the seats left from fn_seats_left, the number graded, the average and the grade distribution, and it ends with one line for the department total. I called it three times: with positional notation for 'Computer Science', with named notation for 'English' and with no argument.

Phase 4: Registration Day integration test

05_registration_day_test.sql is a short series of blocks that runs as one transaction.

Step 1 sets student 1049 to Suspended and max_students of course 115 to 3.
Step 2 goes through the seven enrollment requests with a cursor FOR loop over a SELECT ... FROM dual UNION ALL ..., calls pr_enroll_student for each one and prints its message.
Step 3 records the four scores. The enrollment ID of student 1010 in course 103 is found with a query, not typed in.
Step 4 recalculates the GPA of students 1001 and 1010 and prints the old and new values.
Step 5 runs pr_course_report for Computer Science.
Step 6 counts the log rows per action and checks in user_objects that all the functions and procedures are VALID.
Step 7 does the ROLLBACK and then shows with SQL that enrollments is back to 75 rows and registrar_log has no rows from the test.

The ROLLBACK at the end is what lets the script be run again and again with the same results. The completed test table, with the "Actual result" column filled in from my own output, is in the PDF report.
