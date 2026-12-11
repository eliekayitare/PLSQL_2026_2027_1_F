# SokoTrust — E-Commerce Consumer Protection & Compliance Monitoring System

INSY 8311 Database Development with PL/SQL. Final project by UGANJE Lorie Altessa (28820).

SokoTrust monitors **individual online sellers** in Rwanda. It verifies their RDB licence before they can
sell, enforces the complaint deadlines of the Competition and Consumer Protection Law (Law n° 011/2026)
as stated in the project proposal, detects suspicious reviews and late deliveries, keeps immutable
evidence, and calculates a **Trust Score** for every seller. Oracle is the source of truth. Every business
rule is enforced **inside the database** by packages, triggers and constraints, so the rules hold even
when someone bypasses the web application with plain SQL.

![Entity overview](docs/diagrams/sokotrust_erd_overview.png)

## Technology stack

| Layer | Technology |
|---|---|
| Database | Oracle Database 23ai Free (also runs on 19c / 21c) |
| Business logic | PL/SQL: 15 packages, 48 triggers (row, statement, compound), 48 views, 5 DBMS_SCHEDULER jobs |
| Data loading | Python `oracledb` (CSV → staging) + PL/SQL `BULK COLLECT` / `FORALL … SAVE EXCEPTIONS` |
| Web application | Python 3.10+, Streamlit, Plotly |
| AI assistant | Anthropic Claude API (optional) over a read-only Oracle account; offline keyword mode without a key |
| Version control | Git + GitHub |

## Repository structure

```
sokotrust/
├── database/                  Oracle scripts, run in numeric order (run_all.sql does it)
│   ├── 00_create_accounts.sql      (SYSTEM) users SOKOTRUST, SOKO_APP, SOKO_AI + app context
│   ├── 01_tables.sql               27 core tables, named PK/FK/UQ/CK constraints
│   ├── 02_staging_tables.sql       8 staging tables + import_runs / import_rejects
│   ├── 03_seed_reference_data.sql  roles, 30 districts, region map, config, violation types
│   ├── 10_package_specs.sql        all package specifications
│   ├── 11..17_*.sql                package bodies (security, seller, order, payment, complaint,
│   │                               review, trust, compliance, import, report, prediction, officer API)
│   ├── 15_views.sql                app views, Q1–Q6 analytics views, RICA views, AI views
│   ├── 20_triggers.sql             business-rule triggers   21_audit_triggers.sql  audit trail
│   ├── 30_scheduler_jobs.sql       DBMS_SCHEDULER jobs
│   ├── 40_security_grants.sql      least-privilege grants   45_seed_demo_users.sql demo accounts
│   ├── 50_run_import.sql           full Olist import + report + forecast + findings
│   ├── 60/61_*.sql                 live business-rule change and revert
│   ├── 70_direct_sql_demo.sql      plain-SQL bypass attempts (all must fail)
│   └── run_all.sql                 installs everything
├── data/load_staging.py       CSV (or .csv.zip) → STG_* tables
├── tests/                     self-recording test suite (TEST_RESULTS), AI read-only test
├── app/                       Streamlit app (one file per role in dashboards/, look in ui.py and style.css), AI assistant, unit tests
└── docs/                      architecture, rules, data adaptation, Trust Score, prediction,
                               AI, testing, Git, demo guide, report draft, ER diagrams
```

## Quick start

1. **Oracle.** Install Oracle Database 23ai Free, for example with Docker:
   `docker run -d --name oracle23 -p 1521:1521 -e ORACLE_PASSWORD=Admin#2026 gvenzl/oracle-free:23-slim`
2. **Accounts** (as SYSTEM, from the `database` folder):
   `sqlplus system/Admin#2026@localhost:1521/FREEPDB1 @00_create_accounts.sql`
3. **Schema, packages, triggers, jobs, demo users:**
   `sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/FREEPDB1 @run_all.sql`.
   Check that the last queries in `install.log` list **no invalid objects and no errors**.
4. **Data.** Download all Olist files from Kaggle into `data/olist/`, then run
   `pip install -r app/requirements.txt` and `python data/load_staging.py`
5. **Import** (several minutes):
   `sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/FREEPDB1 @50_run_import.sql`, which writes `import_run.log`.
6. **Tests** (from the repository root):
   `sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/FREEPDB1 @tests/00_test_framework.sql`, then
   `@tests/10_run_all_tests.sql`, `@tests/20_test_report.sql`,
   and `sqlplus soko_ai/"SokoAI#2026"@… @tests/30_ai_readonly_test.sql`. Also run `python -m pytest app/tests`.
7. **App:** `streamlit run app/app.py`. Optionally set `ANTHROPIC_API_KEY` to enable natural-language answers in the AI assistant.

Demo logins (password `Demo#2026`): `admin`, `rdb_officer`, `compliance`, `rica_inspector`,
`consumer1`, `consumer2`, `kigali_crafts` (verified seller), `nyamirambo_mart` (licence pending).

## Honesty notes (read before presenting)

* **Simulated data is labelled.** RDB licence data is not public, so each Olist seller gets one test
  licence with `is_simulated = 'Y'`. Simulated RDB numbers start with 9, demo numbers with 1, 2 or 3.
  Olist has no seller-side complaint handling, so acknowledgement and response times of imported
  complaints are simulated (`handling_simulated = 'Y'`). Filing dates, orders, deliveries, payments and
  reviews are real Olist data.
* **Test and analytics results come from your own run.** No test result, import count, finding or
  forecast is pre-filled anywhere. The test suite writes what actually happened into `TEST_RESULTS`,
  and `report_pkg.print_findings` prints the real numbers for the report.
* The exchange rate is a documented assumption (262.70 RWF per BRL, 13 Nov 2026), stored in
  `SYSTEM_CONFIG.BRL_TO_RWF`.

See `docs/` for the full documentation and `docs/09_demo_guide.md` for the 24-step presentation script.
