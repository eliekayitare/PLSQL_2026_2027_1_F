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

## Pending Live Oracle Execution (Requires SQL Developer Run of `sql/04`–`sql/10`)

- Run `sql/04_errors_security.sql` through `sql/10_ai_views.sql` in SQL Developer (`F5` as `AQUATRACK`).
- Run `python aquatrack\python\loader\stage.py --run-load` (staging `6,114` rows -> `6,108` loaded + `6` rejected).
- Run `python aquatrack\python\ml\train_and_score.py` (writes `6,108` scores via `pkg_predict.store_predictions` -> triggers TR4 alerts).
- Run `tests/sql/test_br01..test_br11`, `test_reconciliation_and_triggers.sql`, `test_ai_reader_permissions.sql`, and `tests/ai_eval/run_eval.py`.
