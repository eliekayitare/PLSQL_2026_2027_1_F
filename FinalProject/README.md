# VaxGap: Childhood Immunization Gap Tracker

Course: INSY 8311 Database Development with PL/SQL, AUCA. Group F.
Author: Ishimwe Ghislain (20251SEN170).
Database: Oracle 21c XE, pluggable database XEPDB1, SQL Developer. Python 3 and Streamlit for the interface.

**Demo video (4 minutes 58 seconds):** [`VaxGap_demo_video.mp4`](VaxGap_demo_video.mp4) in this folder.

## 1. The problem

Every year many children in the world miss the vaccines they need. Health workers often find out too late, because the numbers are in different places and nobody is warned in time.

VaxGap helps in three ways:

- It follows each child and each dose, and tells the parent a few days before a dose is due (and again when it is late).
- It shows health officers which countries are below the target and which are getting worse.
- It predicts next year's DTP3 coverage for each country, so the officer can act before the drop happens.

## 2. The four roles

| Role | What the person can do |
|---|---|
| NURSE | Register a child at her health centre, record a dose that was given, see the doses and alerts of her centre |
| PARENT | See only his or her own children, the next doses, and the reminder and overdue messages |
| OFFICER | See coverage, alerts and predictions of the countries, ask the AI chatbot |
| ADMIN | Create accounts, activate or deactivate them, change the thresholds, read the full history |

The PARENT role was added as the fourth role, with a reminder about 3 days before a dose and an overdue message.
Every action in the database checks the role first. A wrong role gets a clear error (see section 7).

## 3. The data

### Real data (not invented)

| Source | What we used |
|---|---|
| WHO/UNICEF coverage, through Our World in Data | Vaccination coverage by country, year and vaccine (9 vaccines) |
| World Bank | Population of each country and year |
| World Bank | Birth rate of each country and year |

### Simulated data (invented, for the demo only)

The children, their doses, the parents, the health centres and the nurses are **simulated**. No real child is in this project. They exist only to show how the system works.

### How the real data is loaded

The csv files are read as **external tables** (`ext_vaccination`, `ext_population`, `ext_birthrate`) and nothing is changed there, so the raw data stays visible. The package `load_pkg` then cleans and loads it with PL/SQL, using BULK COLLECT and FORALL (5000 rows at a time).
Every load writes one line in `load_report` (rows read, loaded, rejected) and every rejected row is kept in `load_rejects` with the reason.

| Cleaning decision | Why |
|---|---|
| Rows of regions and income groups (Africa, World, High-income countries...) are rejected | They are not countries and would count people twice |
| Values that are not a number, or not from 0 to 100, are rejected | A coverage in percent must be from 0 to 100 |
| Empty values are dropped | Many years have no value; we do not invent one |
| Rows already loaded are skipped | The load can be run again without duplicates |
| Codes that are not a real country are rejected | They cannot be linked to the countries table |

Load numbers:

| Load | Read | Loaded | Rejected |
|---|---|---|---|
| Vaccines | 9 | 9 | 0 |
| Countries | 219 | 195 | 24 |
| Coverage | 51,232 | 43,904 | 7,328 |
| Country statistics | 34,655 | 25,223 | 9,432 |

The raw file has 9,473 rows and 29 of them have an empty DTP3 value.

![staging counts](screenshots/P1_1_staging_counts.png)
![data profile a](screenshots/P2_1_a_data_profile.png)
![data profile b](screenshots/P2_1_b_data_profile.png)
![real data tables](screenshots/P3_1_real_data_tables.png)
![load countries and vaccines](screenshots/P4_1_load_countries_vaccines.png)
![load coverage](screenshots/P4_2_load_coverage.png)
![load statistics](screenshots/P4_3_load_stats.png)
![load report](screenshots/P8_1_load_report.png)

## 4. Database design

18 tables and 23 relationships.

![ERD](erd_vaxgap.png)

| Group | Tables |
|---|---|
| Real data | countries, vaccines, coverage, country_stats |
| Children and doses | health_centres, children, guardians, child_guardians, vaccine_schedule, child_doses |
| System | app_users, thresholds, notifications, alerts, audit_log, predictions |
| Loading | load_report, load_rejects |

![remaining tables](screenshots/P5_1_remaining_tables.png)
![seed data](screenshots/P5_2_seed_data.png)

## 5. Business rules

| Rule | Where it is checked | Error |
|---|---|---|
| A birth date cannot be in the future | trigger `trg_children_birth` | 20401 |
| A dose cannot be given in the future | trigger `trg_doses_given_rules` | 20402 |
| A dose cannot be given before the birth | trigger `trg_doses_given_rules` | 20403 |
| The child must be old enough for the dose | trigger `trg_doses_given_rules` | 20404 |
| A minimum time between two doses of the same vaccine | `child_pkg.record_dose` | 20405 |
| A dose cannot be given twice | `child_pkg.record_dose` | 20406 |
| A nurse can only work on the children of her own centre | `child_pkg.record_dose` | 20407 |
| The previous dose must be given first | `child_pkg.record_dose` | 20410 |
| The parent must exist and be active | `child_pkg.register_child` | 20409 |
| Not logged in, wrong login, inactive account, wrong role | `security_pkg` | 20301 to 20304 |
| Threshold and account rules (password of 8 characters or more, target not above 100) | `admin_pkg` | 20411 to 20414 |

The values that can change (target coverage 95, big drop 5 points, reminder 3 days) are in the table `thresholds` and only the admin can change them.

![security tests](screenshots/P6_1_security_tests.png)
![child rules tests](screenshots/P7_1_child_rules_tests.png)
![admin tests](screenshots/P11_1_admin_tests.png)

## 6. Triggers (8) and history

| Trigger | What it does |
|---|---|
| `trg_children_birth` | Refuses a birth date in the future |
| `trg_children_create_doses` | When a child is registered, creates all 20 doses with their due dates |
| `trg_doses_given_rules` | Refuses a dose in the future, before birth, or too early |
| `trg_doses_audit` | Writes to the history every change of the status of a dose |
| `trg_thresholds_audit` | Writes to the history every change of a threshold |
| `trg_users_audit` | Writes to the history every change of an account |
| `trg_thresholds_stamp` | Puts who and when on a threshold that is changed |
| `trg_coverage_low_alert` | Creates an alert when a coverage is under the target |

The history is in `audit_log`: who changed what, the old value, the new value and when. Changes made by the daily job are written as SYSTEM.

![history tests](screenshots/P10_1_history_tests.png)
![trigger list](screenshots/P10_2_trigger_list.png)

## 7. Packages and PL/SQL

| Package | Job |
|---|---|
| `security_pkg` | Login with a SHA-256 password hash, remembers the user, checks the role |
| `load_pkg` | Cleans and loads the real data (cursors, BULK COLLECT, FORALL) |
| `load_report_pkg` | Reads the load report and the rejected rows |
| `child_pkg` | Register a child, record a dose, with the rules |
| `reminder_pkg` | The daily job: reminders, overdue doses, alerts, messages to parents |
| `admin_pkg` | Thresholds, accounts |
| `audit_pkg` | Writes the history |
| `coverage_pkg` | Alerts when the coverage of a country falls by the big-drop threshold or more |
| `prediction_pkg` | Saves the predictions and creates alerts for low predicted coverage |
| `ui_pkg`, `vax_app` | Functions that give the data to the interface, always after the role check |

The packages never commit. The caller (the interface) commits or rolls back, so a failed action leaves nothing half done.
The job `DAILY_REMINDERS` runs `reminder_pkg.run_daily` every day at 6:00 with DBMS_SCHEDULER.

![reminder tests](screenshots/P9_1_reminder_tests.png)
![coverage drop tests](screenshots/P17_1_coverage_drop_tests.png)
![views](screenshots/P12_1_views.png)

## 8. Prediction

The script `python/01_prediction.py` predicts the DTP3 coverage of 2026 for each country with two methods:

1. **Linear trend**: a straight line through the last 5 years.
2. **Exponential smoothing**: gives more weight to the newest years (weight 0.5).

To compare them we pretend not to know a year, predict it, and measure the error. We did this for the years 2019 to 2025 for every country (mean absolute error, in percentage points):

| Method | Error |
|---|---|
| Linear trend | 3.67 |
| Exponential smoothing | **3.10** (best) |

For each country the best method is marked and saved in `predictions` (390 rows for 195 countries). A prediction under the target creates an alert for the officer.

![prediction run](screenshots/P13_1_prediction_run.png)

## 9. Charts and three findings

Each chart answers one question of the approved proposal. The charts are drawn by `python/02_charts.py` from the views (`v_coverage_history`, `v_latest_gap`) and the `predictions` table.

| Question of the proposal | Where it is answered |
|---|---|
| 1. Which countries have the most children missed by vaccines? | Chart 2 (from `v_latest_gap`) |
| 2. How has Rwanda changed since 2000, compared with its neighbours? | Chart 1 (from `v_coverage_history`) |
| 3. Which vaccines fall behind DTP3 the most? | Chart 6 (from `v_coverage_history`) |
| 4. Which children of a health centre are overdue now? | The nurse pages of the website (doses and overdue list) |
| 5. Which countries are predicted to fall below the target next year? | Chart 5 and the alerts created by `prediction_pkg` |

![chart 1](charts/chart1_dtp3_over_time.png)
![chart 2](charts/chart2_unvaccinated_children.png)
![chart 6](charts/chart6_vaccines_behind_dtp3.png)
![chart 5](charts/chart5_predicted_lowest.png)
![chart 4](charts/chart4_method_error.png)
![chart 3](charts/chart3_countries_under_80.png)

![charts run](screenshots/P14_1_charts_run.png)

**Finding 1: the gap is concentrated in a few countries.** Nigeria, Democratic Republic of Congo, India, Ethiopia and Sudan have 7,806,690 of the 20,912,793 estimated unvaccinated children, which is 37.3 percent. Help in these five countries reaches more than a third of the gap.

**Finding 2: the newer vaccines are the ones that fall behind.** In 2025 rotavirus (ROTAC) is on average 10.5 points below DTP3 (138 countries report it) and pneumococcal (PCV3) is 4.6 points below (167 countries). The older vaccines are within 2 points of DTP3 (MCV1 and RCV1 1.5 below, HEPB3 0.4, HIB3 0.2), and IPV1 is 2.2 points above.

**Finding 3: Rwanda is at the target, but most countries are not.** Rwanda has 95 percent DTP3 in 2025, up from 90 in 2000. Its neighbours in 2025: Uganda 97 (it was 52 in 2000), Burundi 89, Tanzania 83 and DR Congo 65 (it was 30). Only 72 of the 195 countries reach the 95 percent target, and the average of all countries is 86.5.

**One more observation (chart 3):** the number of countries under 80 percent DTP3 went from 35 in 2019 to 50 in 2021, and is still 40 in 2025. The average fell from 88.6 in 2019 to 85.2 in 2021 and is 86.5 in 2025.

## 10. Ask the AI chatbot

The officer can ask questions in normal words (for example "which countries have the lowest DTP3 in 2025?") and gets an answer in plain text, not SQL.

How it works and why it is safe:

- The AI model runs **on the local computer** with Ollama (`qwen2.5-coder:3b`). No data leaves the machine.
- The AI can only read from the views (`v_coverage_history`, `v_dtp3_gap`, `v_latest_gap`, `v_open_alerts`, `v_overdue_by_centre`, `v_predictions`). Views of children's names are not allowed.
- Only one SELECT is accepted. Words like insert, update, delete, drop are refused, and the query runs in a read-only transaction, with a limit of 50 rows.
- The numbers in the answer are counted by the program, not by the AI, and the answer is checked against them.
- A question that asks for an action (change, delete...) is refused. A question that has no answer says so.
- Questions already asked are saved in a local cache and answered at once.

![chatbot 1](screenshots/P15_1_ask_system.png)
![chatbot 2](screenshots/P15_2_ask_system.png)

## 11. The interface

The main interface is a website built with Streamlit (`python/app.py`) with a white, simple design: a login page, a welcome page for each role, and a sidebar with icons. It shows validation messages from the database in plain words, so a user who does not know SQL can use it. The interface calls only the PL/SQL packages. It has no SQL of its own for the rules.

Pages: nurse (register a child, doses), parent (my children, messages), officer (coverage, alerts, predictions, chatbot), admin (accounts, thresholds, history).

The first version of the interface was done in PL/SQL with `vax_app` (Option B), shown here:

![nurse](screenshots/P16_1_interface_nurse.png)
![parent and officer](screenshots/P16_2_interface_parent_officer.png)
![admin](screenshots/P16_3_interface_admin.png)

Test accounts (password `Pass2026`): admin1, officer1, nurse1, nurse2, parent1, parent2 (nurse_old is inactive on purpose).

## 12. How to run

1. Put the csv files in the folder of the directory `vax_dir` (see `sql/00_admin_setup.sql`).
2. As the admin user, run `sql/00_admin_setup.sql` to create the user `vaxgap` and the directory.
3. As `vaxgap`, run the scripts in `sql/` in number order (01, 02, 03 and so on up to 28, then 36). Scripts with `test` in the name check the rules and roll back. `36_schedule_rule.sql` adds the rule that only the admin can change the vaccine schedule, and `37_test_schedule.sql` tests it.
4. Demo scripts: `30_demo_load.sql`, `31_demo_triggers.sql`, `32_demo_rules.sql`, `34_demo_readonly.sql`, `35_demo_proof.sql`. `29_reset_demo.sql` puts the demo data back to clean. `33_ai_reader.sql` creates the read-only user for the chatbot and is run once as SYSDBA, see the comments inside the file.
5. Python (in the `python` folder): `pip install oracledb pandas numpy matplotlib streamlit "pyarrow==19.0.1"`, then `python 01_prediction.py`, `python 02_charts.py`.
6. Chatbot: install Ollama, then `ollama pull qwen2.5-coder:3b`.
7. Interface: `streamlit run app.py`.

Change the connection settings in `python/db.py` if your user or port is different.

## 13. Folders

| Folder | Content |
|---|---|
| `sql` | All SQL and PL/SQL scripts, in number order |
| `python` | Prediction, charts, chatbot, interface |
| `data` | The csv files |
| `charts` | The six charts |
| `erd_vaxgap.png` | The ERD (entity relationship diagram) |
| `VaxGap_report.pdf` | The report |
| `VaxGap_demo_video.mp4` | The demo video (4 minutes 58 seconds, with my voice) |
| `screenshots` | The proof of every phase |
