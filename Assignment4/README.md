## DETAILS AND NEW  LESSON OR CHALLANGE FRO ASSIGNMENT 4

## 1 ##  We got rules(GROUND RULES AND BUSINNESS RULES THE MODULE MUST ENFORCE ) to follow that are stated in document of assignment4 so first read hem and follow them

## 2 ## There is 5 phases of doing this assignment 4 project :
    ## phase 0 setup and sql baseline
    ## phase 1 helper functions
    ## phase 2 core procedures
    ## phase 3 batch processing and reports with cursors
    ## registration day integration test

## 3 ## I started working from phase 0 upto phase 4

#######################################################################
Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN
A BOOLEAN says "no" but not "why". The function has six possible failures (STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, GPA TOO LOW). A VARCHAR2 carries the exact reason. pr_enroll_student writes that reason directly into p_message and into the log, with no second lookup.
A BOOLEAN function cannot be used in SQL. In Oracle (before 23ai), BOOLEAN is a PL/SQL-only type. The SQL engine has no BOOLEAN column or expression type, so it cannot receive that return value.
What happens if you try it. Suppose fn_can_enroll returned BOOLEAN and we ran:
sql
SELECT student_id, fn_can_enroll(student_id, 103) FROM students;

Oracle rejects the statement, with an error such as ORA-06552: PL/SQL: Statement ignored followed by ORA-06553: PLS-00382: expression is of wrong type (or ORA-00902: invalid datatype, depending on the context). The function compiles fine and works inside PL/SQL (IF fn_can_enroll(...) THEN), but it fails the moment it is called from a SELECT, WHERE clause or view. You would have to wrap it in a second function returning a string or number just to see the result in a query. 4. Because it returns VARCHAR2, the Phase 1 proof works. fn_can_enroll(student_id, 103) is shown as the can_enroll_103 column in a normal SELECT. 5. Trade-off. Callers must compare against the string 'OK', which is less type-safe than a boolean. I accepted this because the reason text is worth more than the type safety here. The reason strings are documented in the function header.

(Oracle 23ai adds a SQL BOOLEAN type, but a reason string would still be more informative, and the VARCHAR2 version works on older versions too.)

3.2 Other decisions
Functions are read-only, procedures change data. All DML sits in procedures. Functions can therefore be called safely from SQL.
%TYPE everywhere. Parameters and variables use table.column%TYPE, so the code follows the table definitions if a column size changes.
Order of checks in fn_can_enroll. Student exists, student active, course exists, not already enrolled, seats, GPA. The first failing rule is returned. Existence checks come first so that later checks never run on missing data.
R4 uses REGEXP_SUBSTR(v_code, '[0-9]+'). It reads the first digit of the number in the course code (CS501 gives 5), so the rule does not depend on the letters of the prefix.
NVL(v_gpa, 0) in R4. A student with no GPA is treated as 0, which means 500-level courses are blocked rather than silently allowed.
pr_round_score uses IN OUT. The same variable goes in and comes back rounded: ROUND(score * 2) / 2.
pr_log_action has defaults for course and details (DEFAULT NULL), because GPA_UPDATE entries have no course. logged_by and logged_at come from column defaults, so callers cannot forge them. Details are cut to 400 characters to avoid insert errors.
No COMMIT / ROLLBACK inside procedures (R9). The caller owns the transaction. This is what lets the Phase 4 test run everything and roll it all back, including the log rows.
Error handling returns messages instead of raising. pr_enroll_student and pr_record_score set p_message and log a rejection, so a batch of requests continues after a bad one.
Cursor design in pr_course_report. An explicit outer cursor (courses) opens a parameterised inner cursor (enrollments of one course), with a cursor FOR loop inside. Department totals are accumulated in the same pass. A NULL department means all departments.
4. Phase 3: batch GPA recalculation compared with the Phase 0 GPA check

pr_recalculate_all_gpas(p_min_graded, p_changed, p_unchanged) loops over all Active students, counts their graded courses, and calls pr_recalculate_gpa only when the count is at least p_min_graded. It compares the old and new GPA returned by that procedure to count changed and unchanged students.

The test calls it twice, each followed by ROLLBACK so the data is not altered:

sql
exec pr_recalculate_all_gpas(p_changed=>:v_changed, p_unchanged=>:v_unchanged);                    -- default, p_min_graded = 1
exec pr_recalculate_all_gpas(p_min_graded => 3, p_changed=>:v_changed, p_unchanged=>:v_unchanged); -- named notation
Results (fill in from your run output)
Source	Value
Phase 0 (b): students with stored GPA differing from R7 GPA by more than 0.5	___
Phase 3, default (p_min_graded = 1): changed / unchanged	___ / ___
Phase 3, p_min_graded => 3: changed / unchanged	___ / ___
How the numbers should relate
Changed (default) >= Phase 0 count. Phase 0 only lists students whose GPA is off by more than 0.5. The batch counts any difference, however small, so it should be at least as large. Every student in the Phase 0 list should end up in "changed" (if Active).
Phase 0 includes all statuses; Phase 3 only Active students. A Suspended or Inactive student in the Phase 0 list will not be counted in Phase 3. This is one reason the two numbers may differ even beyond the threshold.
Both ignore students with no graded course. Phase 0 joins only graded enrollments, and R7 only recalculates when at least one graded course exists, so the two agree here.
p_min_graded => 3 processes fewer students, so changed + unchanged is smaller than with the default, and changed cannot be larger than with the default.
Changed + unchanged for the default run equals the number of Active students with at least one graded course.
5. Phase 4: Registration Day test

A single anonymous block, no COMMIT, ending in ROLLBACK so it can be re-run:

Test conditions: student 1049 set to Suspended, course 115 limited to 3 seats.
T1 to T7, enrollment requests: valid enrollments, a suspended student, a full course, a non-existent student (9999) and a non-existent course (999).
T8 to T11, scores: a valid score that is rounded (87.3 becomes 87.5), a normal score, an out-of-range score (105), and an unknown enrollment (9999).
T12 to T13, GPA recalculation for two students, printing old and new values.
Report: pr_course_report('Computer Science').
T14, verification: log rows grouped per action for this run (using log_id > v_max_log to isolate them), and the VALID/INVALID status of all FN_% and PR_% objects from USER_OBJECTS.
T15, clean up: after ROLLBACK, the counts of ENROLLMENTS and test rows in REGISTRAR_LOG are printed. The two plain SELECT COUNT queries at the end are the proof screenshots.

6. Challenges
Challenge 1: Testing without ruining the data.
My procedures change the tables (enroll students, save scores, update GPAs), so running a test could leave junk data behind. The assignment says procedures must not use COMMIT or ROLLBACK, so I could not clean up inside them. My solution was to let the test block make all the changes and then run one ROLLBACK at the very end. Because of this, I can re-run the test as many times as I want and get the same result. I also had to count only the new log rows from my test run, so I saved the highest log_id before the test started and counted only the rows above it.

Challenge 2: The Phase 0 numbers and the Phase 3 numbers did not match exactly.
At first I expected the number of students in the Phase 0 GPA check to equal the “changed” count from pr_recalculate_all_gpas. They are different because they measure different things. Phase 0 lists students whose GPA is wrong by more than 0.5, across all students. Phase 3 counts any change at all, but only for Active students who have enough graded courses. Once I understood this, I could explain why the “changed” number is equal to or bigger than the Phase 0 number, and why p_min_graded => 3 processes fewer students.

7. Lessons learned
Return types matter: a function meant for SQL must return SQL types, and a status string is often more useful than a boolean.
Small single-purpose functions and procedures make rules easy to change in one place and easy to test.
Leaving COMMIT/ROLLBACK to the caller makes a module composable and testable.
Logging every outcome, including rejections, makes debugging and auditing straightforward.
Named notation (p_min_graded => 3) with DEFAULT values keeps calls readable and lets optional parameters be skipped.
Cursor FOR loops are shorter and safer than manual OPEN/FETCH/CLOSE, but an explicit cursor with parameters is a good fit for outer/inner (master/detail) reports.
Test with edge cases: unknown IDs, full courses, suspended students and out-of-range scores found more bugs than the happy path did.
8. How to run
Connect to the schema that owns STUDENTS, COURSES, ENROLLMENTS and ENROLLMENT_SEQ.
Run umuhire_kevine_28877_assignment4.sql in SQL*Plus or SQL Developer (as a script, with SET SERVEROUTPUT ON).
Check that all objects are VALID (Phase 4, Step 6) and that the final two counts match the table sizes before the t

## 4 ## 