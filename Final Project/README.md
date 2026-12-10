# India Air Quality Monitoring & Alert System

My final project: a database system I built with **Oracle PL/SQL** that turns real Indian air-quality data into alerts, insights, predictions, and plain-language answers for three kinds of users.

- **Course:** INSY 8311 — Database Development with PL/SQL
- **Student:** HIRWA KAYIHURA Kevin · 29019
- **Branch:** `29019_hirwa_kayihura_kevin_finalproject`

## Demo video

A ~5-minute walkthrough (code first in SQL Developer, then the website) is included in this repository:

**▶ [Watch the demo video](video/29019_Hirwa_Kayihura_Kevin_Final%20Project%20Demo.mp4)** (`video/29019_Hirwa_Kayihura_Kevin_Final Project Demo.mp4`)

## Problem & users

Air pollution in India is dangerous but hard for ordinary people to act on, so I built a system that serves three roles:

- **Resident** — follows monitoring stations and receives alerts and forecast warnings.
- **Officer** — adds daily readings, closes alerts, flags offline stations.
- **Admin** — manages users, thresholds, runs the forecast, and reviews the audit history.

I put every business rule in **PL/SQL inside Oracle**. My Streamlit website calls the PL/SQL packages, and a local Ollama AI answers questions by reading read-only views.

## Business rules (all enforced in PL/SQL)

1. **Alerting** — a reading with PM2.5 above the daily limit (60) automatically opens an alert and notifies the station's followers; only one open alert per station at a time.
2. **Inactive accounts** — an inactive account cannot perform any action (`ORA-20001`).
3. **Adding readings** — only officers and admins can add readings; residents are blocked (`ORA-20002`).
4. **Thresholds** — only admins can change a threshold, and the value must be greater than zero (`ORA-20002` / `ORA-20014`).
5. **Subscriptions** — a resident can follow at most 5 stations and cannot follow the same station twice (`ORA-20005` / `ORA-20006`).
6. **Closing alerts** — only officers can close an alert, and a reason is required (`ORA-20002` / `ORA-20009`).
7. **Offline stations** — a station with no reading for 7 days is flagged OFFLINE; a new reading reactivates it.

Because I put the checks in the database, every rule holds whether it is called from my website **or** directly in SQL Developer.

## Data

I use real daily readings from fixed monitoring stations across India (CPCB / Kaggle): **108,035 raw daily readings** from **230 stations** (100,877 kept after cleaning), plus **free-text officer notes** (unstructured). I load the raw files through external **staging** tables and clean them in PL/SQL.

## Tech stack

Oracle 21c XE · PL/SQL · Python 3.13 · Streamlit · pandas / numpy / matplotlib · oracledb (thin) · Ollama (`qwen2.5:7b`) for the AI.

## Repository structure

```
sql/        01–16 build scripts (users, tables, loaders, rules, triggers, views, grants, tests, notes)
            demo_seed.sql — populates alerts/notifications/audit for the demo
app/        Streamlit site + data layer (config, db, insights, forecast, ai, pages_*)
notebooks/  analysis_and_prediction.ipynb — charts, forecast comparison, sample AI questions
data/       stations.csv, station_day.csv, station_notes.txt
images/     ER diagram + website screenshots used in this README
video/      the demo video (mp4)
report.docx the project report (in the root — open in Word, export to PDF)
```

## Prerequisites

- Oracle 21c XE running (`OracleServiceXE` + the TNS listener), pluggable DB `XEPDB1`.
- Python 3.13 with a virtual environment.
- Ollama installed with the `qwen2.5:7b` model pulled, serving on `http://localhost:11434`.
- A short, space-free staging folder the Oracle service can read: **`C:\original_air_quality_data`**.

## Setup

**1. Stage the data files.** Copy `data\stations.csv`, `data\station_day.csv`, and `data\station_notes.txt` into **`C:\original_air_quality_data`** (Oracle's external tables read from there).

**2. Create the database objects.** In Oracle, run the `sql/` scripts in order:
- `01_system_setup.sql` as **`SYSTEM`** (creates users `owner` / `app` / `ai` and the `data_dir` directory).
- `02`–`16` as **`owner`**, in numeric order.
- During the run, execute the loaders:
  ```sql
  begin pkg_load.run_all; commit; end;   -- after 08_load.sql
  begin pkg_note.run_all; commit; end;   -- after 16_notes.sql
  ```
- `15_rule_tests.sql` should print **R1–R7 PASS**.

**3. Python environment.**
```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r all_requirements_needed.txt
```

**4. Configure `.env`** in the project root:
```
DB_DSN=localhost:1521/XEPDB1
OWNER_USER=owner
OWNER_PASSWORD=<your password>
APP_USER=app
APP_PASSWORD=<your password>
AI_USER=ai
AI_PASSWORD=<your password>
OLLAMA_URL=http://localhost:11434
OLLAMA_MODEL=qwen2.5:7b
```



**5. (Optional) Seed demo data.** To populate example alerts, notifications, and audit history for a demo, run `sql/demo_seed.sql` as `owner`. It follows stations, adds a reading above the limit, and changes a threshold using the real packages, so the alert, notification, and audit tables are no longer empty.

## Running the website

```powershell
.\.venv\Scripts\python -m streamlit run app/app.py
```
Open http://localhost:8501 and log in.

## Demo accounts

| Email | Role |
|---|---|
| `admin@aq.demo` | Admin |
| `officer1@aq.demo`, `officer2@aq.demo` | Officer |
| `resident1@aq.demo`, `resident2@aq.demo`, `resident3@aq.demo` | Resident |

_All demo accounts share the password **`AUCA2026`**. New residents can self-register from the login page._

## Using the AI ("Ask the data")

I built this so you can type a plain English question (e.g. *"average PM2.5 by city"*). My system generates one SQL `SELECT`, runs three safety checks, executes it as the read-only `ai` user, and words the answer from the returned rows only, so it can never change data and never invents facts.

## Screenshots

Screenshots live in the `images/` folder. Start the website (`streamlit run app/app.py`, open `http://localhost:8501`) and, for the role-based shots, run `sql/demo_seed.sql` first so there is example data to show. All demo logins use the password **`AUCA2026`**. Save each PNG in `images/` with the exact name shown and it renders below.

### 1. Login and registration
![The login screen, where every user signs in and new residents can self-register on the Register tab.](images/login.png)
*Where:* open `http://localhost:8501` while logged out — capture the **Login / Register** tabs.

### 2. Resident — "My air quality" home
![The resident home page showing colour-coded status cards for followed stations and a searchable table to follow new ones.](images/resident_stations.png)
*Where:* log in as `resident1@aq.demo` → sidebar menu **Stations**.

### 3. Resident — alerts and notifications
![The resident alerts page listing the automatic notifications raised when a followed station went over the PM2.5 limit.](images/resident_alert.png)
*Where:* as `resident1@aq.demo` → menu **My alerts** (the seeded notifications appear here).

### 4. A business rule enforced in the website
![A PL/SQL business rule surfaced in the UI: a resident cannot follow the same station twice, so the attempt is rejected with a clear error.](images/rule_blocked.png)
*Where:* as `resident1@aq.demo` → **Stations** → pick a station you already follow and press **Follow** again → capture the red error message.

### 5. Officer — add a reading (auto-opens an alert)
![The officer Add reading form; entering a PM2.5 above the limit of 60 automatically opens an alert and notifies the station's followers.](images/officer_add_reading.png)
*Where:* log in as `officer1@aq.demo` → menu **Add reading** (type a PM2.5 like 180 before the shot to show a value that will trigger an alert).

### 6. Officer — load report (data cleaning)
![The load report showing how many raw rows were read, kept, and rejected with the reason, which demonstrates the cleaning done in PL/SQL.](images/officer_load_report.png)
*Where:* as `officer1@aq.demo` → menu **Load report**.

### 7. Admin — audit log (who changed what, when)
![The admin audit log, written automatically by triggers whenever a threshold, status, user, alert, or reading changes.](images/admin_audit.png)
*Where:* log in as `admin@aq.demo` → menu **Audit log**.

### 8. Admin — forecast (two-method prediction)
![The admin forecast page after a run, reporting how many forecasts were stored and which method won (moving average vs linear trend).](images/admin_forecast.png)
*Where:* as `admin@aq.demo` → menu **Forecast** → press **Run forecast** → capture the result message.

### 9. Insights charts
![The insights page with the analytical charts answering the project's business questions.](images/insights.png)
*Where:* any logged-in user → menu **Insights**.

### 10. Ask the data (question → SQL → answer)
![The AI assistant turning a plain-English question into one read-only SQL SELECT and wording the answer from the returned rows.](images/ask_the_data.png)
*Where:* any logged-in user → menu **Ask the data** → type e.g. *"average PM2.5 by city"*.

### 11. Ask the data — it will not invent an answer
![The AI asked about data the system does not hold (a city outside India): it finds no matching rows and says it cannot answer instead of making something up.](images/ai_out_of_scope.png)
*Where:* menu **Ask the data** → ask for something not in the data, e.g. *"average PM2.5 in Paris"* → capture the "no data / cannot answer" reply.

## Notes & limitations

- Dates in the source are ISO `YYYY-MM-DD`; I validate against that format and reject bad dates.
- I never drop bad rows silently; I keep them in `rejected_row` with a reason and summarise them in `v_load_report`.
- Future work: I would like to ingest the 2022-2025 area-level AQI dataset (~235k rows) into a separate regional table through the same staging-then-clean flow.
