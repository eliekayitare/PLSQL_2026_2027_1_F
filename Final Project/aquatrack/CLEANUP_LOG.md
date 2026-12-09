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

## Removed Unused Code, Demo Data & Demo UI

- Pending subsequent cleanup commits (recorded below as each step commits).
