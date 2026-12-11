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

These are taken from the running website using the demo accounts listed above.

### 1. Login and registration
![Login and Register tabs](images/login.png)
*Every user signs in on the Login tab (left). New residents can create their own account on the Register tab (right).*

### 2. Resident: "My air quality" home
![Resident home page with station status cards](images/resident_stations.png)
*The home page for Resident One. Each followed station gets a colour-coded card with its latest PM2.5: Amaravati at 350 (very unhealthy), Visakhapatnam at 120 (unhealthy) and Aya Nagar, Delhi at 43 (good). Below the cards, the resident can search for more stations to follow.*

### 3. Resident: alerts and notifications
![Resident alerts and forecast warnings](images/resident_alert.png)
*The resident's alerts page. The notifications at the top were created automatically by a trigger when two followed stations went over the PM2.5 limit of 60. The forecast warnings below come from the prediction step and flag days where a followed station is expected to stay above the limit.*

### 4. A business rule enforced in the website
![Error shown when following a station twice](images/rule_blocked.png)
*A resident tries to follow station AP001 a second time. The rule lives in PL/SQL, not in the website: the package raises an error and the page simply shows its message, "You already follow this station."*

### 5. Officer: add a reading
![Officer Add reading form](images/officer_add_reading.png)
*Officer One records a PM2.5 of 180 for station AP001. Because 180 is above the limit of 60, saving the reading also opens an alert and notifies everyone who follows that station, all through triggers.*

### 6. Officer: load report (data cleaning)
![Load report with rows read, loaded and rejected](images/officer_load_report.png)
*The load report from the staging and cleaning step. All 230 stations were loaded. Of the 108,035 daily readings, 7,158 were rejected because every pollutant value was empty. Officer notes were also rejected for a stated reason, such as an unknown station, empty text or a missing station id. Rejected rows are kept, never deleted.*

### 7. Admin: audit log
![Audit log of changes](images/admin_audit.png)
*The audit log, filled automatically by triggers. It shows an admin deactivating and reactivating a user, an officer setting station MH006 to OFFLINE, and the PM2.5 limit being changed from 60 to 55 and back. Changed by is the application user who did it, and DB user is the database account that ran it.*

### 8. Admin: forecast
![Forecast run result](images/admin_forecast.png)
*The admin runs the 7-day PM2.5 forecast. Both methods are tested on the same past period, and the 7-day moving average won with an error of 10.119 against 11.262 for the linear trend. 742 forecasts were saved for 106 stations.*

### 9. Insights charts
![Most polluted cities and stations charts](images/insights.png)
*Average PM2.5 by city and by station, highest first. Delhi is the most polluted city at about 110, nearly double the safe limit of 60. Every one of the top 10 stations is in Delhi.*

### 10. Ask the data
![AI answer for average PM2.5 by city](images/ask_the_data.png)
*The question "average pm2.5 by city" in plain English. The AI writes one read-only SELECT on the `v_ai_readings` view, runs it as the read-only `ai` user, and words the answer from the returned rows. The SQL it ran can be opened under the answer.*

### 11. Ask the data: it does not invent answers
![AI reply for a city outside the data](images/ai_out_of_scope.png)
*Asked about Kigali, Rwanda, which is not in the data, the query returns no value, so the AI replies "Data does not answer." instead of making up a number.*

## Notes & limitations

- Dates in the source are ISO `YYYY-MM-DD`; I validate against that format and reject bad dates.
- I never drop bad rows silently; I keep them in `rejected_row` with a reason and summarise them in `v_load_report`.
- Future work: I would like to ingest the 2022-2025 area-level AQI dataset (~235k rows) into a separate regional table through the same staging-then-clean flow.
