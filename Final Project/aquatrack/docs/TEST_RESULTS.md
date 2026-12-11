# AquaTrack Test Results

## Thu 3 Dec 2026 — Part 2 Setup & Dataset Verification

| Check | Command / Evidence | Result | Date |
|---|---|---|---|
| Work branch verification | `git branch --show-current` -> `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` | **PASS** | 2026-12-03 |
| Pre-push guard blocks `main` | Scratch bare-remote test: `git push origin main` exited `1` with `"Refused: never push to main. Work only in 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project."`; `git push origin HEAD:main` exited `1`; `git push origin 20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project` exited `0` | **PASS** | 2026-12-03 |
| Dataset SHA-256 verification | `python/loader/verify_dataset.py` matched `data/raw/CHECKSUMS.txt` (`c9539def678d8641dcc0cfac3bc6d3762f5a9e6584e953ac091cc389a3bcf959`) and local `wpdx_enhanced.csv` | **PASS** | 2026-12-03 |
| Dataset row count & bounds | `6,114` verified water-point rows (+1 HXL tag row), `0` missing coords, lat `[-2.694817, -1.217342]`, lon `[29.277841, 30.8271667]` | **PASS** | 2026-12-03 |
| Oracle Listener check | `lsnrctl status` -> Listener UP on `SONNY:1521`, services `FREE` and `freepdb1` `READY` | **PASS** | 2026-12-03 |
| Python `.venv` & `pytest` | `.venv` created with CPython 3.13.14 (`win-amd64`), `requirements.txt` installed, `pytest aquatrack/tests/python/test_dataset.py` | **PASS** | 2026-12-03 |
| SQL Developer `.env` connection | Connected in SQL Developer to `localhost:1521/FREEPDB1` (`CON_NAME=FREEPDB1`, `USERS` `ONLINE`, `FREEPDB1_DBA` `SYSDBA` `Status : Success`) | **PASS** | 2026-12-03 |
| `sql/00_users_grants.sql` | Created `AQUATRACK`, `AQUATRACK_APP`, and `AI_READER` in `FREEPDB1`; verified `.env` logins for `AQUATRACK_APP` and `AI_READER` via Python `oracledb` | **PASS** | 2026-12-03 |
| `sql/01_tables.sql` | Created all 16 tables in `AQUATRACK` (`TABLE_COUNT = 16`); every PK, FK, UQ, CK, and explicit NN named (`SYS_C` only on identity implicit NOT NULL) | **PASS** | 2026-12-03 |
| `sql/02_seed_lookups.sql` | Seeded 5 provinces, 30 districts, 8 water source types, 4 statuses, 3 roles, verified `DATA_SOURCE` (`6,114`), and 3 `TEST_DATA` demo users | **PASS** | 2026-12-03 |
| `sql/03_staging.sql` | Created `STG_WPDX_RAW` (`STG_COLUMN_COUNT = 56`: 2 metadata + 54 CSV columns in exact header order) | **PASS** | 2026-12-03 |
| Offline ML evaluation (`train_and_score.py --offline`) | Stratified 80/20 split (`4,886`/`1,222`); Baseline ROC-AUC `0.7683` (`F1=0.4604`), Logistic Regression ROC-AUC `0.8547` (`F1=0.7417`, `+0.0864` gain) | **PASS** | 2026-12-03 |
| Python unit, route & AI eval suite (`pytest`) | `11 passed` across `test_dataset.py`, `test_ml.py`, `test_routes.py`, `test_assistant.py` (`32` answerable intents + `12` refusals + post-check + rate limiter) | **PASS** | 2026-12-03 |
| Analysis notebook (`notebooks/analysis.ipynb`) | Executed end-to-end via `jupyter nbconvert --execute` (`513,434` bytes with embedded charts for Q1–Q5, ML chart, and 3 findings) | **PASS** | 2026-12-03 |
| Ollama local service check (`llama3.2:3b`) | `http://localhost:11434/api/tags` verified `llama3.2:3b`; live `call_ollama_with_rows` returned grounded response (`2372`) | **PASS** | 2026-12-03 |

## Mon 7 Dec 2026 — Live Oracle Execution & Verification

| Check | Command / Evidence | Result | Date |
|---|---|---|---|
| `sql/02_seed_lookups.sql` & `sql/08_triggers.sql` | Fixed `PLS-00231` in `02_seed_lookups.sql`; ran in SQL Developer (`F5` as `AQUATRACK`): `5` provinces, `30` districts, `8` source types, `4` statuses, `3` roles, `1` `DATA_SOURCE`, `3` `TEST_DATA` accounts; `9/9` triggers `ENABLED` | **PASS** | 2026-12-07 |
| Live WPdx staging & load (`stage.py --run-load`) | `python aquatrack\python\loader\stage.py --run-load` -> `load_run_id=1` (`COMPLETED`): `6,114` staged = `6,108` `WPDX_IMPORT` loaded + `6` `INVALID_INSTALL_YEAR` rejected (`v_app_load_runs`, `v_app_rejected_rows`) | **PASS** | 2026-12-07 |
| Live ML scoring (`train_and_score.py`) | Wrote `6,108` predictions via `pkg_predict.store_predictions` (`RUN-20261207093024-f56b2b`), ROC-AUC `0.8547` vs `0.7683` baseline (`+0.0864`), `1,253` `TR4` `PREDICTED_RISK` alerts created, `ml_metrics.json` updated | **PASS** | 2026-12-07 |
| Live `pkg_reports` & `AI_READER` permissions | `pkg_reports.f_non_functional_rate(NULL) = 0.3494` (matches `34.94%`); `AI_READER` queried all `5` `v_ai_*` views (`30`, `6108`, `0`, `6108`, `1253`) and `INSERT INTO aquatrack.water_point` blocked (`ORA-00942`) | **PASS** | 2026-12-07 |
| Live Ask AquaTrack evaluation (`run_eval.py`) | Executed against live `AI_READER` views + Ollama `llama3.2:3b`: **32/32** answerable + **12/12** refusals | **PASS** | 2026-12-07 |
| Live notebook execution (`notebooks/analysis.ipynb`) | Executed via `jupyter nbconvert --execute --inplace` in `oracle_live` mode (`6,108` loaded points, `6,114` staged) | **PASS** | 2026-12-07 |
| Live business rules & triggers (`AQUATRACK_APP`) | Tested `BR1`–`BR9` (`ORA-20001`..`ORA-20007`) and `TR1`, `TR2`, `TR3`, `TR5` live against Oracle inside rolled-back transaction | **PASS** | 2026-12-07 |
| Live Flask route verification (`OracleService`) | Verified `/login` (3 demo accounts) plus all 9 authenticated routes render `200 OK` against live Oracle views | **PASS** | 2026-12-07 |
| SQL Developer suite (`run_all_aquatrack_tests.sql`) | Executed all 12 `AQUATRACK` scripts (`F5` in SQL Developer): `BR1`–`BR11` (`ORA-20001`..`ORA-20008`, `ORA-20014`), reconciliation (`rows_read = rows_loaded + rows_rejected`), uniqueness, and triggers `TR1`, `TR2`, `TR3`, `TR5`, `TR6`, `TR7` all printed `PASS` | **PASS** | 2026-12-07 |
| `test_ai_reader_permissions.sql` | Added `IF USER <> 'AI_READER'` (`ORA-20998`) guard; executed in SQL Developer (`F5` as `AI_READER`) and via `oracledb`: `SELECT` (`30` rows) passed, `INSERT` blocked (`ORA-00942`) | **PASS** | 2026-12-07 |
| `pytest` unit & route suite | `.\.venv\Scripts\python.exe -m pytest aquatrack\tests\python -v` -> `11 passed` | **PASS** | 2026-12-07 |

## Wed 9 Dec 2026 — Final Build & Live Verification

| Check | Command / Evidence | Result | Date |
|---|---|---|---|
| Repository & schema verification | Verified clean schema state, `0` `TEST_DATA` demo users or UI labels, `V_APP_DEMO_ACCOUNTS` absent | **PASS** | 2026-12-09 |
| Clean DB rebuild & live WPdx load | Scripts `00`–`10` + `stage.py --run-load` -> `load_run_id=1` (`COMPLETED` `2026-12-09 13:49:13`): `6,114` staged = `6,108` `WPDX_IMPORT` + `6` `INVALID_INSTALL_YEAR` rejected; `17` `USER_TABLES`, `0` unnamed non-NN constraints, `9/9` triggers `ENABLED`, `0` invalid objects | **PASS** | 2026-12-09 |
| Live ML scoring (`train_and_score.py`) | `RUN-20261209114922-b70ed2`: `6,108` predictions written, Logistic Regression ROC-AUC `0.8547` vs District Baseline `0.7683` (`+0.0864`), `1,253` `TR4` `PREDICTED_RISK` alerts created (`ml_metrics.json`) | **PASS** | 2026-12-09 |
| `pytest` unit, ML & route suite | `.\.venv\Scripts\python.exe -m pytest aquatrack\tests\python -v --rootdir=aquatrack` -> `14 passed` (dataset, offline ML, Ask INTITI, routes including `/repair-priority`, CSV export, `/map`, `/api/map-points`) | **PASS** | 2026-12-09 |
| SQL Developer test suite (`run_all_aquatrack_tests.sql`) | Executed all 12 `AQUATRACK` scripts via `sqlplus`: `BR1`–`BR11` (`ORA-20001`..`ORA-20008`, `ORA-20014`), reconciliation, uniqueness, `TR1`–`TR3`, and `TR5` all printed `PASS` | **PASS** | 2026-12-09 |
| `AI_READER` permissions test (`test_ai_reader_permissions.sql`) | Executed via `sqlplus` as `AI_READER`: `PASS AI_READER SELECT: v_ai_district_summary rows=30`, `PASS AI_READER INSERT BLOCKED: ORA-00942` | **PASS** | 2026-12-09 |
| Live Ask INTITI evaluation (`run_eval.py`) | Executed against live `AI_READER` views + Ollama `llama3.2:3b`: **32/32** answerable + **12/12** refusals | **PASS** | 2026-12-09 |
| Live notebook execution (`notebooks/analysis.ipynb`) | Executed via `nbclient` (`python3` kernel): `Data source mode: oracle_live \| Loaded points: 6108 \| Staged total: 6114` | **PASS** | 2026-12-09 |
| Live browser walkthrough (`http://127.0.0.1:5000`) | Signed in as `grader@aquatrack.rw` (`ADMIN`); verified `/login`, `/dashboard` (`6,114`, `Last data refresh: 2026-12-09 13:49`, `6,108` active, `1,253` alerts, charts), `/points` & `/points/6108` (`Unknown`), `/repair-priority` (`6,108` total, `308` filtered `Ruhango`, CSV link), `/map` (`6,108 points shown`), `/requests/new`, `/requests`, `/admin/users` (`1` account), `/admin/audit`, `/admin/load`, and `/ask` (FAQ chip + `DROP TABLE users` refusal) with `0` console/network errors and `0` demo labels | **PASS** | 2026-12-09 |

## Thu 10 Dec 2026 — Live End-to-End Verification

| Check | Command / Evidence | Result | Date |
|---|---|---|---|
| Clean DB rebuild & live WPdx load | Scripts `01`–`10` + `stage.py --run-load` -> `load_run_id=1` (`COMPLETED` `2026-12-10 11:40`): `6,114` staged = `6,108` `WPDX_IMPORT` loaded + `6` rejected (`REJECTED_ROWS`); `9/9` triggers `ENABLED`, `PKG_PREDICT` `VALID`, `0` `TEST_DATA` accounts (`grader@aquatrack.rw` only) | **PASS** | 2026-12-10 |
| Live ML scoring (`train_and_score.py`) | `RUN-20261210094019-bcd25a` (`2026-12-10T09:40:19+00:00`): `6,108` predictions written, Logistic Regression ROC-AUC `0.8547` vs District Baseline `0.7683` (`+0.0864`), `1,253` `PREDICTED_RISK` alerts generated (`ml_metrics.json`) | **PASS** | 2026-12-10 |
| `pytest` unit, ML & route suite | `Final Project\.venv\Scripts\python.exe -m pytest "Final Project\aquatrack\tests\python" -v --rootdir="Final Project\aquatrack"` -> `14 passed in 18.76s` (`test_assistant.py`, `test_dataset.py`, `test_ml.py`, `test_routes.py`) | **PASS** | 2026-12-10 |
| SQL Developer test suite (`run_all_aquatrack_tests.sql`) | Executed all 12 scripts via `sqlplus`: `BR1`–`BR11` (`ORA-20001`..`ORA-20008`, `ORA-20014`), reconciliation, uniqueness, `TR1`–`TR3`, and `TR5` all printed `PASS` | **PASS** | 2026-12-10 |
| `AI_READER` permissions test (`test_ai_reader_permissions.sql`) | Executed via `sqlplus` as `AI_READER`: `v_ai_district_summary` (`30` rows) `SELECT` passed, `INSERT` into `WATER_POINT` blocked (`ORA-00942`) | **PASS** | 2026-12-10 |
| Live Ask INTITI evaluation (`run_eval.py`) | Executed against live `AI_READER` views + local Ollama (`llama3.2:3b`): **32/32** answerable + **12/12** refusals | **PASS** | 2026-12-10 |
| Live notebook execution (`notebooks/analysis.ipynb`) | Executed via `nbclient` (`python3` kernel): `Data source mode: oracle_live \| Loaded points: 6108 \| Staged total: 6114` (`15` cells) | **PASS** | 2026-12-10 |
| Live Citizen & Admin Playwright walkthroughs | Verified all routes in Chrome (`--mode=full` Admin + temporary Citizen: `/login`, `/dashboard`, `/points`, `/points/6108`, `/repair-priority`, filtered `/repair-priority/export.csv`, `/map`, `/api/map-points`, `/requests/new`, `/requests`, `/ask`, `/admin/users`, `/admin/audit`, `/admin/load`, mobile `375x812` zero overflow, Citizen `403 Access Restricted`, Citizen `BR5` rejection; plus `--mode=readonly` Grader Admin on cleanly rebuilt DB): `0` unexpected console errors, `0` page errors, `0` HTTP 500s, `0` demo labels | **PASS** | 2026-12-10 |

## Fri 11 Dec 2026 — Pre-Flight Fixes, Demo Verification & Clean Post-Demo Rebuild

| Check | Command / Evidence | Result | Date |
|---|---|---|---|
| Source & DB reconciliation (`6,108` + Ruhango `308/308`) | Verified `wpdx_enhanced.csv` (`6,114` rows, `6` pre-1950 Rulindo rows excluded -> `6,108` clean points: `3,735` Functional + `239` Needs repair + `2,134` Non-functional + `0` Unknown); confirmed all `308/308 (100.0%)` Ruhango rows carry `Non-Functional` | **PASS** | 2026-12-11 |
| Demo harness (`demo/reset_demo.sh` & `demo/demo_check.py`) | Confirmed `reset_demo.sh` idempotent across consecutive runs and `demo_check.py` returned all **14 PASS** lines (`Step 01`–`Step 14`) after reverting Step 14 (`c_min_desc_len := 10`, `PKG_REQUESTS` `VALID`) | **PASS** | 2026-12-11 |
| Post-demo clean Oracle rebuild (`01`–`10` + loader + ML) | Rebuilt schema cleanly (`RUN-20261211110057-10c651`): `6,108` `WPDX_IMPORT` water points, `6` rejected rows (`balance_diff=0`), `1` user (`grader@aquatrack.rw`), `0` `TEST_DATA` or demo rows, `1,253` `PREDICTED_RISK` alerts (`ROC-AUC 0.8547 > 0.7683` baseline) | **PASS** | 2026-12-11 |
| SQL & `AI_READER` suites (`run_all_aquatrack_tests.sql`) | All 12 `BR1`–`BR11` + trigger + reconciliation scripts (`SAVEPOINT` rolled back) and `test_ai_reader_permissions.sql` (`SELECT=30`, `INSERT` `ORA-00942`) passed | **PASS** | 2026-12-11 |
| Live Ask INTITI evaluation (`run_eval.py`) | Executed against live `AI_READER` views + local Ollama (`llama3.2:3b`): **32/32** answerable + **12/12** refusals | **PASS** | 2026-12-11 |
| `pytest` unit, ML & route suite | `Final Project\.venv\Scripts\python.exe -m pytest tests/python -v` -> **14 passed in 15.54s** | **PASS** | 2026-12-11 |
