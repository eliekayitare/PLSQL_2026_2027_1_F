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
