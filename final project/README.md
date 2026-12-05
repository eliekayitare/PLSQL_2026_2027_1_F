# Rwanda Wildlife Sightings Validation and Protected Species Alert System

INSY8311 Database Development with PL/SQL, final project.
Student: Kamikazi Carmen Mignonne (28848), Group F.

## Problem
Wildlife sightings in Rwanda come from many people and platforms, and records are often incomplete or wrong
(missing coordinates, incomplete dates, duplicates, unknown species). This system loads real GBIF records,
validates them with PL/SQL business rules, keeps every rejected record with its reason, and raises an alert
automatically when a protected animal is sighted.

## Data
GBIF occurrence records, Country = Rwanda, Occurrence status = Detected.
Link: https://www.gbif.org/occurrence/search?occurrenceStatus=DETECTED&country=RW
Downloaded 23 November 2026. 529,273 rows staged. The CSV is not in the repository (size).

Protected species: IUCN Red List categories CR, EN and VU, looked up through the GBIF API by scientific name.
Only animals raise alerts (76 species). 167 protected plants are recorded but switched off.

## Result of the load
388,690 rows loaded, 140,583 rejected (loaded + rejected = 529,273). See `docs/load_report.txt`.

## Roles
Role: Data Admin 
What it can do: load data, manage users, run area mapping 

Role: Ranger / Officer 
What it can do: see open alerts, confirm or dismiss them, add follow-ups 

Role: Researcher 
What it can do: reports and forecast only |

Inactive accounts can do nothing. There is no password column: the website lets the user pick a username.
This is a stated limitation.

## Business rules and where they are enforced
Rule | Where |
Valid date, not in the future | `pkg_validation.parse_event_date` |
Coordinates inside Rwanda | `pkg_validation.check_coordinates`, limits in `rule_parameters` |
No duplicates | unique constraint `uq_sighting_dup`, caught by `pkg_loader` (FORALL SAVE EXCEPTIONS) |
Known species | `pkg_validation.check_species` |
Protected sighting creates an alert | trigger `trg_sightings_alert` |
Only active Rangers resolve alerts | `pkg_alerts` and trigger `trg_alerts_guard` |

## Rebuild order (run as WILDLIFE unless stated)
1. `00_reset_schema.sql` (optional), `01_setup_schema.sql` and `00b_dba_grants.sql` as SYSTEM
2. `02_create_tables.sql`, `03_seed_lookups.sql`
3. `04_staging_external.sql` (needs the CSV in the folder of the DIRECTORY `GBIF_DIR`)
4. `05_profiling.sql` (read-only)
5. `06` to `09`: rules, users, security and validation packages, tests
6. `10_pkg_loader.sql`, `11_run_load.sql`
7. `12_protected_setup.sql`, then `python/iucn_lookup.py`, then `13_protected_animals_only.sql`
8. `14_area_mapping.sql`
9. `15_audit_and_triggers.sql`, `16_pkg_alerts.sql`, `17_test_alerts.sql`
10. `18_question_views.sql`, `19_forecast.sql`
11. `20a_ask_user.sql` (as SYSTEM), `20b_ask_views.sql`
12. `21_pkg_app.sql`, `22_test_app.sql`

## Run the website
```powershell
cd "final project\python"
$env:WL_PW  = '<WILDLIFE password>'
$env:ASK_PW = '<ASK_READER password>'
py -m pip install streamlit oracledb pandas requests matplotlib
py -m streamlit run app.py
```
The Ask tab needs Ollama running with the model `qwen2.5:3b`. Charts are made with `py charts.py`.

## Ask your system
A local Ollama model writes one SELECT. Python checks that it is a single SELECT on four `v_ask_*` views, then
runs it as the read-only user `ask_reader`, which cannot see any table or change data.

## Prediction
Monthly sightings forecast with two methods (3-month moving average and 24-month trend), compared on the last
6 complete months. The trend had the lower error (117.8 vs 136.3). `pkg_forecast.show_forecast` warns when the
last month is outside 50 to 150 percent of the forecast.

## Limitations
- 153 of 9,495 species could not be looked up at IUCN; they are treated as not protected.
- 17,914 loaded sightings have no area; old prefectures and place names stay UNMAPPED.
- One dataset supplies most sightings until 31 Dec 2025 and none after, so the forecast excludes it.
- November 2026 is excluded from charts and forecast because the data ends on 4 November.
- The `specieskey` column in the file is an alphanumeric code, so species are matched by name.
- No login passwords.

## Screenshots
Files in `docs/screenshots/` by step: 4a (validation), 4b (load), 5a (IUCN), 5b (areas), 6 (alerts and
triggers), 7 (question views), 8 (forecast), 9 (ask), 10 (website). Charts are in `docs/charts/`.
