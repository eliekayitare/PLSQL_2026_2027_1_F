\# University Course Registration System — Database Triggers \& Audit Enforcement



\*\*Author: \[NKINGI Welldone]  

&#x20;ID:\[20251IMA021]  

Course:Database Programming / PL/SQL  



\---



\## 1. Project Overview \& File Structure



This project enforces business rules, data standardization, capacity protection, cascading status updates, maintenance-mode locks, and row-level audit logging on the University Course Registration schema (`STUDENTS`, `COURSES`, `ENROLLMENTS`, `ENROLLMENT\_AUDIT`) using Oracle PL/SQL packages and triggers.



| Order | File | Description |

| :--- | :--- | :--- |

| 0 | `00\_baseline\_check.sql` | Phase 0 baseline queries checking grade mismatches, capacity violations, and name/email formatting issues. |

| 1 | `01\_audit\_schema.sql` | Creates the `ENROLLMENT\_AUDIT` table and sequence/identity structure for tracking `I`, `U`, and `D` changes. |

| 2 | `02\_trg\_support\_pkg.sql` | Shared trigger support package (`trg\_support\_pkg`) defining error code constants (`-20101` to `-20109`), maintenance-mode state, and mutating-table state tracking. |

| 3 | `03\_validation\_triggers.sql` | Row-level validation and normalization triggers (`trg\_students\_validate`, `trg\_enrollments\_before\_insert`, `trg\_enrollments\_score`, `trg\_courses\_protect`). |

| 4 | `04\_audit\_cascade\_triggers.sql` | Audit, cascade, capacity, and maintenance triggers (`trg\_enrollments\_audit`, `trg\_students\_status\_cascade`, `trg\_enrollments\_capacity`, `trg\_enrollments\_maintenance`). |

| 5 | `05\_unit\_tests.sql` | Phase 4 unit tests validating individual trigger behaviors and rollback isolation. |

| 6 | `06\_go\_live\_test.sql` | Phase 5.1 Go-Live integration test suite (`G1`–`G18`) executed within a single transaction ending in `ROLLBACK`. |

| 7 | `07\_trigger\_management.sql` | Phase 5.2 DBA trigger management script (`USER\_TRIGGERS` check, `DISABLE`/`ENABLE` audit test, `USER\_OBJECTS` validity check, and Phase 0 baseline re-verification). |



\---



\## 2. How to Run



1\. Run `00\_baseline\_check.sql` to capture the initial database baseline.

2\. Execute `01\_audit\_schema.sql` and `02\_trg\_support\_pkg.sql` to create the audit table and shared support package.

3\. Compile all triggers by running `03\_validation\_triggers.sql` and `04\_audit\_cascade\_triggers.sql`.

4\. Run `05\_unit\_tests.sql` to verify individual trigger rules.

5\. Run `06\_go\_live\_test.sql` (ensure student `1049` is `'Active'` and `ENROLLMENT\_AUDIT` is clean beforehand) to execute scenarios `G1`–`G18` and verify full transaction rollback.

6\. Run `07\_trigger\_management.sql` to verify trigger enable/disable management, object validity, and post-deployment baseline checks.



\---



\## 3. Trigger \& Business Rule Summary



| Trigger Name | Table | Timing \& Level | Rules Enforced |

| :--- | :--- | :--- | :--- |

| `trg\_students\_validate` | `STUDENTS` | `BEFORE INSERT OR UPDATE` (Row) | \*\*R1:\*\* Trims and applies `INITCAP` to names, lowercases email, validates email format (`@` and `.`), defaults status to `'Active'`, and validates status (`-20101`). |

| `trg\_enrollments\_before\_insert` | `ENROLLMENTS` | `BEFORE INSERT` (Row) | \*\*R2, R3, R11:\*\* Defaults `enrollment\_date` to `SYSDATE` and `status` to `'Active'`; verifies student is `'Active'` (`-20102`); enforces GPA $\\ge 3.0$ for 500-level courses (`-20109`). |

| `trg\_enrollments\_score` | `ENROLLMENTS` | `BEFORE INSERT OR UPDATE OF score, grade` (Row) | \*\*R5, R6:\*\* Validates `score` is between `0` and `100` (`-20104`), rounds score to nearest `0.5`, derives `grade` automatically, and blocks manual grade edits without a score change (`-20105`). |

| `trg\_courses\_protect` | `COURSES` | `BEFORE DELETE` (Row) | \*\*R7:\*\* Prevents deleting a course that has existing enrollment records (`-20106`). |

| `trg\_enrollments\_audit` | `ENROLLMENTS` | `AFTER INSERT OR UPDATE OR DELETE` (Row) | \*\*R9:\*\* Logs every insert (`I`), update (`U`), and delete (`D`) with old/new values, user, and timestamp into `ENROLLMENT\_AUDIT`. |

| `trg\_students\_status\_cascade` | `STUDENTS` | `AFTER UPDATE OF status` (Row) | \*\*R8:\*\* Cascades status changes from `'Active'` to non-active by updating that student's `'Active'` enrollments to `'Dropped'`. |

| `trg\_enrollments\_capacity` | `ENROLLMENTS` / `COURSES` | Compound / Row + Statement | \*\*R4, R10:\*\* Prevents active enrollments from exceeding `max\_students` (`-20103`) and prevents lowering `max\_students` below current active enrollment count (`-20107`) without mutating-table errors. |

| `trg\_enrollments\_maintenance` | `ENROLLMENTS` | `BEFORE INSERT OR UPDATE OR DELETE` (Statement/Row) | \*\*R12:\*\* Blocks DML on `ENROLLMENTS` when `trg\_support\_pkg` maintenance mode is active (`-20108`). |



\---



