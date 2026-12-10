# WaterLossGuard


**Non-Revenue Water & Leak-Risk Monitor**  
INSY 8311 — Database Development with PL/SQL  
**Student:** Umwali Karima Belyse (ID 28963)  
**Interface:** Option B — PL/SQL package interface (no website)  
**Database:** Oracle 21c XE, schema `WATERLOSS_GUARD`

I built WaterLossGuard for my INSY 8311 final project. I started with a real,
messy municipal water-meter file and wanted to see whether I could turn it into
something a water utility could actually use: a database that cleans the data,
calculates non-revenue water, raises alerts, supports field inspections,
forecasts risk and lets an analyst ask questions in plain English.

Because the assignment gave me two interface options, I chose **Option B**. I
did not build a website. Instead, I wrote a PL/SQL package with one procedure per
action, and I run those procedures from VS Code / SQL*Plus. The output is
formatted with `DBMS_OUTPUT`. That kept the project focused on the database,
which is the part I wanted to demonstrate.

## What I built

I built one system that:

- loads 3,000 real meters × 84 months into a raw staging table — 252,000
  rows,
- cleans and aggregates those rows with a PL/SQL ETL package into 2,604
  zone-period records,
- keeps every rejected row with a reason — 48,479 rejected rows,
- enforces three roles, blocks inactive accounts and implements 12 business
  rules,
- uses seven triggers for calculations, alerts, inspection synchronisation
  and immutable audit history,
- produces two independent forecasts per zone (`MOVING_AVG_3` and
  `LINEAR_REGRESSION`) and back-tests them with MAE / weighted MAPE,
- turns risky predictions into `FORECAST_RISK` alerts automatically,
- answers plain-English questions through a read-only assistant that can
  only read eight `VW_*` views in a `READ ONLY` transaction.

## A first look at the interface

![SQL*Plus role checks](docs/charts/09_demo_console.png)

This is the first screen I show in the demo. I connect to the
`WATERLOSS_GUARD` schema and call the access-check procedures for the admin,
analyst and field officer. There is no website and no server — the user only
calls procedures, and `DBMS_OUTPUT` prints the report.

## Contents

- [How I set it up](#how-i-set-it-up)
- [The data I used](#the-data-i-used)
- [How I designed the database](#how-i-designed-the-database)
- [How I loaded and cleaned the data](#how-i-loaded-and-cleaned-the-data)
- [How I handled security](#how-i-handled-security)
- [The rules I put in the database](#the-rules-i-put-in-the-database)
- [What happens automatically](#what-happens-automatically)
- [How I forecast loss](#how-i-forecast-loss)
- [The read-only AI assistant](#the-read-only-ai-assistant)
- [The five questions I answered](#the-five-questions-i-answered)
- [What I found](#what-i-found)
- [Verification](#verification)
- [What was hard and what I learned](#what-was-hard-and-what-i-learned)
- [Repository layout](#repository-layout)
- [Requirement checklist](#requirement-checklist)
- [Troubleshooting](#troubleshooting)
- [Limitations](#limitations)

---

## How I set it up

### What I needed first

- Oracle Database 21c XE on `localhost:1521/XEPDB1`
- SQL*Plus (`sqlplus`), or the full path
  `C:\app\BELYSE\product\21c\dbhomeXE\bin\sqlplus.exe`
- Python 3.10+ with these packages:

```bash
python -m pip install oracledb matplotlib pillow requests reportlab pypdf
```

I did not use pandas; the scripts rely on those packages only.

- The real `AguaH.csv` file (47 MB) from the Kaggle municipal water-meter
  dataset. I included it at `sql/data/AguaH.csv`, so the loader finds it
  automatically. I can also pass `--csv "C:\path\to\AguaH.csv"` to use a
  different copy.

### Creating the schema

I created the Oracle user once, as `SYSTEM`:

```sql
sqlplus system/your_system_password@localhost:1521/XEPDB1 @sql/00_create_user.sql
```

If `WATERLOSS_GUARD` already exists, this step can be skipped. The script only
creates the user and grants the object privileges the project needs.

### Building everything

From the project root in the VS Code terminal, I run:

```bash
sqlplus "WATERLOSS_GUARD/My_Password@localhost:1521/XEPDB1" @sql/run_all.sql
```

`run_all.sql` is my one-command rebuild. It:

1. drops the old project objects,
2. creates the 13 tables and 8 views,
3. seeds 3 roles, 5 users, 7 parameters and 85 periods,
4. compiles all four packages,
5. creates the 7 triggers,
6. runs `scripts/load_staging.py` to fill `STG_AGUAH_RAW` with 252,000 rows,
7. runs the PL/SQL ETL,
8. runs the Option B demo (ETL report, KPIs, alerts, inspections, forecasts,
   answers, security proofs),
9. runs `sql/11_verify.sql`,
10. writes the complete console transcript to `docs/demo_output.txt`.

This script is destructive: it drops and recreates the project objects. I do
not run it during the short live demo; I use it only when I want a clean rebuild.

### Generating the charts, data dictionary and report

```bash
python scripts/charts.py
python scripts/render_console.py
python scripts/data_dictionary.py
python scripts/make_report.py
```

The outputs are:

- `docs/charts/*.png` — analytical charts and console screenshots
- `docs/findings.md` — live findings
- `docs/answers.md` — the five proposal questions with charts
- `docs/data_dictionary.md` — generated from Oracle metadata
- `docs/WaterLossGuard_Report.pdf` — the short final report

### Asking the system

With Ollama installed and a model pulled:

```bash
ollama pull llama3.2
ollama serve
python scripts/ask_system.py --question "Which zones have the highest water loss?"
```

Without Ollama, I use the labelled offline evidence mode:

```bash
python scripts/ask_system.py --offline --question "How many rows were loaded or rejected?"
```

Other useful options:

```bash
python scripts/ask_system.py --list-views
python scripts/ask_system.py --show-sql --question "Show the 2016-01 forecast risk"
```

### Manual step-by-step alternative

If `HOST` is not available in the SQL client, I run the loader separately:

```bash
python scripts/load_staging.py --meters 3000 --batch BATCH_AGUAH_3000 --replace
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/00_drop_all.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/01_schema.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/02_seed.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/03_views.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/04_core_pkg.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/05_etl_pkg.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/06_triggers.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/07_forecast_pkg.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/08_app_pkg.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/09_run_etl.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/10_demo.sql
sqlplus "WATERLOSS_GUARD/my_password@localhost:1521/XEPDB1" @sql/11_verify.sql
```

For the short live demo, I use `docs/demo_script.md`. It has the 14-step
checklist, the exact commands and what I say after each step.

---

## The data I used

| Fact | Value |
|---|---:|
| Meter rows in `AguaH.csv` | 178,597 |
| Monthly columns per meter | 84 (2009-01 to 2015-12) |
| Blank readings in the full file | 1,309,971 |
| Zero readings in the full file | 815,803 |
| Exact duplicate rows in the full file | 15,310 |
| Meters I sampled | 3,000 |
| Raw staging rows I loaded | 252,000 |
| Duplicate copies I injected | 258 meter rows (8.6%, matching the real file) |

The file is wide: one row per meter and 84 monthly reading columns. The Python
loader unpivots it into `STG_AGUAH_RAW` — one row per meter-month — and does no
cleaning. I wanted every validation decision to happen later in PL/SQL so the
rules are visible, testable and auditable.

The public file has no geography, so a **zone** is the combination of the real
tariff code (`TU`) and use code (`USO2013`), for example `COMERCIAL_IRM` or
`DOMESTICO_BAJA_H1`. I document this as a derived zone, not a real municipal
boundary.

The dataset also has no metered supply. I estimate it as:

```text
supplied_vol = billed_vol + (missing_readings + zero_readings) × average_valid_reading
```

That makes the loss an **estimate of apparent loss** — physical leakage plus
metering and reading error — not a measured supply figure. The README, report
and charts all say this explicitly.

---

## How I designed the database

`WATERLOSS_GUARD` contains 13 related tables:

| Table | Purpose |
|---|---|
| `SYS_ROLES` | 3 application roles |
| `SYS_USERS` | 5 accounts, including one inactive account |
| `SYS_PARAMETERS` | Configurable thresholds and data-quality limits |
| `WATER_ZONES` | Zones derived from real `TU` × `USO2013` combinations |
| `REPORTING_PERIODS` | 85 monthly periods (2009-01 to 2016-01) |
| `WATER_RECORDS` | One aggregated NRW record per zone-period |
| `LEAK_ALERTS` | HIGH_LOSS, SUDDEN_DROP and FORECAST_RISK alerts |
| `FIELD_INSPECTIONS` | Field visits and outcomes |
| `FORECAST_RUNS` | Two methods per zone and target period |
| `STG_AGUAH_RAW` | Raw one-row-per-meter-month staging |
| `ETL_BATCHES` | One header per ETL run |
| `ETL_REJECTED_ROWS` | Quarantine: every rejected row and its reason |
| `AUDIT_LOG` | Append-only who/what/when history |

The full generated data dictionary — every column type, nullability, default,
primary key, foreign key and check constraint — is in
[`docs/data_dictionary.md`](docs/data_dictionary.md).

The main relationships are:

```text
SYS_ROLES 1──* SYS_USERS
WATER_ZONES 1──* WATER_RECORDS *──1 REPORTING_PERIODS
WATER_ZONES 1──* LEAK_ALERTS    *──1 REPORTING_PERIODS
WATER_RECORDS 1──* LEAK_ALERTS (ON DELETE SET NULL)
LEAK_ALERTS 1──* FIELD_INSPECTIONS
WATER_ZONES 1──* FORECAST_RUNS  *──1 REPORTING_PERIODS
SYS_USERS 1──* ETL_BATCHES
```

I also created eight read-only views to keep reporting separate from the base
tables:

`VW_ZONE_PERIOD_LOSS`, `VW_ZONE_KPIS`, `VW_ACTIVE_ALERTS`,
`VW_FORECAST_COMPARISON`, `VW_ETL_BATCH_SUMMARY`, `VW_REJECTION_REASONS`,
`VW_MONTHLY_OVERVIEW`, `VW_ALERT_SUMMARY`.

---

## How I loaded and cleaned the data

`WLG_ETL_PKG` is where most of the PL/SQL work happens. I used every required
construct on purpose:

| Construct | Where I used it |
|---|---|
| Explicit cursor | `run_batch` cursor over pending `STG_AGUAH_RAW` rows |
| `BULK COLLECT` | fetches staging rows in batches |
| `FORALL` | bulk inserts into `ETL_REJECTED_ROWS` |
| `MERGE` | idempotent upsert into `WATER_RECORDS` |
| Package | `WLG_CORE_PKG`, `WLG_ETL_PKG`, `WLG_FORECAST_PKG`, `WLG_APP_PKG` |
| Procedures / functions | role gate, report procedures, forecast functions, `get_param` |
| Triggers | 7 triggers |
| Custom exceptions | `ORA-20001` to `ORA-20007` |
| Immutable history | `AUDIT_LOG` + `trg_audit_immutable` |

The ETL result:

| Metric | Value |
|---|---:|
| Rows read | 252,000 |
| Rows loaded | 203,521 (80.76%) |
| Rows rejected | 48,479 (19.24%) |
| Zone-period records | 2,604 |
| Main rejection reasons | DUPLICATE 29,904; MISSING_READING 18,575 |

![ETL load and reject report](docs/charts/10_demo_etl.png)

This is the report I show after the ETL. The number I care about most is not
only the 203,521 loaded rows; it is the **48,479 rejected rows**. I keep every
rejected row in `ETL_REJECTED_ROWS` with its batch, row hash, meter attributes,
period, raw reading and reason. Silently dropping bad rows would make the loss
numbers look better than they are.

![ETL quality chart](docs/charts/07_etl_quality.png)

The chart version of the same result makes the 80.76% / 19.24% split easier to
see. If a batch fails, the package rolls back the partial DML and marks the
batch `FAILED` in a clean transaction, so half-loaded data is never committed.

---

## How I handled security

I used three roles and five accounts:

| Role | Allowed actions |
|---|---|
| `ADMIN` | ETL, user list, alerts, inspections, forecasts, all reports |
| `ANALYST` | KPIs, trends, forecasts, proposal answers |
| `FIELD_OFFICER` | Active alerts, start/complete inspection, dismiss alert |

| Username | Role | Status |
|---|---|---|
| `field.ops1` | FIELD_OFFICER | ACTIVE |
| `analyst.nrw` | ANALYST | ACTIVE |
| `inactive.user` | FIELD_OFFICER | **INACTIVE** |
| `field.ops2` | FIELD_OFFICER | ACTIVE |
| `belyse.admin` | ADMIN | ACTIVE |

Every public procedure starts with `wlg_core_pkg.assert_access`. It checks that
the account exists, is `ACTIVE`, and has one of the allowed roles. The demo
proves:

- `inactive.user` is blocked with `ORA-20001`,
- `field.ops1` cannot run the ETL (`ORA-20002`),
- `analyst.nrw` cannot complete an inspection (`ORA-20002`),
- negative volume and `supplied < billed` are rejected (`ORA-20004`),
- `UPDATE audit_log` is rejected (`ORA-20005`).

![Security and business-rule proof](docs/charts/15_demo_security.png)

This is the security/business-rule screenshot from my live session. All four
lines are expected: the point is that the bad actions **fail**. The script runs
the failing actions and then rolls back, so the database is not changed.

---

## The rules I put in the database

| # | Rule | Implementation |
|---|---|---|
| BR1 | Inactive or unknown account cannot act | `WLG_CORE_PKG.assert_access`, `ORA-20001` |
| BR1 | Role must be allowed for the action | `assert_access`, `ORA-20002` |
| BR2 | Volumes required, non-negative, supplied ≥ billed | `trg_wrec_calc`, `ORA-20004` |
| BR3 | Reporting period must exist and be in range | `WLG_CORE_PKG.assert_period`, `ORA-20003` |
| BR4 | Loss % above zone threshold → HIGH_LOSS alert | `trg_wrec_alerts` |
| BR5 | Sudden billed-volume drop → SUDDEN_DROP alert | `trg_wrec_alerts` |
| BR6 | Audit log cannot be updated or deleted | `trg_audit_immutable`, `ORA-20005` |
| BR7 | Duplicate raw rows rejected | `WLG_ETL_PKG`, `DUPLICATE` |
| BR8 | Missing/blank readings rejected | `WLG_ETL_PKG`, `MISSING_READING` |
| BR9 | Risky prediction → FORECAST_RISK alert | `trg_forecast_alert` |
| BR10 | Inspection completion resolves alert; dismissal needs a reason | `trg_inspection_sync`, `ORA-20006` |
| BR11 | Invalid state / missing parameter rejected | `ORA-20006`, `ORA-20007` |

The thresholds are stored in `SYS_PARAMETERS`, not hard-coded in the interface:
`HIGH_LOSS_PCT_THRESHOLD`, `SUDDEN_DROP_PCT_THRESHOLD`,
`FORECAST_WARNING_PCT`, `FORECAST_HIGH_RISK_PCT`, `MIN_VALID_READING`,
`MAX_VALID_READING` and `MIN_PERIODS_FOR_FORECAST`.

---

## What happens automatically

| Trigger | Automatic action |
|---|---|
| `trg_wrec_calc` | Calculates `loss_vol` and `loss_pct`, validates volumes |
| `trg_wrec_alerts` | Creates HIGH_LOSS and SUDDEN_DROP alerts |
| `trg_inspection_sync` | Moves the alert to IN_PROGRESS / RESOLVED |
| `trg_forecast_alert` | Creates a FORECAST_RISK alert for WARNING/HIGH_RISK |
| `trg_alert_audit` | Writes every alert insert/update/delete to `AUDIT_LOG` |
| `trg_inspection_audit` | Writes every inspection change to `AUDIT_LOG` |
| `trg_audit_immutable` | Blocks UPDATE and DELETE on `AUDIT_LOG` |

The audit trail currently contains **1,090 events**. I demonstrate the immutable
history by attempting an update; it fails with `ORA-20005`, which proves the
history is append-only.

One of my favourite live demonstrations is a single update:

```sql
UPDATE water_records
SET billed_vol = 300,
    loss_pct   = loss_pct
WHERE record_id = 193;
```

The BEFORE trigger recalculates the loss to 39.71%. The AFTER trigger sees that
this is above the zone threshold and creates a CRITICAL `HIGH_LOSS` alert. The
alert audit trigger writes the history row. One update causes three automatic
actions: calculation, alerting and history. I roll it back after showing it.

The inspection trigger is shown with the existing completed inspections: when an
inspection is completed, its alert is moved to `RESOLVED` automatically.

---

## How I forecast loss

`WLG_FORECAST_PKG` scores every zone with at least eight complete periods:

1. **`MOVING_AVG_3`** — average of the last three loss observations.
2. **`LINEAR_REGRESSION`** — least-squares line over the last 12 points,
   extrapolated one period.

I back-test both methods on the last three periods using:

- **MAE** — mean absolute error in loss percentage points.
- **Weighted MAPE** — `sum(|actual - forecast|) / sum(|actual|) × 100`.
  It is labelled weighted because several zones have near-zero measured loss;
  MAE is the primary comparison.

Results for the 3,000-meter sample:

| Method | Zones | Avg MAE | Avg weighted MAPE | HIGH_RISK rows |
|---|---:|---:|---:|---:|
| `MOVING_AVG_3` | 31 | **2.97** | 60.74% | 3 |
| `LINEAR_REGRESSION` | 31 | 3.75 | 65.62% | 2 |

![Forecast comparison report](docs/charts/12_demo_forecast.png)

This is the forecast report from my session. It compares the two methods for the
riskiest zones and shows the predicted loss and risk flag.

For the next period (`2016-01`):

| Zone | Method | Predicted loss | Risk |
|---|---|---:|---|
| `COMERCIAL_IRM` | both | 33.33% | HIGH_RISK |
| `DOMESTICO_BAJA_H1` | both | 22.22% | HIGH_RISK |
| `COMERCIAL_H3` | moving average | 21.43% | HIGH_RISK |
| `COMERCIAL_CU` | regression | 19.70% | WARNING |
| `COMERCIAL_H3` | regression | 16.89% | WARNING |
| `COMERCIAL_MX` | moving average | 16.21% | WARNING |

![Forecast comparison chart](docs/charts/05_forecast_comparison.png)

![Forecast error chart](docs/charts/06_forecast_error_comparison.png)

The forecast is **used by the system**: `trg_forecast_alert` converts
WARNING/HIGH_RISK predictions into `FORECAST_RISK` alerts, which appear in
`vw_active_alerts` and in the field officer's queue.

---

## The read-only AI assistant

`scripts/ask_system.py` is the natural-language layer. It is read-only **by
construction**:

- It has a fixed whitelist of eight `VW_*` views.
- It never accepts or executes user SQL.
- It runs `SET TRANSACTION READ ONLY` before any query.
- It uses canned `SELECT` statements with bind variables.
- It passes only those rows to Ollama.
- If Ollama is unavailable, it prints a labelled deterministic evidence
  summary, so the read-only path can still be demonstrated offline.

The allowed views are:

```text
VW_ZONE_PERIOD_LOSS
VW_ZONE_KPIS
VW_ACTIVE_ALERTS
VW_FORECAST_COMPARISON
VW_ETL_BATCH_SUMMARY
VW_REJECTION_REASONS
VW_MONTHLY_OVERVIEW
VW_ALERT_SUMMARY
```

![Read-only AI assistant](docs/charts/17_ai_offline.png)

This is the offline evidence mode I use for the demo. It is fast and
deterministic, and it still uses only the retrieved rows. The assistant also
runs the same PL/SQL role gate as the Option B interface
(`wlg_core_pkg.assert_access`) for an ACTIVE ANALYST or ADMIN account before
reading.

A notebook wrapper for the same read-only code is included at
`notebooks/ask_system.ipynb`.

I can use a different application account with:

```bash
python scripts/ask_system.py --username analyst.nrw --question "..."
```

On this laptop, Windows Application Control blocks the native `oracledb` DLLs.
I added `scripts/db.py` and `scripts/sqlplus_db.py` so the read-only AI, charts
and report can still run through SQL*Plus. The bulk CSV loader still needs a
working `python-oracledb`; the existing database can be used without reloading.

---

## The five questions I answered

The full answers, tables and charts are in
[`docs/answers.md`](docs/answers.md). Here is the short version.

### Q1. Which zones have the highest loss volume and percentage?

![Top zones by average loss](docs/charts/01_top_zones_avg_loss.png)

`COMERCIAL_IRM` has the highest average loss (38.89%, maximum 66.67%).
`COMERCIAL_H3` in 2014-07 has the largest single-period volume (3,773.33 m³,
35.71%). A short target list is more useful than a network-wide campaign.

![KPI report and worst-zone trend](docs/charts/11_demo_kpis.png)

This is the KPI report I run next: the top 10 zones by average loss and the
worst-zone trend. It is the screen that turns the chart into a short list of
zones an operations team can actually inspect.

### Q2. Where and when do alerts occur most?

![Alerts by type and severity](docs/charts/04_alerts_by_type_severity.png)

There are 1,075 alerts: 886 HIGH_LOSS, 184 SUDDEN_DROP and 5 FORECAST_RISK.
`COMERCIAL_EQ` and `DOMESTICO_BAJA_MX` have the most HIGH_LOSS alerts (74 each).
HIGH_LOSS alerts fall from 160 in 2009 to 48 in 2015.

### Q3. How do supply, consumption and loss compare?

![Monthly volume and loss](docs/charts/02_monthly_loss_trend.png)

Overall estimated loss is 14.67%. Monthly loss falls from 22.03% in 2009-01 to
8.50% in 2015-12 (the low is 7.78% in 2015-10). Zone averages range from 38.89%
down to below 5%.

### Q4. How many rows were loaded and rejected?

252,000 rows were read, 203,521 loaded (80.76%) and 48,479 rejected. The top
reasons are DUPLICATE (29,904) and MISSING_READING (18,575). The live report is
shown earlier in the ETL section.

### Q5. What does the forecast say, and who is at risk?

`MOVING_AVG_3` has MAE 2.97, versus 3.75 for regression. Both methods flag
`COMERCIAL_IRM` (33.33%) and `DOMESTICO_BAJA_H1` (22.22%) as HIGH_RISK for
2016-01.

![Proposal answers Q1-Q2](docs/charts/13_demo_answers.png)

![Proposal answers Q4-Q5](docs/charts/14_demo_answers2.png)

These are the live `show_answers` screenshots. I keep them in the README so the
answers can be seen without running the whole demo again.

---

## What I found

The full generated findings are in [`docs/findings.md`](docs/findings.md).
Three things stood out.

1. **Losses are concentrated.** `COMERCIAL_IRM` averages 38.89% loss, and
   `COMERCIAL_H3` loses 3,773.33 m³ in a single month. A short target list is
   more effective than a network-wide campaign.
2. **Data quality drives apparent loss.** 8.36% of observed meter-months are
   missing and 6.04% read zero; 19.24% of staging rows are rejected. High-loss
   zones should be checked for meter or reading faults before assuming physical
   leakage.
3. **The two models agree on the riskiest zones.** The moving average has the
   lower MAE (2.97 vs 3.75), and both methods flag `COMERCIAL_IRM` and
   `DOMESTICO_BAJA_H1` as HIGH_RISK. The trigger turns that into actionable
   `FORECAST_RISK` alerts.

![Top zone trends](docs/charts/03_top_zone_trends.png)

![Data quality by zone](docs/charts/08_data_quality.png)

These two charts are the ones I use when I explain the findings: the first shows
that a few zones stay high over time, and the second shows that missing and zero
readings are not evenly spread across the network.

---

## Verification

`sql/11_verify.sql` checks object status, row counts, ETL quality, top zones,
top loss records, alerts, forecasts, audit events and data-quality percentages.
The current results are:

| Metric | Value |
|---|---:|
| Tables / views / packages / triggers | 13 / 8 / 4 / 7 |
| Invalid objects | 0 |
| Staging rows | 252,000 |
| Clean zone-period records | 2,604 |
| Rejected rows | 48,479 |
| Alerts | 1,075 |
| Inspections | 2 |
| Forecast rows | 62 |
| Audit events | 1,090 |

![Current verification counts](docs/charts/16_verify_counts.png)

This is the count screenshot from the live database. All objects compile
`VALID`. The security and business-rule tests print `BR1 PASS`, `BR2 PASS`,
`BR6 PASS` and the expected `ORA-2000x` messages.

`docs/demo_output.txt` is a saved transcript from an earlier full demo run. The
table above reflects the current live database, which may be one demo cycle
newer.

---

## What was hard and what I learned

The ETL was the part that took me the longest. The CSV is wide and messy, and I
had to decide what “clean” means: a blank reading is not the same as a zero
reading, duplicate meter rows are not the same as two meters, and a missing
reading affects the supply estimate. Keeping every rejected row forced me to be
honest about those decisions.

The trigger and audit layer was the most satisfying part. Once the rules were in
the database, I could change a zone threshold live and see the alert behaviour
change without recompiling anything. That made the database feel like the system,
not just a place to store data.

The AI part taught me that “read-only” has to be designed, not just promised. I
used a view whitelist, canned queries, a PL/SQL role gate and a read-only
transaction. The offline mode is also useful because it makes the demo
repeatable even when Ollama is slow or missing.

---

## Submission folder layout

Everything in this folder is part of my submission:

```text
28963_umwali_karima_belyse_finalproject/
├── README.md
├── notebooks/
│   └── ask_system.ipynb         notebook deliverable for the read-only AI
├── sql/
│   ├── data/
│   │   └── AguaH.csv           real raw data file (47 MB)
│   ├── 00_create_user.sql      optional DBA bootstrap
│   ├── 00_drop_all.sql         drops project objects
│   ├── 01_schema.sql           13 tables, PK/FK/unique/check constraints
│   ├── 02_seed.sql             3 roles, 5 users, 7 parameters, 85 periods
│   ├── 03_views.sql            8 read-only VW_* views
│   ├── 04_core_pkg.sql         role gate, parameters, audit, exceptions
│   ├── 05_etl_pkg.sql          cursor + BULK COLLECT + FORALL + MERGE ETL
│   ├── 06_triggers.sql         7 automatic-action / audit triggers
│   ├── 07_forecast_pkg.sql     two forecasting methods + back-test
│   ├── 08_app_pkg.sql          Option B interface package
│   ├── 09_run_etl.sql          admin ETL entry point
│   ├── 10_demo.sql             full Option B demonstration
│   ├── 11_verify.sql           post-run verification queries
│   └── run_all.sql             one-command rebuild
├── scripts/
│   ├── db.py                   database import shim (thin mode / fallback)
│   ├── sqlplus_db.py           SQL*Plus fallback adapter for read-only queries
│   ├── capture_readonly.sql    live read-only console capture for screenshots
│   ├── load_staging.py         CSV -> STG_AGUAH_RAW (no cleaning)
│   ├── charts.py               PNG charts + findings.md
│   ├── ask_system.py           read-only AI assistant
│   ├── data_dictionary.py      Oracle metadata -> markdown
│   ├── render_console.py       SQL*Plus / AI transcript -> PNG screenshots
│   └── make_report.py          short report PDF
└── docs/
    ├── answers.md              five proposal questions + charts
    ├── findings.md             generated findings
    ├── data_dictionary.md      generated data dictionary
    ├── demo_script.md          14-step live demo script
    ├── demo_output.txt         full console transcript (earlier full run)
    ├── WaterLossGuard_Report.pdf
    └── charts/                 charts and console screenshots
```

Working material — early SQL drafts, raw screenshot transcripts, the proposal
PDF and Python cache — is kept in a separate `NOT_SUBMIT` folder outside this
submission folder. It is not part of the upload.

Oracle Database and the Python packages are the runtime environment, not
submission files.

---

## Requirement checklist

| Requirement | What I did | Evidence |
|---|---|---|
| ≥10 related tables with PK/FK/constraints | **13 tables** | `sql/01_schema.sql`, `docs/data_dictionary.md` |
| ≥10,000 real public rows | **252,000 staging rows** from 3,000 meters | `docs/demo_output.txt`, `docs/charts/07_etl_quality.png` |
| Cleaned and loaded with PL/SQL | `WLG_ETL_PKG` cursor + BULK COLLECT + FORALL + MERGE | `sql/05_etl_pkg.sql` |
| Rejected rows preserved with reasons | **48,479** rows in `ETL_REJECTED_ROWS`; DUPLICATE / MISSING_READING | `sql/10_demo.sql`, `docs/charts/10_demo_etl.png` |
| Load/reject report | `show_batch_report`, `vw_etl_batch_summary`, `vw_rejection_reasons` | `docs/demo_output.txt`, `docs/charts/10_demo_etl.png` |
| ≥6 business rules with clear errors | **12 rules**, custom exceptions ORA-20001..20007 | `sql/04_core_pkg.sql`, `sql/06_triggers.sql` |
| ≥3 roles, inactive accounts blocked | ADMIN / ANALYST / FIELD_OFFICER; inactive.user blocked | `docs/charts/15_demo_security.png` |
| ≥4 trigger-driven automatic actions | **7 triggers** | `sql/06_triggers.sql` |
| Immutable history / audit | `AUDIT_LOG` + `trg_audit_immutable` (ORA-20005) | `docs/charts/15_demo_security.png` |
| Answer ≥5 proposal questions with charts and ≥3 findings | 5 answers, 8 charts, 3 findings | `docs/answers.md`, `docs/findings.md` |
| Prediction comparing two methods and used in system | MAV vs regression, MAE/WAPE, stored in `FORECAST_RUNS`, FORECAST_RISK trigger | `sql/07_forecast_pkg.sql`, `docs/charts/05_forecast_comparison.png` |
| “Ask your system” AI reads only read-only views, never modifies | Python + Ollama, 8-view whitelist, `SET TRANSACTION READ ONLY` | `scripts/ask_system.py`, `notebooks/ask_system.ipynb`, `docs/charts/17_ai_offline.png` |
| Procedures, functions, cursors, packages, triggers, exceptions, BULK COLLECT + FORALL | all used | `sql/04_core_pkg.sql` to `sql/08_app_pkg.sql` |
| Option B, no website | One procedure per action, DBMS_OUTPUT | `sql/08_app_pkg.sql`, `sql/10_demo.sql` |
| Submission format | `.sql` files, Python scripts + notebook, README with screenshots, report PDF | this folder |

---

## Troubleshooting

**`ORA-01017: invalid username/password`**  
Quote the connect string in PowerShell:

```bash
sqlplus "WATERLOSS_GUARD/YOUR_DB_PASSWORD@localhost:1521/XEPDB1" @sql/run_all.sql
```

Or set the environment variables used by the Python scripts:

```powershell
$env:WLG_DB_USER="WATERLOSS_GUARD"
$env:WLG_DB_PASS="YOUR_DB_PASSWORD"
$env:WLG_DB_DSN="localhost:1521/XEPDB1"
```

**`ORA-00942: table or view does not exist`**  
Run `sql/01_schema.sql` through `sql/03_views.sql` first, or use
`sql/run_all.sql`.

**`SP2-0734` or the `#` in the password is treated as a comment**  
Put the entire connect string in double quotes, as shown above.

**`CSV not found`**  
The CSV is included at `sql\data\AguaH.csv`. If you moved it, pass the real
path:

```bash
python scripts/load_staging.py --csv "C:\path\to\AguaH.csv" --meters 3000 --batch BATCH_AGUAH_3000 --replace
```

**`HOST` command not supported**  
Some VS Code SQL extensions do not support SQL*Plus `HOST`. Run the loader
separately, then run `sql/09_run_etl.sql` and `sql/10_demo.sql`.

**Ollama not found**  
Use `--offline`; the assistant prints a labelled evidence summary. To enable
the LLM path, install Ollama, run `ollama pull llama3.2` and `ollama serve`.

**`pandas` import fails**  
pandas is not required. The loader, charts, report and AI scripts use
`oracledb`, `matplotlib`, `pillow`, `requests` and `reportlab` only.

**`ImportError: DLL load failed while importing thick_impl` /
`arrow_impl`**  
Windows Application Control on this laptop blocks one or more native
`oracledb` DLLs. The project scripts import `scripts/db.py`, which first
registers a no-op thick-mode shim. If the package still cannot load, `db.py`
switches to `scripts/sqlplus_db.py`, a small SQL*Plus adapter used for the
read-only AI, chart and report queries. The bulk CSV loader still needs a
working `python-oracledb`; the existing database can be used without reloading.
Always run the scripts with `python scripts\...`.

**Re-running the ETL says “No PENDING staging rows”**  
That is correct: the batch is already processed. Use `show_batch_report`, or
reload with `--replace` and run the ETL again.

---

## Limitations

- The public dataset has **no geography**, so zones are derived from tariff
  (`TU`) × use (`USO2013`) combinations, not real municipal boundaries.
- The dataset has **no metered supply**, so `supplied_vol` and loss are
  estimates of apparent loss, not measured physical leakage.
- Only 3,000 of 178,597 meters are sampled to keep the project reproducible on
  a laptop; the loader can be run with a larger `--meters` value.
- Ollama may not be installed on the marking machine; the assistant then uses
  the labelled offline evidence mode.
- The project is a database/PL/SQL demonstration; it is not a production
  billing or SCADA system.

---

## Academic note

I built the SQL, PL/SQL, Python, charts and report in this folder for the
INSY 8311 final project. The data comes from the public AguaH water-meter
dataset and the World Bank water indicators referenced in the approved
proposal. The report and README state where values are estimated rather than
measured.
