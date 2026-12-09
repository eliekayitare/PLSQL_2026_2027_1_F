# AquaTrack Code & SQL Explanations

Plain-English walkthroughs for every SQL file and Python module (`CLAUDE.md` Part 15).

---

## SQL Scripts

### `sql/00_users_grants.sql`
- **What it does:** Run by a DBA in `FREEPDB1`, it drops any prior `AQUATRACK`, `AQUATRACK_APP`, and `AI_READER` schemas and recreates them with least-privilege system grants (`AQUATRACK` can create schema objects on `USERS`; `AQUATRACK_APP` and `AI_READER` only get `CREATE SESSION` and zero tablespace quota).
- **Key decision:** Uses SQL Developer `&..._password` substitution prompts instead of hard-coded passwords so no credentials ever enter Git, and checks `SYS_CONTEXT('USERENV', 'CON_NAME')` to refuse accidental execution inside `CDB$ROOT`.
- **Main risk:** If an active Python or SQL Developer session is still connected as `AQUATRACK` when re-running `00_users_grants.sql`, `DROP USER ... CASCADE` will fail with `ORA-01940` until those sessions disconnect.
- **Sample defense question:** *Why does `AI_READER` only get `CREATE SESSION` here instead of `SELECT ANY TABLE`?*  
  **Answer:** Least privilege: `AI_READER` must only read the specific read-only `v_ai_*` views granted later in `10_ai_views.sql`, never underlying core tables or user emails/password hashes.

### `sql/01_tables.sql`
- **What it does:** Creates all 16 normalized AquaTrack tables (`PROVINCE`, `DISTRICT`, `WATER_SOURCE_TYPE`, `FUNCTIONALITY_STATUS`, `DATA_SOURCE`, `WATER_POINT`, `ROLE`, `APP_USER`, `MAINTENANCE_REQUEST`, `ASSIGNMENT`, `CLOSURE`, `PREDICTION`, `ALERT`, `AUDIT_LOG`, `LOAD_RUN`, `REJECTED_ROWS`), named constraints, indexes, and table/column comments.
- **Key decision:** Explicitly names every `PK_`, `FK_`, `UQ_`, `CK_`, and `NN_` constraint so `USER_CONSTRAINTS` has zero anonymous `SYS_C*` names, uses a function-based unique index on `ASSIGNMENT` to enforce one active assignment per request without erasing past assignment history, and stores Kinyarwanda province/district alternate names on `PROVINCE`/`DISTRICT` instead of adding a 17th table.
- **Main risk:** Oracle forbids `SYSDATE` inside table `CHECK` constraints (`ORA-02436`), so `ck_water_point_1` enforces `install_year >= 1950` (`<= 2099`) at the table level while PL/SQL (`pkg_points` and `pkg_load`) enforces the dynamic `<= EXTRACT(YEAR FROM SYSDATE)` upper bound.
- **Sample defense question:** *How does your schema guarantee a request can have only one active technician at a time while keeping reassignment history?*  
  **Answer:** `uq_assignment_active_req` indexes `CASE WHEN is_active = 'Y' THEN request_id END` — Oracle unique indexes ignore `NULL`, so multiple historical rows with `is_active = 'N'` are allowed while at most one `is_active = 'Y'` row can exist per `request_id`.

### `sql/02_seed_lookups.sql`
- **What it does:** Populates the 5 Rwanda provinces (with Kinyarwanda `alt_name` mappings), all 30 districts, 8 WPdx-aligned water source types, 4 functionality statuses, 3 roles, the verified `DATA_SOURCE` record (`6,114` rows, SHA-256), and the single documented grader `ADMIN` account (`grader@aquatrack.rw`).
- **Key decision:** Hashes the grader password on the fly using `SYS_GUID()` per-user salt and Oracle's built-in `STANDARD_HASH(..., 'SHA256')` from the `&grader_password` prompt (supplied via `AQUATRACK_GRADER_PASSWORD`), removing all seeded demo `TEST_DATA` accounts and avoiding hard-coded passwords in Git.
- **Main risk:** If `02_seed_lookups.sql` is re-run after requests or points already reference users or districts, the `DELETE` cleanup at the top will hit FK constraint errors unless `01_tables.sql` was run fresh first.
- **Sample defense question:** *Why did you seed all 30 Rwanda districts when `wpdx_enhanced.csv` only contains 23?*  
  **Answer:** Seeding the full national list ensures any citizen or new water point registered anywhere in Rwanda (e.g., Musanze, Rubavu, Muhanga) works cleanly without schema changes.

### `sql/03_staging.sql`
- **What it does:** Creates the unconstrained `STG_WPDX_RAW` landing table containing `load_run_id`, `staging_row_no`, and all 54 CSV columns of `wpdx_enhanced.csv` as raw `VARCHAR2` columns in exact header order, plus an index and `INSERT, SELECT` grant for `AQUATRACK_APP`.
- **Key decision:** Stores every imported CSV column as `VARCHAR2` with no business constraints so Python can bulk-stage raw data quickly with `executemany` and let `pkg_load` validate, reject, and preserve dirty values in `REJECTED_ROWS`.
- **Main risk:** A CSV file with a different column count or column order would fail staging until the table definition is updated.
- **Sample defense question:** *Why put raw text into `STG_WPDX_RAW` instead of loading straight into `WATER_POINT`?*  
  **Answer:** Staging separates file I/O from database cleaning rules, guarantees every invalid row (like pre-1950 `install_year` rows) is captured in `REJECTED_ROWS`, and proves exact reconciliation (`rows_read = rows_loaded + rows_rejected`).

### `sql/04_errors_security.sql`
- **What it does:** Defines `pkg_errors` (all 14 named custom exceptions `-20001` through `-20014` with `PRAGMA EXCEPTION_INIT` and standardized messages) and `pkg_security` (active-user guard `assert_active`, role enforcement `assert_role`, `f_role_code`, `get_login_account`, `set_user_active`, `create_user`, and `g_current_user_id` session context for audit triggers).
- **Key decision:** `get_login_account` returns the password hash exclusively via a package `OUT` parameter during login instead of exposing `password_hash` or `email` in any view.
- **Main risk:** Any procedure forgetting `pkg_security.set_current_user` at entry would leave `AUDIT_LOG.app_user_id` null for that operation.
- **Sample defense question:** *Why call `assert_active` before `assert_role` in every procedure?*  
  **Answer:** A deactivated user must be blocked immediately with `-20001` regardless of their assigned role (`BR7`).

### `sql/05_points_requests.sql`
- **What it does:** Implements `pkg_points` (coordinate/year validators, `register_point`, admin-only `set_reported_status`, and trigger status sync helpers) and `pkg_requests` (`f_open_request_count`, `open_request`, `assign_technician`, `close_request`, `resolve_alert`).
- **Key decision:** `pkg_points` maintains a depth counter (`g_status_sync_depth`) so only maintenance triggers and `ADMIN` `set_reported_status` can update `reported_status_id` on `WPDX_IMPORT` points while direct tampering triggers `ORA-20014`.
- **Main risk:** Unhandled exceptions before resetting `g_status_sync_depth` would leave the flag stuck, so `sync_reported_status` and `set_reported_status` reset the counter in `EXCEPTION` before re-raising.
- **Sample defense question:** *How is BR3 (one open request per water point) enforced?*  
  **Answer:** `pkg_requests.open_request` calls `f_open_request_count(p_point_id)` and raises `-20004` (`ex_open_request_exists`) whenever any `OPEN` or `ASSIGNED` request already exists for that point.

### `sql/06_load.sql`
- **What it does:** Implements `pkg_load`, managing `LOAD_RUN` metadata (`start_staging_run`, `finish_staging_run`) and transforming `STG_WPDX_RAW` into `WATER_POINT` and `REJECTED_ROWS` via an explicit cursor, `BULK COLLECT ... LIMIT 1000`, and `FORALL` batch inserts.
- **Key decision:** Uses associative arrays for lookups (`PROVINCE`, `DISTRICT`, `WATER_SOURCE_TYPE`, `FUNCTIONALITY_STATUS`) and seen `source_code` deduplication inside PL/SQL so invalid coordinates, duplicate codes, unknown districts, and pre-1950 install years are cleanly routed to `REJECTED_ROWS` without failing the whole batch.
- **Main risk:** Re-running `run_load` on an already completed `load_run_id` is blocked with `-20011` (`ex_load_already_processed`) to prevent duplicate processing.
- **Sample defense question:** *How does `pkg_load` guarantee `rows_read = rows_loaded + rows_rejected`?*  
  **Answer:** Every row fetched in the `BULK COLLECT` loop increments `v_rows_read` and branches strictly into either the valid `FORALL` collection (`v_rows_loaded`) or the rejected `FORALL` collection (`v_rows_rejected`), both persisted before updating `LOAD_RUN`.

### `sql/07_reports.sql`
- **What it does:** Defines `pkg_reports` (`f_non_functional_rate`, `f_avg_days_open`, pipelined `f_district_summaries`, and explicit `OPEN/FETCH/CLOSE` cursor loop `print_district_summary`) plus `v_water_points_all`, `v_records_by_origin`, and read-only `v_app_*` UI views granted to `AQUATRACK_APP`.
- **Key decision:** `f_non_functional_rate` excludes `UNKNOWN` imported statuses from the denominator so its output matches `v_ai_district_summary` and the Jupyter notebook calculations identically.
- **Main risk:** Returning `0` when a district has zero known-status points avoids divide-by-zero (`NULLIF`), which callers must distinguish from "0% failures across many points" using `known_status_points`.
- **Sample defense question:** *Where do you use an explicit cursor loop?*  
  **Answer:** Both `pkg_reports.print_district_summary` and `pkg_reports.f_district_summaries` declare an explicit cursor and iterate with `OPEN`, `FETCH`, `EXIT WHEN %NOTFOUND`, and `CLOSE`.

### `sql/08_triggers.sql`
- **What it does:** Implements all 7 database triggers: TR1 (auto-mark point `NON_FUNCTIONAL` on new request), TR2 (create `STATUS_NON_FUNCTIONAL` alert), TR3 (compound trigger restoring `FUNCTIONAL` on request closure when no open requests remain), TR4 (create `PREDICTED_RISK` alert for score `>= 0.70`), TR5 (audit triggers on `WATER_POINT`, `MAINTENANCE_REQUEST`, `APP_USER`), TR6 (immutable `AUDIT_LOG`), and TR7 (protect `WPDX_IMPORT` rows).
- **Key decision:** TR3 uses an Oracle Compound Trigger (`AFTER EACH ROW` + `AFTER STATEMENT`) so checking remaining open requests on `MAINTENANCE_REQUEST` never raises `ORA-04091` (mutating table).
- **Main risk:** None of the triggers issue `COMMIT`, preserving transactional atomicity with the calling PL/SQL package procedures.
- **Sample defense question:** *Why did TR3 need a compound trigger while TR1 did not?*  
  **Answer:** TR1 queries/updates `WATER_POINT` during a `MAINTENANCE_REQUEST` insert (two different tables), whereas TR3 must query `MAINTENANCE_REQUEST` during a `MAINTENANCE_REQUEST` update, which triggers `ORA-04091` in a plain row-level trigger.

### `sql/09_predict.sql`
- **What it does:** Declares package-scoped PL/SQL collection types (`t_num_arr`, `t_str60_arr`, `t_str40_arr`, `t_pred_rec`, `t_pred_tab`) inside `pkg_predict` and implements `store_predictions` (plus `store_predictions_batch`) to validate risk scores in `[0, 1]` (raising `-20012` otherwise) and bulk-insert predictions with `FORALL`.
- **Key decision:** Keeping collection types inside `PACKAGE pkg_predict` avoids needing standalone `CREATE TYPE` privileges (`ORA-01031`) while still binding efficiently with `oracledb` `cursor.arrayvar(...)` and `FORALL`.
- **Main risk:** Inserting thousands of rows with `risk_score >= 0.70` triggers TR4 once per high-risk prediction row, so re-scoring runs keep distinct `run_id` values.
- **Sample defense question:** *What happens if a prediction score of `1.2` or `-0.1` is passed to `pkg_predict.store_predictions`?*  
  **Answer:** Validation rejects it with `ORA-20012` (`The risk score must be between 0 and 1.`) before any `FORALL` insert occurs.

### `sql/10_ai_views.sql`
- **What it does:** Defines the 5 read-only AI views (`v_ai_district_summary`, `v_ai_point_status`, `v_ai_open_requests`, `v_ai_predictions`, `v_ai_alerts`) and grants `SELECT` on only those 5 views to `AI_READER` (plus `AQUATRACK_APP`).
- **Key decision:** `v_ai_predictions` uses `ROW_NUMBER() OVER (PARTITION BY point_id ORDER BY created_at DESC, prediction_id DESC)` so assistant queries reflect each point's latest risk score, and none of the `v_ai_*` views expose `APP_USER` emails, `password_hash`, or raw `AUDIT_LOG` values.
- **Main risk:** Because `AI_READER` has no grants on base tables or `v_app_*` views, any accidental attempt by the assistant layer to query non-`v_ai_*` objects fails immediately with `ORA-00942`.
- **Sample defense question:** *How is `AI_READER` prevented from reading user emails or modifying tables?*  
  **Answer:** `AI_READER` only holds `CREATE SESSION` (`00_users_grants.sql`) and `SELECT` on the 5 `v_ai_*` views (`10_ai_views.sql`), which omit all user PII and `AUDIT_LOG` tables.

---

## Python Modules

### `python/loader/verify_dataset.py`
- **What it does:** Checks the SHA-256 checksum of `data/raw/wpdx_enhanced.csv` against `data/raw/CHECKSUMS.txt`, strips the HXL tag row (`#geo+lat...`) if present, counts the genuine Rwanda water-point records (`6,114`), and prints bounding-box, missingness, and status summaries.
- **Key decision:** Uses Python's `csv.reader` and detects the HXL `#` metadata row explicitly rather than counting raw newline characters (`len(lines) - 1`), so quoted multi-line cells or HXL headers never skew the official `DATA_SOURCE.verified_row_count`.
- **Main risk:** If a future WPdx file omits the HXL row or uses different column names (`lat_deg`, `status_clean`), `is_hxl_row` handles the absence safely, while missing expected headers would raise a `KeyError` immediately instead of silently miscounting.
- **Sample defense question:** *Why did your script report `6,114` data rows when the file has `6,116` lines?*  
  **Answer:** Line 1 is the 54-column CSV header and line 2 is an HXL metadata tag row (`#geo+lat`, `#geo+lon`, etc.); neither is a physical water point, so the true verified count of Rwanda water points is `6,114`.

### `tests/python/test_dataset.py`
- **What it does:** Runs automated `pytest` assertions on `verify_dataset()` to guarantee `wpdx_enhanced.csv` matches its SHA-256 checksum, has `6,114` water-point rows, and stays inside Rwanda's coordinate box.
- **Key decision:** Validates the raw CSV directly so dataset integrity can be checked before every Git push even when offline from Oracle.
- **Main risk:** Modifying or moving `wpdx_enhanced.csv` without updating `CHECKSUMS.txt` fails the suite immediately (by design).
- **Sample defense question:** *What stops someone from editing the CSV after download?*  
  **Answer:** `test_dataset.py` asserts the exact SHA-256 hash recorded in `data/raw/CHECKSUMS.txt`.

### `python/db.py`
- **What it does:** Loads `aquatrack/.env`, opens `AQUATRACK_APP` and `AI_READER` connections via `oracledb`, and maps `ORA-20001`..`ORA-20014` to the Part 7 user messages without leaking stack traces or SQL text.
- **Key decision:** Centralizes connection handling and error mapping in one module so neither the Flask routes, loader, nor assistant duplicate credentials logic or raw exception formatting.
- **Main risk:** Unmapped `ORA-` errors intentionally display a generic message; developers check server logs when debugging unexpected database issues.
- **Sample defense question:** *Why does the web app never show raw Oracle errors?*  
  **Answer:** `map_oracle_error` extracts only `ORA-20xxx` codes and returns fixed friendly messages, hiding schema internals and SQL text (`CLAUDE.md` Part 7).

### `python/loader/download.py` & `python/loader/stage.py`
- **What it does:** `download.py` fetches the HDX `wpdx_rwa` extract and writes `CHECKSUMS.txt`; `stage.py` verifies the checksum, skips the HXL metadata row, creates a `LOAD_RUN` via `pkg_load.start_staging_run`, inserts all `6,114` rows into `STG_WPDX_RAW` in batches of `1,000` with `executemany`, and updates `rows_read`.
- **Key decision:** Validates CSV column header order against the 54 expected columns before inserting and binds raw strings unchanged so all cleaning/rejection decisions happen inside PL/SQL `pkg_load`.
- **Main risk:** Re-running `stage.py` creates a new `load_run_id`; running `pkg_load.run_load` afterwards correctly rejects duplicate `wpdx_id` values against already-loaded points unless `01..03` were reset fresh.
- **Sample defense question:** *Why use `executemany` with `BATCH_SIZE = 1000` instead of row-by-row inserts?*  
  **Answer:** Array binding reduces thousands of Oracle network round-trips to 7 fast round-trips while keeping row-level lineage via `staging_row_no`.

### `python/ml/train_and_score.py`
- **What it does:** Trains and compares Method 1 (district historical baseline) and Method 2 (balanced logistic regression) on an 80/20 stratified split using only `age_years` (`2026 - install_year`), `install_year_missing`, `water_source_type`, `district_name`, and `province_name`, saves test metrics, and writes predictions for all `6,108` imported points via `pkg_predict.store_predictions`.
- **Key decision:** Computes district baseline rates strictly on the training split and uses `SimpleImputer(strategy="median")` + `install_year_missing` inside a scikit-learn `Pipeline` so no test leakage occurs and missing install years (`42.39%`) do not drop points from scoring.
- **Main risk:** High class imbalance or skewed reporting across southern/western districts means scores reflect dataset status patterns, not time-dated failure forecasts.
- **Sample defense question:** *Why did you exclude `rehab_priority` and `predicted_status_0y` from `wpdx_enhanced.csv`?*  
  **Answer:** `CLAUDE.md` Part 3.1 and Part 10 strictly forbid using WPdx's own analysis/prediction outputs as features or results; AquaTrack trains its own model from structural and geographic features alone.

### `python/assistant/` (`validators.py`, `queries.py`, `ollama_client.py`, `formatter.py`, `service.py`)
- **What it does:** Sanitizes questions (`<= 300` chars), enforces a 20 req/min rate limit, refuses mutations/PII/prompt injections/user SQL/off-topic prompts, routes valid questions to fixed parameterized queries on `AI_READER` (`v_ai_*` views), handles greetings/capabilities safely, calls Ollama (`llama3.2:3b`), runs a numeric grounding post-check, and formats concise structured answers (`formatter.py`) with zero technical leaks.
- **Key decision:** Separates internal audit/eval metadata (`view_name`) from user-facing UI output (`formatter.py`), uses `>3`-row tables vs `<=3`-item bullets with 1-decimal rates and thousands commas, and requires explicit domain relevance in `route_intent`.
- **Main risk:** If a user types a valid water-point phrasing not covered by the fixed regex patterns, the router safely refuses with the capabilities message rather than ever running dynamic SQL.
- **Sample defense question:** *How do you prevent prompt injection or SQL injection in Ask INTITI?*  
  **Answer:** User text never enters SQL (fixed `QuerySpec` templates + bind variables on `AI_READER`), refusal regexes intercept injection/SQL attempts before routing, and the numeric post-check rejects hallucinated numbers.

### `python/app/` (`__init__.py`, `auth.py`, `services.py`, `blueprints/*.py`)
- **What it does:** Implements the Flask web application (`login`, `dashboard`, `points`, `point_detail`, `repair_priority`, `export_repair_priority_csv`, `map_view`, `map_points_api`, `requests/new`, `requests` board, `admin/users` with user creation & activation, `admin/audit`, `admin/load`, `ask`) calling Oracle packages and views via `AQUATRACK_APP`.
- **Key decision:** Separates `OracleService` behind `app.config["AQUATRACK_SERVICE"]` so routes can be thoroughly unit-tested with `pytest` stubs while keeping 100% of business rules inside PL/SQL in production, and generates CSV exports / repair priority rankings strictly from live Oracle views (`v_water_points_all`, `v_ai_open_requests`, `v_ai_predictions`).
- **Main risk:** Missing `.env` passwords prevents live database operations (captured cleanly as safe flash alerts or HTTP 500 JSON error messages rather than stack traces).
- **Sample defense question:** *Where is the rule "a citizen can only open a request in their district" enforced?*  
  **Answer:** Inside `pkg_requests.open_request` in Oracle (`ORA-20005`), not in Python; Flask simply catches `ORA-20005` via `map_oracle_error` and displays it in a red alert banner.
