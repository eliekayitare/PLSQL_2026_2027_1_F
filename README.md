# Cancer Burden and Health Spending Monitor for Africa

**Student:** Leslie Munana · **ID:** 29638 · **Group:** F
**Course:** INSY 8311 Database Development with PL/SQL · **Instructor:** Elie Kayitare
**Branch:** `29638_leslie_munana_finalproject`
**Demo video:** [link to the demo video]
**Report:** [`docs/report.pdf`](docs/report.pdf)

An Oracle 21c and PL/SQL system that shows which African countries lose the most women to breast and cervical cancer, whether things are improving, what is likely by 2030, and how health spending relates to survival. It loads real public data, cleans it in PL/SQL, enforces its rules and access in PL/SQL, reacts with triggers, records its history, and is used through a Streamlit website with a local AI that can only read the data.

![Analyst dashboard](docs/screenshots/02_dashboard_analyst.png)

---

## 1. The problem

Breast and cervical cancer are among the leading causes of cancer death for women in Africa, and both can be found early. A Ministry of Health cannot easily see which countries lose the most women, whether the situation is improving, where it is heading, or whether health spending makes a difference. This system brings three public datasets together for all 54 African countries and answers those questions for three kinds of users.

| Role | What they can do |
|---|---|
| **Ministry analyst** | Load and clean data, approve loads, set alert limits, run predictions, handle alerts, use the AI |
| **Health officer** | See **approved** data and alerts for **their own country only**, acknowledge or close their country's alerts |
| **Admin** | Create users, activate or deactivate them, change roles, read the history (audit log), use the AI |

Questions the system answers:
1. Which countries lose the most women to breast and cervical cancer, by total deaths and by age-standardised death rate?
2. Which countries improved, and which got worse, since 2000?
3. Which countries have the highest mortality-to-incidence ratio (MIR: deaths ÷ new cases)?
4. Does higher health spending per person go with a lower MIR?
5. What will happen by 2030, which countries combine low spending with high MIR, and what is next year's health spending?

## 2. Data

| Source | File | Content | Rows |
|---|---|---|---|
| IHME Global Burden of Disease 2023 | `data/raw/gbd_africa_women_cancer.csv` | Deaths and new cases among women, breast and cervical cancer, numbers and rates (all ages and age-standardised), 54 countries, 1990–2023 | 22,032 |
| World Bank, World Development Indicators | `data/raw/worldbank_africa_raw.csv` | Health spending per person and % of GDP, life expectancy (total and female), total and female population, under-5 mortality; 54 countries, 1960–2025 | 3,564 country-years (19,968 values) |
| IARC GLOBOCAN 2024, Cancer Tomorrow | `data/raw/cancer_*.csv` (4 files) | 2024 cases and deaths among women, and projections to 2070 | 2,376 |

Links: [GBD Results Tool](https://vizhub.healthdata.org/gbd-results/) · [World Bank DataBank](https://databank.worldbank.org) · [Global Cancer Observatory – Cancer Tomorrow](https://gco.iarc.who.int/tomorrow)

Citations:
- Global Burden of Disease Collaborative Network. *Global Burden of Disease Study 2023 (GBD 2023) Results.* Seattle, United States: Institute for Health Metrics and Evaluation (IHME), 2024.
- World Bank. *World Development Indicators.* Licence CC BY-4.0 (definitions in `docs/worldbank_metadata.csv`).
- International Agency for Research on Cancer. *Global Cancer Observatory: Cancer Tomorrow.* Lyon, France: IARC.

Cancer Tomorrow only offered a PDF export, so its four tables were converted to CSV with `scripts/pdf_to_csv.py`. The script only rejoins text the PDF split across lines and page breaks; all cleaning is done in PL/SQL.

## 3. How it fits together

```
6 CSV files ──> external tables ──> staging tables ──> PL/SQL cleaning ──> main tables + triggers ──> views
 (raw, never      (every column      (BULK COLLECT      good rows: MERGE      MIR, alerts, locks,       (approved data
  edited)          read as text)      + FORALL)          bad rows: kept        history happen by         only) ──> website,
                                                         with a reason         themselves                charts, AI
```

| Package | Job |
|---|---|
| `cm_security_pkg` | Checks every caller: user exists, account active, role allowed, officer's own country. Remembers the app user for the history |
| `cm_staging_pkg` | Copies the raw rows from the external tables into staging with BULK COLLECT and FORALL; one batch per load |
| `cm_clean_pkg` | Checks every staged row, MERGEs good rows into the main tables, keeps bad rows in `REJECTED_ROWS` with a reason, prints a load report |
| `cm_actions_pkg` | One procedure per user action (approve, set limit, acknowledge/close alert, create/deactivate user, change role) |
| `cm_report_pkg` | The only way the website reads data; officers only ever receive their own country |
| `cm_predict_pkg` | Predictions to 2030 with two methods |

## 4. Database design

![ER diagram](docs/er_diagram.png)

16 main tables (plus 3 staging tables), each with a primary key, foreign keys and named CHECK constraints (`pk_`, `fk_`, `ck_`).

- **Reference:** `DATA_SOURCES`, `COUNTRIES` (54, ISO codes, region), `COUNTRY_ALIASES` (how each source spells each country), `CANCER_TYPES`, `INDICATORS`
- **Data:** `CANCER_STATS` (GBD, 3,672 rows), `CANCER_PROJECTIONS` (GLOBOCAN, 2,332), `HEALTH_INDICATOR_VALUES` (World Bank, 19,968), `LOAD_BATCHES`, `REJECTED_ROWS`
- **Users and rules:** `ROLES`, `APP_USERS`, `ALERT_LIMITS`, `ALERTS`, `PREDICTIONS`, `AUDIT_LOG`

## 5. Data cleaning

| Problem found | Decision |
|---|---|
| Country names differ between sources ("United Republic of Tanzania", "Tanzania", "Tanzania, United Republic of") | Matched through `COUNTRY_ALIASES`; GLOBOCAN matched on its ISO number code |
| World Bank uses `..` for missing values (4,980 cells) | Stored as missing, never as 0 |
| World Bank file ends with 3 blank lines and 2 notes | Rejected: "Not a data row" (5 rows) |
| GLOBOCAN includes "France, La Réunion", not one of the 54 countries; Seychelles is absent | Rejected: "Not one of the 54 countries in scope" (44 rows); Seychelles reported as having no GLOBOCAN data |
| GBD numbers and rates share one value column, with about 15 decimals | Split into separate columns; numbers rounded to 2 decimals, rates to 4 |
| Health spending only exists from 2000 | Earlier years left empty |
| Possible duplicates, wrong years, negative values, deaths above cases | Checked for every row and rejected with a reason (none found in this data) |

Every load is recorded in `LOAD_BATCHES` (who, when, rows read / loaded / rejected). Rejected rows keep their raw text and reason, and a trigger forbids deleting them. Result of one load: GBD 22,032 read, 22,032 loaded; World Bank 3,569 read, 3,564 loaded, 5 rejected; GLOBOCAN 2,376 read, 2,332 loaded, 44 rejected.

![Data loads](docs/screenshots/10_data_loads.png)

## 6. Business rules and access

Every rule is enforced in PL/SQL, so it applies the same way from the website and from SQL Developer.

| Rule | Where | Error |
|---|---|---|
| An unknown user can do nothing | `cm_security_pkg.check_user` | ORA-20101 |
| An inactive account can do nothing | `cm_security_pkg.check_user` | ORA-20102 |
| Each action only for its roles | `cm_security_pkg.check_user` | ORA-20103 |
| A health officer sees only their own country | `cm_security_pkg.check_country` | ORA-20104 |
| A batch can be approved only when fully loaded, and only once | `cm_actions_pkg.approve_batch` | ORA-20202 / 20203 |
| The MIR alert limit must be between 1% and 100% | `cm_actions_pkg.set_alert_limit` | ORA-20205 |
| Closing an alert needs a comment; a closed alert is final | `close_alert`, `trg_alerts_status` | ORA-20208 / 20303 |
| A health officer must belong to a country; usernames are unique; an admin cannot deactivate themself | `cm_actions_pkg` | ORA-20210 / 20211 / 20212 |
| Deaths can never exceed new cases | `trg_cancer_stats_check` | ORA-20301 |
| Rejected rows are never deleted | `trg_rejected_rows_keep` | ORA-20302 |
| Health officers see approved data only | `cm_report_pkg`, views | (filtered) |

| Inactive account refused | Health officer refused the AI (all countries) |
|---|---|
| ![Inactive](docs/screenshots/01_login_inactive.png) | ![Officer AI blocked](docs/screenshots/07_officer_ai_blocked.png) |

![Rules in SQL Developer](docs/screenshots/13_sql_rules.png)

## 7. Automatic actions (triggers) and history

| Trigger | Event | Automatic action |
|---|---|---|
| `trg_cancer_stats_check` | Figures inserted or changed | Fills the MIR; blocks deaths > cases |
| `trg_cancer_stats_alert` | Figures inserted or changed | Creates an alert when a recent MIR is above the limit |
| `trg_alert_limits_change` | An analyst changes a limit | Re-checks the figures and creates new alerts |
| `trg_rejected_rows_keep` | Delete or edit of a rejected row | Blocks it |
| `trg_alerts_status` | Change to an alert | Blocks reopening or changing a closed alert, and deleting alerts |
| `trg_load_batches_lock` | Change to a batch | Locks approved batches |
| `trg_app_users_change` | Delete of a user | Blocks it (deactivate instead) |

Five of these also write to `AUDIT_LOG`: who (the app user, such as `analyst`), what (table, record, column, old and new value) and when.

| Alerts | History (admin) |
|---|---|
| ![Alerts](docs/screenshots/09_alerts.png) | ![History](docs/screenshots/12_admin_history.png) |

## 8. Answers and three findings

![Trends](docs/screenshots/03_trends.png)

1. **The country that loses the most women is not where women are most at risk.** Nigeria lost the most women in 2023 (38,257) but ranks 23rd by age-standardised death rate. Zambia has the highest rate (94.3 per 100,000 women) but ranks 14th by deaths. (`v_women_lost_ranking`)
2. **Since 2000 it has mostly got worse.** Breast cancer death rates rose in 52 of 54 countries. For cervical cancer, 39 got worse and only 11 improved (Tanzania −23.7%, the best). (`v_trend_change`)
3. **Health spending goes with survival.** Health spending per person and MIR have a correlation of −0.35. 19 countries spend less than the African median ($74 per person) and lose a larger share of diagnosed women than the median. This is a link, not proof of cause. (`v_spending_vs_mir`, `v_low_spend_high_mir`)

Lesotho has the highest MIR for both cancers in 2023 (66.4% breast, 57.7% cervical).

![Findings](docs/screenshots/05_findings.png)

## 9. Prediction

Deaths are predicted to 2030 for every country and cancer with two methods: **LINEAR** (a straight line through the last 10 years) and **MOVING_AVG** (the last value plus the average yearly change of the last 5 years). Both are tested on the past: using data up to 2018, each predicts 2023, and the error is measured against the real number.

| Method | Breast cancer error | Cervical cancer error |
|---|---|---|
| MOVING_AVG | **17.3%** | **14.4%** |
| LINEAR | 20.5% | 15.6% |

MOVING_AVG is more accurate for both cancers, so it is the one the system uses. **The prediction is used to warn:** `v_prediction_warnings` lists the 90 country and cancer pairs where deaths are expected to rise by 25% or more by 2030, shown on the dashboard. Rwanda: breast cancer deaths 1,510 → about 2,434 (+61%); cervical 1,803 → about 2,787 (+55%). Compared with GLOBOCAN's official projection for 2024–2030, ours expects +36.8% for breast (GLOBOCAN +32.4%) and +28.4% for cervical (GLOBOCAN +11.3%), because ours continues the recent trend. Next year's health spending per person is forecast in `v_spending_forecast`.

![Prediction](docs/screenshots/04_prediction.png)

## 10. Ask your system (AI)

A free local model (Qwen 2.5 3B, run by Ollama) answers questions in plain words, using only the data:

1. The model is shown the 13 analysis views and their descriptions, and writes one `SELECT`.
2. Python checks it: a single SELECT, only allowed views, no command that changes data.
3. It runs as **`CM_AI`**, a database account that can only SELECT from those views, so Oracle itself would refuse anything else.
4. The model writes the answer from the returned rows only. If no rows come back, the system says it has no answer and the model is not asked, so it cannot invent one.

Only analysts and admins may use it (checked in PL/SQL by `cm_report_pkg.check_ai_access`), because it can see every country.

![AI answer](docs/screenshots/08_ai_answer.png)

## 11. Website (Option A: Streamlit)

Every button and chart calls a PL/SQL package; the website holds no business rules. When PL/SQL refuses an action, its ORA-20xxx message is shown in red.

| Officer (Rwanda only) | Admin: users |
|---|---|
| ![Officer](docs/screenshots/06_officer_dashboard.png) | ![Users](docs/screenshots/11_admin_users.png) |

## 12. How to run it

Requirements: Oracle 21c XE (pluggable database `XEPDB1`), SQL Developer, Python 3.12, Ollama.

1. **Data folder for Oracle** (Command Prompt as administrator). Oracle cannot read files inside `C:\Users\…`, so the CSVs are copied to a plain folder:
   ```cmd
   mkdir C:\oracle_data\cancer_monitor C:\oracle_logs\cancer_monitor
   copy data\raw\*.csv C:\oracle_data\cancer_monitor\
   icacls "C:\oracle_data\cancer_monitor" /grant "NT SERVICE\OracleServiceXE":(OI)(CI)RX
   icacls "C:\oracle_logs\cancer_monitor" /grant "NT SERVICE\OracleServiceXE":(OI)(CI)M
   ```
2. **As SYSTEM:** run `sql/00_setup.sql` (set a password first), then `sql/11_ai_readonly_user.sql`.
3. **As CANCER_MONITOR**, in order: `01_create_tables`, `02_reference_data`, `03_external_tables`, `04_security`, `05_staging`, `06_cleaning`, `07_actions`, `08_triggers`, `09_views`, `10_predictions`, `12_reports`. Each script ends with checks or tests and prints what to expect.
4. **Python:**
   ```cmd
   python -m pip install oracledb streamlit pandas plotly requests
   ollama pull qwen2.5:3b
   copy .streamlit\secrets.example.toml .streamlit\secrets.toml
   ```
   Put the two passwords in `.streamlit/secrets.toml` (never committed).
5. **Website:** `python -m streamlit run app\streamlit_app.py`, then open http://localhost:8501. Test accounts: `analyst`, `admin`, `officer_rwa`, `officer_ken`, `officer_old` (inactive).

`sql/99_demo.sql` is the script used in the demo video: one section per part of the demo, including each rule broken on purpose.

## 13. Repository layout

```
data/raw/      the 6 raw CSV files, as downloaded or converted
docs/          report, ER diagram, analysis results, citations, screenshots
scripts/       pdf_to_csv.py (GLOBOCAN PDF to CSV)
sql/           00–12 build scripts in run order, 99_demo.sql
app/           streamlit_app.py (website), db.py, ai_assistant.py, config.py
.streamlit/    secrets.example.toml (passwords go in secrets.toml, not committed)
```
