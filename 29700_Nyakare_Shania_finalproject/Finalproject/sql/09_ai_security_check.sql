# Driving School Management System (DSMS) — INSY 8311 Final Project

**Student:** Nyakare Shania (ID: 29700)  
**Database:** Oracle Database 21c XE (`XEPDB1`) | **Schema:** `DSMS_DEV` (Read-Only AI Role: `AI_READER`)

## Architecture Overview
- **15 Normalized Operational & Analytical Tables (`01_tables.sql`)**: Learners, instructors, course packages, enrollments, tuition payments, fleet vehicles, maintenance logs, practical lessons, mock exams, road tests, alerts, audit logs, pass predictions, and UK DVSA historical benchmarks.
- **High-Volume Bulk ETL (`02_staging_etl.sql`, `03_load_dvsa_data.sql`)**: `PKG_ETL` processes **122,400** UK DVSA Practical Car Driving Test records via `BULK COLLECT` + `FORALL` and quarantines invalid rows into `REJECTED_ROWS`.
- **Business-Rule & Compound Triggers (`05_triggers.sql`)**: Enforces vehicle insurance/inspection validity, prevents instructor/vehicle double-booking, rolls up completed lesson hours, automatically assigns **+4 remedial hours** after 2 failed mock exams via compound trigger (`TRG_MOCK_TEST_REMEDIAL`), enforces 3 road-test eligibility gates, and logs `WHO / WHAT / WHEN` changes to `AUDIT_LOG`.
- **Modular PL/SQL Packages (`06_packages.sql`)**: `PKG_DSMS_OPERATIONS`, `PKG_DSMS_PREDICTION` (calibrated on 122,400 UK DVSA records), and `PKG_DSMS_REPORTS` (`DBMS_OUTPUT` executive dashboard).
- **Least-Privilege Views & PL/SQL AI Interface (`07_views_security_ai.sql`)**: PII-masked analytical views granted read-only to `AI_READER`, paired with `PKG_DSMS_AI_ASSISTANT.ask_dsms`.

## Script Execution Order
1. `sql/01_tables.sql` — Create 15 core tables & constraints
2. `sql/02_staging_etl.sql` — Create staging/quarantine tables & `PKG_ETL`
3. `sql/03_load_dvsa_data.sql` — Stage & clean 122,400 UK DVSA records
4. `sql/04_seed_dsms_data.sql` — Seed Kigali driving school operational data
5. `sql/05_triggers.sql` — Compile 6 business-rule & audit triggers
6. `sql/06_packages.sql` — Compile operations, prediction & reporting packages
7. `sql/07_views_security_ai.sql` — Create PII-masked views, `AI_READER` grants & AI assistant
8. `sql/08_testing_demo.sql` — Run re-runnable end-to-end test & demo suite
9. `sql/09_ai_security_check.sql` — Verify `AI_READER` least-privilege grants