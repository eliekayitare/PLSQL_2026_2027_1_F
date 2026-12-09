# Airport Lost & Found System
**Student:** Cynthia Rugira (29581) · **Course:** INSY 8311 Database Development with PL/SQL · **Instructor:** Elie Kayitare
**Deadline:** 12 December 2026, 23:59 · **Branch:** `29581_cynthia_rugira_project`

## 1. Problem
Every day airport staff find thousands of items passengers leave behind, and passengers have no clear way to get them back.
This system lets passengers report lost items, officers log found items and match them, and admins see trends and a
forecast of how busy each airport will be. **Option B**: one PL/SQL procedure per user action, printed with DBMS_OUTPUT.

## 2. Real data
Airports Authority of India, *Day, Airport City and Item wise list of items lost and found in Airports under AAI*
(https://dataful.in/datasets/21448/ - original list https://aai.aero/en/lost-found/item-list).
82,560 found-item rows, 26 airport cities, 2025-2026. A date range with 15,000-20,000 rows is loaded.
Update README.md. Add a section "Data note" saying exactly this in clear English:
The AAI dataset on dataful.in (https://dataful.in/datasets/21448/) requires payment to download, so it could not be used.
A synthetic file with the same 7 columns (lost_found.csv, item codes starting with SYN) was used as a stand-in.
The same loader works unchanged on the real AAI CSV: put it in C:\lf_data as lost_found.csv and run pkg_load.load_found_items again.
All findings in this project come from synthetic data and are not real-world findings.


## 3. Roles
| Role | Can do |
|---|---|
| PASSENGER | report a lost item, search found items, see own reports/claims/notifications, request a claim, add ID type |
| OFFICER | record found items, suggest/propose/confirm/reject matches, approve/reject claims, hand over items, mark old items for disposal - **only at own airport** |
| ADMIN | everything, plus: load data, manage users, approve costly-item claims, read history, run forecast and the 5 questions |

## 4. Business rules (all in PL/SQL)
| # | Rule | Where enforced | Error |
|---|---|---|---|
| 1 | Valid data: known airport/category, date not in the future, terminal Domestic/International | packages + `trg_found_item_rules` | -20001 |
| 2 | A match must be same airport, same category, found on/after the loss date | `trg_match_rules` | -20002 |
| 3 | A RETURNED item cannot be matched or claimed again | `trg_match_rules`, `trg_block_bad_claim`, `trg_found_item_rules` | -20003 |
| 4 | A claim is approved only if the match is CONFIRMED and the passenger gave an ID type | `pkg_claims` | -20004 |
| 5 | Costly items (gold, cash, phones...) - only an ADMIN approves the claim | `pkg_claims`, `trg_costly_alert` | -20005 |
| 6 | An officer works only at their own airport; officers must have an airport | `pkg_security`, `trg_user_rules` | -20006 |
| 7 | Items unclaimed over 90 days become FOR_DISPOSAL and can no longer be matched or claimed | `pkg_items.mark_for_disposal`, triggers | -20007 |
Security errors: -20010 not logged in · -20011 inactive account · -20012 wrong role · -20013 unknown user · -20014 not found · -20015 wrong status · -20016 not your record · -20017 bad input.

## 5. Files and RUN ORDER
Open SQL Developer. Script 00 runs as **SYSTEM**; all other scripts run as **lf_app**. Turn on *View > DBMS Output* and use *Run Script (F5)*.

| Step | File | What it does |
|---|---|---|
| 0 | `sql/00_setup_system.sql` (SYSTEM) | creates `lf_app`, `ai_reader`, folder `data_dir` (create `C:\lf_data` and put `lost_found.csv` in it first) |
| 1 | `sql/01_create_tables.sql` | 12 tables, 3 roles, first admin |
| 2 | `sql/02_staging_external.sql` | external staging table over the CSV + counts per month |
| 3 | `sql/03_pkg_security.sql` | custom exceptions, login, role / active / airport checks |
| 4 | `sql/04_pkg_items.sql` | record/search items, costly test, 90-day rule |
| 5 | `sql/05_pkg_load.sql` | cleaning + BULK COLLECT / FORALL loader + load report |
| - | **load the data** (below) | |
| 6 | `sql/06_views.sql` | views for the 5 questions, forecast data, AI access |
| 7 | `sql/07_pkg_actions.sql` | notifications, lost reports, matches, claims |
| 8 | `sql/08_pkg_admin.sql` | users, history, questions, forecast |
| 9 | `sql/09_triggers.sql` | automatic actions + history triggers |
| 10 | `sql/10_seed_demo_users.sql` | officers, passengers, one inactive user |
| 11 | `sql/11_demo_flow.sql` | the full story (use for the video) |
| 12 | `sql/12_rule_tests.sql` | every rule must print PASS |
| 13 | `sql/13_run_forecast_and_ask.sql` | forecast + the 5 questions |
| - | `notebooks/01_charts_findings_prediction.ipynb` | charts, findings, forecast chart |
| - | `notebooks/02_ask_your_system.ipynb` | AI questions (Ollama) |
| - | `sql/99_reset_all.sql` | wipes everything to start again |

**Load the data** (after script 5), in one worksheet:
```sql
SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC pkg_security.login('admin');
EXEC pkg_load.load_found_items(DATE '2026-01-01', DATE '2026-05-31');   -- pick a range that gives 15,000-20,000 rows
```
Look at the LOAD REPORT. If the loaded number is not between 15,000 and 20,000, widen or narrow the dates and run it again.

## 6. Trigger list (automatic actions)
`trg_costly_alert`, `trg_match_rules`, `trg_match_notify`, `trg_match_confirmed`, `trg_block_bad_claim`, `trg_claim_collected`, `trg_forecast_alert`, `trg_user_rules`, `trg_found_item_rules`, plus 4 history triggers `trg_audit_*`.

## 7. Screenshots (add yours to `screenshots/` and link them here)
- [ ] Table list with 12 tables + staging
- [ ] LOAD REPORT output
- [ ] REJECTED_ROWS sample with reasons
- [ ] 11_demo_flow output, including the BLOCKED rule 4 line
- [ ] 12_rule_tests all PASS
- [ ] History (`pkg_admin.show_history`)
- [ ] Charts Q1-Q5, forecast accuracy and forecast chart
- [ ] Notebook 2: a question, its SQL and answer; the blocked attacks

-- ## 8. Not tested?
-- Anything that is not obviously working: paste the error into the chat and fix it before you -- -- continue.
