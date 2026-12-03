Phase 0: Setup and SQL Baseline


I initially set up the ENROLLMENT_AUDIT table and ENROLLMENT_AUDIT_SEQ sequence in 01_setup_and_baseline.sql. I then
 executed my 3 base queries and then implemented my triggers:

Grade: Identified 13 instances where a score did not correspond to a letter grade (A/B/C/D/F).
Capacity: Identified 0 instances where the number of ‘Active’ students enrolled onto a course exceeded the max_students 
value for that course.
Formatting: Identified 0 instances where students’ names and e-mails were incorrectly formatted. All current names and 
e-mails are correctly initialised using INITCAP and converted to lowercase using LOWER.

Phase 1: `trg_support_pkg`, Error Codes, and Maintenance Mode

ERROR constants & raise_error
I created constants from c_err_invalid_student (-20101) to c_err_gpa_too_low (-20109). I then wrote raise_error so that it 
used a private sub program to generate consistent error messages and then raised an error using RAISE_APPLICATION_ERROR.
Maintenance mode (R10)
I created a private boolean variable g_maintenance_mode which is initially set to FALSE. This can only be accessed by 
set_maintenance_mode and is_maintenance_mode.
Testing
I tested raise_error using two differing error codes within individual WHEN OTHERS sections. This allowed me to check that 
SQLCODE was correctly reflecting the relevant error constant. I also tested reg_util_pkg.round_score and 
reg_util_pkg.letter_grade to ensure these continued to operate as intended.

Phase 2: Row-Level Validation Triggers (`BEFORE`)

I produced 4 BEFORE row-level triggers in 03_validation_triggers.sql including header sections and using trg_support_pkg.raise_error
 to raise errors:

trg_students_validate (R1): Cleans and capitalises first and last names, lower cases email, validates that an email contains
 both an @ and then a ., populates status as ‘Active’ if it is null and raises error -20101 for incorrect entries.
trg_enrollments_before_insert (R2, R3, R11): Sets enrollment_date as TRUNC(SYSDATE) and status as ‘Active’. Prevents inactive 
students enrolling (-20102) and prevents students enrolling on 500 level courses if their GPA is under 3.0 (-20109).
trg_enrollments_score (R5, R6): Prevents a score being directly altered where a grade has also been entered (-20105). 
Validates that a score is between 0 and 100 (-20104). Scores are rounded to the nearest 0.5 using reg_util_pkg.round_score. 
Grades are then allocated using reg_util_pkg.letter_grade.
trg_courses_protect (R9): Prevents deletion of courses which still have enrollments (-20106). Prevents reduction in a course’s
 max_students value below the number of currently active enrollments (-20107).


 Phase 3: Audit, Cascade, and Statement-Level Triggers
 I have created four triggers within ‘04_audit_cascade_triggers.sql’. These achieve auditing, status cascading, capacity 
 control and prevention of maintenance mode modification:
trg_enrollments_audit (R7)
This is an AFTER row-level trigger which audits all inserts, updates and deletions from ENROLLMENTS. It includes information
 about the type of modification (I, U or D) and previous and new status, score and grade. User and date/time are also recorded.
trg_students_status_cascade (R8)
An AFTER row-level trigger that includes a WHEN condition so that it is only activated if a student’s status is changed from 
‘Active’. All of that student’s ‘Active’ enrolments are then changed to ‘Dropped’. The number of rows affected by this 
operation is outputted with SQL%ROWCOUNT.
trg_enrollments_capacity (R4)
An AFTER statement-level trigger which uses GROUP BY and HAVING to analyse whether any course has ‘Active’ enrolment numbers
 that exceed max_students. If so it throws error -20103 (c_err_course_full) and issues a rollback for the statement.
trg_enrollments_maintenance (R10)
A BEFORE statement-level trigger which evaluates trg_support_pkg.is_maintenance_mode and prevents insertion, updating and 
deletion from ENROLLMENTS. It does so by issuing error -20108 if maintenance mode is TRUE.

README Q1: Mutating Table Error (ORA-04091)
Initially I included the R4 capacity validation in a BEFORE row-level trigger on ENROLLMENTS. When I executed an 
INSERT...SELECT statement, Oracle returned ORA-04091 (table LECTURER.ENROLLMENTS is mutating, trigger/function may not see it). This is due to the fact that a row-level trigger is unable to reference the table that it is attached to during the execution of a statement. By placing the capacity validation into an AFTER statement-level trigger (trg_enrollments_capacity), this issue is resolved. This is because the trigger is executed post-statement and so can safely analyse the current state of the table.
Phase 4: Audit Report
I modified the ‘report_pkg’ package in ‘05_report_pkg_audit.sql’ to include a new public procedure ‘audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP))’ along with previous assignment 5 reports:
Outer cursor: Manually declared, opened, fetched and closed a cursor which returned different enrolments that had been audited from ‘p_since’. For each enrolment header, this identified the student name and course code.
Inner cursor: Within a cursor FOR loop, a parameterised inner cursor was used to display, in date order, the details of each audit record including the previous and new values, ‘changed_by’, and ‘changed_at’.
Analysis: A ‘CASE’ statement was implemented within the cursor FOR loop to analyse and tally insert, update and delete operations. These figures were displayed after the loop.
Validation: An example update was made to enrolment 16 (Henry Moore, CS101). The audit report and analysis were then validated. Finally, this test update was reversed.


Phase 5.1: Go-Live Test

I carried out testing on the triggers using basic SQL based commands (INSERT, UPDATE and DELETE). This was so that I could ensure that the database rules are still enforced when tables are manipulated directly. I included tests (G1-G18), to examine both valid data manipulation (styling, defaults, marks rounding and conversion to letter grades, and modifying course numbers) and invalid trigger errors (-20101 to -20109).
Prior to a ROLLBACK command, the audit report (produced by report_pkg.audit_report) was outputted. This enabled me to analyse the insertions (I=1) and modifications (U=72, D=0). The database was then rolled back to ensure that it remained in a pristine state post-testing.
There were two key findings relating to data and checks. Firstly, in test G1, following the UPDATE command there was an immediate SELECT COUNT(*) and so despite 71 rows being successfully updated with no discrepancies, SQL%ROWCOUNT showed a value of 1. Secondly, for test G7, student 1049 was set to status 'Suspended’, and so the number of ‘Active’ student enrolments fell by 0.


Phase 5.2: Trigger Management and Post-Test Baseline Verification

I completed trigger and object verification; disabled and then enabled the trg_enrollments_audit trig, and carried out the three Phase 0 baseline checks again:
Verification – Checked that all 8 triggers in USER_TRIGGERS were ENABLED and all 12 objects (REPORT_PKG and TRG_SUPPORT_PKG specification and body and the 8 triggers also) in USER_OBJECTS were VALID.
Disable and re-enable – Disabled trg_enrollments_audit. Changed data on a test ENROLLMENTS row. Then ROLLEDBACK the change and successfully re-enabled the trigger so that no unwanted data alterations occurred.
Post disable baseline check – After the ROLLBACK of my Go-Live test, I again executed the 3 Phase 0 baseline checks and was able to verify the unchanged baseline results (namely 13 score/grade rows, no over capacity courses and no student format issues).
