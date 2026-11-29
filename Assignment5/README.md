# INSY 8311 – Database Development with PL/SQL

**Name:** Muyango Hirwa Herve
**ID:** 29276
**Branch:** 29276_muyango_hirwa_herve_assignment5
**Course:** INSY 8311 – Database Development with PL/SQL


## Assignment 5: Registrar Module 2.0 – Packages


## 1. Project overview

The purpose of this assignment is to improve the Registrar Module developed in Assignment 4 by organizing standalone functions and procedures into four PL/SQL packages. The project introduces shared constants, overloading, public and private elements, package initialization and session management.

The module manages student enrollment, score recording, GPA calculations, tuition fees and academic reports while respecting the ten business rules. Using packages reduces code duplication, improves code organization, protects internal operations and makes the system easier to maintain.

## 2. Package dependencies

The four packages work together by sharing constants and utility
functions. This reduces code duplication and makes the system
easier to maintain.

| Package | Depends on |
|---|---|
| `reg_constants_pkg` | None |
| `reg_util_pkg` | `reg_constants_pkg` |
| `registrar_pkg` | `reg_constants_pkg`, `reg_util_pkg` |
| `report_pkg` | `reg_constants_pkg`, `reg_util_pkg` |

The constants package provides shared business rule values,
while the utility package provides reusable functions.
The registrar and report packages use these resources
to perform their operations.

## 3. Public and private elements

Public interface reference:
- Constants: all shared business-rule constants.
- Utilities: letter_grade, round_score, student_name (2 versions), seats_left (2 versions), format_rwf.
- Registrar: enroll_student (2 versions), record_score, recalculate_gpa, print_session_summary, reset_session.
- Reports: tuition_for_student, tuition_for_credits, student_transcript, course_report.

| Private element | Reason |
|---|---|
| can_enroll | Internal validation |
| log_action | Controlled logging |
| v_enrolled | Protect enrollment count |
| v_enroll_rejected | Protect rejection count |
| v_scores_saved | Protect saved score count |
| v_scores_rejected | Protect rejected score count |
| v_gpa_updated | Protect GPA update count |
| v_session_start | Preserve start time |
| v_semester | Preserve semester information |

## 4. Required README questions 

1. Phase 1: Constants Package

The constants package has no body because all constants are declared and initialized directly in the specification. If the tuition rate changes, only the constant in the specification needs to be updated. Affected dependent packages must be checked and recompiled if necessary.

2. Phase 3: Package Initialization

The initialization section runs when the package is first accessed in a session. During testing, repeated calls in the same session maintained the same timestamp. In a new session, the package initializes its variables again with a new timestamp and zero counters.

3. Rollback and Session State

After rollback, the database returned to 75 enrollments and zero logs, but the session counters remained unchanged. This happened because package variables are stored in session memory and are not controlled by database transactions. Calling reset_session returned all counters to zero.

4. Phase 5: Package Recompilation

The package specification defines the public interface, while the body contains the implementation. Changing the body normally does not affect the public interface. However, changing the specification can invalidate dependent objects. During testing, all seven package objects remained VALID after recompiling the registrar package body.

## 5. Observed test results

Each package was tested individually, followed by integration testing to verify business rules, package behavior and transaction control.

| Phase | Verification | Actual result |
|---|---|---|
| 0 | SQL baseline | 75 enrollments, 0 logs |
| 1–3 | Package compilation | Successful |
| 4 | Tuition calculation | Matched baseline |
| 4 | Computer Science report | 10 courses, 58 enrollments |
| 5 | Enrollment validation | 1 successful, 5 rejected |
| 5 | Score rounding | 87.3 to 87.5 (B) |
| 5 | GPA recalculation | 2.80 to 3.05 |
| 5 | Session reset | All counters zero |
| 5 | Private function access | PLS-00302 |
| 5 | Rollback | 75 enrollments, 0 logs |
| 5 | Package management | 7 VALID objects, 12 routines removed |

Test P14 confirmed that private routines cannot be accessed externally and was commented out after testing. P9 rejected the invalid score, although the original score was not separately checked.

The final verification confirmed that all four packages remained valid after removing the old standalone routines.

## 6. Challenges faced

- Converting standalone routines into packages.
- Understanding public and private elements.
- Fixing invalid GPA triggers.
- Implementing overloaded functions and procedures.
- Understanding package initialization and session variables.
- Managing rollback and session counters.
- Removing old routines without affecting package dependencies.

## 7. Lessons learned

- Creating and organizing package specifications and bodies.
- Understanding public and private elements.
- Using constants to avoid hardcoded values.
- Implementing function and procedure overloading.
- Managing package initialization and session state.
- Using explicit and parameterized cursors.
- Understanding transaction control and rollback.
- Managing package dependencies and recompilation.
- Improving code reusability and maintainability.

## 8. Execution

To run the project, connect to the Oracle lab database using Oracle SQL Developer and execute the following scripts in order:
1. 01_setup_and_baseline.sql
2. 02_reg_constants_pkg.sql
3. 03_reg_util_pkg.sql
4. 04_registrar_pkg.sql
5. 05_report_pkg.sql
6. 06_integration_test.sql
7. 07_package_management.sql
Enable SERVEROUTPUT to display test results and session summaries. Run each script using F5 (Run Script) and verify the output before proceeding to the next script.

---
**End of README**