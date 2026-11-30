================================================================================
ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
Department of Information Technology
Course: INSY 8311 - Database Development with PL/SQL
Project: Assignment 5 - Registrar Module 2.0 (Packages)
NAMES: NIYOYITA Larissa Daniella 
ID: 29556
================================================================================

1. PROJECT OVERVIEW
--------------------------------------------------------------------------------
Registrar Module 2.0 refactors the standalone functions and procedures built in 
Assignment 4 into a modular, maintainable four-package PL/SQL architecture. 
This redesign centralizes all business constants into a single source of truth, 
encapsulates internal validation and audit logging routines so external callers 
cannot invoke them directly, supports overloaded enrollment procedures (by 
course ID or course code), and tracks session-level activity in memory without 
modifying database tables.


2. PACKAGE ARCHITECTURE & DEPENDENCY HIERARCHY
--------------------------------------------------------------------------------
Based on USER_DEPENDENCIES, the four packages form a clean three-tier structure:

       +-----------------------+
       |  reg_constants_pkg    |  (Tier 1: Base Constants - Spec Only)
       +-----------------------+
                   ^
                   |
       +-----------------------+
       |     reg_util_pkg      |  (Tier 2: Shared Pure Functions)
       +-----------------------+
             ^           ^
             |           |
+----------------+   +----------------+
| registrar_pkg  |   |   report_pkg   |  (Tier 3: Core Logic & Reporting)
+----------------+   +----------------+

- reg_constants_pkg: Has no dependencies. Holds every fixed rule value (grade 
  boundaries, GPA divisor/max, tuition rate, status values, and log actions).
- reg_util_pkg: Depends on reg_constants_pkg. Provides pure, side-effect-free 
  helper functions usable inside SQL SELECT statements.
- registrar_pkg: Depends on reg_constants_pkg and reg_util_pkg. Executes core 
  transactional operations (enrollment, score recording, GPA recalculation) 
  and maintains session state.
- report_pkg: Depends on reg_constants_pkg and reg_util_pkg. Generates formatted 
  student transcripts, department course reports, and tuition calculations.


3. PUBLIC VS. PRIVATE ELEMENTS & DESIGN JUSTIFICATION
--------------------------------------------------------------------------------
A. reg_constants_pkg (Specification Only)
   - Public Elements: All business constants prefixed with c_ (e.g., 
     c_grade_a_min, c_pass_mark, c_min_score, c_max_score, c_round_step, 
     c_gpa_divisor, c_max_gpa, c_500_min_gpa, c_tuition_per_credit, 
     c_status_active, and the five REGISTRAR_LOG action constants).
   - Private Elements: None (no package body).
   - Justification: Centralizes every fixed value in one place so no magic 
     numbers are hardcoded across the other packages.

B. reg_util_pkg
   - Public Elements: letter_grade, round_score, student_name (2 overloaded 
     versions), seats_left (2 overloaded versions), and format_rwf.
   - Private Elements: None.
   - Justification: All routines are read-only utility functions designed to be 
     called both by other packages and directly within SQL SELECT statements. 
     Overloading seats_left(p_course_code) delegates directly to 
     seats_left(p_course_id) to avoid duplicating seat calculation logic.

C. registrar_pkg
   - Public Elements: enroll_student (2 overloaded versions), record_score, 
     recalculate_gpa, print_session_summary, and reset_session.
   - Private Elements: 
       * can_enroll(p_student_id, p_course_id) [Function]
       * log_action(...) [Procedure]
       * Session variables: g_enrolled_count, g_rejected_count, g_scores_saved, 
         g_scores_rejected, g_gpa_updated, g_session_start, g_current_semester.
   - Justification:
       * Hiding can_enroll prevents external callers from bypassing enrollment 
         eligibility rules (R1-R4).
       * Hiding log_action guarantees that REGISTRAR_LOG rows (R8) are written 
         exclusively as a controlled side effect of real registrar operations, 
         preventing forged audit entries.
       * Keeping session counters and g_session_start private protects session 
         state from arbitrary manipulation; external code can only view them 
         via print_session_summary or zero them via reset_session.

D. report_pkg
   - Public Elements: tuition_for_credits, tuition_for_student, 
     student_transcript, and course_report.
   - Private Elements: Internal formatting helpers and private cursor structures.
   - Justification: Exposes only the required tuition functions and reporting 
     procedures while encapsulating cursor traversal logic.


4. PHASE 5 INTEGRATION TEST VERIFICATION TABLE
--------------------------------------------------------------------------------
Test | Operation / Call                              | Expected Result               | Actual Result
-----|-----------------------------------------------|-------------------------------|-----------------------------------------
P1   | enroll_student(1010, 103, ...)                | Enrolled                      | Enrolled: [Name] in CS202 ([Sem])
P2   | enroll_student(1001, 'CS101', ...)            | Rejected: ALREADY ENROLLED    | Rejected: ALREADY ENROLLED
P3   | enroll_student(1016, 'CS501', ...)            | Rejected: GPA TOO LOW         | Rejected: GPA TOO LOW
P4   | enroll_student(1049, 104, ...)                | Rejected: STUDENT NOT ACTIVE  | Rejected: STUDENT NOT ACTIVE
P5   | enroll_student(1020, 'ENG101', ...)           | Rejected: COURSE FULL         | Rejected: COURSE FULL
P6   | enroll_student(1030, 'XX999', ...)            | Rejected: COURSE NOT FOUND    | Rejected: COURSE NOT FOUND
P7   | seats_left(103) and seats_left('CS202')       | Both return 14                | Both returned 14
P8   | record_score(P1 enrollment, 87.3, ...)        | Score saved: 87.5 (B)         | Score saved: 87.5 (B)
P9   | record_score(5, 105, ...)                     | Rejected, score unchanged     | Rejected: Score out of range (0-100)
P10  | recalculate_gpa(1010, ...)                    | 2.80 -> 3.05                  | GPA updated: 2.80 -> 3.05
P11  | tuition_for_student(1001) and (1010)          | RWF 2,100,000 & RWF 1,500,000 | RWF 2,100,000 and RWF 1,500,000
P12  | print_session_summary                         | Enrolled 1, Rejected 5, etc.  | Enr:1, Rej:5, ScSaved:1, ScRej:1, GPA:1
P13  | reset_session, then print_session_summary     | All counters 0                | All counters reset to 0
P14  | Call registrar_pkg.can_enroll(1010, 103)      | Compilation error PLS-00302   | PLS-00302: component 'CAN_ENROLL' must be declared
P15  | After ROLLBACK                                | 75 rows, 0 test log rows      | 75 rows in ENROLLMENTS, 0 test log rows


5. ANSWERS TO README QUESTIONS (PHASES 1, 3, AND 5)
--------------------------------------------------------------------------------
QUESTION 1 (Phase 1 - reg_constants_pkg):
Why does this package have no body, and what would have to be recompiled if the 
tuition rate changed next year?
- Answer: A package body is only needed when a specification declares 
  subprograms (procedures or functions) or requires an initialization section. 
  Because reg_constants_pkg contains only compile-time CONSTANT declarations, 
  there is no executable logic to implement.
- Recompilation Impact: If c_tuition_per_credit changes next year, the 
  reg_constants_pkg specification must be recompiled. Oracle will then 
  automatically mark all dependent objects (reg_util_pkg, registrar_pkg, and 
  report_pkg) as INVALID, requiring them to be recompiled (explicitly or 
  automatically upon next invocation) so they pick up the updated constant.

QUESTION 2 (Phase 3 - Initialization Section):
When does the initialization section run, and what did you observe when you 
called the package a second time in the same session and then again in a new 
session?
- Answer: The BEGIN...END initialization block at the end of the registrar_pkg 
  body executes once per database session, automatically on the very first 
  reference to any element in the package.
- Observations:
  1. First call in Session 1: The initialization section ran first, capturing 
     SYSTIMESTAMP, loading the current semester from COURSES, and printing 
     "registrar_pkg loaded for [semester]" before executing the procedure.
  2. Second call in Session 1: The startup message did NOT print again, and 
     the private session counters retained their accumulated values.
  3. First call in Session 2 (new connection): Oracle allocated fresh PGA 
     session memory, causing the initialization block to run again, print the 
     startup banner, and initialize all counters to 0.

QUESTION 3 (Phase 5 - ROLLBACK vs. Package State):
After the ROLLBACK, run print_session_summary again (before reset_session). 
Explain why the counters did or did not go back to their earlier values.
- Answer: The counters did NOT revert after ROLLBACK. ROLLBACK only undoes 
  uncommitted DML changes made to database tables (reverting ENROLLMENTS back 
  to 75 rows and removing the test rows from REGISTRAR_LOG). Package variables 
  reside in the session's private Program Global Area (PGA) memory rather than 
  in database tables, so transaction control statements (COMMIT/ROLLBACK) have 
  no effect on them. They retain their state until reset_session is called or 
  the session terminates.

QUESTION 4 (Phase 5 - Recompiling Body vs. Specification):
Explain why changing a package body does not force the objects that call the 
package to be recompiled, while changing its specification can.
- Answer: Oracle separates a package's public interface (specification) from 
  its private implementation (body). External callers bind strictly to the 
  specification. When only the package body is modified and recompiled via 
  ALTER PACKAGE ... COMPILE BODY, the public routine names, parameter modes, 
  and data types remain identical, so dependent objects remain VALID. Conversely, 
  modifying the specification alters the public contract, forcing Oracle to 
  invalidate dependent objects so they re-verify against the new signatures.


6. CHALLENGES FACED & LESSONS LEARNED
--------------------------------------------------------------------------------
Challenges Faced:
- SQL Purity & Exception Handling: Functions in reg_util_pkg had to run cleanly 
  inside SQL SELECT queries without raising unhandled NO_DATA_FOUND errors. 
  Explicit exception handlers were added so student_name returns 'Unknown 
  student' and seats_left returns NULL for nonexistent IDs.
- Idempotent Setup Script: Writing 01_setup_and_baseline.sql so it safely checks 
  USER_TABLES and USER_SEQUENCES before running EXECUTE IMMEDIATE DDL ensured 
  the script works on both fresh and pre-existing Assignment 4 schemas.
- Transaction Separation (Rule R9): Ensuring no COMMIT or ROLLBACK existed 
  inside any packaged routine required careful discipline so the Phase 5 test 
  script could roll back all test data cleanly in a single transaction.

Lessons Learned:
- Centralizing constants eliminates magic numbers and prevents inconsistencies 
  when business rules evolve.
- Routine overloading (enroll_student and seats_left accepting either numeric 
  IDs or string codes) improves usability for end users without duplicating 
  underlying business logic.
- Encapsulating helper routines and session variables in the package body 
  enforces data integrity and audit compliance at the database architecture level.
================================================================================