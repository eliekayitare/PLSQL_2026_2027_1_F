INSY 8311 – Database Development with PL/SQL

Assignment 5 (Project): Registrar Module 2.0 – Packages

Student Name: Ineza Ange Promise

Student ID: 29803

Git Branch: 29803_ineza_ange_promise_assignment5

Database Environment: Oracle Database XE (XEPDB1 pluggable database, LECTURER schema)

1. Project Overview & Folder Structure

Registrar Module 2.0 refactors the standalone functions and procedures from Assignment 4 into four cohesive PL/SQL packages. All fixed business constants, internal validation/logging routines, session state counters, overloaded enrollment/lookup routines, and reporting cursors are cleanly separated into modular packages that execute without errors in numerical sequence:

Assignment5/
├── 01_setup_and_baseline.sql     # Phase 0: REGISTRAR_LOG setup & SQL baseline queries
├── 02_reg_constants_pkg.sql      # Phase 1: Specification-only package of module constants
├── 03_reg_util_pkg.sql           # Phase 2: Pure SQL-callable helpers & overloaded functions
├── 04_registrar_pkg.sql          # Phase 3: Core enrollment, scoring, GPA & session state
├── 05_report_pkg.sql             # Phase 4: Tuition functions, transcripts & course reports
├── 06_integration_test.sql       # Phase 5: End-to-end transactional test suite (P1–P15)
├── 07_package_management.sql     # Phase 5: Metadata audit, recompilation & Assignment 4 cleanup
├── README.md                     # Architectural documentation & verification notes
└── 29803_ineza_ange_promise_assignment5.pdf


2. Package Architecture & Dependency Hierarchy

The four packages are structured in a strict layered dependency hierarchy so that lower-level packages never depend on higher-level ones:


reg_constants_pkg sits at the foundation with zero dependencies on other packages.

reg_util_pkg depends only on reg_constants_pkg (for grade thresholds, rounding step 0.5, and 'Active' status) and the base tables (STUDENTS, COURSES, ENROLLMENTS).

registrar_pkg depends on reg_constants_pkg (for validation limits, status strings, and REGISTRAR_LOG action codes) and reg_util_pkg (for student_name, seats_left, round_score, and letter_grade).

report_pkg depends on reg_constants_pkg (for c_tuition_per_credit and c_status_active) and reg_util_pkg (for student_name, letter_grade, seats_left, and format_rwf).

3. Public vs. Private Elements & Design Justification

Every package specification exposes only the minimal interface required by external callers (the Registrar staff, Finance Office, and SQL queries), while keeping internal helpers and mutable session state hidden inside the package body.

3.1 reg_constants_pkg (Specification Only)

Public Elements: c_grade_a, c_grade_b, c_grade_c, c_grade_d, c_pass_mark, c_min_score, c_max_score, c_score_step, c_gpa_divisor, c_max_gpa, c_min_gpa_500, c_tuition_per_credit, c_status_active, c_log_enroll, c_log_enroll_rejected, c_log_score, c_log_score_rejected, c_log_gpa_update.

Private Elements: None (no body exists).

Justification: Centralizing every rule constant in a single public specification eliminates magic numbers across the codebase and guarantees that Finance and Registrar routines always use identical thresholds.

3.2 reg_util_pkg

Public Elements: letter_grade, round_score, student_name (overloaded by p_student_id and by p_first_name, p_last_name), seats_left (overloaded by p_course_id and by p_course_code), and format_rwf.

Private Elements: None.

Justification: All functions in this package are pure, read-only utilities designed to be reusable both by other packages and directly inside SQL SELECT statements.

3.3 registrar_pkg

Public Elements: enroll_student (2 overloaded versions: by p_course_id and by p_course_code), record_score, recalculate_gpa, print_session_summary, and reset_session.

Private Elements (Body Only):

can_enroll(p_student_id, p_course_id) (Function): Enforces business rules R1–R4 in strict priority order (STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, GPA TOO LOW). Keeping it private prevents external callers from invoking validation separately or bypassing rules during enrollment.

log_action(p_action, p_student_id, p_course_id, p_details) (Procedure): Inserts audit records into REGISTRAR_LOG using REGISTRAR_LOG_SEQ. Keeping it private guarantees that audit logs can only be generated as a controlled side effect of real enrollment, scoring, or GPA transactions—preventing forged or unverified log entries.

g_session_start, g_current_semester, g_enrolled_cnt, g_rejected_cnt, g_scores_saved_cnt, g_scores_rej_cnt, g_gpa_updated_cnt (Package Variables): Track session start time, active semester, and operational counts in session memory. Keeping them private prevents external scripts from manually altering counter values except through reset_session.

3.4 report_pkg

Public Elements: tuition_for_student, tuition_for_credits, student_transcript, and course_report.

Private Elements: Explicit cursors c_courses and c_scores(p_course_id) declared locally inside course_report.

Justification: The four reporting routines form the public reporting API for the Registrar and Finance Office, while cursor iteration details remain encapsulated inside the procedures.

4. Answers to Required Phase Questions

Question 1 (Phase 1): Why does reg_constants_pkg have no body, and what would have to be recompiled if the tuition rate changed next year?

Why there is no body: reg_constants_pkg declares only CONSTANT values in its package specification. Because it contains no procedures, functions, or cursors that require executable implementation code, Oracle does not need—and does not require—a package body.

What must be recompiled if c_tuition_per_credit changes: Only reg_constants_pkg needs to be edited and recompiled. Because reg_util_pkg, registrar_pkg, and report_pkg depend on reg_constants_pkg's specification, Oracle marks those dependent packages INVALID when the specification is recompiled and automatically recompiles them (or they can be explicitly recompiled) so they pick up the updated constant value without any code changes in those packages.

Question 2 (Phase 3): When does the initialization section run, and what did you observe when calling the package a second time in the same session and then again in a new session?

When it runs: A package initialization block executes automatically once per database session, at the exact moment that session makes its very first reference to any public element of registrar_pkg.

Observations during testing:

First call in the session: registrar_pkg printed registrar_pkg loaded for Fall 2024, captured g_session_start := SYSTIMESTAMP, and loaded g_current_semester from COURSES.

Second and subsequent calls in the same session: The initialization banner did not print again, g_session_start stayed fixed at the original timestamp, and the session counters continued accumulating across calls until reset_session was executed.

Opening a new session (reconnecting to XEPDB1): On the first call in the new connection, the initialization block ran again, printing the startup banner with a fresh SYSTIMESTAMP and zeroed counters.

Question 3 (Phase 5): After the ROLLBACK, run print_session_summary again (before reset_session). Explain why the counters did or did not go back to their earlier values.

Observation: After ROLLBACK executed in 06_integration_test.sql, calling registrar_pkg.print_session_summary (before reset_session) still displayed Enrolled: 1, Rejected: 5, Scores saved: 1, Scores rejected: 1, GPA updates: 1—the counters did not revert to 0.

Explanation: Oracle's ROLLBACK statement only undoes uncommitted SQL DML changes made to database tables (ENROLLMENTS, STUDENTS, and REGISTRAR_LOG). PL/SQL package variables reside in private session memory (UGA/PGA), not in transactional database blocks, so they are unaffected by COMMIT or ROLLBACK and persist until reset_session is explicitly called or the database session terminates.

Question 4 (Phase 5): Explain why changing a package body does not force the objects that call the package to be recompiled, while changing its specification can.

Why changing a body does not invalidate callers: Dependent packages and standalone programs compile against the package specification (the public contract of routine names, parameter modes, and data types). When ALTER PACKAGE registrar_pkg COMPILE BODY or a body edit occurs without touching the specification, the public interface remains identical, so all dependent objects remain VALID in USER_OBJECTS.

Why changing a specification can invalidate callers: Modifying a package specification alters the public signatures or constants that callers rely on. Oracle therefore marks every dependent object in USER_DEPENDENCIES as INVALID so it will be re-verified and recompiled against the updated contract before its next execution.

5. Verification Summary & Lessons Learned

Baseline Consistency: Verified that report_pkg.tuition_for_student for students 1001–1010 matches the Phase 0 SQL tuition baseline (RWF 2,100,000 for student 1001, RWF 1,500,000 for student 1010) and that report_pkg.course_report('Computer Science') matches the Phase 0 CASE-based grade distribution.

Encapsulation & Integration Testing: Confirmed that attempting to call registrar_pkg.can_enroll externally fails at compile time with PLS-00302: component 'CAN_ENROLL' must be declared, and verified all 15 integration test cases (P1–P15) within a single rollback-safe transaction leaving ENROLLMENTS at 75 rows and REGISTRAR_LOG clean of test entries.

Lessons Learned & Challenges:

Matching exact constant names (c_status_active) and parameter orders (recalculate_gpa(p_student_id, p_message, p_old_gpa, p_new_gpa)) across package specifications and bodies is critical to avoid PLS-00302 and PLS-00306 compilation errors.

Separating pure SQL-callable functions (reg_util_pkg and report_pkg tuition functions) from state-mutating procedures (registrar_pkg) allows seamless use inside SELECT queries while keeping transaction control (COMMIT/ROLLBACK) in the caller's hands (Rule R9).