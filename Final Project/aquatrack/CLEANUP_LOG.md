# AquaTrack Production Cleanup Log

All work performed strictly on branch `20251SEN186_Munyurangabo_Manzi_Sonny_Final_Project`.

## Removed Files

| Date | Removed Path | Category | Reason |
|---|---|---|---|
| 2026-12-09 | `aquatrack/sql/00_users_grants.sql` | Stray untracked file | Duplicate/mismatched SQL script outside `Final Project/aquatrack/` (`test_ai_reader_permissions.sql` saved under wrong path) |
| 2026-12-09 | `aquatrack/sql/05_points_requests.sql` | Stray untracked file | Duplicate/mismatched SQL script outside `Final Project/aquatrack/` (`02_seed_lookups.sql` saved under wrong path) |
| 2026-12-09 | `aquatrack/sql/08_triggers.sql` | Stray untracked file | Duplicate copy outside `Final Project/aquatrack/` |
| 2026-12-09 | `aquatrack/sql/10_ai_views.sql` | Stray untracked file | Duplicate copy outside `Final Project/aquatrack/` |
| 2026-12-09 | `Final Project/aquatrack/docs/DEMO_RUNBOOK.md` | Leftover planning file | Demo recording script referencing removed `TEST_DATA` demo accounts; not needed for production |
| 2026-12-09 | `Final Project/aquatrack/docs/VOICEOVER_SCRIPT.md` | Leftover planning file | Video narration script not needed for production (available in Git history) |
| 2026-12-09 | `Final Project/aquatrack/logs/assistant_audit.log` | Debug / test log | Stale Dec 3–8 test query log (`108 KB`, gitignored); recreated cleanly on live queries |
| 2026-12-09 | `Final Project/aquatrack/data/raw/.gitkeep` | Redundant placeholder | Directory already contains `wpdx_enhanced.csv` and `CHECKSUMS.txt` |
| 2026-12-09 | `Final Project/aquatrack/docs/.gitkeep` | Redundant placeholder | Directory already contains documentation files |
| 2026-12-09 | `Final Project/aquatrack/notebooks/.gitkeep` | Redundant placeholder | Directory already contains `analysis.ipynb` |
| 2026-12-09 | `Final Project/aquatrack/python/app/blueprints/.gitkeep` | Redundant placeholder | Directory already contains blueprint modules |
| 2026-12-09 | `Final Project/aquatrack/python/app/static/.gitkeep` | Redundant placeholder | Directory already contains `css/aquatrack.css` |
| 2026-12-09 | `Final Project/aquatrack/python/app/templates/.gitkeep` | Redundant placeholder | Directory already contains HTML templates |
| 2026-12-09 | `Final Project/aquatrack/python/assistant/.gitkeep` | Redundant placeholder | Directory already contains assistant modules |
| 2026-12-09 | `Final Project/aquatrack/python/loader/.gitkeep` | Redundant placeholder | Directory already contains loader modules |
| 2026-12-09 | `Final Project/aquatrack/python/ml/.gitkeep` | Redundant placeholder | Directory already contains `train_and_score.py` |
| 2026-12-09 | `Final Project/aquatrack/sql/.gitkeep` | Redundant placeholder | Directory already contains SQL scripts `00`–`10` |
| 2026-12-09 | `Final Project/aquatrack/tests/ai_eval/.gitkeep` | Redundant placeholder | Directory already contains evaluation sets and runner |
| 2026-12-09 | `Final Project/aquatrack/tests/python/.gitkeep` | Redundant placeholder | Directory already contains pytest modules |
| 2026-12-09 | `Final Project/aquatrack/tests/sql/.gitkeep` | Redundant placeholder | Directory already contains SQL test scripts |
| 2026-12-10 | `Final Project/aquatrack/docs/DECISIONS.md` | Non-required planning doc | Engineering history notes removed from production documentation |
| 2026-12-10 | `Final Project/aquatrack/docs/EXPLANATIONS.md` | Non-required study doc | File-by-file defense Q&A walkthrough removed from production documentation |
| 2026-12-10 | `Final Project/aquatrack/screenshots/.gitkeep` | Unused placeholder | Empty screenshots placeholder directory removed |
| 2026-12-10 | `Final Project/Support/SUBMISSION_GUIDE.md` | Leftover helper doc | Temporary local checklist/folder removed after moving required logs back to `aquatrack/` |
| 2026-12-10 | `Final Project/aquatrack/logs/assistant_audit.log` | Test log residue | Removed test session log entries generated during walkthroughs (recreated automatically in live use) |

## Removed Unused Code, Demo Data & Demo UI

- **`sql/02_seed_lookups.sql`**: Removed all 3 `TEST_DATA` demo accounts (`Demo Citizen (Rulindo)`, `Demo Technician (Rulindo)`, `Demo Administrator`), `&demo_*_password` prompts, and `hash_demo_password`; replaced with single documented `ADMIN` grader account (`grader@aquatrack.rw`, password via `&grader_password` / `AQUATRACK_GRADER_PASSWORD`).
- **`sql/07_reports.sql`**: Removed unused `v_app_demo_accounts` view and its `GRANT SELECT`.
- **`tests/sql/test_br01..test_br11.sql`, `test_reconciliation_and_triggers.sql`, `test_ai_reader_permissions.sql`**: Removed dependencies on deleted `*.demo@aquatrack.test` emails and `'TEST_DATA'` tags; tests now create and roll back transient users cleanly inside their `SAVEPOINT` via `pkg_security.create_user`.
- **`.env.example`**: Removed default database credentials and replaced `DEMO_*` entries with `AQUATRACK_GRADER_EMAIL` and `AQUATRACK_GRADER_PASSWORD`.
- **`python/ml/train_and_score.py`**: Removed unused `is_hxl_row` import.
- **`python/assistant/ollama_client.py`**: Removed unused `format_rows_fallback` function and `fmt_int` import.
- **`python/assistant/service.py`**: Removed unused `infer_origin_note` function.
- **`python/assistant/formatter.py` & `queries.py`**: Removed `TEST_DATA` / `"Demo/test records"` labels and intent keywords.
- **`python/app/services.py` & `blueprints/main.py` & `templates/login.html` & `templates/base.html`**: Removed `list_demo_accounts()`, the login demo dropdown selector, `TEST_DATA` badges, `"Rulindo"` test badge styling, and pre-filled dummy form defaults; added `create_user()` on `/admin/users`.
- **`python/app/static/css/aquatrack.css`**: Removed unused `.badge-origin-test` rule and consolidated repeated chat/font styles.
