# AUCA Registrar Module 2.0 – Assignment 5

**Student:** Umuhire Sangwa Thania  
**Student ID:** 29314  
**Course:** INSY 8311 – Database Development with PL/SQL  
**Database:** Oracle XEPDB1  
**Branch:** `29314_umuhire_sangwa_thania_assignment5`

## 1. Introduction

This project reorganizes the standalone procedures and functions from Assignment 4 into four PL/SQL packages. The main objectives are to centralize business rules, reduce repeated code, hide internal routines, support enrollment by course ID or code, and provide academic and tuition reports. The module also tracks registrar activities during a database session.

## 2. Project structure

| File | Purpose |
|---|---|
| 01_setup_and_baseline.sql | Log setup and baseline queries |
| 02_reg_constants_pkg.sql | Shared constants |
| 03_reg_util_pkg.sql | Reusable and overloaded functions |
| 04_registrar_pkg.sql | Enrollment, scores, GPA and session state |
| 05_report_pkg.sql | Tuition and academic reports |
| 06_integration_test.sql | Integration tests and rollback verification |
| 07_package_management.sql | Dependencies, recompilation and cleanup |
| README.md | Project documentation |
| 29314_umuhire_sangwa_thania_assignment5.pdf | Report and test evidence |

Run the SQL scripts in numerical order using SQL Developer with DBMS_OUTPUT enabled. The existing lab schema is required. The cleanup script removes the old Assignment 4 routines; retain their source files as a backup.

## 3. Business rules

| Rule | Description |
|---|---|
| R1 | Only Active students may enroll. |
| R2 | Duplicate course enrollments are prohibited. |
| R3 | Active enrollment counts cannot exceed maximum course capacity. |
| R4 | 500-level courses require a GPA of at least 3.0. |
| R5 | Scores must be between 0 and 100 and rounded to the nearest 0.5. |
| R6 | A: 90 or above; B: 80–below 90; C: 70–below 80; D: 60–below 70; F: below 60. |
| R7 | GPA equals average graded score divided by 25, rounded to two decimals and capped at 4.00. At least one graded course is required. |
| R8 | Enrollment, rejection, score and GPA activities are logged. |
| R9 | Packages do not commit or roll back transactions; the caller controls transactions. |
| R10 | Tuition is RWF 150,000 per credit from Active enrollments. |

## 4. Phase 0 – Setup and baseline

The registrar log table and sequence support activity logging. Three baseline queries establish the tuition amounts for students 1001–1010, the grade distribution for Computer Science courses and the existing standalone database objects. Grade distributions are calculated from numerical scores rather than relying on stored grades. These results provide a reference for testing the packages.

## 5. Phase 1 – REG_CONSTANTS_PKG

This specification-only package exposes shared constants for grade boundaries, pass mark, score limits, rounding step, GPA divisor and maximum, minimum GPA for advanced courses, tuition rate, active statuses and logging actions. Centralizing these values avoids repeating business rule values throughout the module. There are no private routines or package body.

## 6. Phase 2 – REG_UTIL_PKG

| Public function | Purpose |
|---|---|
| letter_grade(p_score) | Calculates the letter grade; returns NULL for an ungraded score. |
| round_score(p_score) | Rounds a score to the nearest 0.5. |
| student_name(p_student_id) | Retrieves the student's full name. |
| student_name(p_first_name, p_last_name) | Formats a name from its two parts. |
| seats_left(p_course_id) | Calculates available seats. |
| seats_left(p_course_code) | Resolves a course code and calls the ID version. |
| format_rwf(p_amount) | Formats an amount in Rwandan francs. |

These functions are public because they are reusable by other packages and SQL queries. They do not modify database records. Overloading allows routines to share a name when their parameter lists distinguish them. Oracle selects the appropriate version based on the number and types of arguments. Two versions with the same single NUMBER parameter type cannot be distinguished by type alone. The course-code version of seats_left delegates to the ID version to avoid repeating calculations.

## 7. Phase 3 – REGISTRAR_PKG

### Public interface

| Routine | Purpose |
|---|---|
| enroll_student (course ID) | Validates and creates an enrollment. |
| enroll_student (course code) | Resolves the course code and delegates to the ID version. |
| record_score | Validates, rounds and stores a score and grade. |
| recalculate_gpa | Calculates and updates GPA when appropriate. |
| print_session_summary | Displays counters and session start time. |
| reset_session | Resets session counters. |

### Private elements and justification

| Element | Reason for keeping private |
|---|---|
| can_enroll | Internal validation should be controlled through the public enrollment procedure. |
| log_action | Prevents callers from bypassing normal workflows to create arbitrary log entries through the helper. |
| Successful enrollment counter | Protects the accuracy of session statistics. |
| Rejected enrollment counter | Tracks unsuccessful requests without external modification. |
| Scores saved counter | Tracks completed score operations internally. |
| Scores rejected counter | Tracks invalid score requests internally. |
| GPA updates counter | Tracks actual GPA changes internally. |
| Session start time | Preserves the time recorded during initialization. |
| Current semester | Supplies consistent semester information for enrollment messages. |

The validation function checks student existence, active status, course existence, duplicate enrollment, course capacity and GPA requirements in that order. Public procedures return informative messages through OUT parameters, while logging is handled internally. Initialization records the session start time and loads the semester. The package maintains statistics in session memory instead of creating an additional table for counters.

## 8. Phase 4 – REPORT_PKG

| Public routine | Purpose |
|---|---|
| tuition_for_student | Calculates tuition from active enrolled credits. |
| tuition_for_credits | Multiplies credits by the shared tuition constant. |
| student_transcript | Displays course information, grades, GPA, credits and tuition. |
| course_report | Displays course capacity and grade distribution by department or for all departments. |

The student transcript uses a cursor FOR loop. The course report uses an explicit outer cursor and a parameterized inner cursor. Tuition_for_student calls tuition_for_credits to reuse the tuition calculation. Reports use the utility package for letter grades, available seats and currency formatting.

### Tuition baseline verification

| Student ID | Baseline (RWF) | Package result (RWF) |
|---|---:|---:|
| 1001 | 2,100,000 | 2,100,000 |
| 1002 | 1,500,000 | 1,500,000 |
| 1003 | 1,500,000 | 1,500,000 |
| 1004 | 1,350,000 | 1,350,000 |
| 1005 | 1,500,000 | 1,500,000 |
| 1006 | 1,650,000 | 1,650,000 |
| 1007 | 1,500,000 | 1,500,000 |
| 1008 | 1,350,000 | 1,350,000 |
| 1009 | 1,500,000 | 1,500,000 |
| 1010 | 1,050,000 | 1,050,000 |

All ten tuition results matched the baseline. All ten Computer Science course grade distributions also matched the baseline. The transcript for Alice Johnson (1001) displayed 14 active credits, GPA 3.80 and tuition of RWF 2,100,000.

## 9. Package dependencies

| Package | Other packages required |
|---|---|
| REG_CONSTANTS_PKG | None |
| REG_UTIL_PKG | REG_CONSTANTS_PKG |
| REGISTRAR_PKG | REG_CONSTANTS_PKG, REG_UTIL_PKG |
| REPORT_PKG | REG_CONSTANTS_PKG, REG_UTIL_PKG |

```mermaid
graph TD
  U[REG_UTIL_PKG] --> C[REG_CONSTANTS_PKG]
  R[REGISTRAR_PKG] --> U
  R --> C
  P[REPORT_PKG] --> U
  P --> C
```

Arrows point toward dependencies. The utility package also appeared as a self-reference in USER_DEPENDENCIES. This arrangement centralizes rules and allows shared functions to be reused by the registrar and report packages.

## 10. Phase 5 – Integration testing

The test prepared temporary conditions by suspending student 1049 and reducing course 115 capacity to three. It then exercised the public routines and verified that rollback restored the original records.

| Test | Actual result | Status |
|---|---|---|
| P1 | Enrolled: Jack Anderson in CS202 (Fall 2024) | PASS |
| P2 | Rejected: ALREADY ENROLLED | PASS |
| P3 | Rejected: GPA TOO LOW | PASS |
| P4 | Rejected: STUDENT NOT ACTIVE | PASS |
| P5 | Rejected: COURSE FULL | PASS |
| P6 | Rejected: COURSE NOT FOUND | PASS |
| P7 | Both seats_left versions returned 14 | PASS |
| P8 | Score saved: 87.5 (B) | PASS |
| P9 | Rejected: INVALID SCORE; existing score remained 80 | PASS |
| P10 | GPA changed from 2.80 to 3.05 | PASS |
| P11 | Tuition: RWF 2,100,000 and RWF 1,500,000 | PASS |
| P12 | Counters: 1 enrolled, 5 rejected, 1 score saved, 1 score rejected, 1 GPA updated | PASS |
| P13 | All five counters reset to zero | PASS |
| P14 | PLS-00302: component CAN_ENROLL must be declared | PASS |
| P15 | 75 enrollments and zero log rows after rollback | PASS |

**Results: 15 of 15 tests passed.** The intentionally failing private-function call was tested separately. The summary was printed after rollback and before resetting the counters to verify the persistence of package state.

### Transaction verification

| Item | During testing | After rollback |
|---|---:|---:|
| Enrollments | 76 | 75 |
| Log records | 9 | 0 |
| Student 1010 GPA | 3.05 | 2.80 |
| Course 115 capacity | 3 | 35 |

Student 1049 also returned to Active status. The test demonstrated that database records can be restored without automatically resetting the package session counters.

## 11. Package management

| Package | Specification lines | Body lines | Status |
|---|---:|---:|---|
| REG_CONSTANTS_PKG | 38 | — | VALID |
| REG_UTIL_PKG | 36 | 187 | VALID |
| REGISTRAR_PKG | 31 | 518 | VALID |
| REPORT_PKG | 19 | 270 | VALID |
| Total | 124 | 975 | 7 valid objects |

The combined source line count was 1,099. USER_OBJECTS, USER_SOURCE and USER_DEPENDENCIES were used to inspect package status, size and dependencies. Recompiling the registrar package body produced no errors. Dependency checks confirmed that no new package relied on the old standalone routines. Seven standalone procedures and five standalone functions were then dropped. All seven package objects remained VALID and no standalone functions or procedures remained in the schema.

## 12. Required README questions

### Q1. Why does the constants package have no body, and what would need recompilation if tuition changed?

The package contains initialized constants in its specification and has no routines requiring implementation. A body is therefore unnecessary. Changing the tuition rate requires updating the constants specification. Dependent objects may become invalid and require recompilation, particularly the report package that uses the rate. Their source code does not need a separate tuition value changed because they reference the shared constant.

### Q2. When does initialization run, and what happened in the same and a new session?

Initialization normally runs on the first reference to a package in each database session. The first test printed `registrar_pkg loaded for Fall 2024` and recorded a start time. The second call in the same session did not print the loading message again and retained the same time. A new session printed the message again and recorded a new starting time. This demonstrates that each session maintains its own package state.

### Q3. Why did the counters not reset after rollback?

Rollback reverses transactional database changes, not ordinary PL/SQL package variable assignments. In the test the counters remained 1, 5, 1, 1 and 1 after rollback even though enrollment and log records were restored. Calling reset_session subsequently returned all five counters to zero.

### Q4. Why does changing a package body differ from changing its specification?

The specification defines the public interface that calling programs depend on. Changing it can invalidate dependent programs. A body change normally preserves that public interface, so callers do not need recompilation merely because implementation details changed. The registrar body recompilation completed without errors and the package remained VALID.

## 13. Challenges faced

The testing process revealed a stored grade that did not agree with the numerical score in the CS201 transcript. The report was corrected to derive the letter grade using the shared utility function. Another important verification was distinguishing database rollback from package memory: the counters remained unchanged until reset_session was called. Removing standalone routines also required reviewing dependencies first to avoid breaking the new packages. These are observed project issues; personalize this section with the difficulties actually experienced while writing and testing the code.

## 14. Lessons learned

The project demonstrates how specifications expose public interfaces while bodies hide implementation details. Overloading supports multiple ways of calling a routine without duplicating its main logic. Shared constants simplify maintenance, and cursor-based reports allow processing multiple records. Session variables and transactional records behave differently, making testing and explicit transaction control important. Dependency checks help manage database objects safely. Personalize this section to reflect the concepts independently understood during implementation.

## 15. Conclusion

The Registrar Module was reorganized into four packages supporting enrollment, score recording, GPA calculation, tuition and reporting. All fifteen integration tests produced the expected outcomes, the original database records were restored after testing, and the twelve old standalone routines were removed without invalidating the packages. The final database inspection showed seven valid package objects.
