# Tactical Intelligence System: Data Model

Logical design of the `TACTICAL_ADMIN` schema in the `TACTICAL_INTELLIGENCE_SYSTEM` PDB.
It is based on the measured contents of the source data
([data_profile.md](../evidence/phase2/data_profile.md)), not on assumptions.

- **Sources:** football-data.co.uk (matches, team statistics, odds, referees) and the
  Transfermarkt datasets (players, appearances, minutes, cards, lineups, match events).
- **Normalisation:** third normal form (3NF) for the core tables. Each fact is stored once:
  team names live only in `TEAMS`, and each source spelling maps to a team through `TEAM_NAME_MAP`.
- **Naming:** singular meaning, plural table names, `<table>_id` surrogate primary keys
  (identity columns), and the natural source key kept as a unique column.

The diagram is split into four subject areas so each one stays readable.

---

## 1. Match data (what happened on the pitch)

```mermaid
erDiagram
    COMPETITIONS ||--o{ MATCHES : "is played in"
    SEASONS      ||--o{ MATCHES : "belongs to"
    TEAMS        ||--o{ MATCHES : "home team"
    TEAMS        ||--o{ MATCHES : "away team"
    REFEREES     |o--o{ MATCHES : "officiates"
    TEAMS        ||--o{ TEAM_NAME_MAP : "is spelled as"
    MATCHES      ||--|{ MATCH_TEAM_STATS : "has (home + away)"
    TEAMS        ||--o{ MATCH_TEAM_STATS : "records"
    MATCHES      ||--o{ MATCH_ODDS : "is priced by"
    MATCHES      ||--o{ MATCH_EVENTS : "contains"

    COMPETITIONS {
        number competition_id PK
        varchar2 fd_code UK "E0, SP1 ... (football-data)"
        varchar2 tm_code UK "GB1, ES1 ... (Transfermarkt)"
        varchar2 competition_name
        varchar2 country
        number tier
    }
    SEASONS {
        number season_id PK
        varchar2 season_label UK "2025/26 or 2026"
        number start_year
        number end_year "same year = calendar season"
    }
    TEAMS {
        number team_id PK
        varchar2 team_name "canonical name, UK with country"
        varchar2 country
        number tm_club_id UK "Transfermarkt id, nullable"
    }
    TEAM_NAME_MAP {
        number map_id PK
        varchar2 source "FOOTBALL_DATA or TRANSFERMARKT"
        varchar2 country
        varchar2 source_name "Man United"
        number team_id FK
    }
    REFEREES {
        number referee_id PK
        varchar2 referee_name UK
    }
    MATCHES {
        number match_id PK
        number competition_id FK
        number season_id FK
        date match_date
        number home_team_id FK
        number away_team_id FK
        number referee_id FK
        number home_goals
        number away_goals
        char result "H D A"
        varchar2 match_status "PLAYED SCHEDULED"
        number tm_game_id UK
    }
    MATCH_TEAM_STATS {
        number match_id PK, FK
        number team_id PK, FK
        char is_home
        number shots
        number shots_on_target
        number fouls
        number corners
        number yellow_cards
        number red_cards
        number expected_goals
    }
    MATCH_ODDS {
        number match_id PK, FK
        varchar2 bookmaker PK "B365, AVG ..."
        number home_odds
        number draw_odds
        number away_odds
    }
    MATCH_EVENTS {
        number event_id PK
        number match_id FK
        number player_id FK
        number team_id FK
        number event_minute "NULL when unknown"
        varchar2 event_type "GOAL CARD SUBSTITUTION SHOOTOUT"
        varchar2 description_raw "unstructured source text"
        varchar2 card_type "parsed: YELLOW SECOND_YELLOW RED"
        varchar2 card_reason "parsed: Foul, Dissent ..."
        number season_card_number "parsed: the 5 in 5. Yellow card"
        number player_in_id FK "substitute coming on"
    }
```

## 2. Players and squad management

```mermaid
erDiagram
    TEAMS    ||--o{ PLAYERS : "current club of"
    PLAYERS  ||--o{ PLAYER_APPEARANCES : "plays"
    MATCHES  ||--o{ PLAYER_APPEARANCES : "features"
    TEAMS    ||--o{ PLAYER_APPEARANCES : "plays for"
    PLAYERS  ||--o{ SUSPENSIONS : "receives"
    PLAYER_APPEARANCES |o--o{ SUSPENSIONS : "triggers"
    PLAYERS  ||--o{ INJURIES : "suffers"
    PLAYERS  ||--o{ FITNESS_ASSESSMENTS : "is assessed"
    PLAYERS  ||--o{ SCOUT_REPORTS : "is graded"
    MATCHES  |o--o{ SCOUT_REPORTS : "observed in"
    FORMATIONS ||--|{ FORMATION_SLOTS : "defines"
    FORMATIONS ||--o{ LINEUPS : "uses"
    TEAMS    ||--o{ LINEUPS : "selects"
    MATCHES  |o--o{ LINEUPS : "for fixture"
    LINEUPS  ||--|{ LINEUP_PLAYERS : "contains"
    PLAYERS  ||--o{ LINEUP_PLAYERS : "is selected"

    PLAYERS {
        number player_id PK
        number tm_player_id UK
        varchar2 full_name
        date date_of_birth
        varchar2 position "GOALKEEPER DEFENDER MIDFIELD ATTACK"
        varchar2 sub_position "Centre-Back ..."
        varchar2 preferred_foot
        number height_cm
        varchar2 nationality
        number current_team_id FK
        varchar2 status "AVAILABLE INJURED SUSPENDED"
    }
    PLAYER_APPEARANCES {
        number appearance_id PK
        number match_id FK
        number player_id FK
        number team_id FK
        char started "Y N"
        number minutes_played "0 to 120"
        number goals
        number assists
        number yellow_cards "0 to 2"
        number red_cards "0 to 1"
    }
    SUSPENSIONS {
        number suspension_id PK
        number player_id FK
        number appearance_id FK
        varchar2 reason "YELLOW_LIMIT RED_CARD"
        number matches_banned
        number matches_served
        varchar2 status "ACTIVE SERVED"
    }
    INJURIES {
        number injury_id PK
        number player_id FK
        varchar2 injury_type
        date start_date
        date expected_return
        date end_date
        number recorded_by FK
    }
    FITNESS_ASSESSMENTS {
        number assessment_id PK
        number player_id FK
        date assessment_date
        number fitness_score "0 to 100"
        number recorded_by FK
    }
    SCOUT_REPORTS {
        number report_id PK
        number player_id FK
        number match_id FK
        number scout_id FK
        number grade "1 to 10"
        varchar2 comments
    }
    FORMATIONS {
        varchar2 formation_code PK "4-3-3"
        varchar2 description
    }
    FORMATION_SLOTS {
        varchar2 formation_code PK, FK
        number slot_no PK "1 to 11"
        varchar2 position
    }
    LINEUPS {
        number lineup_id PK
        number team_id FK
        number match_id FK
        varchar2 formation_code FK
        varchar2 status "DRAFT CONFIRMED"
        number created_by FK
    }
    LINEUP_PLAYERS {
        number lineup_id PK, FK
        number player_id PK, FK
        number slot_no "1-11 for starters, NULL for substitutes"
        char is_starter
    }
```

## 3. Users, rules, alerts and audit

```mermaid
erDiagram
    APP_ROLES ||--o{ APP_USERS : "is assigned to"
    APP_ROLES ||--o{ ROLE_PERMISSIONS : "grants"
    APP_ACTIONS ||--o{ ROLE_PERMISSIONS : "is granted by"
    TEAMS     |o--o{ APP_USERS : "coach works for"
    APP_USERS |o--o{ LOGIN_HISTORY : "attempts"
    APP_USERS |o--o{ BUSINESS_RULES : "last changed"
    APP_USERS |o--o{ ALERTS : "acknowledges"
    TEAMS     |o--o{ ALERTS : "concerns"
    PLAYERS   |o--o{ ALERTS : "concerns"

    APP_ROLES {
        varchar2 role_code PK "ADMIN COACH SCOUT"
        varchar2 role_name
        varchar2 description
    }
    APP_ACTIONS {
        varchar2 action_code PK "EDIT_LINEUP, RECORD_INJURY ..."
        varchar2 description
    }
    ROLE_PERMISSIONS {
        varchar2 role_code PK, FK
        varchar2 action_code PK, FK
    }
    APP_USERS {
        number user_id PK
        varchar2 username UK
        varchar2 full_name
        varchar2 role_code FK
        varchar2 password_hash "algorithm, iterations, salt and hash in one string"
        varchar2 status "ACTIVE INACTIVE"
        number team_id FK "required for COACH"
        number failed_attempts
        timestamp last_login_at
    }
    LOGIN_HISTORY {
        number login_id PK
        varchar2 username_attempted
        number user_id FK "NULL if the username is unknown"
        timestamp attempted_at
        char success
        varchar2 failure_reason
    }
    BUSINESS_RULES {
        varchar2 rule_code PK "YELLOW_CARD_LIMIT ..."
        number rule_value
        number min_value "lowest value an admin may set"
        number max_value "highest value an admin may set"
        varchar2 unit
        varchar2 description
        char is_active
        number updated_by FK
        timestamp updated_at
    }
    ALERTS {
        number alert_id PK
        varchar2 alert_type "LOSING_STREAK WORKLOAD SUSPENSION"
        number team_id FK
        number player_id FK
        number match_id FK "match that triggered it"
        varchar2 message
        varchar2 severity
        varchar2 status "OPEN ACKNOWLEDGED"
        number acknowledged_by FK
    }
    AUDIT_LOG {
        number audit_id PK
        varchar2 table_name
        varchar2 operation "INSERT UPDATE DELETE"
        varchar2 record_key
        clob old_values "JSON"
        clob new_values "JSON"
        varchar2 app_username "snapshot, no FK: history survives"
        varchar2 db_user
        timestamp changed_at
    }
```

## 4. Data pipeline and predictions

```mermaid
erDiagram
    ETL_RUNS ||--o{ REJECTED_RECORDS : "rejects"
    ETL_RUNS ||--o{ ETL_RUN_FILES : "reads"
    MODEL_VERSIONS ||--o{ MATCH_PREDICTIONS : "produces"
    MATCHES ||--o{ MATCH_PREDICTIONS : "is predicted"

    ETL_RUNS {
        number run_id PK
        varchar2 source
        timestamp started_at
        timestamp finished_at
        varchar2 status "RUNNING SUCCESS FAILED"
        number rows_read
        number rows_loaded
        number rows_rejected
        varchar2 error_message
    }
    ETL_RUN_FILES {
        number run_id PK, FK
        varchar2 file_name PK
        varchar2 sha256 "from manifest.csv"
        number rows_read
    }
    REJECTED_RECORDS {
        number reject_id PK
        number run_id FK
        varchar2 source_file
        number source_line
        varchar2 target_table
        clob raw_record
        varchar2 reason_code "AGE_OUT_OF_RANGE ..."
        varchar2 reason_text
    }
    MODEL_VERSIONS {
        number model_id PK
        varchar2 model_name UK
        varchar2 target "MATCH_RESULT TOTAL_GOALS TOTAL_CARDS"
        varchar2 algorithm
        timestamp trained_at
        date train_to "training data ends here"
        date test_from "test data starts later"
        number training_rows
        number test_rows
        number accuracy
        number log_loss
        number mae
        char is_active "one active model per target"
    }
    MATCH_PREDICTIONS {
        number prediction_id PK
        number match_id FK
        number model_id FK
        number prob_home_win
        number prob_draw
        number prob_away_win
        number exp_home_goals
        number exp_away_goals
        number exp_total_cards
        timestamp predicted_at
    }
```

Staging tables (`STG_FD_MATCHES`, `STG_TM_PLAYERS`, `STG_TM_GAMES`,
`STG_TM_APPEARANCES`, `STG_TM_EVENTS`) are not in the diagram. They mirror the raw CSV
columns as text (`VARCHAR2`), so that **no source row is lost before validation**.
PL/SQL then moves valid rows into the tables above and invalid rows into `REJECTED_RECORDS`.

---

## Table dictionary

### Match data

| Table | Purpose | Filled by | Key rules |
|---|---|---|---|
| `COMPETITIONS` | Leagues (Premier League, La Liga ...) with the code each source uses | ETL | `fd_code`, `tm_code` unique |
| `SEASONS` | Football seasons: split seasons such as 2025/26 (Europe) and calendar seasons such as 2026 (Brazil, USA, Scandinavia) | ETL | `season_label` and `(start_year, end_year)` unique; end year = start year or start year + 1 |
| `TEAMS` | One row per real club, with one canonical name | ETL | `(team_name, country)` unique: different countries can have clubs with the same name |
| `TEAM_NAME_MAP` | Every source spelling of a club → `TEAMS` ("Man United", "Manchester United FC") | ETL + admin | `(source, country, source_name)` unique; unmapped names are rejected |
| `REFEREES` | Match officials | ETL | name unique. Each match takes its referee from one source (football-data.co.uk first, Transfermarkt otherwise), so one person is not split across two spellings ("A Taylor" vs "Anthony Taylor") |
| `MATCHES` | One row per match, played or scheduled | ETL | home ≠ away; goals ≥ 0; `result` consistent with goals; one match per (competition, date, home, away) |
| `MATCH_TEAM_STATS` | Shots, fouls, corners, cards, xG per team per match | ETL | values ≥ 0; shots on target ≤ shots |
| `MATCH_ODDS` | Bookmaker odds: market baseline for predictions | ETL | odds > 1 |
| `MATCH_EVENTS` | Goals, cards, substitutions, shoot-out kicks with minute; the free-text description (`"5. Yellow card  , Foul"`) is kept and parsed into card type, reason and season card number | ETL | minute 0-130 (source `-1` = unknown → NULL); card columns only for CARD events |

### Players and squad

| Table | Purpose | Filled by | Key rules |
|---|---|---|---|
| `PLAYERS` | Real players with birth date, position, current club and availability status | ETL; status by triggers / coach | height 140-220 cm (the source has a 17 cm error); age at match 15-45 checked at load (Rule 3) |
| `PLAYER_APPEARANCES` | One player in one match: minutes, goals, cards | ETL | minutes 0-120, yellow 0-2, red 0-1; one row per (match, player). Its trigger applies **Rule 4** |
| `SUSPENSIONS` | Bans created automatically when card limits are reached | Trigger (Rule 4) | limits read from `BUSINESS_RULES` |
| `INJURIES` | Injuries recorded by the coach (no public source exists) | Coach via app | `end_date ≥ start_date`; at most one open injury per player |
| `FITNESS_ASSESSMENTS` | Fitness score per player per date (injury-risk input) | Coach via app | score 0-100 |
| `SCOUT_REPORTS` | Post-match grades from scouts | Scout via app | grade 1-10 |
| `FORMATIONS` / `FORMATION_SLOTS` | The 11 formations used most in the real data (4-2-3-1, 4-3-3 Attacking ...) and the position of each of the 11 slots | Seed script | exactly 11 slots, exactly 1 goalkeeper |
| `LINEUPS` / `LINEUP_PLAYERS` | Starting XI chosen by the coach | Coach via app | trigger raises **ORA-20004** for SUSPENDED or INJURED players (Rule 5); each slot 1-11 used once; one confirmed lineup per team per match |

### Users, rules, alerts, audit

| Table | Purpose | Filled by | Key rules |
|---|---|---|---|
| `APP_ROLES` / `APP_ACTIONS` / `ROLE_PERMISSIONS` | The 3 roles, the catalogue of protected actions, and which role may perform which action | Seed script (from the proposal); admin | used by **ORA-20002** (Rule 2) |
| `APP_USERS` | People who log in to the Streamlit app | Admin | passwords stored as salted hashes only; INACTIVE → **ORA-20001** (Rule 1) |
| `LOGIN_HISTORY` | Every login attempt, successful or not, including attempts with unknown usernames | Login procedure | append-only; failed attempts must give a reason |
| `BUSINESS_RULES` | Thresholds the system enforces (card limit, age range, loss streak, minutes limit) | Admin via app | changing a value changes system behaviour live (requirement 13); every change audited |
| `ALERTS` | Losing-streak and workload warnings | Triggers / scheduled procedure (Rule 6) | acknowledged by coach |
| `AUDIT_LOG` | Who changed what, when, old and new values | Audit triggers | append-only; no UPDATE/DELETE granted to anyone |

### Pipeline and predictions

| Table | Purpose | Filled by | Key rules |
|---|---|---|---|
| `ETL_RUNS` | One row per load: start/end, status, counts | ETL | read = loaded + rejected |
| `ETL_RUN_FILES` | Which raw files (with SHA-256) each run read | ETL | traceability to `manifest.csv` |
| `REJECTED_RECORDS` | Every invalid source row with the reason (Rule 3) | ETL / PL/SQL validation | raw row kept unchanged |
| `MODEL_VERSIONS` | Each trained model with its real test metrics | ML training | metrics from held-out data only |
| `MATCH_PREDICTIONS` | Win/draw/loss probabilities, expected goals and cards per fixture | ML scoring | probabilities sum to 1 (± 0.001) |

---

## Business rule → table map

| Proposal rule | Where it is enforced |
|---|---|
| Rule 1: inactive user → ORA-20001 | `APP_USERS.status`, checked by every PL/SQL API |
| Rule 2: role check → ORA-20002 | `ROLE_PERMISSIONS`, checked by every PL/SQL API |
| Rule 3: invalid ages / negative values / duplicates → `REJECTED_RECORDS` | staging validation procedures + check constraints |
| Rule 4: 5 yellows or 1 red → SUSPENDED | trigger on `PLAYER_APPEARANCES` → `SUSPENSIONS`, `PLAYERS.status` |
| Rule 5: SUSPENDED/INJURED in XI → ORA-20004 | trigger on `LINEUP_PLAYERS` |
| Rule 6: 3+ losses, excessive minutes → alerts | procedures over `MATCHES` and `PLAYER_APPEARANCES` → `ALERTS` |
| Live rule modification | `BUSINESS_RULES` (thresholds read at run time, never hard-coded) |

## Initial business-rule values (decided 2026-11-30)

Stored in `BUSINESS_RULES`, read at run time, changeable live by an ADMIN (every change audited).

| rule_code | Value | Meaning |
|---|---|---|
| `YELLOW_CARD_LIMIT` | 5 | Yellow cards in one season that trigger a suspension |
| `YELLOW_BAN_MATCHES` | 1 | Matches banned after reaching the yellow-card limit |
| `RED_CARD_LIMIT` | 1 | Red cards that trigger a suspension |
| `RED_BAN_MATCHES` | 1 | Matches banned after a red card |
| `MIN_PLAYER_AGE` | 15 | Youngest valid age at match date |
| `MAX_PLAYER_AGE` | 45 | Oldest valid age at match date |
| `LOSING_STREAK_ALERT` | 3 | Consecutive losses that create an alert |
| `WORKLOAD_MAX_MINUTES` | 270 | Minutes played in the window that create a workload alert |
| `WORKLOAD_WINDOW_DAYS` | 7 | Length of the workload window in days |

**Coach scope:** each COACH account is linked to one club (`APP_USERS.team_id`) and can
only manage that club's lineups, injuries and fitness. ADMIN sees every club. SCOUT can
grade any player.

## AI read-only views (Phase 10)

`AI_READER` will only see views named `V_AI_*` (for example `V_AI_MATCH_RESULTS`,
`V_AI_TEAM_FORM`, `V_AI_PLAYER_STATS`, `V_AI_REFEREE_STATS`). They expose no passwords,
audit data or user details.
