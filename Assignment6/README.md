# AUCA Registrar Module — Database Triggers (Assignment 6)

**Author:** Mico Shingiro Abou Nasaire  
**Student ID:** 20251SEN235  
**Course:** Database Programming (Oracle PL/SQL)  
**Branch:** `20251SEN235_mico_shingiro_abou_nasaire_assignment6`  

---

## 1. Project Structure & Execution Order

Assignment6/
─ 01_setup_and_baseline.sql               
 # Phase 0: ENROLLMENT_AUDIT table, sequence & SQL baselines
─ 02_trg_support_pkg.sql                  
 # Phase 1: Standardized trigger error codes & maintenance mode
─ 03_validation_triggers.sql              
 # Phase 2: Row-level BEFORE validation triggers (R1-R3, R5, R6, R9, R11)
─ 04_audit_cascade_triggers.sql           
 # Phase 3: Audit, cascade & statement-level triggers (R4, R7, R8, R10)
─ 05_report_pkg_audit.sql                 
 # Phase 4: report_pkg updated with audit_report procedure
─ 06_go_live_test.sql                     
 # Phase 5: Plain SQL Go-Live test suite (G1-G18)
─ 07_trigger_management.sql               
 # Phase 5: DBA trigger management, disable/enable drill & post-baseline
─ 20251SEN235_mico_shingiro_abou_nasaire_assignment6.pdf
 # Object code, screenshots & completed G1-G18 table
─ README.md                               
 # Architecture, trigger firing order, reflections & Q&A

## 2. Answers to README questions

Question 1 (Phase 3): Mutating-Table Error (ORA-04091) vs. Statement-Level Trigger
What happened: When I put SELECT COUNT(*) FROM ENROLLMENTS inside the row-level trg_enrollments_before_insert trigger and ran an INSERT INTO ENROLLMENTS SELECT ... statement, Oracle raised ORA-04091: table ... is mutating, trigger/function may not see it.

What it means: While a multi-row insert is still running, the ENROLLMENTS table is in the middle of changing, so Oracle blocks row-level triggers from querying that same table because the row counts are incomplete.

Why the statement-level trigger fixes it: trg_enrollments_capacity runs AFTER the entire statement finishes (FOR EACH ROW is omitted). At that point, all rows are already inserted and the table is stable, so Oracle allows the capacity query and rolls back the whole statement if any course is over capacity.

##Question 2 (Phase 5): Why ALTER TRIGGER is Kept Out of the Go-Live Test Script
The Go-Live test (06_go_live_test.sql) runs all tests in one transaction and uses ROLLBACK at the end (G18) to restore the original 75 enrollments and 50 students. Putting ALTER TRIGGER inside that script would force an automatic COMMIT and permanently save the test changes, so we keep it in 07_trigger_management.sql instead.

##Question 3 (Phase 5): Redundant Checks in registrar_pkg
Which checks are now redundant: The checks in registrar_pkg.can_enroll for active student status (R3), course capacity (R4), and 500-level GPA (R11), plus score rounding and grading in record_score (R5, R6), now duplicate the rules enforced by our triggers.

Keep or remove? Keep them. The triggers protect the database when someone runs raw SQL directly, while keeping the checks inside registrar_pkg lets the application log rejected attempts to REGISTRAR_LOG and return clean status messages without crashing with unhandled errors.

## 3. Challenges Faced & Lessons Learned

Cascading Trigger Interactions: Observing trg_students_status_cascade (G7) update ENROLLMENTS.status to 'Dropped' and automatically trigger trg_enrollments_audit demonstrated how row-level triggers chain across tables within a single transaction and why every audit row is captured even during cascading updates.

Testing Error Codes Cleanly in PL/SQL: Structuring 06_go_live_test.sql with individual inner BEGIN ... EXCEPTION WHEN OTHERS blocks allowed each negative test (G3, G4, G6, G8, G10, G11, G13–G16) to verify the exact SQLCODE against trg_support_pkg.c_err_* without aborting the rest of the test suite.

Ensuring Maintenance Mode Resets on Failure: Wrapping trg_support_pkg.set_maintenance_mode(FALSE) inside both the normal path and the EXCEPTION handler of G16 ensured that raising -20108 did not leave the session locked in maintenance mode for subsequent statements.