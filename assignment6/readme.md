Assignment 6: Guarding the Registrar Data (Triggers)

Rwigamba Irakoze Corban (20251SEN254)

Course: INSY 8311: Database Development with PL/SQL

 Files


| 01_setup_and_baseline.sql | 0 | Creates the audit table and sequence if missing, then runs the baseline queries. |
| 02_trg_support_pkg.sql | 1 | Defines error codes, error handling, maintenance mode, and a test block. |
| 03_validation_triggers.sql | 2 | Creates the four validation triggers. |
| 04_audit_cascade_triggers.sql | 3 | Creates the audit, cascade, capacity, and maintenance triggers. |
| 05_report_pkg_audit.sql | 4 | Adds the audit report to `report_pkg`. |
| 06_go_live_test.sql | 5.1 | Runs tests G1–G18 and ends with `ROLLBACK`. |
| 07_trigger_management.sql | 5.2 | Checks trigger status, tests disabling and enabling a trigger, and runs the baseline queries again. |
| 20251SEN254.pdf | | Contains the code, screenshots, and Go-Live results. |

Run the scripts in order, from 01 to 07, using F5 in SQL Developer. Connect as lecturer to`XEPDB1. The reg_constants_pkg and reg_util_pkg packages from Assignment 5 must already be installed.

 Phase 0: Setup and SQL baseline

The setup script creates ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ if they do not exist. The audit table records enrollment changes, including the old and new status, score, and grade, as well as who made the change and when.

 Baseline results

| 
| Grade mismatches | 13 |
| Capacity check | 0 |
| Formatting check | 0 |

The grade query found 13 records where the stored grade did not match the score. For example, enrollment 16 had a score of 78.5 but a stored grade of B instead of C.

The capacity query found no courses over their seat limits. The formatting query also found no problems with the checked email addresses or names.

Script 07 runs the queries again. The results should remain the same because the Go-Live test ends with `ROLLBACK`.
 Phase 1: trg_support_pkg

The support package defines error codes from -20101 to -20109, a `raise_error` procedure, and routines for controlling maintenance mode.

A private function supplies the standard message for each error code. The maintenance flag starts as `FALSE` and can be changed through set_maintenance_mode.

Include the results from your tests for errors -20103 and -20109, as well as round_score(87.3) and letter_grade(87.5).
 Phase 2 and Phase 3: The triggers


| trg_students_validate | STUDENTS| BEFORE / row | INSERT OR UPDATE | R1 |
| trg_enrollments_before_insert | ENROLLMENTS | BEFORE / row | INSERT | R2, R3, R11 |
| trg_enrollments_score | ENROLLMENTS | BEFORE / row | INSERT OR UPDATE OF score, grade | R5, R6 |
| trg_courses_protect | COURSES | BEFORE / row | DELETE OR UPDATE OF max_students | R9 |
| trg_enrollments_audit| ENROLLMENTS | AFTER / row | INSERT OR UPDATE OR DELETE | R7 |
| trg_students_status_cascade | STUDENTS | AFTER / row, WHEN | UPDATE OF status | R8 |
| trg_enrollments_capacity | ENROLLMENTS | AFTER / statement | INSERT OR UPDATE OF status | R4 |
| trg_enrollments_maintenance` | ENROLLMENTS | BEFORE / statement | INSERT OR UPDATE OR DELETE | R10 |

The BEFORE triggers check or adjust data before it is saved. The AFTER triggers handle changes after the relevant operation. The support package provides consistent error messages for triggers that use it.

The triggers can also activate one another. For example, changing a student's status can trigger an update to their enrollments. Those changes can then activate the enrollment audit, maintenance, and capacity triggers.

 Firing order for an INSERT on ENROLLMENTS

1. trg_enrollments_maintenance runs before the statement.
2. trg_enrollments_before_insert checks the enrollment rules.
3. trg_enrollments_score rounds the score and calculates the grade when applicable.
4. Oracle stores the row.
5. trg_enrollments_audit records the change.
6. trg_enrollments_capacity checks the course capacity after the statement.

The two BEFORE row triggers have the same timing. The FOLLOWS clause specifies that trg_enrollments_score should run after trg_enrollments_before_insert.

#README question 1: The capacity check in the row trigger

I initially tried to check course capacity inside `trg_enrollments_before_insert`. The test raised `ORA-04091`, which means the trigger tried to read a table that was still being modified by the statement.

I moved the capacity check to `trg_enrollments_capacity`, which runs after the statement has finished. This allows it to check the course's enrollment count without querying the mutating table from a row-level trigger.

Use the actual G10 output to explain whether the over-capacity insert was rejected and whether any rows were left behind.
 Phase 4: Audit report

The updated `report_pkg` keeps the four routines from Assignment 5 and adds `audit_report(p_since)`.

The report uses an explicit cursor to find audit records from the requested time onward and an inner cursor to display changes for each enrollment. It also counts inserts, updates, and deletes.

Include the actual output from your test involving enrollment 16, checking the old and new score and grade against the audit records.

Phase 5: Go-Live test and trigger management

 Go-Live results


| G1 | Updated 66 rows and reduced grade mismatches to 0, but reported FAIL because it expected 71 updates. |
| G2–G15 | Reported PASS in the supplied results. |
| G16 | Add the result from your screenshot. |
| G17 | 1 insert, 68 updates, and 0 deletes. |
| G18 | Rollback restored 70 enrollments, 50 students, and 35 seats in course 115, with no test audit rows remaining. |

My database had 70 enrollments instead of the 75 expected by the lab guide. This explains why some test counts were different. G1 updated 66 rows because that was the number of enrollments with scores. The grade-mismatch query returned zero, although the test reported FAIL because the expected number of updated rows was different.

For G17, check the audit report to confirm how the inserts and updates relate to G1, the G7 cascade, and G12.

For G18, use the query results to show that the test changes were rolled back and the original data was restored.

 README question 2: ALTER TRIGGER is DDL

Oracle DDL statements implicitly commit the current transaction. Running `ALTER TRIGGER` during the Go-Live test could therefore commit changes that the final `ROLLBACK` was supposed to undo.

For this reason, trigger management is kept separate from the Go-Live transaction. Explain the order used in script 07 to disable the trigger, test the update, roll back the test, and enable the trigger again.

 README question 3: Checks in registrar_pkg that are now redundant

The `can_enroll` routine still checks whether a student is active, whether a course is full, and whether the student meets the GPA requirement.

These checks are useful because the package can provide clear rejection messages and record rejected enrollment attempts. The triggers provide another layer of protection when someone changes the database directly.

Although some checks are repeated, the shared constants help keep fixed values consistent.
 Design decisions
- Short triggers: Shared grading and rounding use reg_util_pkg, fixed values come from reg_constants_pkg, and error handling uses trg_support_pkg.
- Mutating-table protection: The capacity check runs at statement level instead of querying ENROLLMENTS from its own row trigger.
- Unknown students and courses: Foreign keys handle missing referenced records, as required by the assignment.
- Audit timing: The audit trigger runs AFTER the row operation to record the resulting values.
- WHEN clause: The status check uses 'Active' because a WHEN clause cannot reference package constants.
- Maintenance mode: The flag is private and starts as FALSE. Explain how the test resets it if an error occurs.
- Statement-level maintenance trigger: It checks the statement rather than each row, so it does not need :NEW or :OLD.
What I learned
I learned how triggers protect data even when someone bypasses the application packages. I also learned the difference between BEFORE and AFTER triggers, why statement-level triggers can prevent mutating-table errors, and how audit records help track database changes.

Another important lesson was that DDL can commit a transaction and that sequence values do not return to their previous values after ROLLBACK.
Challenges
- Different starting data: My database had 70 enrollments instead of 75, so some expected test counts were different.
- Trigger ordering: Recreating trg_enrollments_before_insert required checking and recompiling the trigger that uses FOLLOWS.
- WHEN clause restrictions: The status comparison had to use the literal 'Active'.
- Sequence values: Sequence values were not restored after ROLLBACK. The actual IDs should be confirmed from the test output.
- Test results: Each PASS or FAIL needs to be checked against the Go-Live output, especially where the results differ from the assignment's expected values.