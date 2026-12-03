# Assignment 6

Name: Uwase Cynthia

Branch:29582_cynthia_uwase_assignment6

course: INSY8311_ Database Development with PL/SQL

# Overview

For Assignment 6, I shifted straight into Oracle triggers so data changes on STUDENTS, COURSES, and ENROLLMENTS are checked and recorded automatically. I paired ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ with trg_support_pkg , while reusing reg_util_pkg for rounding and grading plus extending report_pkg with audit_report.

# Execution

01_setup_and_baseline.sql: Creates ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ and captures initial baseline metrics

02_trg_support_pkg.sql: Builds trg_support_pkg and runs package checks

03_validation_triggers.sql: Creates BEFORE row-level triggers for student validation, enrollment inserts, score handling, and course protection

04_audit_cascade_triggers.sql: Adds auditing, status cascades, capacity enforcement, and maintenance checks

05_report_pkg_audit.sql: Updates report_pkg to include audit_report

06_go_live_test.sql: Executes tests G1–G18 and audit_report inside one transaction, then rolls back and checks counts

07_trigger_management.sql: Inspects USER_TRIGGERS, toggles trg_enrollments_audit around a rolled-back update, verifies status, and re-runs baseline queries

# Trigger Interactions

BEFORE statement trigger (trg_enrollments_maintenance): Checks once before row processing whether maintenance mode blocks edits (-20108)

BEFORE row triggers (trg_enrollments_before_insert, trg_enrollments_score): Populate defaults, verify active status (-20102) and 500-level GPA (-20109), validate score bounds (-20104), round :NEW.score, and assign :NEW.grade (without relying on alphabetical firing order between row triggers)

# Takeaway

BEFORE row triggers suit defaults and early checks, AFTER statement triggers suit multi-row rules like capacity without hitting ORA-04091, and separating ALTER TRIGGER into its own script avoids accidental DDL auto-commits during test rollbacks.

# Questions

Question1: A row-level trigger querying ENROLLMENTS during an INSERT ... SELECT caused ORA-04091; an AFTER statement trigger avoids mutating-table errors by checking capacity after rows finish changing.

Question2 (ALTER TRIGGER): ALTER TRIGGER is DDL and auto-commits, so it belongs in 07_trigger_management.sql rather than inside the rollback test in 06_go_live_test.sql.

Question3 (Overlaps): Active-status, capacity, and 500-level GPA checks overlap between registrar_pkg and the triggers; keeping lightweight checks in the package aids callers while triggers protect all SQL, or I could drop package duplicates for a single rule source.