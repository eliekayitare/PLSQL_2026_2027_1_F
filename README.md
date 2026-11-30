# Tactical Intelligence System

A football decision-support system built on **Oracle Database 21c**, **PL/SQL** and **Python**.
It stores historical European match data (source: [football-data.co.uk](https://www.football-data.co.uk/data.php))
and helps coaching staff with:

- match outcome predictions (probabilities, never guarantees),
- player availability, suspension and workload alerts,
- starting XI eligibility enforced by database business rules,
- team form and losing-streak alerts,
- referee and disciplinary statistics,
- a local AI assistant that answers questions through a **read-only** Oracle account.

The main interface will be a **Streamlit** web application connected to Oracle.

> Final project for **INSY 8311 – Database Development with PL/SQL** (2026–2027).
> Student: Elysee Hirwa · Instructor: Elie Kayitare.
> The original proposal is in [`docs/`](docs/).

---

## Technology stack

| Layer | Technology |
|---|---|
| Database | Oracle Database 21c XE, pluggable database `TACTICAL_INTELLIGENCE_SYSTEM` |
| Business logic | SQL, PL/SQL packages, procedures, functions, triggers |
| Data pipeline | Python, pandas, python-oracledb (Thin mode) |
| Machine learning | scikit-learn |
| Visualisation | Plotly, Matplotlib |
| Web application | Streamlit |
| AI assistant | Local language model (planned, Phase 10) |

## Project structure

```text
sql/         Oracle scripts, numbered in execution order (phase0 = environment, phase2 = schema)
sql/tests/   Re-runnable constraint tests (test rows are always rolled back)
database/    Python: Oracle connection layer (connection.py)
etl/         Python: data download, profiling, cleaning, staging
analytics/   Python: analysis and chart helpers
ml/          Python: feature engineering, model training, predictions
ai/          Python: local AI assistant (question -> SQL -> answer)
app/         Streamlit web application (Home.py, pages/, components/, styles/)
tests/       Automated tests
docs/        Proposal, data model and ER diagrams (docs/design), evidence of each phase
data/        Downloaded datasets (not committed)
logs/        Runtime logs (not committed)
```

## Database security design

| Oracle account | Role in the system | Privileges |
|---|---|---|
| `TIS_PDB_ADMIN` | Security administrator of the PDB | Creates and manages accounts only |
| `TACTICAL_ADMIN` | Schema owner: all tables, views, packages | Object-creation privileges, storage quota |
| `TACTICAL_APP` | Streamlit and ETL backend | Log in only; access through approved packages and views (`TIS_APP_ROLE`) |
| `AI_READER` | Local AI assistant | Log in only; `SELECT` on approved `V_AI_*` views (`TIS_AI_READ_ROLE`) |

Proof that the application and AI accounts cannot create, read, modify or drop
the schema owner's tables: [`docs/evidence/phase0/phase0_step08_verify_accounts.txt`](docs/evidence/phase0/phase0_step08_verify_accounts.txt).

## Setup

### 1. Oracle database (run once, in order)

The scripts in [`sql/phase0/`](sql/phase0/) create and configure the PDB and its accounts.
Steps 03–06 run as `SYSDBA`, 07 as `TIS_PDB_ADMIN`, and 08 verifies the result.
Each script records its output in a spool file (see `docs/evidence/phase0/`).

| Script | Purpose |
|---|---|
| `03_create_pdb.sql` | Create the PDB from `PDB$SEED` with its own datafile folder and `TIS_DATA` tablespace |
| `04_open_pdb.sql` | Open it READ WRITE and save its state across restarts |
| `05_fix_restricted_mode.sql` | Resolve a common-user sync violation so the PDB opens unrestricted |
| `06_grant_pdb_admin_privileges.sql` | Give `TIS_PDB_ADMIN` least-privilege account-management rights |
| `07_create_project_accounts.sql` | Create the profile, roles and the three project accounts |
| `08_verify_accounts.sql` | Positive and negative tests for every account |

### 2. Database schema (run as `TACTICAL_ADMIN`, in order)

The design and the explanation of every table are in
[`docs/design/data_model.md`](docs/design/data_model.md).

| Script | Creates | Tests |
|---|---|---|
| `sql/phase2/01_create_match_tables.sql` | Competitions, seasons, teams, name mapping, referees, matches, team stats, odds | `sql/tests/test_match_tables.sql` |
| `sql/phase2/02_create_security_tables.sql` | App roles, actions, permissions, users, login history | `sql/tests/test_security_tables.sql` |
| `sql/phase2/03_create_squad_tables.sql` (+ `03b` fix) | Players, appearances, match events, suspensions, injuries, fitness, scout reports, formations, lineups | `sql/tests/test_squad_tables.sql` |
| `sql/phase2/04_create_rules_audit_pipeline_tables.sql` | Business rules, alerts, audit log, ETL runs/files, rejected records, models, predictions | `sql/tests/test_rules_audit_pipeline_tables.sql` |

Result: 32 tables, 373 named and system constraints, 124 tests passing.

### 3. Python environment (Python 3.14)

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

### 4. Configuration

```powershell
Copy-Item .env.example .env   # then fill in host and passwords
```

`.env` holds passwords and is excluded from Git. The schema owner's password is
deliberately not part of it: Python code never connects as `TACTICAL_ADMIN`.

### 5. Check the connection

```powershell
python -m database.connection
```

Expected: one `[OK]` line for the `app` profile (`TACTICAL_APP`) and one for the `ai` profile (`AI_READER`).

## Progress

| Phase | Status |
|---|---|
| 0 – Oracle administration, PDB and accounts | ✅ Complete |
| 1 – Development environment | ✅ Complete |
| 2 – Database design and ER diagram | ✅ Complete |
| 3 – Data acquisition, cleaning and loading | ⏳ Next (raw data downloaded and profiled) |
| 4 – PL/SQL business rules and custom errors | ☐ |
| 5 – Authentication and access control | ☐ |
| 6 – Triggers and automated processes | ☐ |
| 7 – Audit logging | ☐ |
| 8 – Analytical views and visualisations | ☐ |
| 9 – Predictive analytics | ☐ |
| 10 – Local AI assistant (read-only) | ☐ |
| 11 – Streamlit web application | ☐ |
| 12 – Live business-rule modification | ☐ |
| 13 – Recorded demonstration | ☐ |

## Data source and honesty

Match data comes from football-data.co.uk. No statistic, prediction, chart or audit
record in this project is fabricated: where data is unavailable, the system says so.
