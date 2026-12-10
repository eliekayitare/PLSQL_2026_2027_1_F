# Flight Operations Watch

**Automated flight data pipeline | Oracle PL/SQL · Python IMAP · Streamlit**

Student: UWase Quesie · Student ID: 29208
Course: Database Development with PL/SQL · Institution: AUCA  
Live integration evidence: 6 December 2026

## 1. Project overview

A synthetic flight schedule CSV arrives by email approximately every 15 minutes. The system collects new messages automatically, registers each attachment in Oracle, validates and merges the flight data, records rejected rows and exposes operational reporting views. A Streamlit dashboard presents the results. Python is responsible for email hand-off only; flight validation, status, delay rules, and database updates are implemented in Oracle.

The feed is synthetic training data, not actual airline operations. The supplied file layout describes 16 headerless CSV fields, quoted text and UTC clock times. The field names `std_local` and `sta_local` are inherited from the brief; the later feed helper explicitly describes the source clocks as UTC.

![Live dashboard showing daily flight counts and aircraft activity](docs/screenshots/dashboard_overview.png)

## 2. Architecture and automation

```mermaid
flowchart TD
    A["Gmail: new CSV every 15 min"] --> B["Python IMAP: poll every 3 min"]
    B --> C["Shared folder / FLIGHT_DIR"]
    B --> D["INTAKE_API.REGISTER_FILE / FILE_LOG: PENDING"]
    E["DBMS_SCHEDULER: every 3 min"] --> F["PKG_FEED.PROCESS_PENDING"]
    D --> F
    C --> G[EXT_FLIGHTS]
    G --> F
    F --> H[RAW_FLIGHTS]
    H --> I["Validation and MERGE / CLEAN_FLIGHTS"]
    H --> J[FLIGHT_REJECTS]
    I --> K[DELAY_ALERTS and AUDIT_LOG]
    D --> P[PIPELINE_ALERTS on failure]
    I --> L[Oracle reporting views]
    D --> L
    L --> M["Streamlit: refresh every 3 min"]
```

The three-minute intake, scheduler and dashboard intervals are independent. A file may wait for each stage in turn. The dashboard refreshes while a browser session is active. Scheduler history alone does not establish that a particular file loaded: check `FILE_LOG` as well.

## 3. Repository structure

```text
flight_pipeline/
├── intake/intake.py
├── dashboard/app.py
├── sql/
│   ├── 00_dba_setup_example.sql
│   ├── 01_tables.sql
│   ├── 02_external.sql
│   ├── 03_packages.sql
│   ├── 04_triggers.sql
│   ├── 05_scheduler.sql
│   ├── 06_views.sql
│   ├── 07_access.sql
│   ├── 08_enable_job.sql
│   └── install.sql
├── tests/
│   ├── 01_test_pipeline.sql
│   ├── 02_live_evidence.sql
│   ├── flights_demo_01.csv
│   └── flights_demo_02.csv
├── docs/
│   ├── screenshots/
│   ├── data_quality.md
│   ├── testing_evidence.md
├── .env.example
├── .gitignore
├── requirements.txt
└── README.md
```

## 4. Installation and configuration (Windows)

Prerequisites: Oracle Database XE/compatible Oracle 19c+ with a PDB, SQL Developer or SQLcl/SQL*Plus, Python, an authorised Gmail account with app password, and the libraries in `requirements.txt`. The demonstrated environment used `localhost:1521/XEPDB1`. Change the service if your installation uses another PDB.

From PowerShell in the project folder:

```powershell
cd C:\flight_pipeline
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m pip check
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
New-Item -ItemType Directory -Path C:\flight_inbox -Force
```

Fill `.env` locally with the authorised email, app password, matching feed subject or prefix (according to the installed intake script), database service and the two database account passwords. Never commit the completed `.env`. The shared inbox must be on the Oracle server or a shared location visible to both processes; the Oracle service account needs appropriate read/write permissions.

### Oracle deployment (fresh schema only)

As `SYSTEM` connected to XEPDB1, use `sql/00_dba_setup_example.sql` as a guide. Replace example passwords and paths locally. Create `FLIGHT_OWNER`, `FLIGHT_INTAKE`, `FLIGHT_READER`, and Oracle directory `FLIGHT_DIR` mapped to `C:\flight_inbox`. Grant the owner required creation privileges and directory read/write access.

Connect as `FLIGHT_OWNER`, then execute the files below in order using SQL Developer **Run Script (F5)**. Check output after each file. Do not rerun table-creation or directory changes over an existing working installation merely to demonstrate it.

| Script | Purpose |
|---|---|
| `01_tables.sql` | Persistent tables, constraints, lookup values and settings |
| `02_external.sql` | External CSV table and raw source-line capture  |
| `03_packages.sql` | File registration, raw load, cleaning, MERGE and delay functions |
| `04_triggers.sql` | Delay alerts, flight audit and failed-file alerts |
| `05_scheduler.sql` | Creates the three-minute job, initially disabled |
| `06_views.sql` | Eight reporting views |
| `07_access.sql` | Registration wrapper and restricted-user grants |
| `08_enable_job.sql` | Enables scheduler after tests |

Alternatively, run `@sql/install.sql` from the project directory in SQLcl/SQL*Plus, followed by `@sql/07_access.sql`. Enable the job only after setup and tests. `install.sql` is a fresh-install convenience, not a migration script.

### Run the two application processes

Terminal 1 — Gmail intake:

```powershell
cd C:\flight_pipeline
.\.venv\Scripts\python.exe intake\intake.py
```

Terminal 2 — dashboard:

```powershell
cd C:\flight_pipeline
.\.venv\Scripts\python.exe -m py_compile dashboard\app.py
.\.venv\Scripts\python.exe -m streamlit run dashboard\app.py
```

Open `http://localhost:8501`. Leave both processes running, keep Oracle available and the PC awake. SQL Developer does not need to remain open. Do not manually open unread matching feed messages before intake processes them. Retain `.intake_state.json` on the working machine.

## 5. Database design and PL/SQL techniques

| Component | Role |
|---|---|
| `FILE_LOG` | Unique file name and message ID; lifecycle, row counts and errors |
| `EXT_FLIGHTS` | External staging of the 16 CSV fields and source line |
| `RAW_FLIGHTS` | Text-safe staging with source file lineage |
| `CLEAN_FLIGHTS` | Typed, deduplicated flight records |
| `FLIGHT_REJECTS` | Invalid records, reasons and raw/file references |
| `SERVICE_TYPES`, `SETTINGS` | Provisional service labels and configurable delay threshold |
| `DELAY_ALERTS`, `AUDIT_LOG`, `PIPELINE_ALERTS` | Operational alerts and change history |
| `PIPELINE_LOCK` | Serialises processing in the package |

The flight business key is `(schedule_date, flight_number, suffix, origin_airport, destination_airport)`. The dashboard groups by `operation_date`. Blank suffix is stored as `~` internally. The key does not include aircraft registration, because assignments can change.

| PL/SQL's required technique | Implementation |
|---|---|
| Package specification and body | `PKG_FEED`, `INTAKE_API` |
| Procedures and functions | `register_file`, `process_pending`, `load_file`, `clean_file`, `fn_delay_minutes`, `set_delay_threshold` |
| Cursors, BULK COLLECT and FORALL | Raw-load batches of up to 200 rows; cursor-based validation |
| Dynamic SQL | `EXECUTE IMMEDIATE`, dynamic external file location |
| MERGE | Update existing flight identity or insert new record |
| Custom exceptions | Duplicate registration `ORA-20001`; invalid rows `ORA-20010`; other file/threshold checks |
| Triggers | `TRG_DELAY_ALERT`, `TRG_FLIGHT_AUDIT`, `TRG_PIPELINE_ALERT` |
| DBMS_SCHEDULER | `FLIGHT_PIPELINE_JOB` every three minutes |

The corrected package available for this project uses `EXTERNAL MODIFY (LOCATION ...)` in the read query instead of changing the table with `ALTER TABLE`, which would implicitly commit. Confirm the deployed package matches the corrected source; the integration screenshots alone cannot establish the active loader variant or prove rollback isolation.

### Database access

`FLIGHT_OWNER` owns the objects; `FLIGHT_INTAKE` has `EXECUTE` on the narrow `INTAKE_API` wrapper; `FLIGHT_READER` has `SELECT` on the eight dashboard views. The screenshots show these nine object grants. Negative privilege tests were not yet demostred.

## 6. Data quality and business rules

- Blank actual times do not mean cancelled or on time. Delay is `NULL` until gate arrival is recorded.
- `DELAYED` means actual gate arrival exceeds scheduled arrival by more than the configured 15 minutes; completed flights at or below that threshold are `ON_TIME`.
- Partial actuals without gate arrival mean `IN_PROGRESS`; all actuals missing means `NOT_YET_OPERATED` as an evidence-based label, not proof of the actual movement state.
- Malformed rows, invalid dates/times, unknown codes and duplicate keys are recorded with reasons in `FLIGHT_REJECTS`.
- Repeated snapshots update existing flight identities instead of blindly appending them. See [Data-quality decisions](docs/data_quality.md) for assumptions and limitations.

## 7. Dashboard and business questions

| Business question | Oracle view |
|---|---|
| How many flights are scheduled or completed on a date? | `V_FLIGHTS_BY_DATE` |
| What is the distribution of flight statuses? | `V_STATUS_SUMMARY` |
| How many flights did a selected aircraft complete? | `V_FLIGHTS_BY_AIRCRAFT` |
| Which routes have the highest scheduled volume? | `V_BUSIEST_ROUTES` |
| What is on-time performance by service category? | `V_SERVICE_PERFORMANCE` |
| Which individual flight records and ingestion results are available? | `V_FLIGHT_DETAILS`, `V_PIPELINE_HEALTH`, `V_DASHBOARD_SETTINGS` |

![Status distribution and aircraft flight counts](docs/screenshots/dashboard_status_aircraft.png)

*Figure 2. Status counts and aircraft performance on 6 December.*

![Busiest routes and on-time performance by service](docs/screenshots/dashboard_routes_service.png)

*Figure 3. The two additional operational analyses.*

![Flight detail records](docs/screenshots/dashboard_flight_records.png)

*Figure 4. Individual flight information and service breakdown.*

![Pipeline monitoring with four loaded files](docs/screenshots/dashboard_pipeline_health.png)

*Figure 5. Pipeline health at an earlier point in the integration test.*

On the selected 6 December operation date, the displayed results were 51 scheduled, 24 completed (17 on time and 7 delayed), 8 in progress and 19 not yet operated. On-time performance among completed flights was 17/24 = 70.83%. The status distribution uses all scheduled flights as its denominator.

The enhanced dashboard source adds tabbed navigation, additional KPI cards, filters, CSV export and CAT display for ingestion timestamps. These screenshots show the earlier working interface, not verification of the enhanced interface. The feed helper specifies UTC flight clocks; any display of those fields should be labelled accordingly.

## 8. Integration test evidence — 6 December 2026

| Check | Recorded observation |
|---|---|
| First file | 1,136 rows read/loaded, 1,116 cleaned, 20 rejected, 0 stale |
| First-file trigger activity | 95 delay alerts, 2,670 audit entries, 0 pipeline alerts at that time |
| Subsequent duplicate check | No duplicate composite keys; 1,136 unique flights at that observation |
| Scheduler history | Nine runs returned; visible runs succeeded at three-minute intervals |
| Final file status check | Five files `LOADED`, 5,669 cumulative input rows across five snapshots |

![Scheduler job run details](docs/screenshots/scheduler_success.png)

*Figure 6. Scheduler history observed during the live integration.*

![Duplicate check returning zero rows](docs/screenshots/duplicate_validation.png)

*Figure 7. No duplicate composite flight keys at this observation.*

![Final file status summary](docs/screenshots/file_status_summary.png)

*Figure 8. Five successfully loaded files at the final observed check.*

Counts are snapshots from different times. Repeated input rows are not additional unique flights. File `LOADED` means the batch succeeded, not that every row passed validation. See [testing evidence](docs/testing_evidence.md) for read-only queries and outstanding checks.

## 9. Limitations and reproducibility

The local PC must remain awake and the database, intake and dashboard processes available. The project does not infer cancellations from missing actuals or missing flights in a later snapshot. Service labels are assumptions; airport validation is syntactic rather than against an authoritative airport register. Clock-date inference has limits for extreme delays or ambiguous input. The corrected loader's failure isolation, stale-file behavior, duplicate registration exception and negative privilege tests should be confirmed with the final code in an isolated schema.
## Project Demonstration

The video demonstrates automated email retrieval, Oracle PL/SQL
processing, data validation, scheduled execution and dashboard reporting.

[Watch Project Demonstration](29208_quesie_uwase_demonstration.mp4)

## Source material

- Lecturer's *The Automated Flight Data Pipeline – PL/SQL Project*, sections 2–5.
- *Flight Schedule Feed – File Layout* helper, publication dated 1 December 2026.
- Project SQL/Python sources, and actual SQL Developer and Streamlit screenshots from 6 December 2026.
