# PL/SQL Assignment 4: The AUCA Registrar Module
### Names: Sharangabo Marvin Joseph | ID: 29729
### Branch name: 29729_marvin_sharangabo_assignment4

## How it is organised
We have 5 SQL files that run in the order of their numbers.

1. **Setup and baseline.** This file creates the table REGISTRAR_LOG and its sequence. The table stores every enrollment, rejected enrollment, score change and GPA change. The file also has three queries that take a snapshot of the data before the module is used.

2. **Functions.** This file has 5 functions that return values we need quickly, without rewriting the code. The functions are fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average and fn_can_enroll.

3. **Procedures.** This is where we created 5 procedures that store blocks of code so we can reuse them. The procedures are pr_log_action, pr_round_score, pr_enroll_student, pr_record_score and pr_recalculate_gpa.

4. **Batch and reports.** This file has two more procedures that use cursors: pr_recalculate_all_gpas goes through the students one by one, and pr_course_report prints a detailed report.

5. **Registration Day test.** This is the last file. It has one big block where we ran different tests to see our functions and procedures working. The procedures wrote their rows to the REGISTRAR_LOG table, and at the end we rolled back all the changes. We also ran a query to see that everything we created is valid (5 functions and 7 procedures in total).

## Design decisions

### Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN
When a student is allowed to enroll, fn_can_enroll gives back 'OK'. Otherwise it gives back the first rule that fails, checked in this order: 'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE' (R1), 'COURSE NOT FOUND', 'ALREADY ENROLLED' (R2), 'COURSE FULL' (R3) and 'GPA TOO LOW' (R4).

I believe this is more useful than TRUE or FALSE because it gives a specific message, so the user knows why they cannot enroll.

The procedure pr_enroll_student uses this answer. If the answer is 'OK', it inserts the student into the ENROLLMENTS table. If not, it inserts nothing, and it writes the reason to the log and returns it in its message.

### What happens with a BOOLEAN function in a SELECT
I tested this with a small function called fn_bool_test that returns BOOLEAN. The function compiled without errors, but when I called it with SELECT fn_bool_test FROM dual, it failed with the error ORA-00902: invalid datatype. So a function can return BOOLEAN inside PL/SQL, but it cannot be called from a SELECT statement on my database.

## Phase 3 results compared with the Phase 0 GPA check
The Phase 0 GPA check found only one student, Xander Morris (ID 1050), with a stored GPA of 3 and an R7 GPA of 3.62.

The results of Test 3.1 were:

- Default (at least 1 graded course): changed = 50, unchanged = 0
- Minimum 3 graded courses: changed = 6, unchanged = 0

The batch shows 50 because it checks whether the old GPA is different from the new GPA at all, whatever the difference is, even 0.01. The Phase 0 query only gives the students whose stored GPA and R7 GPA are more than 0.5 apart.

## Lessons learned
I learnt how to call a function inside a procedure to quickly get a value I need. I also learnt that a function can return BOOLEAN in PL/SQL, but it cannot be called from a SELECT statement: my test failed with ORA-00902: invalid datatype.

## Challenges
The first challenge was understanding what each procedure was supposed to do. The second was remembering to declare parameters and variables with %TYPE instead of typing the data type by hand.