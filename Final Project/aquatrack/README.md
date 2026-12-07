# AquaTrack — Rural Water Point Management & Risk Prediction System

**Course:** INSY 8311 — Database Development with PL/SQL (Adventist University of Central Africa)  
**Student:** Munyurangabo Manzi Sonny (`20251SEN186`)  
**Work Branch:** `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` (never push to `main`, never open a pull request)

---

## Overview

AquaTrack is an Oracle PL/SQL and Python Flask application built on genuine Rwanda water-point records from the Water Point Data Exchange (WPdx). All core business rules, role-based access enforcement, auditing, automated alerts, staging-to-clean loading, and prediction storage live inside Oracle PL/SQL packages and triggers.

Key principles:
- **Genuine data only**: real WPdx Rwanda water-point records stored in `data/raw/`, with SHA-256 verification and exact row counts.
- **Clear data provenance**: every record carries `data_origin` (`WPDX_IMPORT`, `APP_SUBMISSION`, or `TEST_DATA`).
- **PL/SQL first**: `AQUATRACK_APP` connects with `EXECUTE` on packages and `SELECT` on views only; `AI_READER` has `SELECT` on read-only `v_ai_*` views only.

---

## Repository Structure

```text
Final Project/
  aquatrack/
    README.md
    CLAUDE.md                     Project build specification
    .gitignore
    .env.example
    requirements.txt
    data/raw/                     Downloaded WPdx Rwanda CSV + CHECKSUMS.txt
    sql/                          00_users_grants.sql through 10_ai_views.sql
    python/
      app/                        Flask web app (blueprints, templates, static)
      loader/                     WPdx download, SHA-256 verification, staging insert
      ml/                         Baseline & logistic regression risk scoring
      assistant/                  Ask INTITI (conversational router, view queries, Ollama, validators)
    notebooks/                    analysis.ipynb (5 questions, charts, 3 findings)
    tests/
      sql/                        Business rule (BR1-BR11) & reconciliation tests
      python/                     pytest route and security tests
      ai_eval/                    Answerable & refusal evaluation sets
    docs/                         ER diagram, data dictionary, decisions, explanations, logs, report
    screenshots/                  Verification screenshots
```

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

3. Edit `.env` with the Oracle host, port, service name, and schema credentials (never commit `.env`).

4. Pull the local assistant model in Ollama:
   ```powershell
   ollama pull llama3.2:3b
   ```

---

## Database Setup Order (Oracle SQL Developer)

Run each script in `sql/` top-to-bottom using **Run Script (F5)**:

1. `sql/00_users_grants.sql` (run as a privileged DBA user in `FREEPDB1`)
2. `sql/01_tables.sql` through `sql/10_ai_views.sql` (run in order as `AQUATRACK`)

---

## Running Loader, ML Scoring, Tests, and Web App

From `C:\Users\manzi\PLSQL_2026_2027_1_F\Final Project` with `.venv` active:

```powershell
# 1. Stage genuine WPdx Rwanda CSV into STG_WPDX_RAW (batches of 1,000)
.\.venv\Scripts\python.exe aquatrack\python\loader\stage.py --run-load

# 2. Train models, log test metrics, and store predictions via pkg_predict
.\.venv\Scripts\python.exe aquatrack\python\ml\train_and_score.py

# 3. Run Python unit & route tests
.\.venv\Scripts\python.exe -m pytest aquatrack\tests\python -v

# 4. Run Flask web application (from Final Project/aquatrack/)
cd aquatrack
..\.venv\Scripts\python.exe -m flask --app python.app run
```

Open `http://127.0.0.1:5000` in your browser.

---

## AI Assistance Disclosure

AI coding and conversational-assistant tools were used to support development of AquaTrack (scaffolding, PL/SQL debugging, test generation, documentation drafting, and the read-only Ask INTITI assistant powered by fixed `v_ai_*` view queries and local Ollama phrasing). Every schema object, PL/SQL package, trigger, Python workflow, and test result was reviewed and verified by the student; full session details are recorded in [docs/AI_USAGE_LOG.md](docs/AI_USAGE_LOG.md).

---

## Git Safety

- Always verify `git branch --show-current` prints `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`.
- A `.git/hooks/pre-push` guard blocks pushes from `main`.
- Always push explicitly:
  ```powershell
  git push origin 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project
  ```
