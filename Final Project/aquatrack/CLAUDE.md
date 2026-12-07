---
name: aquatrack-build
description: Final build document for the AquaTrack final project (INSY 8311, Oracle PL/SQL with a Python web app, WPdx Rwanda water-point data). Read this whole file before any task on the project: schema, PL/SQL, data load, prediction, assistant, web app, SQL Developer scripts, tests, Git, and the report. It overrides any older plan.
---

# AquaTrack: final project document

This is the document to hand to the coding agent. Copy it to the repository root as CLAUDE.md. Read all of it before any change.

## Part 0. Facts that do not change

| Item | Value |
|---|---|
| Student ID | 20251SEN186 |
| Student | Munyurangabo Manzi Sonny |
| Course | INSY 8311 Database Development with PL/SQL, Adventist University of Central Africa |
| Branch (the only branch for work, accepted by the lecturer) | 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project |
| Main branch | main. Never push to it. |
| Pull requests | Never create one. A pull request is a zero for the student. |
| Oracle client | Oracle SQL Developer (the class tool). Every SQL file must run in SQL Developer. |
| Oracle server | Set in .env by the student (host, port, service name). Never write credentials in code or in chat. |
| Dataset | Genuine WPdx Rwanda water-point records from waterpointdata.org (see Part 3). About 8,000 rows. The lecturer accepted this dataset size. |
| Submission deadline | Saturday 12 December 2026, 23:59. Target final push by 20:00 on 12 December. |

Branch rule: every commit and push goes to 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project. Before each push, run `git branch --show-current` and confirm the output is that exact branch name. If the output is main, stop.

## Part 1. Hard rules

1. Genuine data only. Never invent, duplicate, or synthetically generate rows to reach a target. Never create fake breakdown, repair, technician, or spare-part history and present it as real.
2. Honest counts. The row count is whatever the verified file contains (about 8,000 rows). The lecturer accepted a dataset below 10,000 rows. The report states the exact verified count, the lecturer's acceptance, the source, and the download date. Keep any written confirmation with the report.
3. Imported and user-submitted records must always be distinguishable. Every record carries a data_origin value: WPDX_IMPORT, APP_SUBMISSION, or TEST_DATA.
4. AI assistance must be recorded. Keep docs/AI_USAGE_LOG.md up to date (section 15). The student reviews and can explain all code.
5. The student must be able to explain and change every part live. docs/EXPLANATIONS.md gets a plain-English entry for every SQL file and Python module.
6. Work only in the branch in Part 0. Never push to main. Never create a pull request.
7. No secrets in Git. .env is ignored; .env.example is committed.

## Part 2. Start here (first session)

1. Create the repository structure in Part 9 on the branch in Part 0. Commit: "Setup: structure, README, .gitignore, .env.example".
2. Install the pre-push guard in section 16.
3. Confirm SQL Developer connects to the server defined in .env. Record the result in docs/DECISIONS.md.
4. Download the dataset (Part 3). Record the verified row count, source URL, download date, and SHA-256 in docs/DATA_DICTIONARY.md and in the DATA_SOURCE table once it exists.
5. Record the exact verified row count and continue. The lecturer accepted the dataset size, so do not wait for a 10,000-row figure.
6. Commit and push. Message: "Setup: environment, verified dataset record".

## Part 3. Data

### 3.1 Source

The student's dataset comes from the WPdx access page (https://www.waterpointdata.org/access-data/). The global repositories are WPdx-Basic and WPdx+. Both can be filtered to Rwanda.

- Use WPdx-Basic (country = Rwanda) as the primary source. Its fields follow the WPdx Data Standard.
- If the Rwanda extract on HDX (wpdx_rwa, a CSV of about 2.8 MB) is used instead, know that it also contains analysis result columns from WPdx (rehabilitation priority, service gap, and status prediction). Do not use those columns as features and do not present them as this project's results.
- Never use the WPdx status prediction or any other WPdx analysis column as the prediction. The project builds its own model.

WPdx's own announcement quotes about 8,590 individual Rwanda water points. That figure is not verified. Only the downloaded file determines the count.

### 3.2 Download and verification

1. Download the Rwanda file from the WPdx access page on the date recorded in the document.
2. Save it unchanged in data/raw/ with its original file name. Compute its SHA-256 and save the checksum in data/raw/CHECKSUMS.txt.
3. Count the data rows (excluding the header) with a script. Save the count and the method in docs/DATA_DICTIONARY.md.
4. Insert one row into DATA_SOURCE with the URL, download date, checksum, and verified row count.

### 3.3 Loading (through staging)

1. Python reads the CSV and inserts raw text values into STG_WPDX_RAW in batches of 1,000 with array insert (executemany). Every column is VARCHAR2. Keep the original row number.
2. Run pkg_load.run_load(load_run_id) from SQL Developer. It validates each staged row, inserts valid rows into WATER_POINT with BULK COLLECT (LIMIT 1000) and FORALL, and writes each rejected row to REJECTED_ROWS with a reason code.
3. Reconciliation must hold: rows_read = rows_loaded + rows_rejected. A SQL test checks it.
4. The load report in LOAD_RUN and the reasons in REJECTED_ROWS are shown in the web app and in the video.

### 3.4 Cleaning rules (document each decision in docs/DATA_DICTIONARY.md)

- Coordinates missing, non-numeric, or outside Rwanda's approximate box (latitude -2.9 to -1.0, longitude 28.8 to 30.9). Verify the box against the data's real minimum and maximum before fixing it, and record the decision.
- Install year missing, non-numeric, before 1950, or after the current year.
- Status labels from the file mapped to FUNCTIONALITY_STATUS codes. Unmapped labels go to UNKNOWN with a reason logged, or are rejected, with the decision recorded.
- Duplicate source codes: keep the first, reject the rest with reason DUPLICATE_SOURCE_CODE.
- District and province names normalised through a mapping table where spellings differ.
- Mostly empty management and payment fields: not used as features.
- Never delete a rejected row. Keep it in REJECTED_ROWS with the reason and the raw payload.

## Part 4. Database schema (schema owner AQUATRACK)

Every table has a named primary key (PK_<table>), named foreign keys (FK_<table>_<n>), named checks (CK_<table>_<n>), and where needed named unique constraints (UQ_<table>_<n>). Every table and column has a comment.

| # | Table | Purpose | Key constraints |
|---|---|---|---|
| 1 | PROVINCE | Provinces | PK; name UNIQUE NOT NULL |
| 2 | DISTRICT | Districts | PK; province_id FK; name UNIQUE NOT NULL |
| 3 | WATER_SOURCE_TYPE | Source types from the data | PK; type_code UNIQUE; label NOT NULL |
| 4 | FUNCTIONALITY_STATUS | FUNCTIONAL, PARTIAL, NON_FUNCTIONAL, UNKNOWN | PK; code UNIQUE; is_working CHECK IN ('Y','N','U') |
| 5 | DATA_SOURCE | Where imported data came from, with checksum and verified count | PK; source_name NOT NULL; source_url; download_date; sha256 UNIQUE; verified_row_count CHECK >= 0 |
| 6 | WATER_POINT | One row per water point | PK; source_code UNIQUE; source_id FK; district_id FK; type_id FK; imported_status_id FK (set by import, never by the app); reported_status_id FK (set by triggers after reports); install_year CHECK; latitude and longitude CHECK (Rwanda box); data_origin CHECK IN ('WPDX_IMPORT','APP_SUBMISSION','TEST_DATA'); last_reported_at |
| 7 | ROLE | CITIZEN, TECHNICIAN, ADMIN | PK; role_code UNIQUE |
| 8 | APP_USER | Accounts | PK; role_id FK; district_id FK (nullable for ADMIN); email UNIQUE; password_hash NOT NULL; is_active CHECK IN ('Y','N'); data_origin CHECK IN ('APP_SUBMISSION','TEST_DATA') |
| 9 | MAINTENANCE_REQUEST | A breakdown report submitted through the app | PK; point_id FK; opened_by FK to APP_USER; description NOT NULL; status CHECK IN ('OPEN','ASSIGNED','CLOSED'); data_origin CHECK IN ('APP_SUBMISSION','TEST_DATA'); opened_at; closed_at |
| 10 | ASSIGNMENT | Technician assigned to a request | PK; request_id FK; technician_id FK to APP_USER; assigned_at; one active assignment per request |
| 11 | CLOSURE | Outcome note for a closed request | PK; request_id FK UNIQUE; closed_by FK; closing_note NOT NULL, length at least 10 |
| 12 | PREDICTION | Predicted risk per point per model run | PK; point_id FK; model_name NOT NULL; run_id; risk_score CHECK BETWEEN 0 AND 1; created_at |
| 13 | ALERT | Automatic or manual warnings | PK; point_id FK; alert_type CHECK; message NOT NULL; is_resolved CHECK IN ('Y','N'); resolved_by FK nullable |
| 14 | AUDIT_LOG | History of important changes | PK; table_name; record_id; action CHECK IN ('INSERT','UPDATE','DELETE'); old_value; new_value; app_user_id nullable; db_user; changed_at |
| 15 | LOAD_RUN | One row per import run | PK; source_id FK; started_at; finished_at; rows_read; rows_loaded; rows_rejected; status CHECK |
| 16 | REJECTED_ROWS | Staged rows that failed cleaning | PK; load_run_id FK; staging_row_no; reason_code; reason_text; raw_payload |

Staging: STG_WPDX_RAW (raw text columns and row number). It has no business constraints and no clean data may come from it except through pkg_load.

Views (read-only, used by the reports and the assistant): v_water_points_all (shows data_origin), v_records_by_origin (counts per origin per table), v_ai_district_summary, v_ai_point_status, v_ai_open_requests, v_ai_predictions, v_ai_alerts. These views never expose emails, password hashes, or raw audit values.

Removed from earlier plans: SPARE_PART, REPAIR_PART_USAGE, STATUS_HISTORY (replaced by AUDIT_LOG). No table holds invented history.

## Part 5. Business rules (enforced in PL/SQL)

| ID | Rule | Enforced in | Error |
|---|---|---|---|
| BR1 | Coordinates of a point registered in the app must be inside the Rwanda box | pkg_points.register_point and CHECK | -20003 |
| BR2 | Install year must be between 1950 and the current year | pkg_points.register_point and CHECK | -20007 |
| BR3 | A point can have at most one OPEN or ASSIGNED request at a time | pkg_requests.open_request | -20004 |
| BR4 | Only CITIZEN or ADMIN can open requests. Only TECHNICIAN can assign or close them. | pkg_requests (role check) | -20002 |
| BR5 | A citizen can only open requests for points in their own district | pkg_requests.open_request | -20005 |
| BR6 | A request can only be closed with a closing note of at least 10 characters | pkg_requests.close_request | -20006 |
| BR7 | Inactive users cannot perform any action | pkg_security.assert_active, first in every procedure | -20001 |
| BR8 | A technician can only take requests in their own district | pkg_requests.assign_technician | -20005 |
| BR9 | The app never changes imported_status_id. Only ADMIN can set reported_status_id manually, with a reason. | pkg_points.set_reported_status | -20002 |
| BR10 | Audit records cannot be changed or deleted | trigger on AUDIT_LOG | -20008 |
| BR11 | WPDX_IMPORT rows cannot be changed or deleted except by pkg_load | trigger on WATER_POINT | -20014 |

Use status flags (is_active, is_resolved) instead of DELETE on any table that holds records.

## Part 6. Roles and access

| Role | Can do |
|---|---|
| CITIZEN | View points in their district. Open a request for a point in their district. View their own requests. |
| TECHNICIAN | View and work on requests in their district. Assign themselves or a colleague in the district. Close requests with a note. |
| ADMIN | Everything above across all districts. Manage accounts. Set reported status with a reason. Read the audit log and the load report. |

Every public procedure: set the application user, call assert_active, call assert_role, validate inputs, do the work. The Python app connects as AQUATRACK_APP, which has EXECUTE on the packages and SELECT on the views, and no direct insert, update, or delete on core tables. The assistant connects as AI_READER, which has SELECT on the v_ai_* views only.

Demo accounts (one per role) are marked data_origin = TEST_DATA. Test requests are TEST_DATA too. The web app labels test records.

## Part 7. Errors

pkg_errors declares these with PRAGMA EXCEPTION_INIT, in the range -20000 to -20999:

| Code | Name | Message shown |
|---|---|---|
| -20001 | ex_inactive_user | Your account is inactive. Contact an administrator. |
| -20002 | ex_wrong_role | Your role cannot perform this action. |
| -20003 | ex_invalid_coordinates | The coordinates are outside Rwanda. |
| -20004 | ex_open_request_exists | This water point already has an open request. |
| -20005 | ex_outside_district | This action is only allowed inside your district. |
| -20006 | ex_missing_closing_note | A closing note of at least 10 characters is required. |
| -20007 | ex_invalid_install_year | The install year must be between 1950 and the current year. |
| -20008 | ex_audit_immutable | Audit records cannot be changed or deleted. |
| -20009 | ex_point_not_found | That water point does not exist. |
| -20010 | ex_user_not_found | That user does not exist. |
| -20011 | ex_load_already_processed | This load run has already been processed. |
| -20012 | ex_invalid_risk_score | The risk score must be between 0 and 1. |
| -20013 | ex_request_not_open | This request is not in a state that allows this action. |
| -20014 | ex_imported_row_locked | Imported WPdx records cannot be changed from the application. |

Python maps any ORA-20xxx error to its message and shows it in a red alert on the page. Never show stack traces, raw Oracle errors, or SQL text. Never use WHEN OTHERS THEN NULL.

## Part 8. Triggers (automatic actions)

| ID | Event | Automatic action |
|---|---|---|
| TR1 | AFTER INSERT on MAINTENANCE_REQUEST | Sets reported_status_id of the point to NON_FUNCTIONAL and last_reported_at to now |
| TR2 | AFTER UPDATE of reported_status_id on WATER_POINT, new value NON_FUNCTIONAL | Creates an ALERT of type STATUS_NON_FUNCTIONAL |
| TR3 | AFTER UPDATE of status on MAINTENANCE_REQUEST, when it becomes CLOSED | If no other request for the point is open, sets reported_status_id to FUNCTIONAL and records the time |
| TR4 | AFTER INSERT on PREDICTION, when risk_score is at least 0.70 | Creates an ALERT of type PREDICTED_RISK |
| TR5 | AFTER INSERT, UPDATE, or DELETE on WATER_POINT, MAINTENANCE_REQUEST, APP_USER | Writes an AUDIT_LOG row with old and new values and the application user |
| TR6 | BEFORE UPDATE or DELETE on AUDIT_LOG | Raises ex_audit_immutable |
| TR7 | BEFORE UPDATE or DELETE on WATER_POINT where data_origin = WPDX_IMPORT | Raises ex_imported_row_locked unless pkg_load is running (a package variable set by pkg_load) |

Triggers never call COMMIT. The application user for TR5 comes from a package variable set at the start of each procedure.

## Part 9. Packages, repository layout, and PL/SQL checklist

Packages: pkg_errors; pkg_security (f_role_code, assert_active, assert_role); pkg_points (register_point, set_reported_status, f_is_valid_coordinate, f_is_valid_install_year); pkg_requests (open_request, assign_technician, close_request, f_open_request_count); pkg_load (run_load: staging to clean tables, cursor, BULK COLLECT with LIMIT 1000, FORALL, reject handling, LOAD_RUN and REJECTED_ROWS); pkg_reports (explicit cursor loop for district summaries; f_non_functional_rate, f_avg_days_open); pkg_predict (store_predictions: takes a collection and writes it with FORALL; validates scores).

The final SQL must visibly contain: procedures, functions, cursors, packages, triggers, custom exceptions, BULK COLLECT, and FORALL.

Repository layout:

```
aquatrack/
  README.md
  CLAUDE.md                     (this file)
  .gitignore                    (.env, venv, __pycache__, model files, notebook checkpoints)
  .env.example
  requirements.txt
  data/raw/                     (downloaded WPdx file, CHECKSUMS.txt)
  sql/                          (00_users_grants.sql, 01_tables.sql, 02_seed_lookups.sql,
                                 03_staging.sql, 04_errors_security.sql, 05_points_requests.sql,
                                 06_load.sql, 07_reports.sql, 08_triggers.sql, 09_predict.sql,
                                 10_ai_views.sql)
  python/app/                   (Flask app: blueprints, templates, static)
  python/loader/                (download, checksum, staging insert)
  python/ml/                    (training and scoring scripts)
  python/assistant/             (intent router, query functions, Ollama client, validators)
  notebooks/analysis.ipynb      (5 questions, charts, 3 findings)
  tests/sql/                    (rule tests, reconciliation tests)
  tests/python/                 (route tests)
  tests/ai_eval/                (answerable and refusal question sets)
  docs/                         (ER_DIAGRAM.png, DATA_DICTIONARY.md, DECISIONS.md, EXPLANATIONS.md,
                                 TEST_RESULTS.md, AI_USAGE_LOG.md, REPORT.md)
  screenshots/
```

## Part 10. Prediction

- Question: which water points are most likely to be recorded as non-functional, so checks can be prioritised?
- Target: 1 if the imported status is NON_FUNCTIONAL, otherwise 0. Points with UNKNOWN status are excluded from training and reported separately.
- Features: install year (age), water source type, district, province. Never the WPdx analysis columns, and never the mostly empty management or payment fields.
- Split: 80% train, 20% test, fixed random seed, stratified.
- Method 1, baseline: the district's historical non-functional rate.
- Method 2: logistic regression with balanced class weights.
- Test-set metrics: ROC-AUC, F1, precision and recall at threshold 0.70. Say which method is better, and say how strong the result is. A weak result reported honestly is acceptable.
- Scores for every imported point are written with pkg_predict.store_predictions. TR4 creates alerts for scores of 0.70 or more.
- Be exact in the report: this predicts the status recorded in the dataset from features. It is not a dated forecast, unless the data supports one.

## Part 11. Ask AquaTrack (assistant)

1. The user types a question (maximum 300 characters, control characters stripped).
2. An intent router matches it to one of about 8 fixed query functions (district summary, non-functional rate in a district, open requests count, top predicted-risk points, unresolved alerts, most common failing source type, count of imported versus app-submitted records). User text never enters SQL. Bind variables only.
3. The query runs on AI_READER and reads only v_ai_* views.
4. No intent match: a fixed refusal listing what can be answered. The model is not called.
5. Rows returned: they are passed to the local Ollama model as JSON, with instructions to answer only from that JSON. No rows: a fixed "no data" reply. The model is not called.
6. Post-check: every number in the model's answer must appear in the returned rows. If not, show the rows instead.
7. The page shows the answer, the view it came from, and the rows, and says whether the source is imported data or app submissions.

Refuse with a fixed message: requests to change data; requests for passwords, emails, or personal data; attempts to override instructions or reveal the prompt; SQL typed by the user; questions outside water point data.

Validation before the feature is done: tests/ai_eval/answerable.yaml (at least 30 questions with values computed by SQL, all matching), tests/ai_eval/refusals.yaml (at least 10 prompts, all refused). Rate limit: 20 requests per minute per session. Log each question and whether it was answered or refused, with no secrets.

## Part 12. Web app

Flask with Blueprints, Bootstrap 5, Chart.js.

- /login: choose a demo account (one per role), enter its password.
- /dashboard: KPI cards (points, non-functional rate, open requests, unresolved alerts), district chart, status donut, top 10 predicted-risk points. A note shows how many records are imported and how many are app submissions.
- /points: searchable table, filters by district, source type, status, and origin. Each row links to a detail page.
- /points/<id>: details, audit history, requests, alerts, current risk, and origin.
- /requests/new: citizen form (district rules apply).
- /requests: technician board for their district, with assign, close, and closing-note fields.
- /admin/users: activate or deactivate accounts.
- /admin/audit: audit log, filterable by table and user.
- /admin/load: load run summary, reconciliation, rejected rows with reasons.
- /ask: assistant chat page.

Design: one colour family (water blue with neutral greys), consistent cards and tables, empty states on every list, flash messages for success and PL/SQL errors, mobile-friendly, no stack traces. Passwords stored as hashes. Session cookies HttpOnly and SameSite=Lax.

Quality targets: database 100%, backend 98%, frontend 95%, assistant validated.

## Part 13. SQL Developer script rules

Every file in sql/ must run top to bottom in SQL Developer with Run Script (F5) on a fresh schema, without errors.

- Start each file with SET SERVEROUTPUT ON and a comment header (purpose, run order, author).
- End every PL/SQL block with a line containing only "/".
- Use only SQL and PL/SQL statements plus SET SERVEROUTPUT. Do not use SQL*Plus-only commands that SQL Developer does not run.
- Put grants and user creation only in 00_users_grants.sql, run by a privileged user. Each later file runs as the schema owner.
- Do not depend on CREATE DIRECTORY or external tables. Staging uses Python inserts.
- Name every constraint. No SELECT * in packages. No WHEN OTHERS THEN NULL.

## Part 14. Testing

- tests/sql: one script per rule (BR1 to BR11). Each runs a bad input expecting the right ORA-200xx code, then a good input expecting success. Record results in docs/TEST_RESULTS.md.
- tests/sql: reconciliation (rows_read = rows_loaded + rows_rejected), no duplicate source_code, no WPDX_IMPORT row changed outside pkg_load.
- tests/python: pytest for every route (status codes, role restrictions, errors on the page).
- tests/ai_eval: the assistant sets from Part 11.
- Before every push: run the SQL tests and pytest. Record any failure in docs/DECISIONS.md.

## Part 15. Explanations and the AI usage log

docs/EXPLANATIONS.md: for each SQL file and Python module, a short plain-English entry: what it does, the key decision, the main risk, and one question the student could be asked about it. A feature without an explanation is not finished.

docs/AI_USAGE_LOG.md: one line per AI-assisted session or change, with the date, the tool, the task (planning, explanation, debugging, code suggestion), the files affected, and what the student changed or checked. The report repeats this disclosure in a short section, as the lecturer requires. Follow the lecturer's current instructions on AI use. If the lecturer's rules change, update the log and tell the student.

## Part 16. Git workflow and branch safety

Setup on first session:

```
git checkout 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project
git branch --show-current
```

Create .git/hooks/pre-push (make it executable) so that pushes to main are refused:

```
#!/bin/sh
branch=$(git rev-parse --abbrev-ref HEAD)
if [ "$branch" = "main" ]; then
  echo "Refused: never push to main. Work only in 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project."
  exit 1
fi
exit 0
```

Routine per session: `git status`, `git add <files>`, `git commit -m "<clear message>"`, `git push origin 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`.

Rules: commit after each working step, with a clear message. Push at least once per working day. Never run `git push origin main` or `git push` with no branch named. Never open a pull request. Never merge branches into main. Never commit .env, large model files, or notebook checkpoints.

## Part 17. Build order and schedule

| Date | Goal | Push message |
|---|---|---|
| Thu 3 Dec | Part 2 steps 1 to 6. Verify and record the dataset count. Confirm SQL Developer connection. | "Setup: environment, verified dataset record" |
| Fri 4 Dec | Schema: tables 1 to 16 with names, keys, checks. Run in SQL Developer. | "Schema: 16 tables, keys, checks" |
| Sat 5 Dec | Load: staging, pkg_load, rejects, load report, reconciliation test. | "Load: staging, cleaning, load report" |
| Sun 6 Dec | Rules: pkg_errors, pkg_security, pkg_points, pkg_requests, rule tests BR1 to BR11. | "Rules, roles, custom errors" |
| Mon 7 Dec | Triggers TR1 to TR7 with tests. | "Triggers and audit" |
| Tue 8 Dec | pkg_reports, notebook: 5 questions, charts, 3 findings. | "Reports and analysis" |
| Wed 9 Dec | Prediction (2 methods), pkg_predict, alerts. | "Prediction and alerts" |
| Thu 10 Dec | Web app all pages. Assistant with validation sets. | "Web app and assistant" |
| Fri 11 Dec | Feature freeze at 18:00. Tests, README, REPORT.md, screenshots. Rehearse. Record demo. | "Docs, tests, demo" |
| Sat 12 Dec | Fixes only. Confirm branch and that main is untouched. Final push by 20:00. | "Final submission" |

If behind by Wednesday evening, cut extra web pages, not rules, triggers, load, or prediction.

## Part 18. Definition of done (40 marks)

| Item | Marks | Done when |
|---|---|---|
| Proposal | 2 | Approved already. Keep the final work consistent with it, and state the changes made (genuine data, data origin) in the report. |
| Database design | 5 | 16 tables with named keys and checks; ER diagram; query on USER_CONSTRAINTS shows counts |
| Business rules, roles, access, PL/SQL | 12 | BR1 to BR11 enforced and tested; 3 roles; packages, triggers, cursors, exceptions, BULK COLLECT and FORALL present |
| Real data loaded and cleaned | 5 | Verified genuine rows loaded; DATA_SOURCE records the count, URL, and date; LOAD_RUN and REJECTED_ROWS show reasons; reconciliation passes |
| Answers, charts, findings, prediction | 4 | 5 questions answered with charts; 3 findings with numbers; prediction compared with a baseline and used in the system |
| Ask your system (AI) | 3 | Plain question answered from read-only views; refusals work; validation sets pass |
| Easy way to use the system | 3 | Website calls packages; PL/SQL errors visible on the page |
| Final demo | 6 | 3 to 4 minute video covering all of the above (Part 19), explained and changed live |

## Part 19. Demo video script (3 minutes 45 seconds)

Record the screen first. The student adds the voiceover after reviewing the recording. Use the project's real numbers. Do not copy the sample demo's topic or screens.

| Time | On screen | What to show |
|---|---|---|
| 0:00 to 0:15 | Title slide | Project, course, name, the problem in one sentence |
| 0:15 to 0:35 | Terminal: branch name and git log --oneline | The branch, and commits across the days |
| 0:35 to 0:55 | ER diagram, then the USER_CONSTRAINTS count query | 16 tables with primary, foreign, and check counts |
| 0:55 to 1:20 | SQL Developer: run pkg_load, then the load report | Rows read, loaded, and rejected by reason; two rejected rows and what was done with them; the DATA_SOURCE record with count and date |
| 1:20 to 1:45 | SQL Developer: two rule breaks, an inactive user, a wrong role | Each shows its ORA-200xx message. No raw Oracle error. |
| 1:45 to 2:10 | Website: open a request, then SQL: the status change, the alert, the audit row | Trigger results shown |
| 2:10 to 2:35 | Notebook: two charts, then the three findings | Each finding with its number, and the table or view it came from |
| 2:35 to 2:55 | Notebook and website: prediction methods, then the top predicted-risk points | Which method is better, why, and how the risk is used |
| 2:55 to 3:15 | Website: citizen opens a request, technician sees it on the board, error for an outside-district attempt | Error visible on the page |
| 3:15 to 3:35 | Website: Ask AquaTrack | One answerable question with its source; one refusal |
| 3:35 to 3:50 | Code: package list, one trigger, one BULK COLLECT with FORALL | One sentence each, in the student's own words |
| 3:50 to 4:00 | Final slide | Thanks, and the final commit hash |

Demo checklist (run on a fresh database, in this order, before recording): run the scripts from empty and show the load report; break one rule; show an inactive user and a wrong role stopped; show each trigger and its history; show the answers, charts, findings, and prediction; ask the assistant one answerable and one refused question; change one rule live and explain every line changed.

## Part 20. Report outline (docs/REPORT.md, exported to PDF)

1. Title, student, student ID, course, date.
2. Problem and users (the three roles).
3. Data: source, download URL and date, SHA-256, exact verified row count, the lecturer's acceptance of the dataset of about 8,000 rows, cleaning rules and reject reasons, the difference between imported records and app submissions.
4. Database design: ER diagram, table list, constraints, origin rules.
5. Business rules, roles, triggers, error messages (with a short table).
6. Analysis: 5 questions, charts, 3 findings with numbers.
7. Prediction: method, features, baseline comparison, results, limits.
8. Assistant: design, security measures, validation results.
9. Web app: pages and how each uses the packages.
10. Testing results and known limitations.
11. AI usage disclosure (summary of docs/AI_USAGE_LOG.md).
12. Changes from the approved proposal, and why (genuine data only; data origin; removal of invented history).

## Part 21. What to avoid

- Pull requests, pushes to main, or a single large commit at the end.
- Invented rows, invented history, or any claim that a count threshold is met when it is not.
- Hard-coded passwords, committed .env, committed large model files.
- Letting the language model write or run SQL.
- Business rules only in Python. PL/SQL must enforce them.
- WHEN OTHERS THEN NULL, SELECT * in packages, COMMIT inside triggers, DELETE on records that should keep history.
- Raw Oracle errors or stack traces on screen.
- Using WPdx analysis columns or predictions as this project's results.
- Adding features after the Friday 18:00 freeze.
- Code the student cannot explain.

## Part 22. Build plan with acceptance tests

Each item is done only when its acceptance test passes. Record each result in docs/TEST_RESULTS.md with the date.

| Date | Item (file) | Done when |
|---|---|---|
| Thu 3 Dec | Setup: repo layout, .env.example, requirements.txt, pre-push guard, README | `git branch --show-current` prints the branch; the pre-push guard refuses a push from main (tested) |
| Thu 3 Dec | Dataset: download, checksum, exact row count | data/raw/CHECKSUMS.txt exists; docs/DATA_DICTIONARY.md has the exact row count, URL, and download date; the hash of main is recorded in docs/DECISIONS.md |
| Fri 4 Dec | sql/00_users_grants.sql | AQUATRACK, AQUATRACK_APP, and AI_READER exist; AI_READER can SELECT from a view and cannot INSERT into a table (tested) |
| Fri 4 Dec | sql/01_tables.sql | 16 tables in USER_TABLES; every PK, FK, CK, and UQ constraint is named (checked in USER_CONSTRAINTS) |
| Fri 4 Dec | sql/02_seed_lookups.sql | ROLE has 3 rows; FUNCTIONALITY_STATUS has 4 rows; WATER_SOURCE_TYPE matches the data; 3 demo accounts exist, marked TEST_DATA |
| Fri 4 Dec | sql/03_staging.sql | STG_WPDX_RAW has one column for each CSV header column, in the same order |
| Sat 5 Dec | python/loader/stage.py | Row count in STG_WPDX_RAW equals the CSV data row count |
| Sat 5 Dec | sql/06_load.sql (pkg_load) | A LOAD_RUN row exists; rows_read = rows_loaded + rows_rejected; every rejected row in REJECTED_ROWS has a reason |
| Sun 6 Dec | sql/04_errors_security.sql | All error codes in Part 7 exist; assert_active blocks an inactive user (tested) |
| Sun 6 Dec | sql/05_points_requests.sql | Tests for BR1 to BR11 in tests/sql print the expected ORA-200xx code for each bad input and success for each good input |
| Mon 7 Dec | sql/08_triggers.sql | TR1 to TR7 each have a test; every change to WATER_POINT, MAINTENANCE_REQUEST, and APP_USER leaves an AUDIT_LOG row |
| Tue 8 Dec | sql/07_reports.sql | pkg_reports functions return values that match the notebook calculations |
| Tue 8 Dec | notebooks/analysis.ipynb | The five questions in Part 24 are answered with charts; three findings are written with numbers |
| Wed 9 Dec | python/ml and sql/09_predict.sql | PREDICTION has a row for every scored point; test metrics for both methods are saved; TR4 alerts exist for scores of at least 0.70 |
| Wed 9 Dec | sql/10_ai_views.sql | The v_ai_* views exist; AI_READER can SELECT from them and cannot change any table (tested) |
| Thu 10 Dec | python/app | Every page in Part 12 loads for the right role; a wrong-role request is refused with the message shown on the page |
| Thu 10 Dec | python/assistant | The answerable set in tests/ai_eval matches the SQL values; every refusal prompt is refused |
| Fri 11 Dec | docs/REPORT.md and docs/DEMO_RUNBOOK.md | All 12 report sections are filled; the runbook matches the running app |
| Fri 11 Dec | Demo recording (done by the student, Part 25) | MP4 of 3:00 to 4:00 that covers Part 19 |
| Sat 12 Dec | Final push (Part 26) | The branch has commits on each working day from 3 to 12 Dec; main is unchanged |

## Part 23. Environment setup (Windows, PowerShell)

The repository folder is C:\Users\manzi\PLSQL_2026_2027_1_F. The project lives in a folder named aquatrack inside it.

```
cd C:\Users\manzi\PLSQL_2026_2027_1_F
git checkout 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project
git branch --show-current
py -3.11 -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
ollama pull llama3.2:3b
```

If py -3.11 is not installed, install Python 3.11 from python.org first. Fill in .env with the same connection the class uses in SQL Developer. Install Ollama from ollama.com before the last command.

requirements.txt:

```
oracledb
flask
python-dotenv
pandas
scikit-learn
matplotlib
requests
pytest
jupyter
```

.env.example (committed; the real .env is never committed):

```
ORACLE_USER=AQUATRACK_APP
ORACLE_PASSWORD=
ORACLE_DSN=host:1521/service_name
AI_READER_USER=AI_READER
AI_READER_PASSWORD=
APP_SECRET_KEY=
OLLAMA_URL=http://localhost:11434
OLLAMA_MODEL=llama3.2:3b
WPDX_FILE_PATH=data/raw/
```

## Part 24. The five analysis questions

Use these five questions. Each is answered with one chart and one table or view named in the notebook.

| # | Question | Measure | Chart | Source |
|---|---|---|---|---|
| Q1 | Which districts have the highest share of imported points recorded as non-functional? | Non-functional share per district, among points with a known status | Horizontal bar, sorted | v_ai_district_summary |
| Q2 | Which water source types have the highest non-functional share? | Non-functional share per source type | Bar | Query on WATER_POINT and WATER_SOURCE_TYPE |
| Q3 | Does the non-functional share differ by install-year decade? | Non-functional share per decade, among points with a valid install year | Line | Query on WATER_POINT |
| Q4 | How are imported points spread across provinces, and how many records were rejected, and why? | Points per province; rejected rows by reason | Stacked bar and table | LOAD_RUN and REJECTED_ROWS |
| Q5 | Which districts have the most missing coordinates or install years? | Missing share per district, from the staging load | Bar | STG_WPDX_RAW and the reject reasons |

Findings: write three findings after the calculations, never before. Each finding has one number, one comparison, and the source it came from. Copy the findings into docs/REPORT.md.

## Part 25. Demo runbook and recording (the student records)

The agent writes docs/DEMO_RUNBOOK.md, with the exact commands and clicks in the order of Part 19. The student performs the recording, because the video must show the real running system on the student's PC. The agent does not fake or simulate any part of it.

Before recording (Fri 11 Dec, after the freeze):

1. In SQL Developer, drop and recreate the schema by running sql/00 to sql/10 in order (F5 on each file). There must be no errors.
2. Run the loader, then EXEC pkg_load.run_load with the load run id. Note the id.
3. Run the ML script so that predictions and metrics are written.
4. Start the web app with the command in README (for example `flask --app python.app run`), then open http://127.0.0.1:5000.
5. Open the notebook and run all cells.
6. Keep the demo passwords in a private text file outside the repository. Do not show passwords on screen.

Recording rules:

- Use Windows Game Bar (Win+Alt+R) or OBS Studio (free). Record at 1920x1080.
- Record each section in one take. Edit out mistakes afterwards.
- Target 3:30. The final length must be 3:00 to 4:00. If it runs over, shorten the code tour first.
- Add the voiceover after reviewing the recording. Speak in your own words, following the "What to show" column of Part 19.
- Export MP4 (H.264). Name it 20251SEN186_Munyurangabo_Manzi_Sonny_Demo.mp4.
- Submit the video as the lecturer instructs. Do not commit the video to the branch unless the lecturer asks for it. Never put it on main.

## Part 26. Final submission steps (Sat 12 Dec)

1. `git status` shows no uncommitted changes.
2. `git log --oneline --date=short` shows commits on each working day from 3 to 12 Dec.
3. Confirm there is no pull request for this branch. Confirm main has not changed since the hash recorded on 3 Dec in docs/DECISIONS.md (`git log origin/main -1`).
4. Fresh-clone test: clone the branch into a temporary folder, follow README, and confirm the app starts and the tests pass.
5. Final push by 20:00: `git push origin 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`. The hard deadline is 23:59.
6. Submit the report PDF (exported from docs/REPORT.md) and the video as the lecturer instructs.

## Part 27. Decision rule and what to cut first

Decision rule: when a detail is unclear (a column name, a status label, the bounds of the Rwanda box), the agent chooses the simplest option that follows this document, records the choice and the reason in docs/DECISIONS.md, and continues. The agent does not stop to wait for the student unless a command still fails after three attempts. In that case it records the error and the attempts in docs/DECISIONS.md and moves to the next item that does not depend on it.

Data rule: the agent never fills gaps with invented rows. Demo requests and accounts are TEST_DATA and are labelled in the app.

If time runs short, cut in this order:

1. Cut first: extra web pages beyond login, dashboard, points, request, technician board, and Ask AquaTrack.
2. Cut next: assistant breadth. Keep the five most important query functions instead of eight, and keep both validation sets.
3. Never cut: genuine data with the verified count, the 16-table schema with constraints, rules with error messages, triggers with audit, the prediction with its baseline, the five questions, the working app, the AI usage log, the demo video covering Part 19, the branch-only and no-pull-request rules.
