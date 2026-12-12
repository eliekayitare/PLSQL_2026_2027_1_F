# SokoTrust: E-Commerce Consumer Protection & Compliance Monitoring System

My final project is an Oracle PL/SQL system that monitors online sellers in Rwanda. It checks that a seller is
licensed before they can sell, enforces complaint deadlines, detects suspicious reviews and late
deliveries, and gives every seller a public **Trust Score**.

- **Course:** INSY 8311, Database Development with PL/SQL
- **Student:** UGANJE Lorie Altessa · 28820
- **Branch:** `28820_lorie_altessa_uganje_finalproject`

**Contents:** [Problem and users](#problem-and-users) ·
[Business rules](#business-rules) ·
[Trust Score](#trust-score) ·
[Data](#data) ·
[Findings](#what-the-data-shows) ·
[Tech stack](#tech-stack) ·
[Repository structure](#repository-structure) ·
[Setup](#setup) ·
[Running the website](#running-the-website) ·
[Tests](#tests) ·
[AI Assistant](#ai-assistant) ·
[Screenshots](#screenshots) ·
[Limitations](#notes-and-limitations)

## Problem and users

People who buy online cannot easily tell whether a seller is licensed, honest or reliable, and the authorities
have no single place to follow complaints and violations. SokoTrust serves six roles:

| Role | What they do |
|---|---|
| **Consumer** | Buys from verified sellers, pays, reviews, complains, and requests a refund for a late delivery |
| **Seller** | Applies for a licence, manages products and orders, answers complaints, follows their Trust Score |
| **RDB Officer** | Verifies, rejects, suspends and reinstates business licences |
| **Compliance Officer** | Investigates alerts, confirms or dismisses violations, suspends and reactivates sellers |
| **RICA Inspector** | Reads the complete record: violations, evidence, audit history and regional analysis (read-only) |
| **Administrator** | Manages accounts, roles and rule limits, and reads the activity log |

Every business rule lives in PL/SQL inside Oracle. The Streamlit website only calls the packages and reads
views, so the rules still hold when someone bypasses the website with plain SQL.

![Entity overview](docs/diagrams/sokotrust_erd_overview.png)

## Business rules

| # | Rule | Error if broken |
|---|---|---|
| 1 | **Licence.** Only a seller with a verified, unexpired licence can list or sell products. Only an RDB officer can verify a licence. | `ORA-20010`, `ORA-20011` |
| 2 | **Acknowledgement.** A seller must acknowledge a complaint within 72 hours. A missed deadline raises an alert. | `ORA-20020` |
| 3 | **Response.** A seller must formally respond within 15 days. A missed deadline is recorded as a violation. | `ORA-20020` |
| 4 | **Reviews.** Only the customer who received the order can review it, once, after delivery, with a score from 1 to 5. | `ORA-20040` |
| 5 | **Suspicious reviews.** More than 10 five-star reviews for one seller in one day raises a flag that cannot be removed. | `ORA-20090` |
| 6 | **Orders and payment.** Orders move Created → Approved → Shipped → Delivered. The payment must equal the order total, and a paid order cannot be cancelled. | `ORA-20060`, `ORA-20061` |
| 7 | **Late delivery.** The customer can request a refund within 30 days of a late delivery. A seller who refuses an eligible refund receives a violation. | `ORA-20070` |
| 8 | **Suspension.** 3 violations within 90 days, or a Trust Score below 40, suspends the seller automatically. Only a compliance officer can reactivate them. | `ORA-20080` |

Rules that apply to everyone:

- An inactive account cannot do anything (`ORA-20001`), and each action is limited to the roles allowed to do it (`ORA-20002`).
- Orders, reviews, licences and other evidence cannot be deleted (`ORA-20090`).
- Triggers write an audit log of changes and refused attempts.

**Custom exceptions.** `ERR_PKG` gives each error code a name with `PRAGMA EXCEPTION_INIT`, for example
`err_pkg.e_rule8_suspension` for `ORA-20080`. Code can then catch a business error by its name:

- The nightly suspension job (`EVALUATE_ALL_SUSPENSIONS`) catches a refused seller by name, undoes only that
  seller's work, logs it as DENIED, and moves on to the next seller.
- Some procedures also declare their own exceptions and raise them by name:
  - `REACTIVATE_SELLER`: `e_not_suspended` and `e_score_too_low`
  - `REQUEST_REFUND`: `e_not_eligible`. A refused refund is now also logged as DENIED.
  - `RUN_FORECAST`: `e_short_history`
  - `ACKNOWLEDGE_WARNING`: `e_not_open`
- The scheduler script ignores "job does not exist" (`ORA-27475`) by name, so a fresh install shows no errors.
- The import uses `e_bulk` for `FORALL … SAVE EXCEPTIONS`.

The limits (72 hours, 15 days, 10 reviews and so on) are stored in `SYSTEM_CONFIG`, so an administrator can
change them without changing code. The complaint deadlines follow the Competition and Consumer Protection Law
(Law n° 011/2026), as stated in my project proposal.

## Trust Score

Each seller starts at 100 and loses points for four reasons:

| Reason | Points lost |
|---|---|
| Late deliveries | up to 40, in proportion to the late rate |
| Missed complaint deadlines | up to 10 for acknowledgements and 20 for responses |
| Suspicious reviews | 5 for each flagged day, up to 15 |
| Violations | 8 for each active violation, up to 40 |

Rates are smoothed, so one late order does not ruin a small seller. `TRUST_PKG` keeps the history of every
score, and a trigger blocks anyone from editing a score directly.

## Data

I use the public [Olist Brazilian e-commerce dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce),
adapted to Rwanda: Brazilian states are mapped to Rwandan districts and prices are converted to RWF.

Python loads the CSV files as plain text into staging tables. `IMPORT_PKG` then cleans and checks them with
`BULK COLLECT` and `FORALL … SAVE EXCEPTIONS`. My import on 7 December 2026 gave:

| Data | Read | Kept | Rejected |
|---|---:|---:|---:|
| Customers | 99,441 | 99,441 | 0 |
| Sellers | 3,095 | 3,095 | 0 |
| Products | 32,951 | 32,951 | 0 |
| Orders | 99,441 | 98,164 | 1,277 |
| Order items | 112,650 | 111,833 | 817 |
| Payments | 103,886 | 102,527 | 1,359 |
| Reviews | 100,000 | 90,802 | 9,198 |
| Complaints (from 1–2 star reviews with a comment) | 11,407 | 10,745 | 662 |

**Dataset version.** My copy is the original release of the dataset: 8 CSV files with 551,535 rows in total,
including 100,000 reviews. The current Kaggle version has 99,224 reviews, which is the figure in my proposal.

**Why many reviews were rejected.** Olist sends its review survey around the *estimated* delivery date, so
4,786 reviews were written before the order was delivered. Rule 4 does not allow that, so they are rejected
with the reason `RULE4_BEFORE_DELIVERY` instead of being changed.

Rejected rows are never dropped silently. They are kept in `IMPORT_REJECTS` with the reason, for example a
review dated before delivery or a payment that does not match the order total. The full output is in
[import_results.txt](import_results.txt).

**Real and simulated data.** Orders, deliveries, payments, reviews and complaint filing dates come from Olist.
Two things are simulated and labelled in the database, because no public data exists for them:

- **Licences:** imported sellers have a test licence (`is_simulated = 'Y'`) and an RDB number starting with 9.
- **Complaint handling:** acknowledgement and response times of imported complaints (`handling_simulated = 'Y'`).

## What the data shows

These results come from the import above. The charts are in
[notebooks/sokotrust_analytics.ipynb](notebooks/sokotrust_analytics.ipynb).

**Findings (real Olist data only):**

1. **Late delivery is common:** 6.79% of delivered orders were late (6,516 of 95,981).
2. **Late delivery causes complaints and bad reviews:** 43.74% of late orders led to a complaint, against
   7.44% of on-time orders. Late orders also got twice as many 1–2 star reviews (19.94% against 9.44%) and a
   lower average score (3.70 against 4.28).
3. **The data itself breaks the rules:** 4,786 reviews were written before delivery, and 303 orders were paid
   an amount different from their total.

**Forecast:** about 629 complaints for September 2018. The 3-month moving average was more accurate than
linear regression over six test months (average error 316.61 against 353.52), so the system uses it. The
error is about half of the forecast value, so the forecast shows the direction of the trend rather than an
exact number.

**Forecast warning:** the forecast is used, not only shown.
- **When it fires.** After each forecast, `PREDICTION_PKG.RAISE_WARNING` compares the forecast from the more
  accurate method with the median month of the data it was trained on. If the forecast is more than
  `PRED_WARN_PCT_ABOVE` (20%) above that median, it stores a warning in `FORECAST_WARNINGS`.
- **Severity.** HIGH if the forecast minus its typical error is still above the median, otherwise MEDIUM.
- **This data.** 629 against a median of 426.5 over 20 complete months is 47% above, so the system raises a
  MEDIUM warning: 629 − 317 is below 426.5.
- **Who sees it.** Compliance Officers see it under the notification bell, on their Overview and on the
  forecast page. They acknowledge it with a note saying what they will do (`OFFICER_PKG.ACKNOWLEDGE_FORECAST_WARNING`);
  the note goes to the audit log.
- **Repeat runs.** A newer forecast for the same month replaces an open warning (SUPERSEDED). Once a month has
  been acknowledged, the same warning is not raised again.
- **Monthly job.** The monthly forecast job runs the same check.

**Not used as findings**, because they rest on simulated or relabelled data:

- The 321 missed response deadlines and the complaint handling times (42.5 hours, 8.4 days) come from
  simulated handling times. They show that Rules 2 and 3 work.
- The results by district compare Brazilian states that were given Rwandan district names, not real places
  in Rwanda.

## Tech stack

| Layer | Technology |
|---|---|
| Database | Oracle Database 21c Express Edition (XE) |
| Business logic | PL/SQL: 15 packages, 48 triggers, 48 views, 5 scheduled jobs |
| Website | Python 3.12, Streamlit, pandas, Plotly |
| Database driver | `oracledb` |
| AI Assistant | Free local model `qwen2.5:7b` through Ollama, with an offline keyword mode as fallback |
| Tests | PL/SQL test suite and pytest |

The website uses its own Oracle account, `SOKO_APP`, which can only run the packages and read views and a few
reference tables. The AI Assistant uses `SOKO_AI`, which can only read the approved `AI_*` views.

## Repository structure

```
sokotrust/
├── database/            Oracle scripts, numbered in running order
│   ├── 00               database accounts (run as SYSTEM)
│   ├── 01–03            tables, staging tables, reference data
│   ├── 10–17            packages and views
│   ├── 20–21            business-rule and audit triggers
│   ├── 30–45            scheduled jobs, grants, demo accounts
│   ├── 50               data import, forecast and findings
│   ├── 60–61            change a business rule live, then undo it
│   ├── 70               attempts to bypass the rules with plain SQL
│   ├── 80               unlock an account locked after 5 wrong passwords
│   ├── 81               upgrade an existing installation without deleting data
│   ├── 99               removes everything from the schema
│   └── run_all.sql      runs 01 to 45
├── data/                load_staging.py (CSV files go in data/olist/)
├── notebooks/           sokotrust_analytics.ipynb: Q1–Q6 charts, findings and forecast (and its requirements.txt)
├── app/                 Streamlit website, AI Assistant and its tests
│   └── dashboards/      one file per role
├── tests/               PL/SQL test suite
├── docs/                project report (PDF), design notes, demo scripts
│   └── diagrams/        ER diagrams and the script that generates them
├── images/              website screenshots
└── import_results.txt   output of my data import
```

## Setup

**You need:** Oracle Database 21c XE (pluggable database `XEPDB1`) with SQL*Plus, and Python 3.12.

Run these commands in PowerShell, starting from the `sokotrust` folder.

**1. Create the database accounts.** SQL*Plus asks for your SYSTEM password.
This script drops and recreates `SOKOTRUST`, `SOKO_APP` and `SOKO_AI` if they already exist.

```powershell
cd database
sqlplus system@localhost:1521/XEPDB1 "@00_create_accounts.sql"
```

**2. Create the tables, packages, triggers, jobs and demo accounts.**
The last queries should list no invalid objects and no errors.

```powershell
sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/XEPDB1 "@run_all.sql"
cd ..
```

Already installed an earlier version? Run `81_upgrade_existing_db.sql` instead. It adds the custom exceptions
and the forecast warning and keeps all data. Its output goes to `upgrade.log`.

**3. Install the Python packages.**

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r app\requirements.txt
```

**4. Load the data.** Put the Olist files in `data/olist/` first
([list of file names](data/olist/README.md), [notes on the copy I used](data/olist/README_DATA.txt)).

```powershell
$env:SOKO_DB_DSN = "localhost:1521/XEPDB1"
python data\load_staging.py
```

**5. Run the import.** It took about two minutes on my computer.

```powershell
cd database
sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/XEPDB1 "@50_run_import.sql"
cd ..
```

All settings and their default values are listed in [.env.example](.env.example). Change the passwords before any real use.

## Running the website

```powershell
.\.venv\Scripts\Activate.ps1
$env:SOKO_DB_DSN = "localhost:1521/XEPDB1"
python -m streamlit run app\app.py --server.address localhost
```

Open http://localhost:8501 and log in. `SOKO_DB_DSN` must be set in every new PowerShell window.

**The analysis notebook** ([notebooks/sokotrust_analytics.ipynb](notebooks/sokotrust_analytics.ipynb)) is saved
with its charts, so it can be read on GitHub without running it. To run it again on your own database:

```powershell
pip install -r notebooks\requirements.txt
```

Then open it in VS Code or Jupyter and choose *Run All*. It reads the database as the schema owner and only
runs `SELECT` statements.

### Demo accounts

All demo accounts use the password `Demo#2026`.

| Username | Role |
|---|---|
| `consumer1`, `consumer2` | Consumer |
| `kigali_crafts` | Seller with a verified licence |
| `nyamirambo_mart` | Seller waiting for licence verification, so it cannot sell |
| `rdb_officer` | RDB Officer |
| `compliance` | Compliance Officer |
| `rica_inspector` | RICA Inspector |
| `admin` | Administrator |

New consumers and sellers can also register from the login page.

## Tests

```powershell
sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/XEPDB1 "@tests/00_test_framework.sql"
sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/XEPDB1 "@tests/10_run_all_tests.sql"
sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/XEPDB1 "@tests/20_test_report.sql"
sqlplus soko_ai/"SokoAI#2026"@localhost:1521/XEPDB1 "@tests/30_ai_readonly_test.sql"
python -m pytest app\tests
```

- **Database tests:** 134 of 134 passed in my latest run (12 December 2026). They cover:
  - every rule, including attempts to break the rules with plain SQL
  - the forecast warning (PR05–PR07)
  - catching errors by their `ERR_PKG` names (EX01–EX03)

  Each result is saved in the `TEST_RESULTS` table.
- **AI tests (safety check and question router):** 63 of 63 passed (12 December 2026).

The database suite adds its own test users, shops and products, which stay in the database and appear on the website.

## AI Assistant

Any logged-in user can chat with the assistant, as in a chat app: the conversation runs down the page and the
message box stays at the bottom. It uses **`qwen2.5:7b`, a free model that runs on my computer through
[Ollama](https://ollama.com)**, so nothing has to be paid for.

**How it answers.** The model never writes the SQL for common questions. It only decides what kind of
question was asked, and the app does the rest ([app/ai_intents.py](app/ai_intents.py)):

1. **Choose the question type.** Common phrasings, such as "Which sellers break the rules most often?", are
   recognised by fixed phrase rules at once. Otherwise the model picks one of 14 question types and replies
   with a short piece of JSON such as `{"intent": "late_vs_complaints"}`.
2. **Run a fixed query.** Each question type has a `SELECT` written and tested by me, run as the read-only
   `SOKO_AI` account.
3. **Write the answer in Python** from the rows, so every number in the answer comes from the database. The
   answer is marked *"From the SokoTrust database"* and shows the SQL and the rows.

Two question types leave this path:

- **A database question outside the 14 types**, such as "Which seller in Musanze has the lowest Trust
  Score?": the model writes a `SELECT` on the approved `AI_*` views, the app checks it, and the model explains
  the rows. This is slower and less reliable, so the page always shows the SQL and the rows to check.
- **A question that is not about the data**, such as "What is the weather in Kigali tomorrow?" or "What is
  the capital of Rwanda?": the assistant replies with a fixed message, *"The SokoTrust database does not
  contain this information"*, and lists what it can answer. The model only decides that the question is
  outside the data; it never writes an answer from its own knowledge, so the assistant answers only from the
  database and cannot invent information.

When Ollama is not running, keyword mode answers the database questions it recognises, without a model.

**Speed on my computer** (a 4-core laptop processor, no graphics card, measured in the website):

| Question | Path | Time |
|---|---|---|
| what store closed | phrase rule, fixed query | 2 s |
| Do late deliveries cause more complaints? | model picks the type, fixed query | 13.5 s |
| What is the weather in Kigali tomorrow? | model sees it is not about the data, fixed message | 11.5 s |

It cannot change data, for two reasons:

1. The app accepts only a single `SELECT` on approved `AI_*` views. Words such as `DELETE`, `DROP` or `DBMS_`,
   database links and `FOR UPDATE` are refused.
2. It runs as `SOKO_AI`, an Oracle account that can only read those views.

**Setup:** install Ollama, run `ollama pull qwen2.5:7b` once, and keep Ollama running. The mode is set by
`SOKO_AI_PROVIDER` (see [.env.example](.env.example)):

| Value | Mode |
|---|---|
| `ollama` (default) | Free local model, natural language |
| `offline` | Keyword mode with fixed queries. Also used automatically when Ollama is not running. |
| `anthropic` | Optional Claude API. It needs paid credits, so it is not used in this project. |

## Screenshots

**1. Login and registration**
![Login page](images/01_login.png)

**2. Consumer: shop.** Only products from RDB-verified sellers appear, each with the seller's Trust Score.
![Shop page](images/02_consumer_shop.png)

**3. Consumer: orders.** Pay, follow, review, complain or request a refund from one page.
![My Orders page](images/03_consumer_orders.png)

**4. Seller: overview.** Sales, Trust Score with the reason for each lost point, and licence status.
![Seller overview](images/04_seller_overview.png)

**5. Rule 1 in the website.** This seller's licence is not verified yet, so selling is blocked.
![Seller without a verified licence](images/05_unlicensed_seller.png)

**6. RDB Officer: licence verification**
![Pending Verification page](images/06_rdb_verification.png)

**7. Compliance Officer: alerts.** Alerts raised automatically by the rules, ready to investigate.
![Alert Centre](images/07_compliance_alerts.png)

**8. RICA Inspector: late deliveries by district**
![Delivery Analytics page](images/08_rica_delivery.png)

**9. Administrator: activity log.** Who did what and when, written by the database.
![Activity Logs page](images/09_admin_activity_log.png)

**10. Administrator: import report.** Rows read, kept and rejected, with the reasons.
![Data import report](images/10_import_report.png)

**11. Analysis: late deliveries and complaints**
![Late deliveries compared with complaints](images/11_late_vs_complaints.png)

**12. Analysis: complaint forecast**
![Complaint forecast](images/12_forecast.png)

**13. AI Assistant: an answer from the database.** The local model (Ollama) chose the question type; the
answer, the SQL and the rows come from Oracle.
![AI Assistant answer from the database](images/13_ai_answer.png)

The screenshot shows 43.72% of late orders with a complaint; the finding above says 43.74%. Why they differ:
- **Different data.** The finding uses only the imported Olist orders (`is_imported = 'Y'`): 2,850 of 6,516
  late orders, which is 43.74%. The website and the AI Assistant read the live database, which also holds
  demo and test orders.
- **When the screenshot was taken,** there were 3 extra late test orders, none with a complaint:
  2,850 of 6,519 = 43.72%.
- **Each run of the test suite** adds a few more, so the live figure keeps moving slightly (43.70% on
  12 December 2026). The imported-only figure stays 43.74%.

**14. AI Assistant: a question the database cannot answer.** It says so instead of guessing.
![AI Assistant declines to answer](images/14_ai_refuses.png)

The totals in the screenshots are slightly higher than the import results because the database also contains
demo and test records.

## Notes and limitations

- **Payments are recorded, not processed.** The system is not connected to MTN Mobile Money or Airtel Money.
- **Product photos are examples** for each type of product, because Olist has none.
  Sources are in [CREDITS.csv](app/static/products/CREDITS.csv).
- **The cart and wishlist** last only until the user logs out. They are not stored in the database.
- **Users cannot edit their profile** in the website yet.
- **The exchange rate is fixed** at 262.70 RWF per BRL (13 November 2026) and stored in `SYSTEM_CONFIG`.
- **The data is from Brazil, 2016–2018**, so the results show how the system works, not how Rwandan sellers behave.
