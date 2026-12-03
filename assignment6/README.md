# Assignment 6 – Guarding the Registrar Data (Triggers)

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Uwera Justine | **ID:** 28866


## 1. Files and how to run them

Run in this order on XEPDB1 as the `lecturer` user:

| Script | Phase | Content |
|---|---|---|
| `01_setup_and_baseline.sql` | 0 | `ENROLLMENT_AUDIT`, sequence, three baseline queries |
| `02_trg_support_pkg.sql` | 1 | error constants, `raise_error`, maintenance mode, package test |
| `03_validation_triggers.sql` | 2 | `trg_students_validate`, `trg_enrollments_before_insert`, `trg_enrollments_score`, `trg_courses_protect` |
| `04_audit_cascade_triggers.sql` | 3 | `trg_enrollments_audit`, `trg_students_status_cascade`, `trg_enrollments_capacity`, `trg_enrollments_maintenance` |
| `05_report_pkg_audit.sql` | 4 | `report_pkg.audit_report` |
| `06_go_live_test.sql` | 5 | Go-Live test G1–G18 (rolls back at the end) |
| `07_trigger_management.sql` | 5 | DBA script: list, disable/enable, validity check, baseline again |

## 2. How the triggers work together – order for an INSERT on ENROLLMENTS

1. `trg_enrollments_maintenance` – BEFORE STATEMENT: stops everything if maintenance mode is on.
2. BEFORE ROW, for each row: `trg_enrollments_before_insert` (defaults, student status, GPA) and `trg_enrollments_score` (range, rounding, grade). Oracle does not guarantee the order between these two unless `FOLLOWS` is used; they do not depend on each other.
3. The row is inserted and the foreign keys are checked.
4. `trg_enrollments_audit` – AFTER ROW: writes the audit row.
5. `trg_enrollments_capacity` – AFTER STATEMENT: checks every course once; if one is over its limit the whole statement is undone, including the audit rows.

When a student stops being Active, `trg_students_status_cascade` updates ENROLLMENTS, so steps 1, 4 and 5 fire again for that update.

## 3. Design decisions

Draft points taken from the code – keep only those you can explain, and add your own:

- All errors go through `trg_support_pkg.raise_error`; no error number is typed inside a trigger.
- The maintenance flag is a private variable in the package body, changeable only through `set_maintenance_mode`.
- Rules that need other rows of ENROLLMENTS (R4) are in a statement-level trigger.
- `trg_enrollments_before_insert` leaves unknown student/course ids to the foreign keys.
- R6 uses `UPDATING('GRADE') AND NOT UPDATING('SCORE')`.
- A NULL e-mail is accepted; only a given e-mail is checked.

