# AquaTrack Rwanda — Rural Water Point Management & Risk Prediction System

**Course:** INSY 8311 — Database Development with PL/SQL (Adventist University of Central Africa)  
**Student:** Munyurangabo Manzi Sonny (`20251SEN186`)  
**Work Branch:** `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` (never push to `main`, never open a pull request)

---

## Overview

AquaTrack Rwanda is an Oracle PL/SQL and Python Flask application built on verified Rwanda water-point records from the Water Point Data Exchange (WPdx). All core business rules, role-based access controls, immutable auditing, automatic alerts, batch staging-to-clean loading, and prediction storage live inside Oracle PL/SQL packages and triggers.

Key principles:
- **Verified data only**: `6,114` genuine WPdx Rwanda records (`data/raw/wpdx_enhanced.csv`, verified by SHA-256 checksum; `6,108` loaded water points + `6` archived pre-1950 rejects; below the 10,000-row cap and within the lecturer-accepted ~8,000-row target). No fabricated repair history or synthetic status entries.
- **Honest missing values**: Missing source attributes (such as `install_year` or `point_name`) display as `Unknown` rather than default values.
- **PL/SQL least privilege**: `AQUATRACK_APP` has `EXECUTE` on PL/SQL packages, `SELECT` on reporting views, and `INSERT, SELECT` on `STG_WPDX_RAW` only; `AI_READER` has `SELECT` exclusively on read-only `v_ai_*` views.

---

## Repository Structure

```text
Final Project/
  aquatrack/
    README.md
    CLEANUP_LOG.md                Production cleanup record of removed files and code
    CLAUDE.md                     Course project guidelines and build checklist
    .gitignore
    .env.example
    requirements.txt
    data/raw/                     Verified WPdx Rwanda CSV + CHECKSUMS.txt
    sql/                          00_users_grants.sql through 10_ai_views.sql
    python/
      app/                        Flask web app (blueprints, templates, static)
      loader/                     WPdx download, SHA-256 verification, staging insert
      ml/                         Baseline & logistic regression risk scoring
      assistant/                  Ask INTITI (conversational router, v_ai_* queries, Ollama, formatter)
    notebooks/                    analysis.ipynb (5 questions, charts, 3 findings)
    tests/
      sql/                        Business rule (BR1–BR11) & reconciliation tests
      python/                     pytest route, ML, dataset, and assistant tests
      ai_eval/                    Answerable (32) & refusal (12) evaluation sets
    docs/                         ER diagram, data dictionary, decisions, explanations, logs, report
    screenshots/                  Verification screenshots
```

---

## Roles & Permissions

1. **CITIZEN**: Views water points, repair priority rankings, and map data; submits new water points (`pkg_points.register_point`) and maintenance requests (`pkg_requests.open_request`) strictly within their assigned district (`ORA-20005` outside district).
2. **TECHNICIAN**: Views district requests and alerts; assigns technicians within their district and closes requests with a mandatory outcome note of at least 10 characters (`ORA-20006` otherwise).
3. **ADMIN**: Full national scope across all 30 districts; creates and activates/deactivates accounts (`pkg_security.create_user`, `set_user_active`), overrides `reported_status_id` with an explicit audit reason (`ORA-20002` for non-admins), inspects the immutable `AUDIT_LOG`, and monitors `LOAD_RUN` / `REJECTED_ROWS` reconciliation.

---

## Grader Login Configuration

Only one documented grader account (`ADMIN`) is seeded by `sql/02_seed_lookups.sql` (zero seeded demo or `TEST_DATA` accounts):

- **Email:** `grader@aquatrack.rw` (configured via `AQUATRACK_GRADER_EMAIL` in `.env`)
- **Role:** `ADMIN` (all districts)
- **Password:** Supplied via the `AQUATRACK_GRADER_PASSWORD` environment variable in `Final Project/aquatrack/.env` (never stored in code or Git).

Additional `CITIZEN`, `TECHNICIAN`, or `ADMIN` accounts can be provisioned after sign-in from **Admin → User Accounts** (`/admin/users`).

---

## Environment Setup (Windows PowerShell)

1. Confirm you are on the work branch and enter `Final Project`:
   ```powershell
   cd C:\Users\manzi\PLSQL_2026_2027_1_F
   git checkout 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project
   git branch --show-current
   cd "Final Project"
   ```

2. Create and activate the virtual environment, install dependencies, and prepare `.env` (using `py -3.11` if installed, or Oracle's bundled CPython `C:\app\manzi\product\26ai\dbhomeFree\python\bin\python.exe`):
   ```powershell
   C:\app\manzi\product\26ai\dbhomeFree\python\bin\python.exe -m venv .venv
   .\.venv\Scripts\Activate.ps1
   cd aquatrack
   pip install -r requirements.txt
   Copy-Item .env.example .env
   ```

3. Edit `aquatrack/.env` with your Oracle connection (`ORACLE_DSN`, `ORACLE_PASSWORD`, `AI_READER_PASSWORD`), `APP_SECRET_KEY`, and `AQUATRACK_GRADER_PASSWORD` (at least 8 characters; never commit `.env`).

4. Pull the local assistant model in Ollama:
   ```powershell
   ollama pull llama3.2:3b
   ```

---

## Database Setup Order (Oracle SQL Developer)

Run each script in `sql/` top-to-bottom using **Run Script (F5)**:

1. `sql/00_users_grants.sql` (run as a privileged DBA user in `FREEPDB1`)
2. `sql/01_tables.sql` through `sql/10_ai_views.sql` (run in order as `AQUATRACK`; when prompted for `&grader_password` in `02_seed_lookups.sql`, enter the same password configured in `.env` `AQUATRACK_GRADER_PASSWORD`).

---

## Running Loader, ML Scoring, Tests, and Web App

From `C:\Users\manzi\PLSQL_2026_2027_1_F\Final Project` with `.venv` active:

```powershell
# 1. Stage verified WPdx Rwanda CSV into STG_WPDX_RAW (batches of 1,000) and run pkg_load
.\.venv\Scripts\python.exe aquatrack\python\loader\stage.py --run-load

# 2. Train models, log test metrics, and store predictions via pkg_predict
.\.venv\Scripts\python.exe aquatrack\python\ml\train_and_score.py

# 3. Run Python unit & route tests
.\.venv\Scripts\python.exe -m pytest aquatrack\tests\python -v --rootdir=aquatrack

# 4. Run live Ask INTITI evaluation against AI_READER views
.\.venv\Scripts\python.exe aquatrack\tests\ai_eval\run_eval.py

# 5. Run Flask web application (from Final Project/aquatrack/)
cd aquatrack
..\.venv\Scripts\python.exe -m flask --app python.app run
```

Open `http://127.0.0.1:5000`.

### Key Web Routes
- `/dashboard`: Verified dataset record count, last refresh timestamp, KPI cards, district and status charts (with legend), top 10 predicted-risk water points, and data source summary.
- `/points` & `/points/<id>`: Searchable/filterable water-point catalog, water-point registration, metadata, alerts, requests, audit history, and admin status updates.
- `/repair-priority` & `/repair-priority/export.csv`: Ranked repair priority list (ordered by open requests, non-functional status, days open, and predicted risk) with District and Source Type filters plus CSV export.
- `/map` & `/api/map-points`: Interactive geographic map of Rwanda water points color-coded by operational status.
- `/requests/new` & `/requests`: Citizen fault reporting and technician assignment/closure board.
- `/ask`: **Ask INTITI** read-only assistant.
- `/admin/users`, `/admin/audit`, `/admin/load`: User provisioning & activation, immutable audit log viewer, and staging load reconciliation report.

---

## Ask INTITI AI Assistant

**Ask INTITI** (`/ask`) answers natural-language questions about Rwanda water points strictly via `AI_READER` against the five read-only `v_ai_*` views using fixed parameterized SQL templates (user text never enters SQL). Questions undergo length (`<= 300` chars) and control-character sanitization, sliding 20 requests/minute session rate limiting, refusal checks for data mutations, PII/passwords/audit internals, prompt overrides, user-supplied SQL, and off-topic queries, plus a numeric grounding post-check on optional local Ollama (`llama3.2:3b`) responses.

---

## AI Assistance Disclosure

AI coding assistants were used to support development and production cleanup of AquaTrack (scaffolding, PL/SQL debugging, test generation, UI refinement, documentation updates, and the read-only Ask INTITI assistant powered by fixed `v_ai_*` view queries and local Ollama phrasing). Every schema object, PL/SQL package, trigger, Python workflow, and verification result was reviewed and executed by the student; full session details are recorded in [docs/AI_USAGE_LOG.md](docs/AI_USAGE_LOG.md).

---

## Git Safety

- Always verify `git branch --show-current` prints `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`.
- A `.git/hooks/pre-push` guard blocks pushes from `main`.
- Always push explicitly:
  ```powershell
  git push origin 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project
  ```
