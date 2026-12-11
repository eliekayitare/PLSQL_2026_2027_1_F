# Household Service-Access Equity Monitor (Nigeria MICS 2021)

**Student:** Mpole Qketzia  
**Student ID:** 29027  
**Course:** INSY 8311 Database Development with PL/SQL  
**Project Type:** Individual Final Project  
**Branch:** `29027_Mpole_Qketzia_finalproject`

## 1. Problem
Households in Nigeria do not have equal access to basic services like safe drinking water, sanitation, electricity, clean cooking, and basic handwashing. The gap is visible across states, urban/rural areas, and wealth groups. This project builds an Oracle + PL/SQL system that loads real MICS 2021 household data, cleans it, enforces business rules, tracks changes, computes equity scores, predicts future risk, and gives users clear reports.

## 2. Users and Roles
| Role | What they can do |
|---|---|
| `DATA_OFFICER` | Load staging data, run cleaning, review rejection/load reports |
| `PLANNER` | Compute scores, view rankings/gaps/thresholds, generate predictions, view alerts |
| `ADMIN` | Manage users/status, run all actions, review audit logs |

Role checks are enforced in PL/SQL (`pkg_security_rules`, `pkg_interface`, core packages). Inactive users are blocked with clear error messages.

## 3. Real Data
- **Source:** Nigeria Multiple Indicator Cluster Survey (MICS) 2021, Round 6, Household (hh) file
- **Links:** https://mics.unicef.org/surveys, https://microdata.worldbank.org/index.php/catalog/5959
- **Raw hh file:** 41,532 household records, 354 variables
- **Project extract:** `data/hh_selected.csv` (20 selected columns used by the system)

Key variables: `HH1, HH2, HH6, HH7, zone, HH48, HHSEX, HHAGE, helevel, WS1, WS11, HC8, HC11, HC14, EU1, HW1, HW7A, windex5, wscore, HHWEIGHT`.

**Real data-quality issues found and how they are handled:**

| Issue | Count | Decision |
|---|---:|---|
| `windex5 = 0` and all five service codes blank | 1,900 raw rows (4.57%) | Reject; kept in `REJECTED_ROWS` with reason. |
| `HW7A` (soap observed) blank | 28,907 raw (69.6%); 27,007 clean | Treat handwashing as unknown, not "no soap"; 8,142 scored households are affected, and 102 of 103 insufficient records involve handwash. |
| Unknown indicator codes (`HC8=9`, `EU1=96/97/99`, `WS1=99`) | 79 electricity, 355 cooking, 1 water | Keep as unknown and apply the 4-of-5 completeness rule. |
| Duplicate household keys | 0 in this extract | Still enforced by the unique constraint and cleaning rule. |
| `HHWEIGHT` blank in the extract | 41,532 | Not used; wealth analysis uses `wscore`, which is populated. |

## 4. Business Rules (enforced in PL/SQL)
1. **Valid references:** state/area/period must exist in reference tables.
2. **Domain/range validation:** indicator codes must be in allowed domains; age/size/wealth ranges checked.
3. **No duplicates:** `source_record_key` must be unique; duplicates are rejected with reason.
4. **Completeness for scoring:** score computed only when at least 4 of 5 indicators are known; otherwise `INSUFFICIENT_DATA`.
5. **Role/account control:** every action checks role and active status in PL/SQL; unauthorized/inactive actions raise clear errors.
6. **Audit/history integrity:** important changes logged with who, when, action, old/new summary.

Rejected rows are never lost - they are stored in `REJECTED_ROWS` with reasons, and `LOAD_LOG`/report summarize loaded vs rejected.

## 5. Project Structure
```text
29027_Mpole_Qketzia_finalproject/
  sql/                    # Oracle schema, packages, triggers, views, demo
  data/
    hh_selected.csv       # 20-column extract from Nigeria MICS 2021 hh.sav
    ai_views/             # CSV snapshots mirroring approved AI views
  docs/
    report.md
    report.pdf
    DEMO_CHEAT_SHEET.pdf  # Demo run order, commands, expected output, Q&A
    ERD.pdf               # One-page simplified ERD / table map
    ERD.png               # Image version of the same ERD
    results_summary.json  # Real computed results
    figures/              # Generated charts (fig0_erd.png starts the sequence)
  notebooks/
    analysis_and_ai.ipynb
  scripts/
    export_hh.js          # Export selected columns from hh.sav
    build_results.py      # Recompute real results/charts/data.json
    make_erd.py           # Regenerate the one-page ERD (PDF/PNG)
  website/                # optional dashboard + Ask AI (static, supporting visualization)
  screenshots/            # website screenshots and real SQL*Plus evidence
  README.md
```

## 6. Database Design (>=10 related tables)
**17 user tables**: 16 designed base tables plus the external staging table `EXT_HH_RAW`.

Base tables: `REF_ZONES`, `REF_STATES`, `REF_AREAS`, `REF_SURVEY_PERIODS`, `REF_INDICATOR_CODES`, `APP_ROLES`, `APP_USERS`, `LOAD_LOG`, `STG_HH_RAW`, `REJECTED_ROWS`, `HOUSEHOLDS`, `HOUSEHOLD_SERVICES`, `EQUITY_SCORES`, `AUDIT_LOG`, `ALERTS`, `PREDICTIONS`. All have PK/FK/constraints as appropriate; `EXT_HH_RAW` is the read-only external table over `hh_selected.csv`.

**One-page ERD / table map:** `docs/ERD.pdf` (image: `docs/ERD.png`, source: `docs/figures/fig0_erd.png`) shows the five table groups, key columns, and all 10 foreign keys.

## 7. PL/SQL Features Used
- **Procedures/Functions:** loading, cleaning, scoring, prediction, security checks, interface actions.
- **Packages:** `pkg_data_load`, `pkg_security_rules`, `pkg_equity_scoring`, `pkg_prediction`, `pkg_ai_ask`, `pkg_interface`.
- **Cursors:** staging read, alert/report loops.
- **BULK COLLECT + FORALL:** staging external load and batch operations.
- **Triggers:** 3 audit/history triggers + 4 automatic actions.
- **Exceptions:** custom and `RAISE_APPLICATION_ERROR` with clear messages.

## 8. Automatic Actions (Triggers)
1. `trg_score_auto_alert` - creates alert when score becomes insufficient or crosses below 40%.
2. `trg_reject_sync_loadlog` - updates load log rejected count automatically.
3. `trg_user_status_guard` - blocks invalid status and prevents deactivating last active admin.
4. `trg_household_ref_guard` - normalizes key and validates references before household insert/update.

History/audit triggers: `trg_audit_households`, `trg_audit_equity_scores`, `trg_audit_app_users`.

## 9. How to Run (Oracle)
1. Copy `data/hh_selected.csv` to `C:\mics_data\hh_selected.csv` (directory used by `03_staging_external.sql`). On Windows, ensure the CSV has CRLF line endings for the Oracle external table loader.
2. Create the Oracle directory once (as a DBA, or replace the path in `03_staging_external.sql`) and grant access to the project user:
   ```sql
   CREATE OR REPLACE DIRECTORY mics_data_dir AS 'C:\mics_data';
   GRANT READ, WRITE ON DIRECTORY mics_data_dir TO your_project_user;
   ```
3. In SQL Developer/SQL*Plus, connect as the project user and run:
   ```sql
   SET SERVEROUTPUT ON SIZE UNLIMITED;
   @sql/00_master_install.sql
   ```
4. Run the demo (re-runnable; it skips reloading if households already exist):
   ```sql
   @sql/13_demo.sql
   ```
   The demo prints real role checks, Q1-Q5 results, prediction metrics, all four trigger actions, alerts, audit history, and the friendly security errors.

**Demo helper:** `docs/DEMO_CHEAT_SHEET.pdf` contains the run order, exact commands, expected outputs, key findings, and likely teacher questions with answers. Keep `docs/ERD.pdf` open as the one-page ERD/table map during the architecture walkthrough.

## 10. Real Results (computed from the dataset)
- **Raw rows:** 41,532 | **Clean loaded:** 39,632 | **Rejected:** 1,900 (4.57%) | **Scored:** 39,529 | **Insufficient:** 103
- **Main rejection reason:** `Wealth quintile windex5=0 is out of range (1..5).` (1,900 rows)
- **Urban vs Rural avg score:** 69.61% vs 35.14% (gap 34.47 pts)
- **Poorest vs Richest quintile:** 19.67% vs 85.36% (gap 65.69 pts)
- **Best/Worst state:** Lagos 84.21% / Taraba 20.43% (gap 63.78 pts)
- **National service coverage:** water 74.12%, sanitation 51.49%, electricity 56.54%, clean cooking 19.23%, handwash 22.61%

**Findings**
1. Urban households average 69.61% access vs 35.14% rural; largest gaps are electricity (45.40 pts), sanitation (44.86 pts), clean cooking (35.46 pts).
2. Richest quintile averages 85.36% vs poorest 19.67%; electricity is 99.91% (richest) vs 10.03% (poorest).
3. Lagos leads (84.21%) and Taraba lags (20.43%); clean cooking is the weakest national service (19.23%), driving low-ranked states.

**Prediction (2024 projection, 2 methods)**
| Method | MAE | RMSE |
|---|---:|---:|
| LINEAR_REGRESSION | 4.2108 | 5.0861 |
| WEIGHTED_TREND | 6.7927 | 6.8813 |

14 states projected below 40% by at least one method: Jigawa, Taraba, Yobe, Bauchi, Kebbi, Adamawa, Ebonyi, Sokoto, Zamfara, Benue, Katsina, Gombe, Plateau, Cross River. Predictions are stored in `PREDICTIONS` and generate `PREDICTED_LOW_ACCESS` alerts.

## 11. Ask Your System (AI)
- AI reads **only** approved views: `vw_ai_region_summary`, `vw_ai_equity_gaps`, `vw_ai_load_quality`, `vw_ai_alerts`, `vw_ai_prediction_summary`.
- AI never changes data and should not invent values.
- Implemented in `notebooks/analysis_and_ai.ipynb` (executed with real outputs) with optional local Ollama call; fallback rule-based answers use the same approved context.
- The AI cells read only `data/ai_views/*.csv`, which mirror the approved Oracle views. `pkg_ai_ask.build_context` builds the same read-only context directly from those views in Oracle.
- Website Ask AI uses the same approved data context.

## 12. Interface
- **Option B (PL/SQL, primary compliant interface):** `sql/11_interface_pkg.sql` provides one procedure per user action, enforces role/active checks in PL/SQL, and prints clear `DBMS_OUTPUT`. Run `sql/13_demo.sql` in SQL Developer/SQL*Plus.
- **Website dashboard (supporting visualization):** `website/` is a static HTML/CSS/JavaScript dashboard that displays real computed results (`website/data.json`), charts, findings, prediction comparison, and an Ask-AI panel constrained to approved project data. Run a local server inside `website` (for example `python -m http.server 8080`) and open `http://localhost:8080`. On Windows, if `py`/`python` is not on PATH, use the full path to `python.exe`. It does **not** replace PL/SQL rule enforcement; all business rules remain in PL/SQL.

## 13. Screenshots
| Evidence | File |
|---|---|
| Website dashboard | `screenshots/website_dashboard.png` |
| Website full page | `screenshots/website_full.png` |
| SQL load/clean/report (rendered from real SQL*Plus output) | `screenshots/sql_load_clean.png` |
| SQL scoring/prediction (rendered from real SQL*Plus output) | `screenshots/sql_scoring_prediction.png` |
| SQL triggers/security/alerts/audit (rendered from real SQL*Plus output) | `screenshots/sql_security_audit.png` |
| One-page ERD / table map | `docs/ERD.pdf` |
| Raw SQL*Plus evidence text (verifiable output) | `screenshots/sql_evidence_output.txt` |
| Generated analysis charts | `docs/figures/fig1_wealth_area.png` ... `fig6_wealth_services.png` |
| Executed notebook | `notebooks/analysis_and_ai.ipynb` |

## 14. Notes / Honest Limitations
- The dataset is one survey period, so prediction is a planning projection, not a true multi-year forecast.
- Some MICS indicator classifications use documented assumptions aligned with common MICS/JMP practice.
- Missing/unknown survey responses are handled as unknown; records with insufficient known indicators are scored as `INSUFFICIENT_DATA`.
- The Oracle external table loader is sensitive to CSV line endings on Windows; use the provided CSV in `C:\mics_data`.
- Push target: personal branch `29027_Mpole_Qketzia_finalproject`; never push to `main`, and do not open a pull request.
