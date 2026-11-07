
# Phase 0: Setup and SQL Baseline
# 1. How the Module is Organized
Phase 0 establishes the fundamental database schema architecture required by the registrar system. It organizes the environment by dropping and safely recreating the mandatory audit logging table (`registrar_log`) and its corresponding auto-incrementing sequence (`registrar_log_seq`). It also incorporates baseline analytical queries designed to inspect course capacity fill rates, detect stored versus calculated GPA discrepancies, and identify ungraded student enrollments.
# 2. Design Decisions
*Database-Level Constraints (Rule R8)*: We implemented an explicit check constraint (`CONSTRAINT chk_registrar_action CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))`) directly on the `registrar_log` table. This ensures that data integrity is enforced at the database engine level, preventing invalid or unauthorized log actions even if application-level code fails.
*Defensive Drop Blocks*: All table and sequence creation statements are wrapped in anonymous PL/SQL blocks with `EXCEPTION WHEN OTHERS THEN NULL;` clauses. This allows the setup script to be executed repeatedly without throwing fatal errors if objects already exist in the schema.
# 3. Challenges Faced
Ensuring that foreign key and primary key dependencies did not cause blocking errors when resetting the schema environment during multiple test iterations.
# 4. Lessons Learned
Establishing a clean, idempotent baseline script ensures that any developer or evaluator can reinitialize the testing environment instantly from scratch without manual intervention.

# Phase 1: Helper Functions

# 1. How the Module is Organized
Phase 1 encapsulates all standalone validation and calculation logic into modular helper functions. This includes `fn_letter_grade` (score-to-grade mapping), `fn_student_name` (full name retrieval), `fn_seats_left` (capacity calculation), `fn_student_average` (numeric average computation), and `fn_can_enroll` (comprehensive rule validation for R1–R4).
# 2. Design Decisions
*Why `fn_can_enroll` Returns `VARCHAR2` Instead of `BOOLEAN`*: 
*SQL Engine Compatibility*: In Oracle, `BOOLEAN` is restricted strictly to PL/SQL procedural blocks and can not be queried directly inside standard SQL `SELECT` statements, views, or data dictionary expressions. By returning a descriptive `VARCHAR2` status string (such as 'OK', 'COURSE FULL','GPA TOO LOW', etc.), the function can be invoked seamlessly inside SQL projection queries and verification cursors.
*Descriptive Error Handling*: Returning a string rather than a binary `TRUE/FALSE` allows calling procedures (`pr_enroll_student`) to immediately capture the exact rejection reason and pass it straight into the audit log table (`registrar_log`) without requiring extra translation logic.
*Exception Shielding*: Functions like `fn_student_name` and `fn_seats_left` use local exception blocks (`WHEN NO_DATA_FOUND THEN`) to return graceful fallback values (`'Unknown student'` or `NULL`) instead of crashing upstream queries.
# 3. Challenges Faced
Handling potential division-by-zero errors or null values when calculating student averages and fill rates for courses with zero active enrollments.
# 4. Lessons Learned
 Building small, single-responsibility helper functions drastically simplifies debugging, as each rule (such as 500-level GPA prerequisites or capacity limits) can be tested independently before building core procedures.

# Phase 2: Core Stored Procedures
# 2. How the Module is Organized
Phase 2 builds upon the helper functions to introduce state-modifying procedural modules. This phase organizes core operations into dedicated procedures: `pr_log_action` (audit logger), `pr_round_score` (rounding utility), `pr_enroll_student` (conditional enrollment execution), `pr_record_score` (score entry and grading), and `pr_recalculate_gpa` (individual student GPA updates).
# 2. Design Decisions
*Centralized Audit Logging (`pr_log_action`)*: All security-sensitive actions and rejections route through a single centralized logging procedure. This decouples auditing logic from business logic, ensuring strict compliance with rule *R8* across the entire application without code duplication.
*Score Rounding Normalization (`pr_round_score`)*: Utilizing an `IN OUT` parameter mode allows scores to be passed by reference, rounded precisely to the nearest 0.5 increment (Rule R5), and immediately fed into letter grade mapping without redundant variable declarations.

# 3. Challenges Faced
 Managing compilation dependency chains: because procedures like `pr_enroll_student` depend on `fn_can_enroll`, altering function parameters required careful recompilation order to avoid invalid object states (`ORA-06550`).
# 4. Lessons Learned
 Modular separation between validation functions (Phase 1) and state-modifying procedures (Phase 2) ensures clear separation of concerns and makes transactional error tracking much more reliable.

# Phase 3: Batch Processing and Reports
# 1. How the Module is Organized
Phase 3 introduces advanced batch execution mechanisms and comprehensive reporting tools. It organizes batch operations using explicit cursor loops (`pr_recalculate_all_gpas`) to process active student populations conditionally based on minimum graded course thresholds. Furthermore, it implements parameterized nested cursors (`pr_course_report`) to generate structured department-level rosters, calculate aggregate class statistics, and tally letter grade distributions (`A` through `F`).
# 2. Design Decisions
*Explicit Cursor Loops with Parameters*: Using parameterized cursors for course enrollments (`c_enrollments(p_cid NUMBER)`) inside an outer course loop (`c_courses`) allows efficient, memory-optimized traversal of relational data without loading unnecessary datasets into memory.
*Conditional Batch Filtering*: Designing `pr_recalculate_all_gpas` with default input parameters (`p_min_graded NUMBER DEFAULT 1`) gives administrators the flexibility to run targeted batch updates or full campus-wide recalculations dynamically.
# 3. Challenges Faced
 Managing cursor scope and avoiding variable pollution when aggregating multiple letter grade counters (`v_cnt_a` through `v_cnt_f`) across different department filters.
# 4. Lessons Learned
 Parameterized nested cursors provide an exceptionally clean, readable way to generate complex hierarchical reports (Course $\rightarrow$ Roster $\rightarrow$ Grade Distribution) entirely within PL/SQL.

# Phase 4: Registration Day Integration Test Suite

# 1. How the Module is Organized
Phase 4 ties the entire module together into a robust, end-to-end integration test script (`05_registration_day_test.sql`). It organizes testing into clear sequential steps: test condition setup overrides (suspending students and adjusting course capacities), processing batch test request sets (`T1`–`T7`) via `UNION ALL` cursors, recording scores (`T8`–`T11`), recalculating GPAs (`T12`–`T13`), generating department reports, performing log summary verifications (`T14`), checking compilation object validity (`user_objects`), and concluding with an explicit transaction `ROLLBACK` (`T15`).
# 2. Design Decisions
*Transactional Safety via Explicit Rollback*: Wrapping the entire test suite in a controlled transaction block that ends with a `ROLLBACK` ensures that heavy testing, bulk inserts, and status overrides do not permanently corrupt or pollute baseline academic records in the shared database schema.
*Data Dictionary Object Validation*: Querying `user_objects` programmatically inside the test script ensures that all functions and procedures are verified as *`VALID`* at runtime.
# 3. Challenges Faced
Reconciling the fact that querying `registrar_log` *after* a script execution returns zero rows due to the transaction rollback, which required capturing log counts via `DBMS_OUTPUT` loops *prior* to the rollback statement.
# 4. Lessons Learned
Comprehensive integration testing combined with transactional rollbacks is indispensable for validating complex business logic rules under simulated high-stress registration scenarios without leaving residual test data behind.