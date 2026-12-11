# Final Project: Driving School Management System (DSMS)

Names: Nyakare Shania

Student ID: 29700

Branch: 29700_Nyakare_Shania_finalproject

Course: Database Development with PL/SQL (INSY 8311)


## Overview

This repository contains the database scripts for the Driving School Management System (DSMS) capstone project. It manages learner enrollments, tuition installments, vehicle compliance, practical driving lessons, mock exams, and road-test eligibility gates in Oracle PL/SQL. It also loads 122,400 real public records from the UK Driver and Vehicle Standards Agency (DVSA) via bulk ETL to calibrate a candidate pass-probability model, and exposes PII-masked analytical views through a read-only `AI_READER` role and a pure PL/SQL natural-language query assistant (`pkg_dsms_ai_assistant`).

## Prerequisites

- Oracle Database 21c XE (`XEPDB1`) with schemas `DSMS_DEV` (owner) and `AI_READER` (least-privilege read-only user).
- Oracle SQL Developer or VS Code with the Oracle SQL Developer extension.
- UK DVSA Practical Car Driving Test Pass Rates dataset staged and loaded through scripts `02` and `03`.

## How to Run

Run each script as `DSMS_DEV` on `XEPDB1` using Run Script (`F5`), in this order.

| Order | Script | Phase |
| ----- | ------ | ----- |
| 1 | `sql/01_tables.sql` | Schema & Constraints |
| 2 | `sql/02_staging_etl.sql` | Staging Tables & `PKG_ETL` |
| 3 | `sql/03_load_dvsa_data.sql` | Bulk Load 122,400 UK DVSA Rows |
| 4 | `sql/04_seed_dsms_data.sql` | Operational Kigali DSMS Seed Data |
| 5 | `sql/05_triggers.sql` | Business-Rule & Audit Triggers |
| 6 | `sql/06_packages.sql` | Operations, Prediction & Reporting Packages |
| 7 | `sql/07_views_security_ai.sql` | Masked Views, `AI_READER` Grants & AI Assistant |
| 8 | `sql/08_testing_demo.sql` | End-to-End Integration & Business Gate Tests |
| 9 | `sql/09_ai_security_check.sql` | Least-Privilege `AI_READER` Verification |

### Running the Streamlit Web Portal

1. Install Python dependencies: `pip install streamlit oracledb`
2. Launch the portal from the project root: `python -m streamlit run app.py` (opens at `http://localhost:8501`)

Notes:

- `sql/08_testing_demo.sql` cleans its own demo records at the top of the script, so it can be re-run safely with `F5`.
- `README.md` is documentation only and should not be executed in SQL Developer.

## What Each Script Does

| Script | What it does |
| ------ | ------------ |
| `01_tables.sql` | Creates the 15 core operational, analytical, audit, and alert tables with primary keys, foreign keys, and check constraints. |
| `02_staging_etl.sql` | Creates `STG_DVSA_RAW` and `REJECTED_ROWS` along with `PKG_ETL` using `BULK COLLECT` and `FORALL`. |
| `03_load_dvsa_data.sql` | Stages and loads 122,400 clean UK DVSA rows into `HIST_GOV_DRIVING_TESTS` and quarantines 5 dirty test rows into `REJECTED_ROWS`. |
| `04_seed_dsms_data.sql` | Seeds app users, instructors, course packages, students, enrollments, payments, fleet vehicles, lessons, mock tests, and road tests. |
| `05_triggers.sql` | Compiles six triggers enforcing vehicle validity, double-booking prevention, hour rollups, remedial hours, road-test gates, and `AUDIT_LOG` tracking. |
| `06_packages.sql` | Implements `PKG_DSMS_OPERATIONS`, `PKG_DSMS_PREDICTION` (DVSA-calibrated pass probability), and `PKG_DSMS_REPORTS` (`DBMS_OUTPUT` dashboard). |
| `07_views_security_ai.sql` | Creates four PII-masked analytical views, grants least-privilege `SELECT`/`EXECUTE` access to `AI_READER`, and builds `PKG_DSMS_AI_ASSISTANT`. |
| `08_testing_demo.sql` | Verifies custom exceptions (`ORA-20002`, `ORA-20004`, `ORA-20011`), lesson hour rollups, `+4` remedial hours, pass predictions, and AI queries. |
| `09_ai_security_check.sql` | Confirms `AI_READER` object privileges in `USER_TAB_PRIVS` and runs natural-language queries against the masked views. |

## Rules and Triggers

| Trigger | Table | Timing and level | Events | Rule Enforced |
| ------- | ----- | ---------------- | ------ | ------------- |
| `trg_audit_enrollments` | `ENROLLMENTS` | `AFTER`, row | `INSERT` or `UPDATE` or `DELETE` | Logs old/new enrollment values and `USER` into `AUDIT_LOG`. |
| `trg_payments_sync_and_audit` | `PAYMENTS` | `AFTER`, row | `INSERT` | Blocks overpayment (`-20005`), updates `AMOUNT_PAID`/`TUITION_BALANCE`, and logs to `AUDIT_LOG`. |
| `trg_lessons_compound` | `LESSONS` | Compound (`BEFORE` row / `AFTER` stmt) | `INSERT` or `UPDATE` | Blocks unavailable/expired cars (`-20001` to `-20003`), blocks double-booking (`-20004`), and adds completed hours to `ENROLLMENTS`. |
| `trg_mock_test_remedial` | `MOCK_TESTS` | Compound (`AFTER` row / `AFTER` stmt) | `INSERT` | Adds `+4` `REQUIRED_HOURS` and logs a `REMEDIAL_HOURS` alert after 2 failed mock tests. |
| `trg_road_test_eligibility` | `ROAD_TESTS` | `BEFORE`, row | `INSERT` | Blocks booking unless required hours are met (`-20010`), balance is `0` (`-20011`), and a mock test is passed (`-20012`). |
| `trg_vehicle_maint_alert` | `VEHICLE_MAINTENANCE_LOGS` | `AFTER`, row | `INSERT` | Sets `VEHICLES.STATUS = 'NEEDS_REPAIR'` and inserts a `CRITICAL` `VEHICLE_REPAIR` alert on repair issues. |

## Packages: Public and Private Elements

| Package | Public Elements | Private Elements | Why |
| ------- | --------------- | ---------------- | --- |
| `pkg_etl` | `load_dvsa_staging` | Validation & quarantine helpers | Bulk-loads valid DVSA rows via `FORALL` and isolates malformed rows in `REJECTED_ROWS`. |
| `pkg_dsms_operations` | `register_and_enroll_student`, `record_tuition_payment`, `schedule_practical_lesson`, `complete_practical_lesson`, `record_mock_test`, `book_road_test`, `scan_vehicle_compliance` | Cursor & transaction checks | Centralizes operational workflows and enforces `COMMIT`/`ROLLBACK` boundaries. |
| `pkg_dsms_prediction` | `predict_student_pass_prob`, `score_all_active_candidates` | `get_age_group` | Maps learner age to UK DVSA cohorts (`17-20`, `21-25`, `26-35`, `36-50`, `51+`) and computes weighted pass probabilities. |
| `pkg_dsms_reports` | `print_executive_dashboard` | Internal formatting queries | Outputs enrollment, revenue, UK DVSA benchmark, and risk rankings via `DBMS_OUTPUT`. |
| `pkg_dsms_ai_assistant` | `ask_dsms` | Intent keyword routing | Translates natural-language prompts into read-only queries over PII-masked views. |

## Design Decisions

| Decision | Why |
| -------- | --- |
| Compound triggers on `LESSONS` and `MOCK_TESTS` | Querying `MOCK_TESTS` or updating parent rollups inside a row-level trigger triggers `ORA-04091` (mutating table); `AFTER STATEMENT` avoids it cleanly. |
| `BULK COLLECT` + `FORALL` in `PKG_ETL` | Processes 122,400 UK DVSA records in memory batches rather than slow row-by-row SQL context switches. |
| PII-masked views for `AI_READER` | Allows analytical and natural-language queries without exposing `STUDENTS.NATIONAL_ID` or `APP_USERS.PASSWORD_HASH`. |
| Pure PL/SQL + `DBMS_OUTPUT` architecture | Keeps all business rules, reporting, and AI query execution inside Oracle Database without external web dependencies. |

## Results

| Check | Result |
| ----- | ------ |
| DVSA Bulk ETL (`03_load_dvsa_data.sql`) | `122,400` clean rows loaded into `HIST_GOV_DRIVING_TESTS`; `5` malformed rows quarantined in `REJECTED_ROWS`. |
| Trigger & Gate Verification (`08_testing_demo.sql`) | Blocked expired insurance (`ORA-20002`), double-booking (`ORA-20004`), and unpaid road test (`ORA-20011`); auto-added `+4` remedial hours on 2 mock fails. |
| Pass Prediction & Dashboard (`06_packages.sql`) | Ranked all 8 active learners across `LOW_RISK`, `MODERATE_RISK`, and `HIGH_RISK` tiers calibrated against the 47.63% DVSA baseline. |
| Security & AI Check (`09_ai_security_check.sql`) | Verified `AI_READER` holds only 8 read-only/execute privileges on approved views and `PKG_DSMS_AI_ASSISTANT`. |

## Lessons Learned

Using compound triggers with `AFTER EACH ROW` collection and `AFTER STATEMENT` aggregation resolves `ORA-04091` mutating-table errors while keeping business rules enforced directly at the database layer. Combining `BULK COLLECT` and `FORALL` with a quarantine table also ensures high-volume public datasets load fast without letting dirty rows corrupt analytics.

## Challenges Faced

The main challenge was hitting `ORA-04091` when `trg_mock_test_remedial` counted prior failed attempts on `MOCK_TESTS` inside an `AFTER INSERT` row trigger. Refactoring it into a compound trigger solved the mutating-table error, and adding a reset block at the top of `08_testing_demo.sql` made the demonstration script repeatable without unique-constraint or schedule-conflict errors.