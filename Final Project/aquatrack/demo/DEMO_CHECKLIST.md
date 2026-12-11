# AquaTrack Lecturer Demo Checklist Mapping

Each of the seven required lecturer checklist items maps cleanly to its exact step in [DEMO_RUNBOOK.md](DEMO_RUNBOOK.md):

| Checklist # | Lecturer Requirement | Mapped Demo Step(s) | Exact Evidence Shown |
|---|---|---|---|
| **1** | Run scripts from clean state & show load report reconciliation | **Step 4** (`0:40–0:50`), **Step 5** (`0:50–1:10`) | `USER_CONSTRAINTS` proof across all 16 tables + `LOAD_RUN` (`6,114` read = `6,108` loaded + `6` `INVALID_INSTALL_YEAR` rejected) on `/admin/load` and SQL |
| **2** | Break one business rule on web form cleanly (friendly message, nothing saved) | **Step 6** (`1:10–1:25`), **Step 13** (`3:10–3:25`) | Fault form `/requests/new` short description `"Broken"` (6 chars `< 10` rule) + invalid coordinates (`latitude=10.0`) on `/points` show clean red banners without raw `ORA-` text |
| **3** | Show inactive user and wrong role stopped in web UI and PL/SQL package | **Step 7** (`1:25–1:40`) | Web logins blocked for `demo_inactive` (`Your account is inactive`) and `demo_viewer` on `/admin/users` (`403 Access Restricted`), plus `demo/queries/step07_blocked_calls.sql` (`ORA-20001`, `ORA-20002`) |
| **4** | Show triggers firing, audit history (`who, what, when`), and clean rollback | **Step 8** (`1:40–2:00`), **Step 9** (`2:00–2:10`) | Transaction in `demo/queries/step08_triggers_rollback.sql` fires `TR1`, `TR2`, `TR5a/b` then `ROLLBACK`; `/admin/audit` displays `app_user_id`, `db_user`, action, old/new values, and timestamp |
| **5** | Show Q1–Q5 answers, charts, and 3 quantified findings from verified data | **Step 10** (`2:10–2:35`) | `notebooks/analysis.ipynb` charts & findings (`6,108` clean rows, Ruhango `308/308 = 100.0%` verified from `status_clean`, Borehole `100.0%`, Gicumbi `62.58%` missing `install_year`) |
| **6** | Compare baseline vs logistic regression & show where predicted risk appears | **Step 11** (`2:35–2:55`) | Balanced Logistic Regression ROC-AUC `0.8547` vs District Baseline `0.7683` (`+0.0864`), plus risk scores on `/repair-priority` and `/points/<id>` |
| **7** | Ask AI assistant one answerable + one refusal, and perform live rule change + revert | **Step 12** (`2:55–3:10`), **Step 14** (`3:25–3:50`) | Ask INTITI answers `"How many water points are there in Rwanda?"` (`3,735 + 239 + 2,134 + 0 = 6,108` via `v_ai_*`), refuses `"what is my password?"`; Step 14 backs up `PKG_REQUESTS`, edits `c_min_desc_len` (`10 -> 5`), recompiles, retries `"Broken"` -> succeeds, then reverts to `10` |
