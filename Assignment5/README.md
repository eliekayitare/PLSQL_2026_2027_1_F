# Registrar Module 2.0 (Assignment 5)

Author: Uwera Justine | ID: 28866 
Run the scripts in order: `01` to `07`.

## Package dependencies
- `reg_constants_pkg`: no dependencies (specification only).
- `reg_util_pkg` uses `reg_constants_pkg`.
- `registrar_pkg` uses `reg_constants_pkg` and `reg_util_pkg`.
- `report_pkg` uses `reg_constants_pkg` and `reg_util_pkg`.

## Public and private elements
| Package | Public | Private (and why) |
|---|---|---|
| reg_constants_pkg | all `c_` constants | none |
| reg_util_pkg | letter_grade, round_score, student_name (2), seats_left (2), format_rwf | none; every helper is needed by other packages or SQL |
| registrar_pkg | enroll_student (2), record_score, recalculate_gpa, print_session_summary, reset_session | `can_enroll` (eligibility must only run inside enroll_student so rules cannot be bypassed); `log_action` (logging must be consistent and not forgeable by callers); the five counters, start time and semester (session state must only change through the public procedures) |
| report_pkg | tuition_for_credits, tuition_for_student, student_transcript, course_report | none |

## Answers
**Q1.** `reg_constants_pkg` has no body because constants need no code: they are
compiled into the specification and read as values. If the tuition rate changed,
the specification would be recompiled, and every object that references the
package (reg_util_pkg, registrar_pkg, report_pkg and anything using the constant)
becomes INVALID and is recompiled.

**Q2.** The initialization section runs once per session, the first time any
element of the package is referenced. On the second call in the same session
nothing was printed and the counters kept their values. In a new session the
message `registrar_pkg loaded for [semester]` printed again and the counters
started at zero. (Confirm with your own output.)

**Q3.** After ROLLBACK the counters did not go back. Package variables live in
session memory (PGA), not in tables, so ROLLBACK only undoes data changes. The
summary therefore shows work that no longer exists in the database.

**Q4.** Callers depend on the specification (the interface). Changing only the
body leaves the specification's signature unchanged, so dependents stay VALID.
Changing the specification changes the interface and the dependent objects are
invalidated and recompiled.

