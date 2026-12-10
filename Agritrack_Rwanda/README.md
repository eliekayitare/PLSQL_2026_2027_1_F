# AgriTrack Rwanda

**INSY 8311 – Database Development with PL/SQL** · MARARA Ishimwe (20251SEN045) · AUCA

AgriTrack Rwanda is an Oracle 21c system for Rwanda's farm survey data. It loads two real surveys from the
National Institute of Statistics of Rwanda (NISR), checks every record against business rules inside the
database, records who changed what and when, and sends suspicious values to a supervisor. A website shows the
checked results to everyone: graphs, a harvest prediction made with machine learning, and an AI assistant that
answers questions in plain language.

---

## 1. The problem and the users

Survey data on Rwanda's farms sits in large files. Typing mistakes are hard to catch, nobody can tell who changed
a value, and the people who need the results (district officers, researchers, farmers' groups) cannot read the
files easily.

| Who | Role | What they do |
|---|---|---|
| Data-entry clerk (claudine) | `DATA_ENTRY` | Adds and fixes harvests, **only in her own district**; asks a supervisor to delete a record |
| Supervisor (eric) | `SUPERVISOR` | Approves or rejects new records with a reason; settles alerts and delete requests |
| Administrator (patrick) | `ADMIN` | Checks what the supervisor approved and sends back what looks wrong; locks the checked work every week; reopens a locked record; manages users; reads the history |
| Anyone | public, no login | Reads the checked totals, the prediction, and asks the AI |

The flow of one record:

```
DATA_ENTRY saves ──► PENDING ──► SUPERVISOR approves ──► APPROVED ──► weekly lock ──► LOCKED
                        ▲                                    │
                        │            ADMIN: "looks wrong" ───┘
                        │                     │
                        └── SUPERVISOR sends it back to data entry, with the reasons
```

## 2. The data

| Survey | Original format | Rows used | What it gives |
|---|---|---|---|
| Seasonal Agricultural Survey 2024, Season A (SAS) | CSV | 39,330 read, 37,833 loaded, 1,497 rejected with a reason | segments, farmers, plots, harvests, what each harvest was used for |
| Agricultural Household Survey 2024 (AHS) | Stata `.dta`, converted to CSV | members, livestock, milk files | households, members, livestock, cattle milk by month |

Source: NISR Microdata Catalog. See [`docs/dataset_card.md`](docs/dataset_card.md).
After loading: 14,147 farmers, 16,980 plots, 37,833 harvests, 31,032 harvest uses, 3,724 households.

## 3. What is in the database

| Object | Count | Examples |
|---|---|---|
| Tables | 27 (+ staging tables for the load) | survey: `FARMER`, `FARM_PLOT`, `HARVEST`, `HARVEST_USE`, `HOUSEHOLD`, `LIVESTOCK`, `MILK_PRODUCTION` · system: `APP_USER`, `AUDIT_HISTORY`, `DATA_ALERT`, `DELETE_REQUEST`, `ADMIN_NOTE`, `LOCK_RUN`, `MODEL_RUN`, `HARVEST_PREDICTION`, `AI_QUERY_LOG`, `ETL_RUN`, `ETL_REJECT` |
| Packages | 13 | `PKG_ETL`, `PKG_ERRORS`, `PKG_SECURITY`, `PKG_AUDIT`, `PKG_RULES`, `PKG_REPORTS`, `PKG_HARVEST`, `PKG_REVIEW`, `PKG_REQUEST`, `PKG_ADMIN`, `PKG_OVERSIGHT`, `PKG_FORECAST`, `PKG_AI` |
| Triggers | 13 | 4 history triggers, 8 rule triggers (status flow, yield check, farmer total as a compound trigger, …), 1 delete guard |
| Views | 10 | 9 public `V_PUB_*` views (totals only, checked data only) + `V_ML_HARVEST` for the model |
| Custom errors | 11 | `ORA-20001` … `ORA-20011`, each with a plain message (`PKG_ERRORS`) |
| Scheduler job | 1 | `AGRITRACK_WEEKLY_LOCK`, every Sunday 23:00 |
| Database accounts | 3 | `AGRITRACK` (owner), `AGRITRACK_WEB` (may only run packages), `AGRITRACK_PUBLIC` (may only read the 9 public views) |

ERD: [`docs/AgriTrack_Rwanda_ERD_Report.pdf`](docs/AgriTrack_Rwanda_ERD_Report.pdf) and [`docs/erd/`](docs/erd/).

![Whole model](docs/erd/00_whole_model.png)

## 4. How to run everything

### What you need

- Oracle Database 21c XE, pluggable database `XEPDB1`
- SQL Developer (the VS Code extension works)
- Python 3.11 or newer, on Windows PowerShell
- A Google Gemini API key for "Ask the AI" (free at https://aistudio.google.com)

### Step 1: the database (SQL Developer)

Run each file with **F5**, in this order, on the connection named in the table. `SYSTEM` = `Agritrack_admin`,
`AGRITRACK` = the project owner.

| # | File | Run as | What it does |
|---|---|---|---|
| 1 | `sql/1_setup/01_create_tables.sql` | AGRITRACK | the tables, keys and checks |
| 2 | `sql/1_setup/02_starting_data.sql` | AGRITRACK | provinces, districts, crops, roles, demo users. **Run once only** |
| 3 | `sql/2_etl/03_staging_tables.sql` → `04_loading_staging.sql` | AGRITRACK | staging tables read the CSV files |
| 4 | `sql/2_etl/05_pkg_etl.sql` → `06` → `07` → `08` → `09_load_SAS.sql` | AGRITRACK | the load package and the four load procedures |
| 5 | `sql/2_etl/10_run_etl.sql` | AGRITRACK | loads everything and prints the load report. **Resets all loaded data** |
| 6 | `sql/3_security/11_pkg_errors.sql` → `12_pkg_security.sql` | AGRITRACK | error messages, login, roles, access checks |
| 7 | `sql/3_security/13_web_account.sql` | SYSTEM | creates `AGRITRACK_WEB` |
| 8 | `sql/3_security/14_test_security.sql`, `14b_test_security_web.sql` | AGRITRACK / AGRITRACK_WEB | tests (optional) |
| 9 | `sql/4_triggers/15_history.sql` → `16_rule_triggers.sql` | AGRITRACK | history and rule triggers, with tests |
| 10 | `sql/5_reports/17_pkg_reports.sql` | AGRITRACK | report queries |
| 11 | `sql/8_prediction/23_ml_tables.sql` → `21_pkg_forecast.sql` | AGRITRACK | model tables, then the forecast package (23 first) |
| 12 | `sql/6_review/18_pkg_harvest.sql` → `19_pkg_review.sql` | AGRITRACK | data entry and review |
| 13 | `sql/7_admin/20_pkg_admin.sql` | AGRITRACK | history and users for the admin |
| 14 | `GRANT CREATE JOB TO agritrack;` | SYSTEM | lets Oracle run the weekly lock |
| 15 | `sql/10_requests/24_delete_requests.sql` | AGRITRACK | delete requests and trigger 13 |
| 16 | `sql/7_admin/25_admin_oversight.sql` | AGRITRACK | send-back notes, weekly lock job, reopen |
| 17 | `sql/11_public/26_public_account.sql` | SYSTEM | creates `AGRITRACK_PUBLIC` |
| 18 | `sql/11_public/27_public_views.sql` | AGRITRACK | the 9 public views and their grants |
| 19 | `sql/9_AI/22_pkg_ai.sql` | AGRITRACK | the AI question log |

Every file after 02 can be run again safely, with two exceptions: `10_run_etl.sql` reloads all the data, and
`23_ml_tables.sql` empties the model tables, so run `python ml\train_model.py` again after it.

### Step 2: the website (PowerShell, in the `web` folder)

```powershell
cd web
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
copy .env.example .env        # then open .env and fill in the passwords and the Gemini key
python ml\train_model.py      # trains the two models and saves 33,260 predictions into Oracle (a few minutes)
python app.py
```

Open http://127.0.0.1:5000. The home page needs no login; **Staff login** is at the top right.

### Demo accounts

| Username | Password | Role |
|---|---|---|
| patrick | `Admin#2026` | ADMIN |
| eric | `Super#2026` | SUPERVISOR |
| claudine | `Entry#2026` | DATA_ENTRY, district 43 (Musanze) |
| aline | `Analyst#2026` | ANALYST, deactivated (shows the "inactive account" rule) |

These passwords are for the demo only, so keep this repository private.

## 5. The approach

**Rules live in the database, not in the website.** The website never touches a table. It calls PL/SQL packages,
and each package first checks who is logged in, their role and their district. Triggers guard the tables even
from plain SQL: a data-entry clerk who types `DELETE FROM harvest` in SQL Developer is refused, exactly as on the
website. One rule, one place, one message.

**Bad data is kept, never lost.** The load reads 1,000 rows at a time (`BULK COLLECT … LIMIT 1000`) and writes
them with `FORALL … SAVE EXCEPTIONS`. A row that fails a check goes to `ETL_REJECT` with its reason; a suspicious
row (for example a yield above the crop's maximum) is loaded as PENDING with an alert for the supervisor.

**Four eyes on every change.** The person who types a value is never the one who approves it, and the person who
wants to delete a record is never the one who deletes it. The admin checks the supervisor's approvals. Every
insert, update, delete, login and refused attempt is written to `AUDIT_HISTORY` with the application user and
role; a deleted record keeps all its old values there.

**Separate doors for separate people.** Staff use `AGRITRACK_WEB`, which can only run packages. The public pages
and the AI use `AGRITRACK_PUBLIC`, which can only read nine views of checked totals: no single farmer, no
pending record, no table.

**Machine learning, checked honestly.** The target is the kg of one crop on one plot. The features are crop,
district, province, plot area, irrigation, seed type, sowing period, farmer type, sex and age. The data is split
80/20, and two models are compared on harvests they never saw:

| Model | MAE test | RMSE test | R² train | R² test |
|---|---|---|---|---|
| Linear regression | 2,148 kg | 33,131 kg | 0.736 | 0.729 |
| **Random forest (chosen)** | **1,879 kg** | 35,142 kg | 0.849 | 0.758 |

The random forest was chosen for its lower typical error (MAE) and higher test R²; its RMSE is a little worse
because a few very large harvests are hard for any model. The predictions are saved into Oracle with an
idempotent `MERGE`. PL/SQL then uses them: when a new harvest is
more than 3 times, or less than a third of, the prediction, the clerk sees a warning and the supervisor gets alert
P1. The milk trend uses Oracle's own `REGR_SLOPE` and `REGR_INTERCEPT`; its R² is only 0.01, and the page says so.

**The AI writes SQL, but cannot do harm (NL-to-SQL).** Gemini receives the question and the description of the
public views, and writes one `SELECT`. The website checks it: one statement, only `V_PUB_*` views, no forbidden
words, at most 50 rows. It then runs it as `AGRITRACK_PUBLIC`. Gemini writes the answer from the returned rows
only, and the page shows the SQL and the rows. A question the data cannot answer gets "I don't have that data",
not an invented number. Every question and its SQL is logged.

## 6. What I learnt

- **Where a rule lives matters more than how it is written.** A check in the website can be skipped; a check in a
  package or trigger cannot. Moving rules into PL/SQL made the website small and the system trustworthy.
- **Packages and triggers do different jobs.** Packages are the doors (who may do what); triggers are the
  guards that act on their own whenever a row changes. A compound trigger was needed to keep the farmer's total
  correct without the mutating-table error.
- **Bulk processing.** `BULK COLLECT` with `LIMIT` and `FORALL … SAVE EXCEPTIONS` loads tens of thousands of rows
  quickly and still tells you exactly which rows failed and why.
- **Security is layers.** Hashed passwords, a role check in every package, a district check, an account that can
  only run packages, and another that can only read views. Each layer covers a gap in the one before.
- **A model is only good if it is honest on new data.** Every score is measured on the 20% test harvests, and
  the train-test gap is checked: the random forest's R² falls from 0.849 to 0.758, a gap of 0.09, so it learned
  a pattern rather than memorising. Its trees are kept small (`min_samples_leaf=5`, `max_features=0.5`) for that
  reason. One score is not enough either: the forest wins on MAE and R² but loses on RMSE, because a few very
  large harvests weigh heavily there.
- **Question your own charts.** The first chart said 64% of the harvest went to animal fodder. Checking showed
  one crop, Napia grass weighed fresh, was 261,468 tonnes. Fodder crops are now shown apart from food crops.

## 7. Challenges and how they were solved

| Challenge | What happened | Solution |
|---|---|---|
| Real data is messy | Crop names had trailing spaces; group farmers had no sex; some values were impossible | `TRIM` in the lookups, `sex` allowed empty only for groups, bad rows kept in `ETL_REJECT` with a reason |
| `&` in a script | SQL Developer asked for a "substitution variable" and cancelled the load | `CHR(38)` instead of `&` |
| Mutating table | A trigger on `HARVEST` could not update the farmer's total from the same table | a compound trigger that collects the farmers and updates them after the statement |
| Triggers during the load | Rule triggers would have checked and logged every one of 37,833 loaded rows | a package flag, `pkg_etl.g_loading`, so triggers skip during a load |
| Who is logged in | One database account serves every website user | `pkg_security.set_user` on every request; package state holds the user, role and district |
| A wrong connection | A test ran on the SYSTEM connection and deleted 37,833 harvests | `ROLLBACK` saved them; since then every script says which connection to use |
| `ORA-00937` | Aggregates and names mixed in one query | aggregates in an inner query, names joined outside |
| Windows blocked the Oracle driver | Smart App Control blocked `oracledb`'s DLL after an upgrade | reinstalled a signed version: `pip install --force-reinstall --no-deps "oracledb==26.2.0"` |
| Gemini refused the key | The new "AQ." keys gave `401` through the Python SDK | called the REST API directly with the `x-goog-api-key` header |
| Unclear roles | At first the admin could do everything, which broke the four-eyes rule | redesigned the roles: data entry types, the supervisor decides, the admin checks and locks |

## 8. Repository layout

| Folder | Contents |
|---|---|
| `sql/` | numbered scripts in 11 folders, run in the order above |
| `data/csv/` | the survey files, converted to CSV |
| `docs/` | ERD report, ERD pictures, dataset card |
| `web/` | the website: `app.py` (pages), `db.py` (connections), `public.py` (public data), `ai.py` (Ask the AI), `ml/` (training and prediction), `templates/`, `static/` |

All work is on the branch `20251SEN045_MARARA_Ishimwe_finalproject`; `main` is not used.
