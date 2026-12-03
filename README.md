## Registrar Module 2.0 (Assignment 5)

## Name: UTAMURIZA   UWASE Sandrine

## Student ID: 24803

## Course: INSY 8311 – Database Development with PL/SQL

## My Project Files

## 01_setup_and_baseline.sql — Phase 0: 
checked/created REGISTRAR_LOG and REGISTRAR_LOG_SEQ and ran my three baseline queries (tuition for students 1001–1010, Computer Science grade counts, and old functions/procedures)

## 02_reg_constants_pkg.sql — Phase 1: 
created the reg_constants_pkg specification with all fixed values
## 03_reg_util_pkg.sql — Phase 2:
 created reg_util_pkg with shared functions and overloading
## 04_registrar_pkg.sql — Phase 3:
 created registrar_pkg with enrollment, scoring, GPA, private helpers, session counters, and initialization
## 05_report_pkg.sql — Phase 4: 
created report_pkg for tuition, student transcript, and course report
## 06_integration_test.sql — Phase 5.1: 
ran tests P1–P15 in one transaction, checked session summary, and ran ROLLBACK
## 07_package_management.sql — Phase 5.2: 
checked objects, source lines, and dependencies, recompiled registrar_pkg body, and dropped old standalone routines
## README.md 
 explains how my packages work together, my design choices, answers to the README questions, challenges, and what I learned
## pdf  
contains all package code, screenshots of my test outputs, and the completed Phase 5 test table

## How My Four Packages Depend on Each Other
I split my code into four packages so I do not repeat fixed values or write COMMIT or ROLLBACK inside package routines:

## reg_constants_pkg  (specification only): 
 Holds all my constants (c_grade_a_min, c_grade_b_min, c_grade_c_min, c_grade_d_min, c_pass_mark, c_score_min, c_score_max, c_score_step, c_gpa_divisor, c_gpa_max, c_min_gpa_500, c_tuition_per_credit, c_student_active, c_enrollment_active, and the five c_act_* log actions) and does not depend on the other packages.

## reg_util_pkg: 
 Uses reg_constants_pkg for grade limits, rounding step, and active enrollment status, and provides helper functions I can call in SELECT statements (letter_grade, round_score, student_name x2, seats_left x2, format_rwf).
## registrar_pkg:
 Uses reg_constants_pkg (for statuses, 500-level GPA limit, score limits, GPA rules, and log actions) and reg_util_pkg (student_name, seats_left, round_score, letter_grade).
## report_pkg: 
Uses reg_constants_pkg (c_tuition_per_credit and c_enrollment_active) and reg_util_pkg (student_name, letter_grade, seats_left, format_rwf). 

## In 07_package_management.sql
I used USER_DEPENDENCIES to check    dependencies on reg_constants_pkg and reg_util_pkg and to make sure no package still depended on my old standalone routines before dropping them. 

## Main Design Choices

## Single source of truth for rules: 
I put all fixed values (grade boundaries, score limits, GPA numbers, tuition rate, statuses, and log actions) in `reg_constants_pkg` instead of repeating them across packages.

## No duplicate logic in overloaded routines: 
I made `seats_left(course_code)` call `seats_left(course_id)` and `enroll_student(course_code)` call `enroll_student(course_id)` so course lookup and enrollment rules are written only once.

## Private helpers and session state:
 I kept `can_enroll`, `log_action`, and the session counter/semester variables private inside `registrar_pkg` body so outside callers cannot bypass checks, fake logs, or edit counters directly.
## Pure functions for SQL and no `COMMIT`/`ROLLBACK` in packages:
I kept `reg_util_pkg` and tuition functions free of data changes so they work in `SELECT` queries, and I kept `COMMIT` and `ROLLBACK` out of all package routines so the caller controls the transaction.

## What I Made Public vs. Private (and Why)

## Public (in Package Specifications)

## reg_constants_pkg:
 I made all c_* constants public so every package and query gets fixed values like 25 or 150000 from one place. 
## reg_util_pkg:
 I made letter_grade, round_score, student_name (by ID, and by first and last name), seats_left (by course ID, and by course code calling the ID version), and format_rwf public. Since none of them change data, I can run all of them inside SELECT queries. 
## registrar_pkg:
 I made enroll_student (by course ID and by course code), record_score, recalculate_gpa, print_session_summary, and reset_session public so callers can use the main operations. 
## report_pkg:
 I made tuition_for_credits, tuition_for_student (which calls tuition_for_credits), student_transcript, and course_report public. 
Private (in Package Bodies Only)
## registrar_pkg.log_action:
 I kept this private so rows are added to REGISTRAR_LOG only by my enrollment, score, and GPA routines, not called directly from outside. 
## registrar_pkg.can_enroll:
 I kept this private so eligibility checks (R1–R4) always run in the right order inside enroll_student. When I tried calling it from outside in test P14, I got PLS-00302 as expected. 
## registrar_pkg session variables (g_enrolled, g_enroll_reject, g_scores_saved, g_scores_reject, g_gpa_updates, g_session_start, g_semester): 
I kept these private in the body so outside code cannot change the counters directly, while print_session_summary and reset_session let me view and reset them safely. 

## Answers to the README Questions
## Phase 1 Question

## Why does reg_constants_pkg have no body, and what would have to be recompiled if the tuition rate changed next year?

reg_constants_pkg has no body because it only holds constants and has no procedures, functions, or body code that need to run. If the tuition rate (c_tuition_per_credit) changed next year, updating it in the specification would recompile reg_constants_pkg, and any dependent objects using that constant—like report_pkg (tuition_for_credits and tuition_for_student) and queries or code calling it—would need to be valid or recompiled with the new value. 

## Phase 3 Question

## When does the initialization section run, and what did you observe when you called the package a second time in the same session and then again in a new session?

The initialization section (BEGIN ... END registrar_pkg;) runs once per session the first time registrar_pkg is used in that session. It sets g_session_start, loads g_semester, and prints registrar_pkg loaded for [semester]. When I called the package a second time in the same session, the initialization block did not run again, and my counters and start time stayed in that session. When I opened a new session and called the package, the initialization block ran again, set a new start time, and printed registrar_pkg loaded for [semester] again. 

## Phase 5, Question 3 (After ROLLBACK)
After the ROLLBACK in 06_integration_test.sql, run print_session_summary again (before reset_session). Explain why the counters did or did not go back to their earlier values.

After ROLLBACK, the counters did not go back to their earlier values—they stayed at the test counts until I ran reset_session. That is because ROLLBACK only undoes table changes (INSERT, UPDATE, DELETE) on ENROLLMENTS, STUDENTS, COURSES, and REGISTRAR_LOG, while PL/SQL package variables stay in session memory until reset or until the session ends. 

## Phase 5, Question 4 (Package Body vs. Specification Changes)

## Explain why changing a package body does not force the objects that call the package to be recompiled, while changing its specification can.

Other objects compile against what is declared in the package specification (routine names, parameters, and public constants). When I only change the package body, the specification stays the same, so callers do not have to be recompiled. When I change the specification, the public interface or definitions that callers depend on can change, which can make dependent objects invalid until they are recompiled. 

## Challenges I Faced and How I Solved Them
## Avoiding repeated numbers and rules: 
I made sure reg_util_pkg, registrar_pkg, and report_pkg read their rules, statuses, tuition rate, and log action names from reg_constants_pkg instead of typing fixed values again. 
## Not duplicating logic in overloaded routines: 
I had seats_left(VARCHAR2) call seats_left(NUMBER) and enroll_student(VARCHAR2) call enroll_student(NUMBER) so the main logic is written only once. 
## Testing private access and ROLLBACK: 
I tested calling registrar_pkg.can_enroll(1010, 103) outside the package to see PLS-00302 for my screenshot and then commented it out so the script runs cleanly, and I checked that ROLLBACK brought ENROLLMENTS back to 75 rows and removed test rows from REGISTRAR_LOG while leaving session counters in memory.

## What I Learned
1.Putting related standalone functions and procedures into packages makes the code much cleaner and easier to manage.
2.Hiding helper routines like can_enroll and log_action and keeping session counters private protects internal logic while giving callers a clear interface.

3.Not putting COMMIT or ROLLBACK inside package routines (Rule R9) and keeping pure functions free of data changes makes the code safer to call from SQL and easier to test in a single transaction.


