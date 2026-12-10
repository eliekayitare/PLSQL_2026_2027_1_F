# Demo guide check – Rwanda Youth Employment & Labour Market Insights

The instructor's demo guide (14 steps) compared with this project. ✅ = ready.

| # | Demo step | Our project | Where to show it |
|---|---|---|---|
| 1 | Problem, users, data source and size (30 s) | Youth (16-30) unemployment in Rwanda; roles **Admin, Analyst, Officer**; NISR Labour Force Survey 2017-2025, **724,015 rows staged**, 433,443 loaded | say it (intro) |
| 2 | Own branch, many small commits | branch `20251SEN254_RWIGAMBA_IRAKOZE_CORBAN_final_project`, one commit per step, never `main` | `git branch`, `git log --oneline` |
| 3 | ER diagram, why each table exists | 23 tables in 8 groups (reference, rules, security, loading, unstructured, clean data, results, monitoring) | `docs/ERD.png` |
| 4 | Design exists in Oracle: keys and checks per table | one query: primary / foreign / check / unique per table + total | `23_demo.sql` part 4 |
| 5 | Load real data live, report, rejected rows kept | external table → staging → `clean_pkg` (BULK COLLECT 5000, 15 checks, FORALL SAVE EXCEPTIONS) → load report (balance OK) → reasons → rejected rows with original line | `23_demo.sql` part 5, or website Data loading |
| 6 | Break a business rule: blocked, then passes | youth max age 40 blocked (allowed 24-35), 35 passes; approving a DRAFT report blocked, submitted one passes; last admin cannot be deactivated | `23_demo.sql` part 6 |
| 7 | Inactive account and wrong role, inside PL/SQL | analyst2 (inactive) blocked; officer1 loading data / approving blocked; analyst1 passes. Every action calls `sec_pkg.authorize` | `23_demo.sql` part 7 |
| 8 | Triggers (4+) firing, list and explain | 10 triggers: derive youth flag, protect approved reports, protect rejected rows, lock account, reject-rate alert, forecast alert, 4 audit triggers | `23_demo.sql` part 8, `15_test_triggers.sql` |
| 9 | History: who, what changed, when (application user) | `AUDIT_LOG.app_username` = admin / analyst1…, old → new values, approvals, user status, refused actions | `23_demo.sql` part 9, website History |
| 10 | Questions answered with charts from Oracle views + findings with numbers | Q1-Q6, 9 charts from `V_Q…` views in the notebook, computed findings and measures | `notebook/analysis.ipynb` |
| 11 | Prediction: 2 methods, same test years, smaller error used, stored and used | linear vs Holt on 2023-2025, Holt MAE 8.24 vs 10.48; stored in `FORECAST`; used by trigger 7, website, AI, Q6 measure | `23_demo.sql` part 11, notebook Q6 |
| 12 | Ask in plain words, read-only AI, source named, says when it has no data | LFS_AI SELECT on 10 views only; every answer ends with **[Source: Oracle view …]**; off-topic → "I don't have data about that" | website Ask the system, `ai/test_ask.py` |
| 13 | Simple UI with no business rules, PL/SQL errors shown | Streamlit, connects as LFS_APP (EXECUTE only); e.g. youth max age 40 → the package's message on the page | website Business rules |
| 14 | Live rule change | rules are rows in `SYSTEM_PARAMETER` (changed live, no recompile) or constants in `forecast_pkg` | `23_demo.sql` part 14 |

## Golden rule of the AI
A number is given **only** when it was read from an Oracle view, and the answer names that view.
Anything outside the data gets "Sorry, I don't have data about that…"; an unfinished question or an
unclear year gets a request to complete it. `test_ask.py` checks this for every question.

## Before the demo (practice once)
1. Fresh run: `install_all.sql` (about 15 minutes) → "ALL CHECKS PASSED".
2. `23_demo.sql` part by part.
3. Notebook: Restart & Run All.
4. Website: the 3 logins and Ask the system.
