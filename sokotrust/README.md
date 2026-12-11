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

Rejected rows are never dropped silently. They are kept in `IMPORT_REJECTS` with the reason, for example a
review dated before delivery or a payment that does not match the order total. The full output is in
[import_results.txt](import_results.txt).

**Real and simulated data.** Orders, deliveries, payments, reviews and complaint filing dates come from Olist.
Two things are simulated and labelled in the database, because no public data exists for them:

- **Licences:** imported sellers have a test licence (`is_simulated = 'Y'`) and an RDB number starting with 9.
- **Complaint handling:** acknowledgement and response times of imported complaints (`handling_simulated = 'Y'`).

## What the data shows

These results come from the import above:

1. **Violations:** 321 missed response deadlines across 164 sellers. One seller has 43 of them.
2. **Complaint speed:** 42.5 hours on average to acknowledge and 8.4 days to respond. These times are simulated.
3. **Suspicious reviews:** 5 sellers flagged. The highest count was 24 five-star reviews in one day.
4. **Late deliveries:** 6.79% of delivered orders were late. Gakenke is the worst district at 21.52%.
5. **Effect of lateness:** 43.74% of late orders led to a complaint, against 7.44% of on-time orders.
6. **Forecast:** about 629 complaints for September 2018. The 3-month moving average was more accurate than
   linear regression over six test months (average error 316.61 against 353.52).

## Tech stack

| Layer | Technology |
|---|---|
| Database | Oracle Database 21c Express Edition (XE) |
| Business logic | PL/SQL: 15 packages, 48 triggers, 48 views, 5 scheduled jobs |
| Website | Python 3.12, Streamlit, pandas, Plotly |
| Database driver | `oracledb` |
| AI Assistant | Read-only keyword mode, or the Anthropic Claude API when a key is set |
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
│   ├── 99               removes everything from the schema
│   └── run_all.sql      runs 01 to 45
├── data/                load_staging.py (CSV files go in data/olist/)
├── app/                 Streamlit website, AI Assistant and its tests
│   └── dashboards/      one file per role
├── tests/               PL/SQL test suite
├── docs/diagrams/       ER diagrams and the script that generates them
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

- **Database tests:** 128 of 128 passed in my latest run (7 December 2026). They cover every rule, including attempts
  to break the rules with plain SQL. Each result is saved in the `TEST_RESULTS` table.
- **AI guard tests:** 21 of 21 passed (11 December 2026).

The database suite adds its own test users, shops and products, which stay in the database and appear on the website.

## AI Assistant

Any logged-in user can ask a question such as "Which sellers have the most violations?". The assistant answers
from the database and shows the SQL it used. It works in two modes:

- **Keyword mode (default):** matches the question to a fixed query. It needs no key or internet connection.
- **Natural-language mode:** Claude writes the query. Set `ANTHROPIC_API_KEY` to turn it on.

In both modes it cannot change data:

1. The app accepts only a single `SELECT` on approved `AI_*` views.
2. It runs as `SOKO_AI`, an Oracle account that can only read those views.

If the database cannot answer a question, the assistant is designed to say so instead of guessing.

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

**13. AI Assistant: an answer from the database**
![AI Assistant answer](images/13_ai_answer.png)

**14. AI Assistant: a question the database cannot answer**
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
