# Food Safe Watch - A Restaurant Inspection and Risk Tracker

**INSY 8311 Database Development with PL/SQL - Final Project**  
Student: Uwizeye Olga - ID 29586 - Group F  
Instructor: Elie Kayitare  
Database: Oracle 21c XE (pluggable database `XEPDB1`), SQL Developer  
Interface: **Option B** - a PL/SQL package with one procedure per user action, results printed with `DBMS_OUTPUT`

## Problem

Health inspectors visit thousands of restaurants, but it is hard to see which restaurants keep failing, which
ones need a quick re-inspection, and which violations are most common. Customers also cannot easily see how safe
a restaurant is. Food Safe Watch stores real NYC inspection records, works out the grade with PL/SQL rules,
and creates alerts and re-inspection dates for dangerous restaurants.

## Data

NYC DOHMH Restaurant Inspection Results 2017-2021 (Kaggle) - 329,120 rows in total.
Bronx + Staten Island are loaded (42,474 raw rows). See [data/README.md](data/README.md) for the data problems
found and how each one is handled.

## Users and roles

| Role | Can do |
|---|---|
| PUBLIC | View grades, scores and violations only |
| INSPECTOR | Record inspections and violations, schedule re-inspections, confirm and close alerts |
| ADMIN | Add or deactivate users, change score limits, load and clean the data |

An inactive account cannot do anything. Every action checks the role in PL/SQL.

## How to run (in this order)

| Step | Script | Run as | Status |
|---|---|---|---|
| 0 | `sql/00_setup_as_system.sql` - user, privileges, data directory | SYSTEM @ XEPDB1 | done |
| 1 | `sql/01_create_tables.sql` - 16 tables, keys, constraints, starting data | FOODSAFE | done |
| 2 | `sql/02_external_table.sql` - raw CSV as an external table | FOODSAFE | done |
| 3 | `sql/03_pkg_load.sql` - clean load with BULK COLLECT / FORALL, rejects, load report | FOODSAFE | done |
| 4 | `sql/04_pkg_security.sql` - login, active check (rule 1), role check (rule 2), custom exception | FOODSAFE | done |
| 5 | `sql/05_triggers.sql` - grade, alerts, re-inspection, closure review, history | FOODSAFE | done |
| 6 | `sql/06_pkg_app.sql` - Option B: one procedure per user action | FOODSAFE | done |
| 7 | `sql/07_views.sql` - views for the questions and for the AI | FOODSAFE | done |
| 8 | `sql/08_prediction.sql` - two forecasting methods compared, warning alert | FOODSAFE | done |
| 9 | `sql/09a_ai_user_as_system.sql`, `sql/09_ai_views.sql`, `sql/09b_ai_plsql_setup_as_system.sql`, `sql/09c_pkg_ask_as_ai_reader.sql` - Ask your system: the AI (Ollama, called from PL/SQL) reads only the v_ai_ views as the read-only user AI_READER | SYSTEM, FOODSAFE, AI_READER | ready |
| 10 | `sql/10_demo_tests.sql` - one test per rule, good and bad cases | FOODSAFE | to do |
| - | `notebook/analysis.ipynb` - charts, 3 findings | Python | to do |
| - | `docs/report.pdf` - final report | - | to do |

## Database design

| Group | Tables |
|---|---|
| Users and access | `ROLES`, `APP_USERS` |
| Reference | `BOROUGHS`, `CUISINES`, `INSPECTION_TYPES`, `VIOLATION_CODES` |
| Core | `RESTAURANTS`, `INSPECTIONS`, `INSPECTION_VIOLATIONS`, `ALERTS`, `REINSPECTIONS`, `SCORE_LIMITS`, `PREDICTIONS` |
| Control and history | `LOAD_RUNS`, `REJECTED_ROWS`, `AUDIT_HISTORY` |

`SCORE_LIMITS` holds every number the rules use (13 / 27 / 28 / 30 days / 3 critical / 3 fails), so a rule can
be changed with one `UPDATE` and no code change.

## Business rules (all in PL/SQL)

1. Only active users can perform any action.
2. Public users can only view data, never change it.
3. Inspection date cannot be in the future or a placeholder (1900); score cannot be negative. Bad rows are rejected and kept with the reason.
4. The grade (A, B, C) is worked out by one function from the score (0-13 A, 14-27 B, 28+ C), never typed by hand.
5. Score of 28 or more: a trigger creates a High-Risk Alert and sets a re-inspection date within 30 days.
6. 3 or more critical violations in one inspection: a trigger creates a Critical Violation Alert.
7. 3 failed inspections in a row: the restaurant is flagged for Closure Review.
8. Only an inspector or admin can close an alert, and a closing note is required.
9. Every change to an inspection, alert or score limit is saved in a history table (who, what, when).

## Questions the system answers

1. Which boroughs have the most grade C restaurants?
2. Which violations are the most common?
3. Which cuisine types have the highest average score?
4. How many alerts and re-inspections are still open?
5. What will the average inspection score probably be next month?

## Screenshots

Screenshots of each step are in [docs/screenshots](docs/screenshots).
