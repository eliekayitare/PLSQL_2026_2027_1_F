Assignment 4 _Core SQL(INSY 8311)
Student: Nadia Niyompano
Student ID: 29124
Branch: 29124_Nadia_Niyompano_assignment4
Course Code & Name: INSY 8311 — Database Development with PL/SQL
1. Environment
Database: Oracle XEPDB1
Database user: lecturer
Tool used: Oracle SQL Developer
Schema used: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS Also REGISTRAR_LOG
Expected schema size: 50 students, 15 courses, approximately 90 enrollments, 40 employees, and 6 departments.

2. How to access and run the SQL file
1.Open the class GitHub repository.
2.Switch to the branch 29124_Nadia_Niyompano_assignment4
3.Open the Assignment1 folder.
4.Open 29124_Nadia_Niyompano_assignment4.sql
5.Download/open the SQL file in Oracle SQL Developer.
6.Connect to the lecturer user in the XEPDB1 database.
7.Run the queries according to their phase
8.Review the result/output area in SQL Developer after each query.

3. Module Organization

The AUCA Registrar Module is organized into five sequential scripts inside the Assignment4/ directory, matching the five phases of development so that each layer builds cleanly on the previous one when executed on a fresh database instance:

a)01_setup_and_baseline.sql (Phase 0 — Setup & SQL Baseline):

Creates the REGISTRAR_LOG audit table with a CHECK constraint enforcing valid action codes (ENROLL, ENROLL_REJECTED, SCORE, SCORE_REJECTED, GPA_UPDATE) and default metadata (USER and SYSDATE).

Creates REGISTRAR_LOG_SEQ starting at 1.

Executes three baseline SQL queries (Capacity Overview, GPA Check, and Waiting for Grades) to capture the initial state of the database prior to procedural automation.

b)02_functions.sql (Phase 1 — Helper Functions):

Implements five read-only standalone functions (fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, and fn_can_enroll) that encapsulate business rules R1–R4, R6, and R7 without modifying database state.

Includes SELECT verification queries proving that every function executes inside standard SQL statements.

c)03_procedures.sql (Phase 2 — Core Procedures):

Implements five standalone procedures (pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, and pr_recalculate_gpa) that enforce rules R1–R9, reuse the Phase 1 functions, and centralize audit logging through pr_log_action.

d)04_batch_and_reports.sql (Phase 3 — Batch Processing & Cursor Reports):

Implements pr_recalculate_all_gpas (using a cursor FOR loop to update active student GPAs in bulk based on minimum graded courses) and pr_course_report (using explicit outer and parameterized inner cursors to generate department-level and course-level enrollment and grade distribution summaries).

e)05_registration_day_test.sql (Phase 4 — Registration Day Integration Test):

Runs an end-to-end simulation of registration day operations (T1 through T15) in a single transaction ending with ROLLBACK, ensuring repeatability and verifying object validity and database cleanup.

4. Key Design Decisions

Why fn_can_enroll Returns VARCHAR2 Instead of BOOLEAN

SQL Engine Compatibility: In Oracle Database, BOOLEAN is a PL/SQL-only data type and is not supported as a column or expression return type inside SQL queries. If fn_can_enroll returned a BOOLEAN, attempting to invoke it in a SELECT statement (such as SELECT s.student_id, c.course_id, fn_can_enroll(s.student_id, c.course_id) FROM ...) would raise an Oracle compilation/runtime error (ORA-00902: invalid datatype or ORA-06552: PL/SQL: Statement ignored).

Diagnostic Clarity & Audit Logging: Returning VARCHAR2 allows the function to communicate not just pass/fail status, but the exact business rule violated ('STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND', 'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'). This string can be passed directly into pr_log_action for REGISTRAR_LOG.details and returned to the caller without extra translation logic.

Strict Adherence to Rule R9 (Transaction Control Separation)

None of the functions or procedures contain COMMIT or ROLLBACK statements. Keeping transaction control outside the stored subprograms ensures that callers—such as the Phase 4 integration test script—can group multiple procedure calls into an atomic unit of work and roll back all changes cleanly after verification.

Modular Reuse & Anchored Types (%TYPE)

Every parameter and local variable referencing a table column is declared with %TYPE (e.g., students.student_id%TYPE) to prevent datatype mismatch errors if table schemas evolve.

Higher-level procedures delegate validation, rounding, letter-grade conversion, and logging to existing functions and procedures (fn_can_enroll, fn_seats_left, fn_letter_grade, fn_student_average, pr_round_score, pr_log_action) rather than duplicating logic.

Comparing Phase 0 GPA Check with pr_recalculate_all_gpas

In Phase 0 (Query B), plain SQL identified students whose stored GPA differed from LEAST(ROUND(AVG(score)/25, 2), 4) by more than 0.5.

Running pr_recalculate_all_gpas with the default p_min_graded => 1 updates every active student whose stored GPA differs by any amount (not just > 0.5), whereas calling pr_recalculate_all_gpas(p_min_graded => 3, ...) restricts updates strictly to active students with at least three graded courses.

5. Challenges Faced & Lessons Learned

Cursor Management & Safe Cleanup in pr_course_report: Managing an explicit outer cursor (course_cur) alongside a parameterized inner cursor (enr_cur) required careful initialization of accumulator variables (v_graded, v_score_sum, and letter grade counters v_a–v_f) inside the outer loop so counts would not carry over between courses. Adding %ISOPEN checks inside the EXCEPTION block ensured cursors close cleanly if an error occurs mid-report.

Handling Edge Cases Without Unhandled Exceptions: In pr_record_score, looking up student_id, course_id, and the existing score before updating required a nested BEGIN ... EXCEPTION WHEN NO_DATA_FOUND THEN NULL; END; block so that non-existent enrollment IDs (such as test T11 for enrollment 9999) do not crash the procedure before SQL%ROWCOUNT = 0 logs 'SCORE_REJECTED'.

Dynamic ID Resolution in Integration Testing: Rather than hardcoding the enrollment_id generated when student 1010 enrolls in course 103 during T1, querying enrollment_id dynamically in Step 3 (T8) made the test script resilient to sequence increments across repeated runs.