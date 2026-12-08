# 9. Live demonstration guide (24 steps, about 30–35 minutes)

**Prepare before the session:** the database is installed and imported, the tests have run once, the app is
running, and SQL Developer is open as SOKOTRUST. Keep `import_run.log`, `tests/test_report.txt` and the ER
diagram open in tabs. Run `61_revert_rule_change.sql` if you rehearsed step 22.

| # | Show | How / what to say |
|---|---|---|
| 1 | Problem | Rwanda has marketplaces, but the Trust Seal certifies platforms, not sellers. Consumers lose money to unreliable individual sellers. Law 011/2026 duties: licence, 72 h, 15 days, no fake reviews |
| 2 | Objectives and users | README table of six roles; "every action checks role and account status" |
| 3 | Git | `git branch`, `git log --oneline --graph --all`, the GitHub page |
| 4 | ER diagram | `docs/diagrams/sokotrust_erd_overview.png`, then zoom into `sokotrust_erd.svg`; explain the 6 groups |
| 5 | Tables and constraints | `SELECT table_name FROM user_tables ORDER BY 1;` · `SELECT constraint_name, constraint_type, search_condition FROM user_constraints WHERE table_name='ORDERS';` |
| 6 | Olist import | Explain staging → validation → BULK COLLECT/FORALL; show `14_body_import.sql` (one entity) |
| 7 | Successful and rejected rows | `SELECT * FROM v_import_report;` `SELECT * FROM v_import_reject_reasons;` and a few raw rows from `import_rejects` |
| 8 | Packages | `SELECT object_name, object_type, status FROM user_objects WHERE object_type LIKE 'PACKAGE%';` Open `SECURITY_PKG.REQUIRE` |
| 9 | Eight rules | `docs/02_business_rules.md`: package layer + database layer for each rule |
| 10 | Licence verification | App: `nyamirambo_mart` tries to add a product → refused. `rdb_officer` verifies → retry works. RDB suspends → products disappear from the consumer shop |
| 11 | Complaint deadline alerts | App: consumer files a complaint. SQL: `EXEC test_support_pkg.backdate_complaint(<id>, 4); EXEC complaint_pkg.check_ack_deadlines;` → alert in the Compliance → Alerts page |
| 12 | Review validation, suspicious reviews | Review of an undelivered order refused; Q3 tab; flags from the real Olist data |
| 13 | Late delivery, refund | Q4/Q5 tabs; consumer requests a refund on an on-time order (refused) and on a late one (accepted) |
| 14 | Trust Score | Seller → Trust Score page (explanation + history); compliance officer dismisses a violation → score rises |
| 15 | Automatic suspension | Record 2 more violations for a seller with 1 → status SUSPENDED, AUTO_SUSPEND decision, products hidden |
| 16 | Triggers | `SELECT trigger_name, trigger_type, triggering_event, table_name FROM user_triggers ORDER BY table_name;` Explain the compound-trigger pattern and execution order (`docs/01_architecture.md` §1.4) |
| 17 | Audit and evidence | RICA → Seller histories: evidence from before and after the status change; Audit history filtered on DENIED |
| 18 | Role dashboards | Log in as each role. RICA has no action buttons; admin creates a user and assigns a role |
| 19 | Analytics | Compliance → Analytics: KPIs, Q1–Q5 tabs, three findings (`docs/10_final_report.md` §6) |
| 20 | Predictions | Predictions page: back-test chart, MAE of both methods, best method, next-month forecast |
| 21 | AI assistant | The four questions of `docs/06_ai_assistant.md` §6.4, the "Sources" expander, the DELETE button |
| 22 | Live rule change | Run `database/60_live_rule_change.sql` part A (config 10→5) and part B (package body v2, recompile, before/after) |
| 23 | Direct SQL | Run `database/70_direct_sql_demo.sql` (F5): every statement fails with the rule's error, then the DENIED audit rows |
| 24 | Test results | `tests/test_report.txt` / `docs/test_results.md`: PASS/FAIL counts per area; `pytest app/tests` |

**If something fails live:** show the Oracle error message. It is the database enforcing a rule, which is itself
part of the demonstration. Keep `install.log` ready to prove that all objects are VALID.
