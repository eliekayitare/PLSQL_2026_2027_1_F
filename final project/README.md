# EV Charge Watch

**Reliable chargers and fair charging bills**
INSY 8311 Database Development with PL/SQL, final project
Ingabire Urujeni Rena, 20251SEN244

EV Charge Watch is an Oracle PL/SQL system that checks every electric-vehicle
charging session for two things: **did the charger work, and was the driver
billed correctly?** It loads 259,415 real charging sessions from the City of
Palo Alto, enforces eight business rules in PL/SQL, checks every bill
automatically with triggers, answers five analysis questions, predicts demand,
and offers a read-only AI assistant and a small website.

**Demo video:** [add the link after recording]

**Contents:** [Data](#data) · [Questions](#the-five-questions) ·
[Database design](#database-design) · [What the system does](#what-the-system-does) ·
[Findings](#findings) · [Repository contents](#repository-contents) ·
[Requirements](#requirements) · [Building the database](#building-the-database-from-scratch) ·
[Analysis, AI and website](#analysis-ai-and-website) · [Test accounts](#test-accounts) ·
[Running the demo](#running-the-demo) · [Limitations](#limitations-and-next-steps)

---

## Data

|             |                                                                                                                                                                                   |
| ----------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Source      | City of Palo Alto, _Electric Vehicle Charging Station Usage (July 2011 - Dec 2020)_, published on the ORNL OpenEnergy Hub and mirrored on Kaggle                                  |
| Rows        | 259,415 charging sessions (one row per session)                                                                                                                                   |
| Loaded      | 259,268 sessions; 147 rejected and kept in `LOAD_REJECTS` with a reason                                                                                                           |
| Reloading   | the load can be run again at any time: new rows in the file are inserted, changed rows are updated (and their billing check redone), rows already loaded are counted as unchanged |
| Main fields | station, port, start / end time, charging time, energy (kWh), fee (USD), user id                                                                                                  |

The CSV file (`EVChargingStationUsage.csv`, about 60 MB) is not stored in the
repository; it is read by an external table from the server folder `C:\ev_data`.
Download it from Kaggle (search for "Palo Alto EV charging station usage") or the
City of Palo Alto open data portal.

---

## The five questions

Each question has its own view (`v_q1_...` to `v_q5_...` in `09_views.sql`) and chart.

|     | Question                                                                             | View                       |
| --- | ------------------------------------------------------------------------------------ | -------------------------- |
| Q1  | Which site has the highest share of paid sessions with a billing error?              | `v_q1_mismatch_rate`       |
| Q2  | How big is the monthly gap between what was billed and what should have been billed? | `v_q2_billing_gap_monthly` |
| Q3  | Which charger ports are most likely faulty (many sessions under 0.1 kWh)?            | `v_q3_faulty_chargers`     |
| Q4  | At which hours and weekdays is demand highest?                                       | `v_q4_peak_hours`          |
| Q5  | How did usage and idle time change after fees started in August 2017?                | `v_q5_before_after_fees`   |

---

## Database design

Twelve core tables, all constraints named (`pk_`, `fk_`, `uq_`, `ck_`):

![ER diagram of the 12 tables](EV_Charge_Watch_ER_diagram.png)

_Drawn with Oracle SQL Developer Data Modeler from the live schema. P = primary key,
F = foreign key, U = unique, \* = NOT NULL. Solid line = required relationship,
dashed line = optional (the foreign key can be NULL). Each line is labelled with
the relationship and its cardinality._

**Relationships**

| Parent (one)      | Relationship        | Child (many)       | Cardinality                                        |
| ----------------- | ------------------- | ------------------ | -------------------------------------------------- |
| ROLES             | grants              | ROLE_PERMISSIONS   | 1:M                                                |
| ROLES             | has                 | APP_USERS          | 1:M                                                |
| APP_USERS         | charges             | CHARGING_SESSIONS  | 1:M (optional: a session can be anonymous)         |
| APP_USERS         | raises / resolves   | BILLING_DISPUTES   | 1:M each (optional: the system can open a dispute) |
| APP_USERS         | proposes / approves | TARIFFS            | 1:M each (optional)                                |
| APP_USERS         | records             | AUDIT_LOG          | 1:M (optional)                                     |
| SITES             | has                 | CHARGERS           | 1:M                                                |
| SITES             | has                 | TARIFFS            | 1:M (optional: NULL = city-wide tariff)            |
| SITES             | is forecast in      | DEMAND_PREDICTIONS | 1:M                                                |
| SITES             | raises              | CHARGER_ALERTS     | 1:M                                                |
| CHARGERS          | records             | CHARGING_SESSIONS  | 1:M                                                |
| CHARGERS          | raises              | CHARGER_ALERTS     | 1:M (optional: a capacity warning is per site)     |
| TARIFFS           | prices              | CHARGING_SESSIONS  | 1:M (optional)                                     |
| TARIFFS           | used in             | BILLING_CHECKS     | 1:M (optional)                                     |
| CHARGING_SESSIONS | is disputed in      | BILLING_DISPUTES   | 1:M                                                |
| CHARGING_SESSIONS | is checked by       | BILLING_CHECKS     | **1:1** (`session_id` is unique in BILLING_CHECKS) |

| Group                | Tables                                                               |
| -------------------- | -------------------------------------------------------------------- |
| Users and security   | `ROLES`, `ROLE_PERMISSIONS`, `APP_USERS`, `AUDIT_LOG`                |
| Sites and chargers   | `SITES`, `CHARGERS`, `CHARGER_ALERTS`, `DEMAND_PREDICTIONS`          |
| Sessions and billing | `TARIFFS`, `CHARGING_SESSIONS`, `BILLING_CHECKS`, `BILLING_DISPUTES` |

Supporting tables: `LOAD_RUNS` and `LOAD_REJECTS` (the load report and the
rejected rows) and `PREDICTION_EVAL` (the prediction test results).

---

## What the system does

**Users and roles**

| Role             | Can                                                                         |
| ---------------- | --------------------------------------------------------------------------- |
| Driver           | view own sessions, raise a billing dispute                                  |
| Station Operator | record sessions, set charger status                                         |
| Billing Officer  | review disputes, approve refunds, propose tariffs                           |
| Admin            | manage users, approve large tariff changes, run the load and the prediction |

**Business rules** (thresholds in `pkg_rules`, enforced in the packages)

|     | Rule                                                                                                                                                                                     |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| R1  | Energy must be 0 or more and not above the port's max kW x charging hours x 1.1                                                                                                          |
| R2  | A session must end after it starts; charging time cannot exceed plugged-in time                                                                                                          |
| R3  | No session can start on a charger that is OUT_OF_SERVICE                                                                                                                                 |
| R4  | Billed fee = kWh x tariff rate (+ overstay fee after a 30-minute grace period), within 2% and never less than 1 cent; otherwise the session is FLAGGED and a dispute opens automatically |
| R5  | Two sessions cannot overlap on the same charger port                                                                                                                                     |
| R6  | A new tariff cannot overlap the dates of an existing tariff for the same site                                                                                                            |
| R7  | A tariff rise above 25% needs Admin approval                                                                                                                                             |
| R8  | A refund cannot exceed the billed fee, and only a Billing Officer can approve it                                                                                                         |

**Automatic actions (triggers)**

- every new session gets a billing check (`TRG_BILLING_CHECK`) and a status (`TRG_SESSION_STATUS`)
- three zero-kWh sessions in a row raise an alert and set the charger to NEEDS_INSPECTION (`TRG_CHARGER_HEALTH`, a compound trigger)
- site totals are kept up to date (`TRG_SITE_TOTALS`)
- an audit history records who did what and when (`TRG_AUDIT_*`)

**Custom errors** (defined once in `pkg_security`)

| Code                   | Meaning                                                                                                         |
| ---------------------- | --------------------------------------------------------------------------------------------------------------- |
| ORA-20001              | the account is inactive                                                                                         |
| ORA-20002              | the user's role is not allowed to do this                                                                       |
| ORA-20003              | the user does not exist                                                                                         |
| ORA-20004              | an invalid value                                                                                                |
| ORA-20011 to ORA-20018 | a business rule was broken (R1 = 20011, R2 = 20012, R3 = 20013, R5 = 20015, R6 = 20016, R7 = 20017, R8 = 20018) |

Every refused attempt is written to `AUDIT_LOG` as `DENIED`, in an autonomous
transaction, so the record survives the rollback.

---

## Findings

![Q1: share of paid sessions with a billing error, by site](charts/q1_mismatch_by_site.png)

1. **Uncollected overstay fees are the real billing problem.** 7,991 sessions overstayed without being charged, about **$13,669** never billed, while true billing errors were small (overbilled +$484, underbilled about -$935).
2. **Rinconada Library has the highest error rate:** about 21% of its paid sessions, against 7.9% across all sites. Its chargers never applied the overstay fee.
3. **Fees changed driver behaviour:** in the 12 months after fees started (1 Aug 2017), monthly sessions fell 23% (4,455 to 3,431) and average idle time halved (43 to 20 minutes).

**Prediction:** on 2020, the 3-month moving average (MAE 1,005 kWh per site-month) beat the 24-month linear regression (MAE 1,529 kWh), because it adapted faster to the COVID drop.

The tariff itself was reconstructed from the data: free until 1 August 2017,
then a flat $0.23 per kWh, plus an overstay fee of about $1.45 per idle hour
after 30 minutes, discovered by analysis (`05a_overstay_analysis.sql`).

---

## Repository contents

| File                             | Purpose                                                                                                                             |
| -------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `EV_Charge_Watch_Proposal.pdf`   | one-page project proposal                                                                                                           |
| `02_create_tables.sql`           | the 12 core tables with named constraints                                                                                           |
| `03a_directory_as_system.sql`    | directory object for the CSV folder (run as SYSTEM)                                                                                 |
| `03_staging.sql`                 | external table over the CSV, `LOAD_RUNS`, `LOAD_REJECTS`                                                                            |
| `03b_seed_roles_users.sql`       | roles, permissions and five staff users                                                                                             |
| `03c_pkg_rules.sql`              | `pkg_rules`: every rule threshold in one place                                                                                      |
| `04_pkg_load.sql`                | `pkg_load`: loads the CSV in batches (BULK COLLECT, FORALL); a repeat run inserts new rows, updates changed ones and skips the rest |
| `04b_fix_sites_reload.sql`       | one-time reload after the site-grouping fix (not needed on a fresh build)                                                           |
| `05_derive_tariffs.sql`          | tariffs derived from the data                                                                                                       |
| `05a_overstay_analysis.sql`      | analysis that discovered the overstay fee (read-only)                                                                               |
| `05b_overstay_fee.sql`           | overstay fee and the five billing outcomes                                                                                          |
| `06_pkg_security.sql`            | `pkg_security`: role checks, custom errors, refused-attempt log                                                                     |
| `07_pkg_rules_engine.sql`        | `pkg_operator`, `pkg_billing`, `pkg_driver` (rules R1-R8)                                                                           |
| `07_tests.sql`                   | test cases for every rule                                                                                                           |
| `08_triggers.sql`                | the automatic actions and the audit history                                                                                         |
| `08b_backfill_billing.sql`       | one-time billing check of the loaded sessions                                                                                       |
| `08_tests.sql`                   | test cases for the triggers                                                                                                         |
| `09_views.sql`                   | one view per analysis question                                                                                                      |
| `09b_export_views.sql`           | exports the views to `exports/`                                                                                                     |
| `10_prediction.sql`              | `pkg_predict`: demand forecast and capacity warning                                                                                 |
| `11a_ai_user_as_system.sql`      | read-only `AI_READER` account (run as SYSTEM)                                                                                       |
| `11b_ai_views.sql`               | the three views the AI may read, and their export                                                                                   |
| `11c_test_as_ai_reader.sql`      | proves AI_READER can only read those views                                                                                          |
| `11d_ai_driver_sessions.sql`     | session-level view for the assistant, limited by role (driver: own sessions; admin: all)                                            |
| `12_reset_test_data.sql`         | removes test data before a presentation                                                                                             |
| `13_demo_steps.sql`              | the SQL shown in the demo video, one section per demo step                                                                          |
| `EV_Charge_Watch_ER_diagram.png` | entity relationship diagram of the 12 tables                                                                                        |
| `analysis.ipynb`                 | charts and findings for the five questions                                                                                          |
| `ask_data.py`                    | question answering over the AI views (Ollama or Claude)                                                                             |
| `app.py`                         | Streamlit website                                                                                                                   |
| `charts/`, `exports/`            | chart images and exported view data                                                                                                 |

---

## Requirements

- Oracle Database XE 21c (or 12.2+) and SQL Developer
- Python 3.11+ with `pandas`, `matplotlib`, `duckdb`, `streamlit` (and `oracledb` for live mode)
- Ollama with the `qwen2.5-coder` model, for the AI assistant (optional: an Anthropic API key works instead)

---

## Building the database from scratch

**As SYSTEM**

1. Create the folder `C:\ev_data` and copy `EVChargingStationUsage.csv` into it.
2. Run `03a_directory_as_system.sql`.
3. Grant the project schema its privileges:
   ```sql
   GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE SYNONYM,
         CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE MATERIALIZED VIEW TO rena;
   ```

**As the project schema**, in this order:

| Step | Script                                                                                              | Notes                                           |
| ---- | --------------------------------------------------------------------------------------------------- | ----------------------------------------------- |
| 1    | `02_create_tables.sql`                                                                              | drops and recreates the 12 tables               |
| 2    | `03_staging.sql`                                                                                    | the verification query should show 259,415 rows |
| 3    | `03b_seed_roles_users.sql`                                                                          |                                                 |
| 4    | `03c_pkg_rules.sql`                                                                                 |                                                 |
| 5    | `06_pkg_security.sql`                                                                               | must exist before pkg_load is compiled          |
| 6    | `04_pkg_load.sql`, then `EXEC pkg_load.run_load(p_user_id => 1);`                                   | about 1 minute                                  |
| 7    | `05_derive_tariffs.sql`, then `05b_overstay_fee.sql`                                                | `05a` is optional analysis                      |
| 8    | `07_pkg_rules_engine.sql`                                                                           | `07_tests.sql` to test the rules                |
| 9    | `08_triggers.sql`, then `08b_backfill_billing.sql` (once)                                           | `08_tests.sql` to test the triggers             |
| 10   | `09_views.sql`, then `09b_export_views.sql`                                                         | create the `exports` folder first               |
| 11   | `10_prediction.sql`                                                                                 | runs the prediction once                        |
| 12   | `11a_ai_user_as_system.sql` (as SYSTEM), then `11b_ai_views.sql`, then `11d_ai_driver_sessions.sql` | `11c` is run while connected as AI_READER       |

`04b_fix_sites_reload.sql` is only needed on a database loaded with the
earlier version of `pkg_load`; a fresh build groups the sites correctly.

---

## Analysis, AI and website

Create a Python environment in the project folder and install the libraries:

```
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install pandas matplotlib duckdb streamlit oracledb
```

**Analysis:** open `analysis.ipynb` and run all cells. It reads the CSV files
in `exports/`, saves the five charts to `charts/`, prints the findings, and
writes clean copies of the view data to `powerbi_data/` (CSV files that a BI
tool such as Power BI can read; the folder is generated, so it is not committed).

**AI assistant:** install Ollama (ollama.com), then download the model once:

```
ollama pull qwen2.5-coder:3b
```

Ask questions from the terminal:

```
$env:EV_OLLAMA_MODEL="qwen2.5-coder:3b"
.\.venv\Scripts\python.exe ask_data.py "Which month in 2019 had the most revenue at HIGH?"
```

The model writes one SELECT per question on the three AI views; the script
accepts only a read-only query on those views, runs it, and the answer uses
only the rows returned. Questions the views cannot answer get
"I have no data on that."

What the assistant may see depends on who is signed in to the website:
operators and billing officers get the three views of totals; a driver also
gets **their own sessions** only; an admin gets **every driver's sessions**.
The website loads only the rows the role permits before the question is
asked, so the assistant's query cannot reach other rows. With `ANTHROPIC_API_KEY` set, Claude is used instead
of Ollama; with neither, a limited rule-based answerer is used.

**Website:**

```
.\.venv\Scripts\python.exe -m streamlit run app.py
```

Users sign in with an APP_USERS username and the schema's database password,
and can switch user from the sidebar. Pages: Overview, Ask the data, Record a
session (operator), My sessions (driver) and Review disputes (billing officer). The three role pages need the
Oracle password and call the PL/SQL packages; every rule is enforced by
PL/SQL, and the website only shows the package's message.

**Dashboard:** the Overview page of the website is the project dashboard: the
headline numbers, the five charts (Q1-Q5) and the billing results by site.

---

## Test accounts

| Id  | User          | Role            | Used for                                                                        |
| --- | ------------- | --------------- | ------------------------------------------------------------------------------- |
| 1   | admin_main    | ADMIN           | load, prediction, user management                                               |
| 2   | operator_one  | OPERATOR        | recording sessions                                                              |
| 3   | billing_one   | BILLING_OFFICER | refunds and disputes                                                            |
| 4   | billing_two   | BILLING_OFFICER | inactive-account test                                                           |
| 5   | driver_demo   | DRIVER          | disputes and wrong-role test                                                    |
|     | driver_283441 | DRIVER          | a real driver from the data (1,116 sessions), for the website and the assistant |

`12_reset_test_data.sql` removes the sessions, disputes and alerts created by
the test scripts and the website, and reactivates the test accounts, without
touching the loaded data.

---

## Running the demo

1. Run `12_reset_test_data.sql`, so the demo starts from the loaded data only.
2. Start Ollama, then the website (see above).
3. Run the sections of `13_demo_steps.sql` one at a time in SQL Developer
   (F5 on the selected lines): constraints, load report, broken rules,
   roles, triggers, audit history, prediction and the live rule change.
4. Run `12_reset_test_data.sql` again afterwards.

---

## Limitations and next steps

- The data stops in December 2020 and covers one city, so the prediction
  cannot be checked against later years.
- The website's Overview reads the exported views (`exports/`), so its numbers
  change when `09b_export_views.sql` is run again; the role pages are live.
- The AI assistant runs a small local model; complex questions sometimes need
  rephrasing. Every query it writes is checked, so a wrong query can return
  no answer, never wrong rows from another user.
- Next steps: a live feed from the chargers instead of a file, email alerts
  for chargers that need inspection, and a tariff per site.
