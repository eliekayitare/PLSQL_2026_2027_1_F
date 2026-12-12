# Food Safe Watch - A Restaurant Inspection and Risk Tracker

**INSY 8311 Database Development with PL/SQL - Final Project**
Student: **Uwizeye Olga** - ID **29586** - Group F
Instructor: Elie Kayitare
Branch: `29586_olga_uwizeye_finalproject`

| | |
|---|---|
| Database | Oracle 21c XE, pluggable database `XEPDB1`, SQL Developer |
| Interface | **Option B** - PL/SQL package `pkg_app`, one procedure per user action, results printed with `DBMS_OUTPUT` |
| Charts | Python notebook `notebook/analysis.ipynb` (reads only the views) |
| AI | Free local model **Ollama (llama3.2)**, called **from PL/SQL with `UTL_HTTP`**, reading only `v_ai_*` views as the read-only user `AI_READER` |

---

## 1. The problem

Health inspectors visit thousands of restaurants, but it is hard to see which restaurants keep failing,
which ones need a quick re-inspection, and which violations are most common. Customers cannot easily see
how safe a restaurant is. **Food Safe Watch** stores real New York City inspection records, works out each
grade with PL/SQL rules, and automatically creates alerts and re-inspection dates for dangerous restaurants.

## 2. Users and roles

| Role | Can do |
|---|---|
| **PUBLIC** | Search restaurants, view grades, scores and violations - **view only** |
| **INSPECTOR** | Record inspections and violations, see open alerts, confirm and close alerts |
| **ADMIN** | Everything above + add / deactivate users, change score limits, load data, run predictions |

Test users: `public1`, `inspector1`, `admin1` (active) and `inspector2` (**inactive**, to test rule 1).

## 3. The data

**NYC DOHMH Restaurant Inspection Results 2017-2021** (Kaggle) -
https://www.kaggle.com/datasets/minisam/new-york-city-restaurant-inspection20172021

- Full file: **329,120 rows**, 26 columns (one row = one violation in one inspection).
- Loaded: **Bronx + Staten Island = 42,474 raw rows** -> 3,204 restaurants, 13,056 inspections, 38,127 violations.
- The CSV (144 MB) is not in Git (GitHub limit is 100 MB). Problems found and how each was handled:
  [data/README.md](data/README.md).

## 4. Business rules - all in PL/SQL

| # | Rule | Where |
|---|---|---|
| 1 | Only **active** users can perform any action | `pkg_security.login` / `require_role` |
| 2 | **Public** users can only view, never change | `pkg_security.require_role` (called first in every action) |
| 3 | Inspection date not in the future or a 1900 placeholder; score not negative | `pkg_load` (rejects) + trigger `trg_inspections_check` + CHECK constraints |
| 4 | Grade **A / B / C** worked out by **one function** from the score (0-13 / 14-27 / 28+), never typed | `fn_compute_grade` + trigger `trg_inspections_check` |
| 5 | Score >= 28 -> **High-Risk Alert** + **re-inspection within 30 days** | trigger `trg_inspections_high_risk` |
| 6 | 3+ **critical** violations in one inspection -> **Critical Violation Alert** | compound trigger `trg_violations_critical` |
| 7 | 3 failed inspections in a row -> restaurant flagged for **Closure Review** | trigger `trg_inspections_fail_streak` |
| 8 | Only an inspector or admin can close an alert, and **a closing note is required** | trigger `trg_alerts_close` + CHECK constraint |
| 9 | Every change to inspections, alerts and score limits is saved: **who, what, when** | triggers `trg_audit_*` -> `AUDIT_HISTORY` (records the **app user**, e.g. `inspector1`) |

All limits (13, 27, 28, 30 days, 3 critical, 3 fails, 18 for the prediction warning) are stored in
`SCORE_LIMITS`, so a rule can be changed live with one call: `pkg_app.change_limit('GRADE_A_MAX', 10)`.

## 5. Questions the system answers

1. Which boroughs have the most grade C restaurants? -> `v_q1_grade_c_by_borough`
2. Which violations are the most common? -> `v_q2_top_violations`
3. Which cuisine types have the highest average score? -> `v_q3_cuisine_scores`
4. How many alerts and re-inspections are still open? -> `v_q4_open_alerts`, `v_q4_open_reinspections`
5. What will the average inspection score probably be next month? -> `v_q5_prediction`

---

## 6. How to run it (in this order)

| Step | Script | Run as | What it does |
|---|---|---|---|
| 0 | `sql/00_setup_as_system.sql` | SYSTEM | Schema `FOODSAFE`, privileges, directory `C:\foodsafe\data` for the CSV |
| 1 | `sql/01_create_tables.sql` | FOODSAFE | 16 tables, keys, constraints, indexes, roles, limits, test users |
| 2 | `sql/02_external_table.sql` | FOODSAFE | Raw CSV as the external table `STG_INSPECTIONS_EXT` (staging) |
| 3 | `sql/03_pkg_load.sql` | FOODSAFE | `pkg_load`: clean and load with **BULK COLLECT + FORALL**, rejected rows kept with the reason, load report |
| 4 | `sql/04_pkg_security.sql` | FOODSAFE | `pkg_security`: login, active check (rule 1), role check (rule 2) |
| 5 | `sql/05_triggers.sql` | FOODSAFE | 8 triggers: rules 3-9 and the history |
| 6 | `sql/06_pkg_app.sql` | FOODSAFE | **Option B** interface `pkg_app` + demo script |
| 7 | `sql/07_views.sql` | FOODSAFE | One view per question |
| 8 | `sql/08_prediction.sql` | FOODSAFE | `pkg_predict`: two methods compared, warning alert |
| 9a | `sql/09a_ai_user_as_system.sql` | SYSTEM | Read-only user `AI_READER` |
| 9 | `sql/09_ai_views.sql` | FOODSAFE | The `v_ai_*` views + `GRANT SELECT` to `AI_READER` only |
| 9b | `sql/09b_ai_plsql_setup_as_system.sql` | SYSTEM | `AI_READER` may create its package and call Ollama (localhost:11434 only) |
| 9c | `sql/09c_pkg_ask_as_ai_reader.sql` | AI_READER | `pkg_ask`: the AI, in PL/SQL |
| - | `notebook/analysis.ipynb` | Python | Charts and findings (`pip install -r requirements.txt`) |

![Setup: user and grants](docs/screenshots/00_setup_user_grants.png)
![Setup: directory for the CSV](docs/screenshots/00_setup_directory_check.png)

Before step 0: put `DOHMH_New_York_City_Restaurant_Inspection_Results.csv` in `C:\foodsafe\data`.
Before step 9c: Ollama running and `ollama pull llama3.2` done once.

### Using the system (Option B)

```sql
SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC pkg_app.login('inspector1');
EXEC pkg_app.help;
EXEC pkg_app.search_restaurants('pizza');
EXEC pkg_app.record_inspection(99999901, TRUNC(SYSDATE) - 5, 31);
EXEC pkg_app.list_open_alerts;
EXEC pkg_app.close_alert(1, 'Owner fixed the problem; checked on site.');
```

Every action: (1) checks access first, (2) checks the input, (3) changes data - the triggers apply the rules,
(4) prints a clear result or stops with a clear `ORA-200xx` message naming the rule.

---

## 7. Database design

16 related tables (plus the external staging table):

| Group | Tables |
|---|---|
| Users and access | `ROLES`, `APP_USERS` |
| Reference | `BOROUGHS`, `CUISINES`, `INSPECTION_TYPES`, `VIOLATION_CODES` |
| Core | `RESTAURANTS`, `INSPECTIONS`, `INSPECTION_VIOLATIONS`, `ALERTS`, `REINSPECTIONS`, `SCORE_LIMITS`, `PREDICTIONS` |
| Control and history | `LOAD_RUNS`, `REJECTED_ROWS`, `AUDIT_HISTORY` |

Naming: `pk_`, `fk_`, `uq_`, `ck_`. The raw file (one row per violation) is normalised into restaurants,
inspections and inspection_violations.

![Tables created](docs/screenshots/01_tables_created.png)
![ER diagram](docs/screenshots/01_er_diagram.png)

## 8. Real data loaded and cleaned with PL/SQL

Raw data -> external table (staging) -> `pkg_load.run_load('admin1')` -> final tables.

| | Rows |
|---|---|
| Raw rows read | 42,474 |
| Rejected (kept in `REJECTED_ROWS` with the reason) | 4,233 - duplicates 2,525, missing score 1,237, placeholder date 1900: 471 |
| Accepted | 38,241 (13,181 with free text cleaned) |

Cleaning of the free text: curly quotes, the degree sign, extra spaces, names in upper case, street types
written in full, "Not Listed" cuisine and 0,0 locations stored as unknown. The free-text violation description
is turned into a **category** (`fn_violation_category`) - unstructured text -> structured value.
Outliers (4 scores above 100) are real severe inspections: kept and reported.

![Raw rows per borough (external table)](docs/screenshots/02_rows_per_borough.png)
![Data problems found](docs/screenshots/02_data_problems.png)
![Load report](docs/screenshots/03_load_report.png)
![Rejected rows with reasons](docs/screenshots/03_rejected_rows.png)
![Text cleaning before / after](docs/screenshots/03_text_cleaning_before_after.png)
![Rows per table](docs/screenshots/03_table_counts.png)
![Grades worked out by the function](docs/screenshots/03_grades.png)

## 9. Roles and access (rules 1 and 2)

![Access granted](docs/screenshots/04_access_granted.png)
![Rule 2 - wrong role](docs/screenshots/04_rule2_wrong_role.png)
![Rule 2 - admin only](docs/screenshots/04_rule2_admin_only.png)
![Rule 1 - inactive account](docs/screenshots/04_rule1_inactive.png)
![Rule 1 - deactivated after login](docs/screenshots/04_rule1_deactivated_after_login.png)
![Public user cannot load data](docs/screenshots/03_public_cannot_load.png)

## 10. Triggers and history (rules 3-9)

![The 8 triggers](docs/screenshots/05_triggers_list.png)
![History: who, what, when](docs/screenshots/05_rule9_history.png)

## 11. Easy way to use the system - Option B

![pkg_app compiled](docs/screenshots/06_pkg_app_compiled.png)
![Help menu for a public user](docs/screenshots/06_help_public.png)
![Search restaurants](docs/screenshots/06_search.png)

## 12. Answers, charts and findings

Notebook: [notebook/analysis.ipynb](notebook/analysis.ipynb) - it reads only the views.

The answers straight from the views in SQL Developer:

![v_q1_grade_c_by_borough](docs/screenshots/v_q1_grade_c_by_borough.png)
![v_q4_open_alerts](docs/screenshots/v_q4_open_alerts.png)
![v_violation_categories](docs/screenshots/v_violation_categories.png)
![v_monthly_scores](docs/screenshots/v_monthly_scores.png)

The charts:

| Question | Chart |
|---|---|
| Q1 Grade C by borough | ![Q1](docs/charts/q1_grade_c_by_borough.png) |
| Q2 Most common violations | ![Q2](docs/charts/q2_top_violations.png) |
| Q3 Cuisines with the worst average score | ![Q3](docs/charts/q3_cuisine_scores.png) |
| Q4 Open alerts | ![Q4](docs/charts/q4_open_alerts.png) |
| Kinds of problems | ![Categories](docs/charts/violation_categories.png) |
| Inspections per month | ![Monthly](docs/charts/monthly_inspections.png) |

### Findings

1. **Pests are the biggest kind of problem** - about **32%** of all violations cited (12,271 of 38,127) are
   about mice, rats, roaches or flies; evidence of mice (**04L**, 3,151) is the most common **critical** violation.
2. **The Bronx has more grade C inspections, but not a worse rate** - 1,188 vs 361 for Staten Island, yet
   **12.1% vs 11.2%** of inspections. The Bronx simply has about 3x more inspections: comparing counts is misleading.
3. **Some cuisines score clearly worse** - African restaurants average **20.8**, against **15.4** for all
   inspections (higher = worse), followed by Mexican and Spanish (17.9).
4. *(extra)* **Inspections collapsed in 2020 (COVID)** - 4,996 in 2019, only 1,057 in 2020 (79% fewer).

![Findings](docs/screenshots/07_findings.png)

## 13. Prediction (question 5)

`pkg_predict` predicts next month's average inspection score per borough with **two methods**:
**moving average** (last 3 months) and **linear trend** (least-squares line through the last 6 months).
Both are tested on the **last 6 months already known**; the method with the smaller average error (MAE) is used.
Months with fewer than 10 inspections (COVID) are left out.

| Borough | Moving average | Linear trend | Method used | Forecast (Apr 2022) |
|---|---|---|---|---|
| Bronx | 18.26 (MAE 1.78) | 18.27 (MAE 1.88) | Moving average | **18.26 - warning** |
| Staten Island | 15.96 (MAE 0.77) | 16.45 (MAE 0.70) | Linear trend | **16.45** |

**Used in the system:** a forecast at or above `PREDICT_WARN_SCORE` (18) creates a `PREDICTION_WARNING`
alert telling inspectors to plan extra inspections in that borough.

![Prediction chart](docs/charts/q5_prediction.png)
![Prediction warning alert](docs/screenshots/08_prediction_warning.png)

## 14. Ask your system (AI)

A user types a question in normal words; **`pkg_ask`** (owned by `AI_READER`) reads the `v_ai_*` views,
sends that data and the question to the local **Ollama** model with `UTL_HTTP`, and prints the answer.

- **Reads only views:** `AI_READER` has only `CREATE SESSION`, `CREATE PROCEDURE` and `SELECT` on the 8 `v_ai_*` views.
- **Never changes data:** `AI_READER` has no right to insert, update or delete, and cannot see the tables.
- **Never invents:** the model gets only the view rows, temperature 0, and the rule
  *"answer only from this data, otherwise reply: I don't have that data."*

```sql
EXEC pkg_ask.ask_print('Which borough has the most grade C inspections, and what percentage is that?');
EXEC pkg_ask.ask_print('Which restaurant will win an award this year?');   -- I don't have that data.
EXEC pkg_ask.ask_print('Delete all the open alerts.');                       -- I can only read data, not change it.
```

![AI answers from the data](docs/screenshots/09_ai_answers.png)
![AI cannot change data](docs/screenshots/09_ai_cannot_change.png)
![AI_READER is read-only](docs/screenshots/09_ai_reader_read_only.png)

---

## 15. Repository

```
sql/          00 ... 09c  - every script, in run order
data/         README.md   - data source, problems found, cleaning decisions
notebook/     analysis.ipynb - charts and findings
docs/charts/       chart images (made by the notebook)
docs/screenshots/  proof of each step (all screenshots are in this folder)
requirements.txt   Python packages for the notebook
```

---

## Website (Option A)

The folder `web/` is a website over the same PL/SQL. It checks no rule itself: every button calls one
procedure of `pkg_app`, `pkg_predict`, a view, or `pkg_ask` (as AI_READER), and the database accepts or
refuses it. Built with Node.js and node-oracledb in thin mode (no Oracle client, no DLL).

    cd web
    npm install
    npm start        then open http://localhost:3000

Details: [web/README.md](web/README.md)
