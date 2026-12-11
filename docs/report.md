# Short Project Report
## Household Service-Access Equity Monitor (Nigeria MICS 2021)

**Student:** Mpole Qketzia (29027)  
**Course:** INSY 8311 Database Development with PL/SQL  
**Instructor:** Elie Kayitare  
**Branch:** `29027_Mpole_Qketzia_finalproject`

## 1. Problem
In Nigeria, access to basic household services is uneven. Some households have safe drinking water, improved sanitation, electricity, clean cooking fuel, and basic handwashing facilities, while others do not. The gap is often worse in rural areas, poorer households, and certain states. Planners and officers need a system that does more than store data: it should clean the data, enforce rules, track who changed what, and turn indicators into clear equity insights for prioritization.

## 2. Users and Roles
| Role | Responsibilities |
|---|---|
| `DATA_OFFICER` | Load staging data, run cleaning/validation, review rejection reasons and load reports. |
| `PLANNER` | Compute equity scores, view rankings/gaps/thresholds, generate predictions, review alerts. |
| `ADMIN` | Manage users and account status, run all actions, review audit logs. |

Role checks and active-account checks are enforced in PL/SQL (`pkg_security_rules`, `pkg_interface`, and core packages). An inactive user cannot perform actions, and unauthorized actions raise clear `RAISE_APPLICATION_ERROR` messages.

## 3. Real Data
- **Source:** Nigeria Multiple Indicator Cluster Survey (MICS) 2021, Round 6, Household (hh) file.
- **Links:** https://mics.unicef.org/surveys and https://microdata.worldbank.org/index.php/catalog/5959
- **Raw source file:** `hh.sav` (41,532 household records, 354 variables).
- **Project extract:** `data/hh_selected.csv` (20 selected columns used by the system).

Selected variables: `HH1, HH2, HH6, HH7, zone, HH48, HHSEX, HHAGE, helevel, WS1, WS11, HC8, HC11, HC14, EU1, HW1, HW7A, windex5, wscore, HHWEIGHT`.

## 4. Database Design
The Oracle schema has 17 user tables: 16 designed base tables plus the external staging table `EXT_HH_RAW`. They use primary keys, foreign keys, unique/check constraints, and indexes:

- **Reference:** `REF_ZONES`, `REF_STATES`, `REF_AREAS`, `REF_SURVEY_PERIODS`, `REF_INDICATOR_CODES`
- **Security:** `APP_ROLES`, `APP_USERS`
- **Staging/quality:** `LOAD_LOG`, `STG_HH_RAW`, `REJECTED_ROWS`
- **Core data:** `HOUSEHOLDS`, `HOUSEHOLD_SERVICES`
- **Analytics/operations:** `EQUITY_SCORES`, `AUDIT_LOG`, `ALERTS`, `PREDICTIONS`

Flow: external/staging raw data -> PL/SQL cleaning -> clean `HOUSEHOLDS` and `HOUSEHOLD_SERVICES` -> equity scoring -> reporting views -> prediction and AI.

## 5. Data Cleaning and Load
Raw data is loaded through `EXT_HH_RAW` (external table) into `STG_HH_RAW`, then cleaned by `pkg_data_load`.

**Real load result (from the actual CSV):**
- Raw rows: **41,532**
- Clean rows loaded: **39,632**
- Rejected rows: **1,900** (4.57%)
- Scored households: **39,529**
- Insufficient-data scores: **103**

**Main rejection reason:**
- `Wealth quintile windex5=0 is out of range (1..5).` — 1,900 rows

**Real data-quality issues found and how they are handled:**

| Issue found in the data | Count | Decision |
|---|---:|---|
| `windex5 = 0` and all five service codes blank (invalid wealth quintile) | 1,900 raw rows (4.57%) | Reject and keep in `REJECTED_ROWS` with the reason. |
| `HW7A` (soap observed) blank | 28,907 raw rows (69.6%); 27,007 clean rows | Treat handwashing as **unknown**, never as "no soap"; this affects 8,142 scored households and 102 of the 103 insufficient-data records. |
| Unknown/not-applicable indicator codes (`HC8=9`, `EU1=96/97/99`, `WS1=99`) | 79 electricity, 355 cooking, 1 water | Keep as unknown and apply the 4-of-5 completeness rule. |
| Duplicate household keys | 0 in this extract | Still enforced by the unique constraint and cleaning rule. |
| `HHWEIGHT` blank in the extract | 41,532 rows | Not used; wealth analysis uses `wscore`, which is populated for all clean rows. |

Additional decisions:
- Invalid references/domains/out-of-range values are rejected with clear reasons.
- Missing/unknown indicator codes that are valid survey responses (e.g., `99`, blank `HW7A`) are kept as unknown where appropriate; scoring marks records `INSUFFICIENT_DATA` when fewer than 4 of 5 indicators are known.
- Duplicates by `source_record_key` are rejected.
- Bad rows are never lost: they are stored in `REJECTED_ROWS` with reason and line number; `LOAD_LOG` and `vw_q5_load_summary` report totals.

The load uses **BULK COLLECT + FORALL** in staging insertion and batch operations.

## 6. Business Rules, Security, and Automation
Business rules are enforced in PL/SQL (not in interface code):

1. **Valid references:** state, area, and period must exist in reference tables.
2. **Domain/range validation:** indicator codes must be in allowed domains; age/size/wealth ranges are checked.
3. **No duplicates:** `source_record_key` must be unique.
4. **Completeness for scoring:** score is computed only when at least 4 of 5 indicators are known; otherwise `INSUFFICIENT_DATA`.
5. **Role/account control:** every action checks role and active status; inactive/unauthorized actions raise clear errors.
6. **Audit/history integrity:** important changes are recorded with who, when, action, and old/new summary.

**Triggers / automatic actions:**
- `trg_score_auto_alert` — creates an alert when a score becomes insufficient or crosses below 40%.
- `trg_reject_sync_loadlog` — updates `LOAD_LOG.rejected_rows` when a rejected row is inserted.
- `trg_user_status_guard` — blocks invalid status and prevents deactivating the last active ADMIN.
- `trg_household_ref_guard` — normalizes keys and validates references before household insert/update.

**History/audit triggers:** `trg_audit_households`, `trg_audit_equity_scores`, `trg_audit_app_users`.

## 7. Answers, Charts, and Findings
The system answers the proposal questions through SQL views:
- Q1: `vw_q1_access_by_state_area`
- Q2: `vw_q2_equity_gaps`
- Q3: `vw_q3_region_thresholds`
- Q4: `vw_q4_region_ranking`
- Q5: `vw_q5_load_summary`, `vw_q5_rejection_reasons`

Charts are generated in `docs/figures/` and `notebooks/analysis_and_ai.ipynb`.

**Finding 1 — Urban/rural gap:** Urban households average **69.61%** service access, while rural households average **35.14%** (gap **34.47** points). The gap is widest in electricity (**45.40** pts), sanitation (**44.86** pts), and clean cooking (**35.46** pts).

**Finding 2 — Wealth gradient:** The richest quintile averages **85.36%**, while the poorest quintile averages **19.67%** (gap **65.69** points). Electricity access is **99.91%** in the richest quintile vs **10.03%** in the poorest.

**Finding 3 — State inequality and cooking driver:** Lagos ranks highest at **84.21%**, while Taraba ranks lowest at **20.43%** (gap **63.78** points). Clean cooking is the weakest national service at **19.23%** coverage, so low-ranked states are mainly held back by cooking fuel, sanitation, and electricity gaps.

## 8. Prediction
I predicted 2024 state average service-access scores using two methods:

1. **Linear Regression** — OLS model using urban percentage and average wealth score, with a modest 2% projection factor for 2024 planning.
2. **Weighted Trend** — gap-closing trend adjusted by electricity coverage and urbanization.

**Model metrics (stored in `PREDICTIONS`):**
| Method | MAE | RMSE |
|---|---:|---:|
| LINEAR_REGRESSION | 4.2108 | 5.0861 |
| WEIGHTED_TREND | 6.7927 | 6.8813 |

**Use in system:** predictions are stored in `PREDICTIONS`, compared in `vw_prediction_comparison`, and states projected below 40% generate `PREDICTED_LOW_ACCESS` alerts. In the current projection, 14 states fall below 40% by at least one method: Jigawa, Taraba, Yobe, Bauchi, Kebbi, Adamawa, Ebonyi, Sokoto, Zamfara, Benue, Katsina, Gombe, Plateau, Cross River.

**Honest limitation:** the dataset has one survey period, so this is a planning projection, not a true multi-year time-series forecast. Both methods are compared transparently.

## 9. Ask Your System (AI)
The AI feature answers natural-language questions using only approved views: `vw_ai_region_summary`, `vw_ai_equity_gaps`, `vw_ai_load_quality`, `vw_ai_alerts`, and `vw_ai_prediction_summary`. It does not modify data and is instructed not to invent values.

Implementation:
- `pkg_ai_ask.build_context` builds context only from approved views.
- `notebooks/analysis_and_ai.ipynb` is executed with real outputs; it reads only `data/ai_views/*.csv` (exports mirroring the approved views), supports local Ollama via HTTP, and has a rule-based fallback that uses the same approved data.
- `website/app.js` provides an Ask AI panel with local rule-based answers and optional local Ollama.

## 10. Interface (Option B chosen)
- **Option B (official interface):** `pkg_interface` exposes one procedure per user action, checks roles and active status in PL/SQL, and prints clear `DBMS_OUTPUT`. Run `sql/13_demo.sql`; it demonstrates loading, cleaning, Q1-Q5, scoring, prediction, all four trigger actions, alerts, audit history, and the friendly security errors. Real SQL*Plus output is saved in `screenshots/sql_evidence_output.txt`.
- **Supporting dashboard (not the chosen interface):** `website/` is a static HTML/CSS/JavaScript dashboard with charts, findings, prediction comparison, and Ask AI. It reads `website/data.json` generated from the real cleaned dataset. It does not enforce business rules; those remain in PL/SQL.

## 11. Limitations and Honest Notes
- The MICS dataset is one survey period; prediction is a projection, not a causal or multi-year forecast.
- Some MICS indicator codes (e.g., bottled/sachet water, specific sanitation categories) are classified using documented assumptions aligned with common MICS/JMP practice.
- `HW7A` has many missing observations; the cleaning/scoring logic treats them as unknown where appropriate and marks records insufficient when minimum completeness is not met.
- The external CSV uses line endings that must be compatible with Oracle's external table loader on Windows; the project includes the prepared CSV and scripts.

## 12. Conclusion
The project meets the required Oracle/PL/SQL scope: a real public dataset (41,532 rows), a 17-table schema (16 base tables + external staging), staging/cleaning with rejection tracking, role-based security in PL/SQL, four automatic trigger actions plus audit history, reporting views, a two-method prediction used for alerts, AI Q&A over approved views, and the Option B PL/SQL interface. The system turns raw household survey data into actionable equity evidence for planning and prioritization.
