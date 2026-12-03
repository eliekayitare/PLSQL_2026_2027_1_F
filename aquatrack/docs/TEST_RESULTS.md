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
| SQL Developer `.env` connection | Pending student `.env` credentials and SQL Developer GUI confirmation | **PENDING STUDENT** | 2026-12-03 |
| Ollama local service check | `ollama` CLI not found on `PATH` | **PENDING INSTALL** | 2026-12-03 |
