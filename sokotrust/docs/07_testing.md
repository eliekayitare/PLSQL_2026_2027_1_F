# 7. Testing plan

## 7.1 Approach

* **Self-recording tests.** `TEST_PKG.EXPECT_OK / EXPECT_ERROR / EXPECT_VALUE` run each test with
  `EXECUTE IMMEDIATE` and store the **actual** Oracle result in TEST_RESULTS, with PASS only when the observed
  error code or value matches. Nothing is pre-filled.
* **Direct SQL bypass.** Tests marked "DIRECT SQL" use plain INSERT/UPDATE/DELETE as the schema owner, with no
  application user in the context. They prove that triggers and constraints protect the data by themselves.
* **Time simulation.** Deadlines (72 h, 15 days, licence expiry, late delivery) are tested by back-dating
  through `TEST_SUPPORT_PKG` in MAINTENANCE mode. This mode can only be set by the schema owner, and every use
  is audited.
* **Re-runnable.** Each run creates its own sellers and users with a run-number suffix.

## 7.2 How to run

```
sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/FREEPDB1
SQL> @tests/00_test_framework.sql
SQL> @tests/10_run_all_tests.sql      -- prints PASS/FAIL per test and a summary
SQL> @tests/20_test_report.sql        -- table: Test ID | description | expected | actual | status
sqlplus soko_ai/"SokoAI#2026"@localhost:1521/FREEPDB1 @tests/30_ai_readonly_test.sql
python -m pytest app/tests -q
python app/export_test_results.py     -- writes docs/test_results.md and .csv for the report
```

Run the suite **after** `50_run_import.sql`, because the IM, AN and PR tests check the imported data.
The Rule 5 tests create 11 reviews "today", so avoid running across midnight.

## 7.3 Test catalogue (128 Oracle checks + 9 AI read-only checks + 21 Python unit tests)

| Area | IDs | What is covered |
|---|---|---|
| Setup | SET01 | Test seller registration (account, profile, licence) |
| Tables and constraints | TC01–TC07 | PK, FK, NOT NULL, CHECK, UNIQUE (via package and via index), RDB format |
| Roles and accounts | SEC01–SEC13 | Login OK / wrong password; wrong role for RDB, RICA (read-only) and order actions; self-registration as ADMIN; deactivation blocks actions and login; reactivation; hashed passwords; no plain-text passwords; no deleting users |
| Rule 1 | R101–R116 | Pending seller cannot list products; direct SQL activation, verification and visibility blocked; RDB verify → ACTIVE; suspend → BLOCKED and products hidden; blocked sale through package and through SQL; reinstate → restored; RDB number mismatch; nightly expiry → EXPIRED, BLOCKED, hidden, alert |
| Rule 6 | R601–R615 | Insert as DELIVERED; approve before payment; underpayment (package and SQL); invalid method; exact payment; total frozen; skipped and backward transitions; full sequence; no deleting orders or payments |
| Rule 4 | R401–R409 | Not delivered (package and SQL); wrong customer; score 6 / 0; valid review; second review; no edits |
| Rule 5 | R501–R506 | 10 reviews → no flag; 11 → flag + alert + 11 suspicious reviews; score lowered; flag cannot be removed |
| Rule 2 | R201–R208 | Deadlines 72 h / 15 d; deadline edit blocked; wrong seller; fake flag before deadline; overdue → alert; on time → evidence, no alert |
| Rule 3 | R301–R307 | Response before acknowledgement; no text; on time; overdue → violation and lower score; flag cannot be undone; complaint cannot be deleted |
| Rule 7 | R701–R709 | No refund for on-time orders; late delivery → flag, days, alert, lower score; direct SQL refund; another consumer; eligible refund; payment REFUNDED only after the refund is paid; approve and pay |
| Trust Score and Rule 8 | R801–R815 | Suspension without a decision; score overwrite; history edit; explanation; 3 violations → auto-suspension and hidden products; unsuspend via SQL blocked; dismissal raises the score; reactivation restores products; evidence survives; score below 40 → suspension; reactivation refused; weights restored |
| Triggers | TR01–TR06 | Statement-level immutability (evidence, audit, decisions); no deleting sellers or violations; violation status change needs a compliance officer |
| Audit and evidence | AU01–AU04, R811 | Officer recorded as actor; DENIED attempts kept after rollback; configuration old/new values; RICA view |
| Data import | IM01–IM06 | All runs finished; processed = imported + rejected; all rejects logged; payments = totals; simulated flag; late flag consistent |
| Analytics | AN01–AN02 | All six questions return data; view equals a direct count |
| Prediction | PR01–PR04 | Run stored; one best method; MAE recomputes; best = lowest MAE |
| AI read-only | AI01–AI09 | As SOKO_AI: views readable; tables, DML, EXECUTE and DDL refused |
| AI guard (Python) | 21 pytest cases | Allowed and blocked queries, unsupported question, empty result |
| Web app integration | manual checklist below | |

## 7.4 Web application integration checklist (manual, record the results)

| ID | Step | Expected |
|---|---|---|
| WEB01 | Log in as `consumer2` after the admin deactivated it | Error "Account is INACTIVE" |
| WEB02 | `nyamirambo_mart` → Products → Add | Error "Rule 1 …" |
| WEB03 | `rdb_officer` verifies DEMO-LIC-0002 | nyamirambo_mart can sell |
| WEB04 | `consumer1` orders a product and pays 1 RWF less | Error "Rule 6 …" |
| WEB05 | Pay the exact total; seller approves, ships; consumer confirms | DELIVERED |
| WEB06 | Consumer reviews twice | Second attempt refused (Rule 4) |
| WEB07 | Consumer files a complaint; seller acknowledges and responds | Status RESPONDED, evidence on the RICA screen |
| WEB08 | RICA inspector looks for any action button | None (read-only) |
| WEB09 | Admin changes SUSPICIOUS_5STAR_THRESHOLD to 0 | Refused (range 1–1000) |
| WEB10 | AI page: the four demo questions + the DELETE button | Answers with sources; DELETE refused by Oracle |

## 7.5 Results

Results are produced by your run (`tests/test_run.log`, `tests/test_report.txt`, `docs/test_results.md`).
The only results recorded while building this project are the Python ones: **21/21 AI guard tests passed**,
the staging loader read the supplied customers file (99,441 rows), and the Streamlit login page rendered
without errors in a headless smoke test. The Oracle scripts were written for Oracle 19c–23ai but **could not
be executed in the build environment** (no Oracle instance available), so the first install must be checked
in `install.log` (no invalid objects, no errors). Report any FAIL honestly and fix it before the demonstration.
