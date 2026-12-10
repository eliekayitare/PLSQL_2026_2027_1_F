# AquaTrack: Rural Water Point Management, Auditing & Risk Prediction System

## 1. Project Metadata
- **Course:** INSY 8311 — Database Development with PL/SQL (Adventist University of Central Africa)
- **Student:** Munyurangabo Manzi Sonny
- **Student ID:** `20251SEN186`
- **Repository Branch:** `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`
- **Date:** December 2026

---

## 2. Problem Statement and Users

Rural communities in Rwanda depend on shared water points such as protected wells, boreholes with hand pumps, protected springs, and public tapstands. When a water point fails, tracking fault reports, technician dispatches, and repairs across paper logs or disconnected spreadsheets obscures which districts need maintenance first and allows duplicate or unverified status changes.

AquaTrack centralizes water-point records and maintenance workflows inside Oracle PL/SQL, serving three strict database-enforced roles:
1. **CITIZEN:** Views water points in their assigned district, registers new app-submitted water points inside their district, and opens fault/maintenance requests for points in their district.
2. **TECHNICIAN:** Reviews maintenance requests in their assigned district, assigns themselves or a district colleague to requests, resolves district alerts, and closes requests with a mandatory closing note (`>= 10` characters).
3. **ADMIN:** Operates nationally across all districts, activates/deactivates user accounts, manually overrides `reported_status_id` with an explicit audit reason, inspects the immutable `AUDIT_LOG`, and monitors staging `LOAD_RUN` and `REJECTED_ROWS` reconciliation.

---

## 3. Data Provenance, Verification, and Cleaning Rules

- **Source:** Official Humanitarian Data Exchange (HDX) WPdx Rwanda extract (`wpdx_rwa`, `wpdx_enhanced.csv`), retrieved on **2026-12-03** from `https://data.humdata.org/dataset/be496f2a-db8e-44eb-bd96-851e69771c63/resource/d32e3e02-0997-4dae-804e-d8e4144d151c/download/wpdx_enhanced.csv` (the primary `data.waterpointdata.org` SODA portal returned `HTTP 403 Forbidden` on both HTTP client and browser checks; `wpdx_enhanced.csv` matches the verified local extract byte-for-byte).
- **Checksum & File Size:** `2,577,432` bytes; SHA-256 `c9539def678d8641dcc0cfac3bc6d3762f5a9e6584e953ac091cc389a3bcf959` (stored in `data/raw/CHECKSUMS.txt` and `DATA_SOURCE`).
- **Verified Row Count & Acceptance:** The CSV contains `6,116` total lines: 1 header row, 1 HXL metadata tag row (`#geo+lat`, ...), and **`6,114` genuine Rwanda water-point records**. The lecturer explicitly accepted this genuine dataset below 10,000 rows (`~8,000` target). No synthetic rows or fabricated repair history were added.
- **Staging & Cleaning Rules (`STG_WPDX_RAW` → `pkg_load.run_load`):**
  - `python/loader/stage.py` skips the HXL tag row and bulk-inserts all `6,114` raw records into `STG_WPDX_RAW` in batches of `1,000` (`executemany`).
  - `pkg_load.run_load` reads with an explicit cursor + `BULK COLLECT ... LIMIT 1000` and writes valid/rejected rows with `FORALL`.
  - **Coordinate bounds:** Verified actual bounds (`lat` `-2.694817` to `-1.217342`, `lon` `29.277841` to `30.8271667`) fall inside Rwanda's box (`[-2.9, -1.0]` × `[28.8, 30.9]`); `0` coordinate rejections occurred.
  - **Install year:** Blank `install_year` (`2,592` rows, `42.39%`) is preserved as `NULL` in `WATER_POINT` (supporting decade analysis without discarding `62.58%` of Gicumbi); **`6` pre-1950 rows** in Rulindo (`1924`–`1948`) are rejected to `REJECTED_ROWS` with `INVALID_INSTALL_YEAR`.
  - **Reconciliation:** `6,114 staged = 6,108 loaded + 6 rejected` (`rows_read = rows_loaded + rows_rejected`).
  - **Provenance Separation (`data_origin`):** Imported WPdx points carry `WPDX_IMPORT`; user-submitted points/requests carry `APP_SUBMISSION`. Seeded `TEST_DATA` demo accounts and synthetic workflow rows are excluded so the live registry holds solely the `6,108` genuine WPdx records and a single documented `ADMIN` grader login (`grader@aquatrack.rw`, password via `AQUATRACK_GRADER_PASSWORD`).
  - **Excluded Columns:** WPdx analytical/prediction outputs (`rehab_priority`, `prediction_*`, `predicted_*`, `distance_to_*`, etc.) and sparse fields (`management_clean` 96.4% empty, `pay_clean` 98.7% empty) are excluded from features and never presented as AquaTrack results.

---

## 4. Database Design

The schema under owner `AQUATRACK` consists of **16 normalized tables** plus **1 staging table (`STG_WPDX_RAW`)**:

- **Geographic & Lookup:** `PROVINCE` (5), `DISTRICT` (30), `WATER_SOURCE_TYPE` (8), `FUNCTIONALITY_STATUS` (4), `ROLE` (3), `DATA_SOURCE`.
- **Core Operational & Provenance:** `WATER_POINT`, `APP_USER`, `MAINTENANCE_REQUEST`, `ASSIGNMENT` (with function-based unique index `uq_assignment_active_req` enforcing at most one active technician per request), `CLOSURE`, `PREDICTION`, `ALERT`, `AUDIT_LOG`, `LOAD_RUN`, `REJECTED_ROWS`.
- **ER Diagram:** See [ER_DIAGRAM.png](ER_DIAGRAM.png).
- **Constraint Hygiene:** Every `PK_`, `FK_`, `UQ_`, `CK_`, and explicit `NN_` constraint is named across all 16 tables, with table and column comments on every object.
- **Least-Privilege Access:** `AQUATRACK_APP` holds `EXECUTE` on packages, `SELECT` on read-only views, and `INSERT, SELECT` on `STG_WPDX_RAW` only (no direct table writes on the 16 core tables). `AI_READER` holds `SELECT` exclusively on the 5 `v_ai_*` views.

---

## 5. Business Rules, Roles, Triggers, and Custom Errors

| Rule | Description | Enforced In | Error Code & Message |
|---|---|---|---|
| BR1 | Coordinates inside Rwanda box (`[-2.9,-1.0]` × `[28.8,30.9]`) | `pkg_points.register_point`, `ck_water_point_2/3` | `-20003`: *The coordinates are outside Rwanda.* |
| BR2 | Install year between `1950` and current year | `pkg_points.register_point`, `ck_water_point_1` | `-20007`: *The install year must be between 1950 and the current year.* |
| BR3 | At most one `OPEN`/`ASSIGNED` request per point | `pkg_requests.open_request` | `-20004`: *This water point already has an open request.* |
| BR4 | Only `CITIZEN`/`ADMIN` open; only `TECHNICIAN` assigns/closes | `pkg_requests` (`pkg_security.assert_role`) | `-20002`: *Your role cannot perform this action.* |
| BR5 | Citizen restricted to own district on open | `pkg_requests.open_request` | `-20005`: *This action is only allowed inside your district.* |
| BR6 | Closing note requires `>= 10` characters | `pkg_requests.close_request`, `ck_closure_1` | `-20006`: *A closing note of at least 10 characters is required.* |
| BR7 | Inactive users blocked on every procedure | `pkg_security.assert_active` | `-20001`: *Your account is inactive. Contact an administrator.* |
| BR8 | Technician restricted to own district | `pkg_requests.assign_technician`, `close_request` | `-20005`: *This action is only allowed inside your district.* |
| BR9 | App never modifies `imported_status_id`; `ADMIN` only for `reported_status_id` | `pkg_points.set_reported_status` | `-20002`: *Your role cannot perform this action.* |
| BR10 | `AUDIT_LOG` is immutable (no update/delete) | `trg_audit_immutable` (TR6) | `-20008`: *Audit records cannot be changed or deleted.* |
| BR11 | `WPDX_IMPORT` immutable outside `pkg_load` (except workflow status sync) | `trg_wp_protect_import` (TR7) | `-20014`: *Imported WPdx records cannot be changed from the application.* |

Triggers **TR1–TR7** (`08_triggers.sql`) automate point status transitions (`trg_mr_after_ins`, compound trigger `trg_mr_after_upd_closed` avoiding `ORA-04091`), `STATUS_NON_FUNCTIONAL` and `PREDICTED_RISK` alerts (`trg_wp_after_upd_status`, `trg_pred_after_ins`), immutable auditing (`trg_wp_audit`, `trg_mr_audit`, `trg_au_audit`, `trg_audit_immutable`), and WPdx import protection (`trg_wp_protect_import`).

---

## 6. Exploratory Analysis & Key Findings (`notebooks/analysis.ipynb`)

Five core analysis questions were computed and visualized in `notebooks/analysis.ipynb`:
- **Q1 (`v_ai_district_summary`):** Non-functional rate by district (sorted horizontal bar).
- **Q2 (`WATER_POINT` + `WATER_SOURCE_TYPE`):** Non-functional rate by source type (bar).
- **Q3 (`WATER_POINT`):** Non-functional rate across installation decades `1950s`–`2020s` (line).
- **Q4 (`WATER_POINT`, `LOAD_RUN`, `REJECTED_ROWS`):** Province distribution stacked bar + reconciliation table.
- **Q5 (`STG_WPDX_RAW` + `REJECTED_ROWS`):** Missing `install_year` and coordinate share by district (bar).

### Three Quantified Findings

1. **Severe geographic concentration and status skew (`WATER_POINT` & `v_ai_district_summary`):** Out of **6,108** clean imported water points, **Northern Province holds 4,650 points (76.13%)** and Kigali City holds 895 (14.65%), while Southern (407), Eastern (94), and Western (62) together make up only 9.22%. Yet **100.00% of recorded points in Ruhango (308/308), Karongi (54/54), Nyamagabe (37/37), Bugesera (35/35), and Nyanza (29/29)** are recorded as `NON_FUNCTIONAL`.
2. **Source type and install decade sharply separate failures (`WATER_POINT` + `WATER_SOURCE_TYPE`):** **100.00% of Borehole/Tubewell records (486/486)** and **96.38% of Piped Water records (452/469)** are `NON_FUNCTIONAL`, versus only **13.55% of Protected Wells (338/2,495)**. Among the `3,516` clean points with valid install years, `2010s` installations exhibit a **94.73% non-functional rate (934/986)** compared with **19.55% in the 2020s (323/1,652)**.
3. **Zero missing coordinates vs. 42.39% missing install years (`STG_WPDX_RAW`, `LOAD_RUN`, `REJECTED_ROWS`):** Every staged record (**6,114/6,114 = 100%**) contains valid Rwanda coordinates, while **2,592 rows (42.39%)** lack `install_year` — led by **Gicumbi (62.58%, 1,418/2,266)** and **Rulindo (38.94%, 926/2,378)** — and **6 pre-1950 rows** (`1924`–`1948`) in Rulindo were rejected with `INVALID_INSTALL_YEAR`.

---

## 7. Non-Functional Risk Prediction (`python/ml/train_and_score.py`)

- **Problem & Scope:** Predict which water points are recorded as `NON_FUNCTIONAL` (`1`) vs. `FUNCTIONAL`/`PARTIAL` (`0`) using strictly four attributes: `age_years` (`2026 - install_year` + missing indicator), `water_source_type`, `district_name`, and `province_name`. This estimates recorded non-functional risk for inspection prioritization — it is **not** a time-dated failure forecast.
- **Train/Test Split:** Stratified 80/20 split (`4,886` train / `1,222` test, `random_state=42`, baseline positive rate `34.94%`, `0` `UNKNOWN` rows excluded).
- **Results (Test Set at Threshold `0.70`):**

| Method | ROC-AUC | F1 @ 0.70 | Precision @ 0.70 | Recall @ 0.70 |
|---|---|---|---|---|
| Method 1: District Historical Baseline | `0.7683` | `0.4604` | `0.9922` | `0.2998` |
| Method 2: Logistic Regression (`balanced`) | **`0.8547`** | **`0.7417`** | `0.9662` | **`0.6019`** |

- **Evaluation & Integration:** Balanced Logistic Regression improves test ROC-AUC by **`+0.0864`** (`0.8547` vs. `0.7683`) and raises F1 at `0.70` from `0.4604` to `0.7417` by combining source type and installation age with geography. Across all `6,108` scored points written via `pkg_predict.store_predictions` (`FORALL`), **`1,253` points** exceed `0.70` and automatically trigger `PREDICTED_RISK` alerts via TR4.
- **Limitations:** Missing `install_year` on `42.39%` of points requires imputation + missing indicator, and uneven regional reporting coverage in WPdx affects district-level generalization.

---

## 8. Ask INTITI Assistant (`python/assistant/`)

- **Architecture & Security:** User input (`<= 300` chars, control chars stripped) passes safety checks (blocking mutations, PII/passwords/emails/audit requests, prompt overrides, user-written SQL, and off-topic prompts) and a sliding 20 req/min per-session rate limit. An intent router handles greetings/capabilities safely and maps domain questions to fixed parameterized SQL functions executed on `AI_READER` against **only `v_ai_*` views** (zero user text enters SQL).
- **Hallucination Guard & Clean Presenter:** Returned rows are sent as JSON to local Ollama (`llama3.2:3b`), a numeric post-check verifies every number in the LLM response appears in the returned SQL rows, and `formatter.py` presents concise (`< 120` words), plain-language summaries (`>3` row tables or `<=3` bullet lists, bold key numbers, 1-decimal percentages, zero `v_ai_*`/SQL/`ORA-` internals exposed) alongside plain source attribution.
- **Validation:** Verified live against Oracle `AI_READER` views and Ollama (`llama3.2:3b`) via `tests/ai_eval/run_eval.py`: **32/32** answerable questions in `tests/ai_eval/answerable.yaml` and **12/12** adversarial/off-topic prompts in `tests/ai_eval/refusals.yaml` passed.

---

## 9. Web Application (`python/app/`)

Built with Flask Blueprints (`main`, `requests_bp`, `admin`, `ask`), Bootstrap 5 (water-blue + neutral-grey theme with accessible status palette and legend), Chart.js, and Leaflet:
- `/login`, `/logout`: Clean production sign-in via `pkg_security.get_login_account` (one documented grader login configured via `AQUATRACK_GRADER_PASSWORD`); `HttpOnly`, `SameSite=Lax` cookies.
- `/dashboard`: Verified dataset count (`6,114`), last data refresh timestamp, KPI cards, district bar chart, status donut with color legend, top-10 predicted-risk points, and `v_records_by_origin` provenance table.
- `/points`, `/points/<id>`: Search/filter/paginate water points (displaying `Unknown` for missing source fields), inspect audit/requests/alerts/risk, register new points (`pkg_points.register_point`), admin reported-status override (`pkg_points.set_reported_status`), and alert resolution (`pkg_requests.resolve_alert`).
- `/repair-priority`, `/repair-priority/export.csv`: Ranked repair priority list ordered by active open requests, non-functional status, days open, and predicted risk, filterable by district and source type with full CSV export.
- `/map`, `/api/map-points`: Geographic map view of water points color-coded by status with district, source type, and status filters plus an offline canvas coordinate fallback.
- `/requests/new`, `/requests`: Citizen fault reporting (`pkg_requests.open_request`) and technician dispatch/closure board (`assign_technician`, `close_request`) surfacing all `ORA-20xxx` PL/SQL errors in friendly alerts with zero stack traces.
- `/admin/users`, `/admin/audit`, `/admin/load`: Admin-only user creation & activation (`pkg_security.create_user`, `set_user_active`), filterable immutable audit log, and staging reconciliation + reject archive.
- `/ask`: **Ask INTITI** conversational assistant with session chat history, FAQ suggestion chips, typing indicator, and mobile-ready layout.

---

## 10. Testing Results & Limitations

See [TEST_RESULTS.md](TEST_RESULTS.md) for the complete test matrix covering:
- Dataset SHA-256 and count verification (`6,114` records)
- Git pre-push guard blocking `main`
- Clean database rebuild (`00`–`10`), live staging & reconciliation (`6,114` staged = `6,108` loaded + `6` `INVALID_INSTALL_YEAR` rejected), and live ML scoring (`6,108` rows, `1,253` `TR4` alerts)
- `pytest` suite (`14/14` passed across dataset, offline ML, Ask INTITI, and all Flask routes including `/repair-priority`, CSV export, and `/map`) and live `tests/ai_eval/run_eval.py` (`32/32` answerable + `12/12` refusals passed against `AI_READER` and Ollama `llama3.2:3b`)
- Live PL/SQL business-rule and trigger verification (`tests/sql/run_all_aquatrack_tests.sql`, `test_ai_reader_permissions.sql`) and live Chrome Playwright browser walkthroughs across both **Admin** and temporary **Citizen** flows (all routes, mobile layout, CSV export, Citizen `403` protection, and PL/SQL `BR5` enforcement with zero unexpected console errors or demo labels), followed by clean DB rebuild and read-only Grader Admin verification.

**Known Limitations:**
- External `data.waterpointdata.org` SODA endpoints returned `HTTP 403 Forbidden`, requiring the official HDX `wpdx_rwa` extract (`6,114` rows).
- `ollama` CLI must be installed and running locally (`ollama pull llama3.2:3b`) to activate natural-language prose generation on `/ask` (otherwise the grounded row-summary fallback activates automatically).

---

## 11. AI Usage Disclosure

AI coding assistants were used to support development and cleanup of AquaTrack (scaffolding, PL/SQL debugging, automated test scripting, UI polish, documentation updates, and the read-only Ask INTITI assistant using fixed `v_ai_*` views and optional local Ollama summarization). Every SQL script, PL/SQL rule, Python module, notebook execution, and verification run was reviewed and validated by the student; session-by-session records are maintained in [AI_USAGE_LOG.md](AI_USAGE_LOG.md).

---

## 12. Changes From the Approved Proposal

1. **Genuine WPdx Data Only:** Replaced sample/seed point assumptions from the earlier proposal (`AquaTrack_Proposal.pdf`) with the verified `6,114`-row HDX WPdx Rwanda dataset (`DATA_SOURCE` + `STG_WPDX_RAW` + `pkg_load` + `REJECTED_ROWS`).
2. **Explicit Provenance (`data_origin`):** Schema check constraints retain explicit provenance tracking (`WPDX_IMPORT`, `APP_SUBMISSION`, `TEST_DATA`), while the cleaned production database contains exclusively genuine `WPDX_IMPORT` water points and the single `APP_SUBMISSION` grader login (`grader@aquatrack.rw`).
3. **Removal of Invented History & Unused Tables:** Dropped `SPARE_PART`, `REPAIR_PART_USAGE`, and `STATUS_HISTORY` from the earlier proposal, replacing `STATUS_HISTORY` with immutable trigger-maintained `AUDIT_LOG` and keeping zero synthetic repair/parts history.
4. **Expanded Architecture:** Grew from 9 proposal tables / 3 packages / 2 triggers to **16 normalized tables + staging**, **7 PL/SQL packages**, **7 triggers (TR1–TR7)**, **read-only `v_ai_*` views**, **Flask UI (with repair priority + CSV export + map view)**, **ML risk scoring**, and **Ask INTITI**.
