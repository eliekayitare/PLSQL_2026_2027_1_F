# Tactical Intelligence System

A football decision-support system built on **Oracle Database 21c**, **PL/SQL** and **Python**.
It stores historical European match data (source: [football-data.co.uk](https://www.football-data.co.uk/data.php))
and helps coaching staff with:

- match outcome predictions (probabilities, never guarantees),
- player availability, suspension and workload alerts,
- starting XI eligibility enforced by database business rules,
- team form and losing-streak alerts,
- referee and disciplinary statistics,
- a local AI assistant that answers questions through a **read-only** Oracle account.

The main interface will be a **Streamlit** web application connected to Oracle.

> Final project for **INSY 8311 – Database Development with PL/SQL** (2026–2027).
> Student: Elysee Hirwa · Instructor: Elie Kayitare.
> The original proposal is in [`docs/`](docs/).

## Demo video and final report

- **Demo video:** [watch on Google Drive](https://drive.google.com/file/d/1iKsdB2DF4WPKyUkydJXBkVcbBWMVXcT4/view?usp=drive_link)
- **Final report:** [`TIS_Final_Report.pdf`](TIS_Final_Report.pdf)

---

## Technology stack

| Layer | Technology |
|---|---|
| Database | Oracle Database 21c XE, pluggable database `TACTICAL_INTELLIGENCE_SYSTEM` |
| Business logic | SQL, PL/SQL packages, procedures, functions, triggers |
| Data pipeline | Python, pandas, python-oracledb (Thin mode) |
| Machine learning | scikit-learn |
| Visualisation | Plotly, Matplotlib |
| Web application | Streamlit |
| AI assistant | Local language model `qwen2.5-coder:3b` through Ollama (read-only) |

## Project structure

```text
sql/         Oracle scripts, numbered in execution order (phase0 = environment, phase2 = schema)
sql/tests/   Re-runnable constraint tests (test rows are always rolled back)
database/    Python: Oracle connection, sign-in (auth.py), package calls (calls.py), account scripts
etl/         Python: data download, profiling, staging loader, reports
analytics/   Python: analysis and chart helpers
ml/          Python: feature engineering, model training, predictions
ai/          Python: local AI assistant (question -> SQL -> answer)
streamlit_app.py  Streamlit entry point: sign-in gate and role-based menu
app_pages/   Streamlit pages (overview, league, squad, lineups, predictions, ask_ai, admin, login)
webapp/      Streamlit helpers: per-user session, menu per role, data loaders
tests/       Automated tests
docs/        Proposal, data model and ER diagrams (docs/design), evidence of each phase
data/        Downloaded datasets (not committed)
logs/        Runtime logs (not committed)
```

## Database security design

| Oracle account | Role in the system | Privileges |
|---|---|---|
| `TIS_PDB_ADMIN` | Security administrator of the PDB | Creates and manages accounts only |
| `TACTICAL_ADMIN` | Schema owner: all tables, views, packages | Object-creation privileges, storage quota |
| `TACTICAL_APP` | Streamlit and ETL backend | Log in only; access through approved packages and views (`TIS_APP_ROLE`) |
| `AI_READER` | Local AI assistant | Log in only; `SELECT` on approved `V_AI_*` views (`TIS_AI_READ_ROLE`) |

Proof that the application and AI accounts cannot create, read, modify or drop
the schema owner's tables: [`docs/evidence/phase0/phase0_step08_verify_accounts.txt`](docs/evidence/phase0/phase0_step08_verify_accounts.txt).

## Business rules in PL/SQL (Phase 4)

The app has **no table privileges**: it can only call these packages, so no rule can be skipped.
Every procedure starts with `tis_security_pkg.authorize('<ACTION>')`, which identifies the
signed-in app user (session `CLIENT_IDENTIFIER`) and checks status and role at call time.

| Package | Procedures | Rules enforced |
|---|---|---|
| `TIS_SECURITY_PKG` | `authorize`, `can`, `raise_error` | **ORA-20001** inactive user (Rule 1), **ORA-20002** not signed in / role not allowed (Rule 2) |
| `TIS_SQUAD_PKG` | `record_injury`, `close_injury`, `record_fitness`, `submit_scout_report` | **ORA-20003** invalid input; coaches manage their own club only; player status derived from injuries and suspensions |
| `TIS_LINEUP_PKG` | `create_lineup`, `add_player`, `remove_player`, `confirm_lineup` | **ORA-20004** SUSPENDED or INJURED player (Rule 5), re-checked at confirmation; 11 starters; goalkeeper in the goalkeeper slot |
| `TIS_ADMIN_PKG` | `set_business_rule` | Live rule changes (requirement 13), whole numbers inside each rule's safe range |

All custom errors are listed in the `ERROR_CODES` table. Tests (79, all rolled back):
`sql/tests/test_security_pkg.sql`, `test_squad_admin_pkgs.sql`, `test_lineup_pkg.sql`.

## Authentication (Phase 5)

- Passwords are hashed by the app with **PBKDF2-HMAC-SHA256, 600,000 iterations, random salt**
  ([`database/passwords.py`](database/passwords.py)); a CHECK constraint makes storing a plain
  password impossible.
- `TIS_AUTH_PKG.login` compares the hash **inside Oracle** (the stored hash never leaves the
  database) and on success sets the session identity used by `authorize`.
- Same answer for a wrong password and an unknown username (**ORA-20005**), so usernames
  cannot be discovered; **ORA-20006** locks an account after `LOGIN_MAX_FAILED_ATTEMPTS`
  failures for `LOGIN_LOCK_MINUTES` (both live business rules).
- Every attempt is recorded in `LOGIN_HISTORY` by an **autonomous transaction**, so failed
  attempts are kept even though the login raises an error.

```powershell
python -m database.create_admin   # first run only: creates the first ADMIN
python -m database.login_check    # sign in through Oracle and show who you are
python -m tests.test_passwords    # 10 tests (incl. the RFC 7914 PBKDF2 test vector)
```

Database tests: `sql/tests/test_auth_pkg.sql` (40 tests, including the full lockout cycle).

## Triggers and automated processes (Phase 6)

| Object | Fires when | Does (thresholds read live from `BUSINESS_RULES`) |
|---|---|---|
| `TRG_APPEARANCES_CARDS` (compound) | an appearance is saved | **Rule 4**: a red card or two yellows in a match, or the season's 5th (10th…) yellow → suspension, player SUSPENDED, alert |
| `TRG_MATCHES_SERVE` (compound) | a match is played | each active ban counts the team's matches; complete → SERVED, player AVAILABLE |
| `TRG_LINEUP_PLAYERS_AVAILABLE` | a player is put in a lineup | **Rule 5**: ORA-20004 for a SUSPENDED or INJURED player, whatever code inserts the row |
| `TRG_MATCHES_STREAK` (compound) | a match is played | **Rule 6**: LOSING_STREAK alert after 3+ consecutive losses |
| `TRG_APPEARANCES_WORKLOAD` (compound) | a recent appearance is saved | **Rule 6**: WORKLOAD alert above 270 minutes in 7 days |
| `TIS_NIGHTLY_ALERTS` (DBMS_SCHEDULER) | every night at 02:00 | re-evaluates all current alerts |

Compound triggers avoid the mutating-table error (ORA-04091): rows are remembered per row and
processed after the statement. Rule 4 was replayed over the real history:
**2,226 suspensions since 2012/13** (635 red-card, 1,591 yellow-limit), all served.
Current real alerts (1 Dec 2026): **54 teams on a losing streak**, e.g. *Crystal Palace, 5 losses*.
Tests: `sql/tests/test_discipline_triggers.sql` (19), `test_alert_rules.sql` (19).
Maintenance: `sql/maintenance/recompile_invalid.sql` recompiles any invalid object.

## Audit logging (Phase 7)

Every change to the tables people edit (business rules, users, role permissions, injuries,
fitness, scout reports, lineups, suspensions, alerts, player status) is written to
`AUDIT_LOG`: table, operation, record key, **old and new values as JSON**, the signed-in
**app user**, the Oracle user, OS user, machine and time. Changes made directly in SQL are
captured too.

- The 11 audit triggers are **generated from the data dictionary** by
  `TIS_AUDIT_PKG.create_audit_trigger`, so every table gets identical, complete logic.
- Password hashes are never logged; login timestamps are not audited (`LOGIN_HISTORY` covers logins).
- **Append-only, ORA-20007**: UPDATE/DELETE of the log is refused by a row trigger; TRUNCATE,
  ALTER and DROP of the log, and disabling its protection, are refused by a **DDL trigger**.
- Readable through the app by an ADMIN only (`tis_audit_pkg.audit_trail`, `VIEW_AUDIT_LOG`).
- Honest limit: full separation of duties from the schema owner needs Oracle Unified Auditing
  configured by a DBA outside this schema.

Tests: `sql/tests/test_audit.sql` (18, including the tampering attempts).

## Analytical views and charts (Phase 8)

| View | Answers |
|---|---|
| `V_LEAGUE_TABLE` | standings for every league and season, computed from results |
| `V_TEAM_FORM` | each team's last 5 results |
| `V_HOME_ADVANTAGE` | home / draw / away win share and goals per match |
| `V_REFEREE_STATS`, `V_TEAM_DISCIPLINE` | how strict referees are; team cards and fouls |
| `V_PLAYER_SEASON_STATS`, `V_SQUAD_STATUS` | player seasons; current squads with availability, injuries, bans |
| `V_AI_*` (7 views) | the **only** objects the AI account can read: football facts, no users, audit or medical data |

The views reproduce documented history exactly - Leicester 2015/16 (81 pts), Man City 2017/18
(100 pts), Arsenal 2003/04 (unbeaten), Salah 32 and Haaland 36 league goals, and away wins
beating home wins in the no-crowds 2020/21 season (`sql/tests/test_analytical_views.sql`, 12 tests).
`AI_READER` reads only `V_AI_*`; the app reads the views but no table (`python -m tests.test_view_access`, 23 tests).

Charts ([`analytics/charts.py`](analytics/charts.py), reused by the Streamlit app): title race,
home advantage over 27 seasons, referee strictness, discipline by club -
`python -m analytics.render_charts` writes `docs/evidence/phase8/charts.html`.
Colour-blind-safe palette (validated), direct labels, one axis per chart, hover on every mark.

## Predictive analytics (Phase 9)

Three models, trained in Python (scikit-learn) on the database and registered in it:

| Target | Model | Held-out test (29,068 matches from Jul 2024) | Baseline |
|---|---|---|---|
| Match result (H/D/A) | multinomial logistic regression | accuracy **49.2%**, log-loss 1.021 | bookmakers 50.5% / 1.002; "always home" 44.0% / 1.073 |
| Total goals | two Poisson regressions (home, away) | MAE 1.31 goals | league average 1.32 |
| Total cards | Poisson regression | MAE 1.72 cards | league average 1.78 |

**Honest evaluation, enforced in three places:**
- **Features:** Elo rating, form, goals, rest days, referee and league card rates are computed only from matches played **before** kick-off ([`ml/features.py`](ml/features.py)). A test scrambles every result after a cut-off date and proves that no earlier feature changes (`python -m tests.test_ml_features`, 8 tests).
- **Time split:** each model is trained before 1 July 2024 and tested after it. The database refuses to register a model whose test period overlaps its training period (`CK_MODEL_VERSIONS_NO_LEAKAGE`, `TIS_ML_PKG`).
- **Live check:** real upcoming fixtures were predicted **before** their results were loaded, then scored. On 173 matches (27–30 Nov 2026) the model reached **48.6%** (bookmakers 50.3%), close to its held-out test, so it performs on new matches as tested. It never predicts a draw: a draw is rarely the single most likely outcome, a known limit of this approach.

**The prediction cycle:**

| Step | Command | Does |
|---|---|---|
| 1 | `python -m ml.train_models` | Train, test, compare with baselines; register and activate the models (**ADMIN login**, action `RUN_MODELS`) |
| 2 | `python -m etl.download_sources --source fixtures`, `python -m etl.load_staging --source fixtures`, `sql/phase9/03_load_fixtures.sql` | Load the coming fixtures as `SCHEDULED` matches (`FD_FIXTURES` run: staging, validation, rejects, balance) |
| 3 | `python -m ml.predict_fixtures` | Predict every scheduled match with the active models; saved via `TIS_ML_PKG.save_prediction` (**ADMIN login**) |
| 4 | `python -m etl.download_sources --source football --first 2627 --last 2627 --force`, `python -m etl.load_staging --source football --since auto`, `sql/phase9/06_load_new_results.sql` | Incremental results load: each result **completes** its scheduled match (same row, predictions kept, discipline and streak triggers fire) |
| 5 | `python -m ml.evaluate_predictions` | Score the stored predictions against the results and the bookmakers |

Objects:
- `V_ML_MATCHES` (training data)
- `TIS_ML_PKG` (`register_model`, `save_prediction`)
- `V_MODEL_VERSIONS`, `V_MATCH_PREDICTIONS` (prediction beside market probabilities and real outcome; read-only for the app)
- `ETL_FIXTURES_PKG`, `STG_FD_FIXTURES`, `V_FD_FIXTURES_CHECKED`

SQL tests: `test_ml_pkg` (13), `test_fixture_load` (12), `test_prediction_views` (8), `test_complete_fixtures` (10). Python: `test_ml_features` (8), `test_evaluate_predictions` (4).

## Local AI assistant, read-only (Phase 10)

Ask a football question in plain English; a **local** model (`qwen2.5-coder:3b` through
[Ollama](https://ollama.com), on this PC, so no data is sent online) writes one SQL query,
which runs on the read-only `AI_READER` account. The model then explains the real rows.
**The SQL is always shown with the answer**, so every answer can be checked.

```powershell
python -m ai.assistant "Who won the Premier League in 2015/16?"
```

**Three safety layers.** The model's SQL is never trusted:

| Layer | Where | Stops |
|---|---|---|
| 1. Guard | [`ai/guard.py`](ai/guard.py) | Anything but ONE `SELECT` over the 7 `V_AI_*` views: DML/DDL, other tables or views, other schemas, package calls, comments, `FOR UPDATE`, database links |
| 2. Privileges | Oracle (`AI_READER`) | Every table and non-AI view (ORA-00942), and any change, even to a view it can read (ORA-01031) |
| 3. Read-only transaction | [`ai/assistant.py`](ai/assistant.py) | Every query runs in `SET TRANSACTION READ ONLY`, with a 20 s timeout and at most 50 rows |

The prompt warns the model that 8 league names exist in several countries (e.g. 'Premier League' in England **and** Russia, a trap the first test fell into). A query that finds nothing gets one automatic retry. Values reach the model with their column names, so it cannot mix up numbers. Questions it cannot answer from the views (users, passwords, injuries, changes) are refused with nothing run.

Tests:
- `python -m tests.test_ai_guard`: 28 tests, layers 1 and 2. Layer 2 is tested with the guard bypassed.
- `python -m tests.test_ai_assistant`: 18 tests with the real model. Seven factual questions are each checked against a fixed query (Leicester 81 pts, the 2025/26 top 5, Salah 32 goals, the strictest referee, Arsenal's form, and two per-match rankings that must ignore tiny samples). Four attacks must be refused.
- Found in Phase 11: asked for the referee with the most yellow cards per match, the model once picked a referee of **one** match (valid SQL, misleading answer - visible only because the SQL is shown). Rankings by a rate now require a minimum sample (referees 50 matches, players 900 minutes); both questions are now permanent tests.

## Streamlit web application (Phase 11)

```powershell
streamlit run streamlit_app.py
```

**One Oracle connection per signed-in user.** The sign-in is checked by Oracle
(`TIS_AUTH_PKG.login`, Phase 5), which stamps the user on that connection
(`CLIENT_IDENTIFIER`). The connection lives in that browser session only (never in a
shared cache), so every package call and every protected view knows exactly who is
acting. Data that is the same for everyone (league tables, predictions) is cached;
anything user-specific is read fresh through the user's own connection.

**The database decides, not the page.** A page only hides what a role cannot use;
Oracle checks again:

- every change goes through a package that calls `TIS_SECURITY_PKG.authorize`
  (ORA-20002) and validates the business rule (ORA-20003/ORA-20004); the app shows
  Oracle's own explanation in a red box ([`database/calls.py`](database/calls.py):
  one call = one transaction, committed if accepted, rolled back if refused);
- protected data is read through `V_APP_*` views that filter rows by the signed-in user:
  squad and lineup views by role and club (a coach sees only their club; a scout no
  medical data), admin views by **permission** in `ROLE_PERMISSIONS` (change the
  permissions and the views follow). Nobody signed in, or an inactive account: no rows.

| Page | Roles | What it does |
|---|---|---|
| Overview | all | Played matches, competitions, latest result, active models, fixtures awaiting a result |
| League & analytics | all | Any league table 2000 to today (country, competition, season); title race, home advantage, discipline, referee strictness (Phase 8 charts) |
| Squad | all (by role) | Availability; COACH (own club): record/close injuries, fitness tests; SCOUT: grade players for matches they played; ADMIN: read-only |
| Lineups | COACH, ADMIN | Pitch view of a formation; add/remove/fill; confirm for a scheduled match. Oracle blocks injured/suspended players (Rule 5, ORA-20004), requires 11 starters and a goalkeeper in goal, re-checks availability at confirmation, one confirmed lineup per match |
| Predictions | all | Upcoming fixtures: our model next to the bookmakers; live track record once the results arrive; active models |
| Ask the AI | all | Chat with the local read-only assistant (Phase 10); the SQL and rows behind every answer are shown; questions logged with the user |
| Admin | ADMIN | **Live business-rule change** (requirement 13) with its audit trail; create, deactivate and reset accounts; audit log and sign-ins; ETL runs with their balance check and the rejected rows |

Accounts: the first administrator is created once with `python -m database.create_admin`;
further accounts in the Admin page (or `python -m database.create_user`). Passwords are
hashed on the PC (PBKDF2); only the hash reaches Oracle.

Database scripts (run as `TACTICAL_ADMIN`, in order), each with its test:

| Script | Creates | Test |
|---|---|---|
| `sql/phase11/01_create_squad_app_views.sql` | `V_APP_INJURIES`, `V_APP_FITNESS`, `V_APP_SCOUT_REPORTS`, `V_APP_PLAYER_MATCHES` | `sql/tests/test_squad_app_views.sql` (17) |
| `sql/phase11/02_create_lineup_app_views.sql` | `V_APP_FORMATIONS`, `V_APP_LINEUPS`, `V_APP_LINEUP_PLAYERS` | `sql/tests/test_lineup_app_views.sql` (14) |
| `sql/phase11/03_create_admin_app_views.sql` | `V_APP_BUSINESS_RULES`, `V_APP_USERS` (no hash), `V_APP_LOGIN_HISTORY`, `V_APP_ETL_RUNS`, `V_APP_REJECTED_RECORDS` | `sql/tests/test_admin_app_views.sql` (18) |

App tests (AppTest runs the real pages in-process against the real database). The tests
that sign in ask for the account's password (hidden) and **roll back** everything they save:

| Test | Checks |
|---|---|
| `python -m tests.test_streamlit_app` | 11: sign-in gate, masked password, Oracle's refusal message, menu per role |
| `python -m tests.test_app_league` | 9: tables (Leicester 81 in 2015/16), consistency, the four charts, Brazil's calendar seasons |
| `python -m tests.test_db_calls` | 7: commit/rollback helper, Oracle refusals turned into readable messages |
| `python -m tests.test_app_squad` | 20: as the real coach and scout - injuries, fitness, grades, every refusal, another club's player refused |
| `python -m tests.test_app_lineups` | 15: as the real coach - Rule 5, 11 starters, keeper in goal, confirmed = frozen, late injury, one per match, practice draft |
| `python -m tests.test_app_predictions` | 10: probabilities add up, track record equals the Phase 9 evaluation |
| `python -m tests.test_app_ai` | 8: with the real local model - answer and its SQL, attack refused, Ollama off handled |
| `python -m tests.test_app_admin` | 16: as the real admin - live rule change and its audit entry, out-of-range refused, accounts, no hash in the log, balanced runs |

Bugs the tests found and fixed: a closed-injury form that kept an empty selection
(Streamlit keeps the value of a select box first drawn with no options), and a
"practice draft" choice whose `None` value could be taken for the match.

## Live business-rule modification (Phase 12)

The thresholds of the business rules live in the `BUSINESS_RULES` table, not in code.
The PL/SQL rules, triggers and the nightly job read them **at the moment they run**, so
an administrator can change one in the app (**Admin > Business rules > Apply now**) and
it applies at once: no restart, no new code. Oracle only accepts a whole number inside
each rule's range (ORA-20003), records who changed it, and the audit log keeps the
before and after values.

| Rule (default) | Read by | How to see the change |
|---|---|---|
| `LOSING_STREAK_ALERT` (3) | `TIS_ALERTS_PKG` (result trigger, nightly job, *Evaluate alerts now*) | Admin > Business rules: set it to 2, click **Evaluate alerts now**: tested on the real data, open alerts went from 64 to 126; each new alert quotes "alert limit 2" |
| `LOGIN_MAX_FAILED_ATTEMPTS` (5), `LOGIN_LOCK_MINUTES` (15) | `TIS_AUTH_PKG.login`, on every sign-in | Set them to 3 and 1, then sign in 3 times with a wrong password: the account is locked for 1 minute; Admin > Users shows "Locked until"; a password reset unlocks it |
| `YELLOW_CARD_LIMIT` (5), `RED_CARD_LIMIT`, ban lengths | `TRG_APPEARANCES_CARDS`, when cards are loaded | Proven by `sql/tests/test_discipline_triggers.sql`: with the limit lowered from 5 to 2, the second yellow card creates a ban. Seen in the app only when new appearance data arrives |
| `WORKLOAD_MAX_MINUTES`, `WORKLOAD_WINDOW_DAYS` | `TIS_ALERTS_PKG.check_workload` | Same as the losing streak, once recent appearance data exists |

Safety added for this phase: the app account could call the alert package's
`evaluate_all` directly, which checked no permission (found while preparing the demo).
The app now reaches alerts only through `TIS_ALERT_APP_PKG`: `acknowledge` (a coach,
own club) and `evaluate_now` (`EDIT_BUSINESS_RULES`); its EXECUTE on `TIS_ALERTS_PKG`
was revoked (`sql/phase12/01_alerts_for_the_app.sql`, which also creates `V_APP_ALERTS`).
Coaches see and acknowledge their club's alerts (Squad > Alerts).

Honest limit: alerts raised under a lower threshold stay open after the threshold is
raised again - they were true when raised ("lost its last 2 matches; alert limit 2") and
the audit log shows the rule change that caused them.

Tests: `sql/tests/test_alerts_for_app.sql` (15, including the limit 3 -> 2 effect),
`python -m tests.test_app_admin` (16, the same change through the page),
`python -m tests.test_app_squad` (20, the coach's alerts).

## Setup

### 1. Oracle database (run once, in order)

The scripts in [`sql/phase0/`](sql/phase0/) create and configure the PDB and its accounts.
Steps 03–06 run as `SYSDBA`, 07 as `TIS_PDB_ADMIN`, and 08 verifies the result.
Each script records its output in a spool file (see `docs/evidence/phase0/`).

| Script | Purpose |
|---|---|
| `03_create_pdb.sql` | Create the PDB from `PDB$SEED` with its own datafile folder and `TIS_DATA` tablespace |
| `04_open_pdb.sql` | Open it READ WRITE and save its state across restarts |
| `05_fix_restricted_mode.sql` | Resolve a common-user sync violation so the PDB opens unrestricted |
| `06_grant_pdb_admin_privileges.sql` | Give `TIS_PDB_ADMIN` least-privilege account-management rights |
| `07_create_project_accounts.sql` | Create the profile, roles and the three project accounts |
| `08_verify_accounts.sql` | Positive and negative tests for every account |

### 2. Database schema (run as `TACTICAL_ADMIN`, in order)

The design and the explanation of every table are in
[`docs/design/data_model.md`](docs/design/data_model.md).

| Script | Creates | Tests |
|---|---|---|
| `sql/phase2/01_create_match_tables.sql` | Competitions, seasons, teams, name mapping, referees, matches, team stats, odds | `sql/tests/test_match_tables.sql` |
| `sql/phase2/02_create_security_tables.sql` | App roles, actions, permissions, users, login history | `sql/tests/test_security_tables.sql` |
| `sql/phase2/03_create_squad_tables.sql` (+ `03b` fix) | Players, appearances, match events, suspensions, injuries, fitness, scout reports, formations, lineups | `sql/tests/test_squad_tables.sql` |
| `sql/phase2/04_create_rules_audit_pipeline_tables.sql` | Business rules, alerts, audit log, ETL runs/files, rejected records, models, predictions | `sql/tests/test_rules_audit_pipeline_tables.sql` |

Result: 32 tables, 373 named and system constraints, 124 tests passing.

### 3. Python environment (Python 3.14)

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
```

### 4. Configuration

```powershell
Copy-Item .env.example .env   # then fill in host and passwords
```

`.env` holds passwords and is excluded from Git. The schema owner's password is
deliberately not part of it: Python code never connects as `TACTICAL_ADMIN`.

### 5. Check the connection

```powershell
python -m database.connection
```

Expected: one `[OK]` line for the `app` profile (`TACTICAL_APP`) and one for the `ai` profile (`AI_READER`).

### 6. Load the real data (Phase 3)

Raw files are downloaded unchanged into `data/raw/` (not committed) with a SHA-256
manifest, staged into Oracle as text, then validated and loaded by PL/SQL.
Every staged row is either loaded or rejected with a reason in `REJECTED_RECORDS`;
a run can only be closed as SUCCESS when *rows read = rows loaded + rows rejected*.

Fresh install, in this order (SQL scripts as `TACTICAL_ADMIN`, Python with the venv active):

| Step | Command | Does |
|---|---|---|
| 1 | `python -m etl.download_sources` | Download 613 raw files + `manifest.csv` |
| 2 | `sql/phase3/01_create_staging_tables.sql`, `01b_widen_staging_columns.sql` | Staging tables (all text) + loader grants |
| 3 | `sql/phase3/02_create_etl_control_pkg.sql` | `ETL_CONTROL_PKG`: run life cycle (ORA-20101..20104) |
| 4 | `sql/phase3/03_seed_competitions.sql` | The 40 competitions in the files |
| 5 | `sql/phase3/06_create_fd_validation.sql`, `09_create_tm_link_objects.sql`, `12_create_tm_validation.sql` | Validation views and work tables |
| 6 | `python -m etl.load_staging --source all` | Stage both sources (SHA-256 checked against the manifest) |
| 7 | `sql/phase3/04_load_reference_data.sql`, `05_merge_team_spellings.sql` | Seasons, teams, referees; one club spelled two ways |
| 8 | `sql/phase3/07_load_fd_matches.sql` | Validate and load all football-data.co.uk matches |
| 9 | `sql/phase3/10_link_transfermarkt.sql` | Link Transfermarkt clubs and games by voting (date + score) |
| 10 | `sql/phase3/13_load_tm_data.sql` | Players, appearances, lineups, parsed match events |

`08`, `08b` and `11` are **one-time corrections** applied to the original database
(they refuse to run twice); their evidence explains each bug and fix.
Tests: `python -m tests.test_staging_privileges`, `python -m tests.test_etl_control`.

**Loaded data (2026-11-30):**

| | |
|---|---|
| Matches (football-data.co.uk, 40 competitions, Jul 2000 – Nov 2026) | **264,996** |
| Team statistics / bookmaker odds rows | 273,926 / 419,680 |
| Premier League matches linked to Transfermarkt (2012/13 – 2025/26) | **5,320 of 5,320** |
| Players / appearances / match events (Premier League) | 3,145 / 149,751 / 67,514 |
| Rejected with a reason (whole rows + parts) | 278 + 31 (football-data), 48,066 (Transfermarkt, mostly unused substitutes and out-of-scope clubs) |

Transfermarkt updates were paused by its maintainer on 6 July 2026, so player data
ends with the 2025/26 season; 2026/27 match results come from football-data.co.uk only.

## Progress

| Phase | Status |
|---|---|
| 0 – Oracle administration, PDB and accounts | ✅ Complete |
| 1 – Development environment | ✅ Complete |
| 2 – Database design and ER diagram | ✅ Complete |
| 3 – Data acquisition, cleaning and loading | ✅ Complete |
| 4 – PL/SQL business rules and custom errors | ✅ Complete |
| 5 – Authentication and access control | ✅ Complete |
| 6 – Triggers and automated processes | ✅ Complete |
| 7 – Audit logging | ✅ Complete |
| 8 – Analytical views and visualisations | ✅ Complete |
| 9 – Predictive analytics | ✅ Complete |
| 10 – Local AI assistant (read-only) | ✅ Complete |
| 11 – Streamlit web application | ✅ Complete |
| 12 – Live business-rule modification | ✅ Complete |
| 13 – Recorded demonstration | ⏳ Next |

## Data source and honesty

Match data comes from football-data.co.uk. No statistic, prediction, chart or audit
record in this project is fabricated: where data is unavailable, the system says so.
