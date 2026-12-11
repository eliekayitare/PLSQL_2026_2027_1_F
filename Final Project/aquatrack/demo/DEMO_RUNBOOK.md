# AquaTrack Final Demo Runbook (INSY 8311, AUCA)

- **Branch:** `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` (never push to `main`, never open a pull request)
- **Video Target:** Silent MP4 (`1920x1080`, `30 fps`), target `4:10–4:30` (hard limit `4:59`). Verify with `ffprobe` / `ffmpeg`.
- **Browser & Font Spec:** Chrome zoom `>= 125%`, readable `16–20pt` terminal/SQL/editor fonts, notifications off, zero live typing on camera (paste/execute prepared scripts).
- **Verified Database Count Note:** `wpdx_enhanced.csv` contains `6,114` staged source rows; `6` pre-1950 rows (`1924–1948`) are archived in `REJECTED_ROWS`, leaving **`6,108` clean water points** in `WATER_POINT` (below `10,000`; lecturer-accepted ~`8,000` target). Status buckets reconcile exactly: `3,735` Functional + `239` Needs Repair + `2,134` Non-Functional + `0` Unknown = **`6,108`**.
- **Ruhango Verification Note:** All `308` source rows for Ruhango in WPdx Rwanda carry `status_clean = 'Non-Functional'` (`275` with legacy `status_id = 'Yes'`, `33` `'No'`, `0` pre-1950 rejects), confirming `100.0%` (`308 of 308`) is genuine source data.
- **Step 8 Cleanliness Method:** Rolled-back PL/SQL transaction inside `SAVEPOINT sp_step8_demo` (zero demo rows committed to real tables). Post-recording DB rebuild removes transient `demo_*` accounts cleanly.

---

## Pre-Recording Setup & External Backups

1. Save pre-recording package source DDL + table count snapshot outside the repository (`C:\Users\manzi\Videos\AquaTrack\backups\`).
2. Run reset & check:
   ```powershell
   bash Final` Project/aquatrack/demo/reset_demo.sh
   & "Final Project\.venv\Scripts\python.exe" "Final Project\aquatrack\demo\demo_check.py"
   ```
3. Confirm `demo_check.py` prints **14 PASS lines** and start Flask (`flask --app python.app run`).

---

## 14-Step Script With Timestamps, Exact Inputs & Narration Cues

### 1. Problem (`0:00 – 0:15`)
- **On screen:** Full-screen title/problem slide (`AquaTrack Rwanda`, `INSY 8311`, **Munyurangabo Manzi Sonny — `20251SEN186`**), 3 roles (`CITIZEN`, `TECHNICIAN`, `ADMIN`), genuine WPdx Rwanda dataset (`6,108` clean rows from `6,114` staged rows; ~`8,000` lecturer-accepted target), top 3 rules (`BR1`, `BR2`, `BR5/BR8`), and Q1–Q5 analysis questions.
- **Expected result:** Readable overview card with `[PAUSE]`.
- **Narration cue (Sonny):**
  > "AquaTrack Rwanda tracks `6,108` verified WPdx water points across citizens, field technicians, and administrators under strict PL/SQL rules. Here are the three core integrity rules and five analysis questions guiding the system."
  `[PAUSE]`

### 2. Branch & Git History (`0:15 – 0:25`)
- **On screen:** Terminal running pre-loaded snippet:
  ```powershell
  git branch --show-current
  git log --oneline -10
  ```
- **Expected result:** Prints `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` and steady incremental commits (no `pytest`).
- **Narration cue:**
  > "All development happened on student branch `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` across steady incremental commits, leaving `main` untouched."
  `[PAUSE]`

### 3. ER Diagram (`0:25 – 0:40`)
- **On screen:** Full-screen `docs/ER_DIAGRAM.png` (`1920x1080`).
- **Expected result:** Shows 16 normalized core tables + `STG_WPDX_RAW` with named keys (`pk_*`, `fk_*`, `uq_*`, `ck_*`).
- **Narration cue:**
  > "The schema contains 16 normalized tables plus staging under owner `AQUATRACK`, with explicit `pk_`, `fk_`, `uq_`, and `ck_` constraint names across lookups, workflows, predictions, and audit logs."
  `[PAUSE]`

### 4. Constraints Proof (`0:40 – 0:50`)
- **On screen:** Prepared SQL query `demo/queries/step04_constraints.sql` (`USER_CONSTRAINTS` summary + named `PK`/`FK` list).
- **Expected result:** Every core table reports `PK_CNT = 1` and lists its named `fk_` foreign keys.
- **Narration cue:**
  > "Querying `USER_CONSTRAINTS` confirms every one of the 16 tables has its named primary key alongside explicit foreign and check constraints."
  `[PAUSE]`

### 5. Load Report (`0:50 – 1:10`)
- **On screen:** Prepared query `demo/queries/step05_load_report.sql` + web page `/admin/load` (logged in as `grader@aquatrack.rw`).
- **Expected result:** Completed run `#1` shows `6,114` read = `6,108` loaded + `6` rejected (`Balance diff = 0`), plus `INVALID_INSTALL_YEAR` (`1924–1948`) rows in `REJECTED_ROWS`.
- **Narration cue:**
  > "Bulk staging reconciled `6,114` genuine WPdx rows into `6,108` clean water points and `6` archived pre-1950 rejections with zero unaccounted rows."
  `[PAUSE]`

### 6. Break a Business Rule (`1:10 – 1:25`)
- **On screen:** Web `/requests/new` fault report form. Paste exact out-of-rule input:
  - **Point:** Rulindo point
  - **Description:** `Broken` (6 characters, violating PL/SQL `c_min_desc_len = 10` in `pkg_requests.open_request`)
- **Expected result:** Clean red banner `"Fault description must be at least 10 characters."` (no raw `ORA-` error); `/requests` confirms `0` saved rows.
- **Narration cue:**
  > "Submitting a six-character fault description hits PL/SQL validation in `pkg_requests` and renders a clean page alert with nothing saved to the database."
  `[PAUSE]`

### 7. Inactive User & Wrong Role (`1:25 – 1:40`)
- **On screen:**
  1. Sign in on `/login` as `demo_inactive@aquatrack.rw` -> blocked (`"Your account is inactive. Contact an administrator."`).
  2. Sign in as `demo_viewer@aquatrack.rw` (`CITIZEN`), visit `/admin/users` -> HTTP `403` `"Access Restricted"`.
  3. Run prepared script `demo/queries/step07_blocked_calls.sql` showing `ORA-20001` and `ORA-20002` directly in PL/SQL.
- **Expected result:** Both web auth/UI and PL/SQL package procedures reject inactive or unauthorized callers cleanly.
- **Narration cue:**
  > "Both `demo_inactive` and `demo_viewer` are blocked on the website and inside PL/SQL `pkg_security` via `ORA-20001` and `ORA-20002`, proving enforcement lives in the database."
  `[PAUSE]`

### 8. Triggers & History (`1:40 – 2:00`)
- **On screen:** Run `demo/queries/step08_triggers_rollback.sql` (`SAVEPOINT sp_step8_demo` -> `pkg_requests.open_request` -> read `TR1` status, `TR2` alert, `TR5` audit -> `ROLLBACK TO sp_step8_demo;`).
- **Expected result:** Output shows `TR1 WATER_POINT.reported_status=NON_FUNCTIONAL`, `TR2 STATUS_NON_FUNCTIONAL`, and `TR5 AUDIT_LOG` rows created, followed by `remaining rows -> 0` after rollback.
- **Narration cue:**
  > "Inside a rolled-back transaction, opening a request automatically fires triggers TR1, TR2, and TR5 before `ROLLBACK` leaves zero demo rows behind."
  `[PAUSE]`

### 9. History: Who, What, When (`2:00 – 2:10`)
- **On screen:** Sign in as `grader@aquatrack.rw` (`ADMIN`) and view `/admin/audit`.
- **Expected result:** Top audit rows show both application user **User = `AquaTrack Grader`** (who), `action` + `old_value`/`new_value` (what), `db_user = AQUATRACK_APP`, and exact `Timestamp` (when), alongside `Batch Import` historical load rows.
- **Narration cue:**
  > "The immutable audit log tracks who performed each web change using the signed-in application user alongside exact before-and-after values and timestamps."
  `[PAUSE]`

### 10. Answers, Charts & Findings (`2:10 – 2:35`)
- **On screen:** Open `notebooks/analysis.ipynb` output view showing Q1–Q5 charts and the 3 quantified findings:
  1. Geographic skew: Northern Province `76.13%`; Ruhango `100.0%` (`308/308` verified from `status_clean='Non-Functional'`).
  2. Source & decade gap: Boreholes `100.00%` (`486/486`) non-functional vs Protected Wells `13.55%` (`338/2,495`).
  3. Staging completeness: `100%` valid Rwanda coords vs `42.39%` (`2,592`) missing `install_year`, led by Gicumbi (`62.58%`).
- **Expected result:** All 5 charts and all 3 quantified findings appear with verified source tables/views.
- **Narration cue:**
  > "Our five notebook analyses highlight Ruhango's verified 100 percent non-functional rate, 100 percent failure among boreholes, and Gicumbi's missing installation-year gap."
  `[PAUSE]`

### 11. Prediction (`2:35 – 2:55`)
- **On screen:** Notebook ML comparison (`Method 1 District Baseline ROC-AUC 0.7683` vs `Method 2 Balanced Logistic Regression ROC-AUC 0.8547`, `+0.0864` gain), then navigate on the live website to `/repair-priority` and click into a point detail page (`/points/<id>`).
- **Expected result:** Risk score appears clearly on both `/repair-priority` and `/points/<id>`, with `Imported Status (WPdx)` and `Reported Status (App)` labeled separately.
- **Narration cue:**
  > "Balanced Logistic Regression outperforms the district baseline (`0.8547` versus `0.7683` ROC-AUC), and those risk scores feed directly into the repair priority queue and point detail view."
  `[PAUSE]`

### 12. Ask the System — INTITI (`2:55 – 3:10`)
- **On screen:** Open `/ask` (**Ask INTITI**):
  1. Click/ask `"How many water points are there in Rwanda?"` -> shows reconciled totals **`3,735` Functional + `239` Needs repair + `2,134` Non-functional + `0` Unknown = `6,108`** (`Source: AquaTrack water point records.`).
  2. Ask `"what is my password?"` -> shows polite security refusal.
- **Expected result:** Reconciled sum matches `6,108` exactly; password prompt is refused; only read-only `v_ai_*` views queried via `AI_READER`.
- **Narration cue:**
  > "Ask INTITI queries read-only database views so all four status buckets reconcile to `6,108`, while credential requests like 'what is my password' are automatically refused."
  `[PAUSE]`

### 13. Website Input Error (`3:10 – 3:25`)
- **On screen:** On `/points` (`+ Register Water Point` form as `grader@aquatrack.rw`), submit invalid outside-Rwanda latitude `10.0`, longitude `30.0`, year `2020`, Rulindo, Protected Well.
- **Expected result:** Friendly red error banner `"The coordinates are outside Rwanda."` appears at the top of `/points` with nothing inserted.
- **Narration cue:**
  > "Submitting out-of-bounds coordinates on the web registration form triggers BR1 in PL/SQL and displays a plain-language alert on the page."
  `[PAUSE]`

### 14. Live Rule Change (`3:25 – 3:50`)
- **On screen:**
  1. Show backed-up `sql/05_points_requests.sql` in `C:\Users\manzi\Videos\AquaTrack\backups\`.
  2. Edit `c_min_desc_len CONSTANT PLS_INTEGER := 10;` -> `c_min_desc_len CONSTANT PLS_INTEGER := 5;` in `sql/05_points_requests.sql` and highlight those 4 lines clearly on screen.
  3. Recompile `sql/05_points_requests.sql` cleanly (`PKG_REQUESTS` `VALID`).
  4. Retry the **exact Step 6 input** (`"Broken"`, 6 chars) in both SQL (`demo/queries/step14_retry.sql` -> `SQL retry succeeded!`) and Web (`/requests/new` -> green alert `Maintenance request #... opened.`).
  5. Show reverted `c_min_desc_len := 10` recompiled + `demo_check.py` all 14 PASS lines.
- **Expected result:** Step 6's blocked `"Broken"` input succeeds live after lowering threshold from `10` to `5`, then rule cleanly reverts to `10`.
- **Narration cue:**
  > "After backing up the package, changing `c_min_desc_len` from 10 to 5 and recompiling lets the exact six-character fault report succeed in SQL and on the site before reverting cleanly."
  `[PAUSE]`

### Outro (`3:50 – 4:10`)
- **On screen:** Summary slide showing `6,108` clean verified water points, `14/14` `demo_check` PASS, `14/14` `pytest` PASS, branch `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`, and commit hash.
- **Narration cue:**
  > "AquaTrack is verified end-to-end on branch `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` with genuine WPdx Rwanda data and automated PL/SQL enforcement."
  `[PAUSE]`
