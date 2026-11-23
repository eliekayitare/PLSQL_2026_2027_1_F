-- =====================================================================
--  01_core_schema.sql   (run as FOOTREF)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  The 17 core tables, their keys, constraints, indexes,
--  and the fixed reference rows (seasons, stages, card reasons).
--  Safe to re-run: step 0 drops the old objects first.
-- =====================================================================

SET SERVEROUTPUT ON


-- ---------------------------------------------------------------------
-- 0. Clean start (drops only this project's objects)
-- ---------------------------------------------------------------------
BEGIN
    FOR t IN (SELECT table_name FROM user_tables
              WHERE  table_name IN (
                  'REFEREE_CARD_LOG', 'MATCH_EVENTS', 'MATCH_PARTICIPATION',
                  'REFEREE_APPOINTMENTS', 'MATCHES', 'PLAYERS', 'REFEREE_ALIASES',
                  'REFEREES', 'CLUBS', 'STADIUMS', 'ROUND_MAP', 'STAGES', 'SEASONS',
                  'CARD_REASONS', 'COUNTRIES', 'DATA_QUALITY_LOG', 'AUDIT_LOG'))
    LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;

    FOR s IN (SELECT sequence_name FROM user_sequences
              WHERE  sequence_name = 'SEQ_LOCAL_MATCH_ID')
    LOOP
        EXECUTE IMMEDIATE 'DROP SEQUENCE ' || s.sequence_name;
    END LOOP;
END;
/


-- ---------------------------------------------------------------------
-- 1. LOOKUP TABLES
-- ---------------------------------------------------------------------

-- countries of clubs, referees and players
CREATE TABLE countries (
    country_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    country_name  VARCHAR2(60) NOT NULL,
    CONSTRAINT pk_countries      PRIMARY KEY (country_id),
    CONSTRAINT uq_countries_name UNIQUE (country_name)
);

-- season_id = start year (2024 means 2024/25, same as Transfermarkt)
CREATE TABLE seasons (
    season_id     NUMBER(4)    NOT NULL,
    season_label  VARCHAR2(7)  NOT NULL,
    format        VARCHAR2(12) NOT NULL,
    CONSTRAINT pk_seasons        PRIMARY KEY (season_id),
    CONSTRAINT ck_seasons_format CHECK (format IN ('GROUP_STAGE', 'LEAGUE_PHASE'))
);

-- competition stages, in playing order
CREATE TABLE stages (
    stage_code    VARCHAR2(10) NOT NULL,
    stage_name    VARCHAR2(40) NOT NULL,
    is_knockout   CHAR(1)      NOT NULL,
    stage_order   NUMBER(2)    NOT NULL,
    CONSTRAINT pk_stages    PRIMARY KEY (stage_code),
    CONSTRAINT ck_stages_ko CHECK (is_knockout IN ('Y', 'N'))
);

-- raw Transfermarkt round text -> our stage (filled on Day 3 after profiling)
CREATE TABLE round_map (
    raw_round     VARCHAR2(60) NOT NULL,
    stage_code    VARCHAR2(10) NOT NULL,
    CONSTRAINT pk_round_map       PRIMARY KEY (raw_round),
    CONSTRAINT fk_round_map_stage FOREIGN KEY (stage_code) REFERENCES stages (stage_code)
);

-- why a card was shown: reason_name = the exact Transfermarkt text
CREATE TABLE card_reasons (
    reason_code   VARCHAR2(20) NOT NULL,
    reason_name   VARCHAR2(40) NOT NULL,
    reason_group  VARCHAR2(15) NOT NULL,
    CONSTRAINT pk_card_reasons       PRIMARY KEY (reason_code),
    CONSTRAINT uq_card_reasons_name  UNIQUE (reason_name),
    CONSTRAINT ck_card_reasons_group CHECK (reason_group IN
        ('FOUL_PLAY', 'BEHAVIOUR', 'TIME_MANAGEMENT', 'CELEBRATION', 'NOT_STATED'))
);


-- ---------------------------------------------------------------------
-- 2. MAIN ENTITIES
-- ---------------------------------------------------------------------

CREATE TABLE stadiums (
    stadium_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    stadium_name  VARCHAR2(100) NOT NULL,
    country_id    NUMBER,
    capacity      NUMBER(6),                      -- NULL = unknown, never 0
    CONSTRAINT pk_stadiums          PRIMARY KEY (stadium_id),
    CONSTRAINT uq_stadiums_name     UNIQUE (stadium_name),
    CONSTRAINT fk_stadiums_country  FOREIGN KEY (country_id) REFERENCES countries (country_id),
    CONSTRAINT ck_stadiums_capacity CHECK (capacity > 0)
);

-- club_id = Transfermarkt club id (keeps reloads and ID mapping simple)
CREATE TABLE clubs (
    club_id          NUMBER        NOT NULL,
    club_name        VARCHAR2(100) NOT NULL,
    country_id       NUMBER,
    home_stadium_id  NUMBER,
    is_stub          CHAR(1) DEFAULT 'N' NOT NULL,  -- Y = not in clubs.csv, built from games.csv
    CONSTRAINT pk_clubs         PRIMARY KEY (club_id),
    CONSTRAINT fk_clubs_country FOREIGN KEY (country_id)      REFERENCES countries (country_id),
    CONSTRAINT fk_clubs_stadium FOREIGN KEY (home_stadium_id) REFERENCES stadiums (stadium_id),
    CONSTRAINT ck_clubs_stub    CHECK (is_stub IN ('Y', 'N'))
);

-- the source has referee NAMES only, so we give each one our own id
CREATE TABLE referees (
    referee_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    full_name     VARCHAR2(100) NOT NULL,
    country_id    NUMBER,                         -- NULL until the manual CSV is loaded
    country_src   VARCHAR2(200),                  -- where the nationality came from
    CONSTRAINT pk_referees         PRIMARY KEY (referee_id),
    CONSTRAINT uq_referees_name    UNIQUE (full_name),
    CONSTRAINT fk_referees_country FOREIGN KEY (country_id) REFERENCES countries (country_id)
);

-- spelling variants of the same referee ("Danny Desmond Makkelie" -> Danny Makkelie)
CREATE TABLE referee_aliases (
    alias_name    VARCHAR2(100) NOT NULL,
    referee_id    NUMBER        NOT NULL,
    CONSTRAINT pk_referee_aliases PRIMARY KEY (alias_name),
    CONSTRAINT fk_alias_referee   FOREIGN KEY (referee_id) REFERENCES referees (referee_id)
);

-- player_id = Transfermarkt player id
CREATE TABLE players (
    player_id      NUMBER        NOT NULL,
    full_name      VARCHAR2(100) NOT NULL,
    position       VARCHAR2(30),
    country_id     NUMBER,                        -- citizenship
    date_of_birth  DATE,
    is_stub        CHAR(1) DEFAULT 'N' NOT NULL,  -- Y = not in players.csv, name from lineups
    CONSTRAINT pk_players         PRIMARY KEY (player_id),
    CONSTRAINT fk_players_country FOREIGN KEY (country_id) REFERENCES countries (country_id),
    CONSTRAINT ck_players_stub    CHECK (is_stub IN ('Y', 'N'))
);


-- ---------------------------------------------------------------------
-- 3. MATCHES AND WHO TOOK PART
-- ---------------------------------------------------------------------

-- ids for matches created inside our system (never collide with TM ids)
CREATE SEQUENCE seq_local_match_id START WITH 900000000 INCREMENT BY 1 NOCACHE;

CREATE TABLE matches (
    match_id       NUMBER        NOT NULL,          -- Transfermarkt game_id
    season_id      NUMBER(4)     NOT NULL,
    stage_code     VARCHAR2(10)  NOT NULL,
    round_label    VARCHAR2(60),                    -- raw text kept for traceability
    leg_no         NUMBER(1),                       -- 1 or 2 in two-legged ties, else NULL
    match_date     DATE          NOT NULL,
    home_club_id   NUMBER        NOT NULL,
    away_club_id   NUMBER        NOT NULL,
    stadium_id     NUMBER,
    attendance     NUMBER(6),                       -- NULL = unknown or closed doors
    home_goals     NUMBER(2),
    away_goals     NUMBER(2),
    is_neutral     CHAR(1)      DEFAULT 'N'         NOT NULL,  -- Y for finals
    status         VARCHAR2(10) DEFAULT 'SCHEDULED' NOT NULL,
    source_url     VARCHAR2(300),
    CONSTRAINT pk_matches            PRIMARY KEY (match_id),
    CONSTRAINT fk_matches_season     FOREIGN KEY (season_id)    REFERENCES seasons (season_id),
    CONSTRAINT fk_matches_stage      FOREIGN KEY (stage_code)   REFERENCES stages (stage_code),
    CONSTRAINT fk_matches_home       FOREIGN KEY (home_club_id) REFERENCES clubs (club_id),
    CONSTRAINT fk_matches_away       FOREIGN KEY (away_club_id) REFERENCES clubs (club_id),
    CONSTRAINT fk_matches_stadium    FOREIGN KEY (stadium_id)   REFERENCES stadiums (stadium_id),
    CONSTRAINT ck_matches_two_clubs  CHECK (home_club_id <> away_club_id),
    CONSTRAINT ck_matches_leg        CHECK (leg_no IN (1, 2)),
    CONSTRAINT ck_matches_neutral    CHECK (is_neutral IN ('Y', 'N')),
    CONSTRAINT ck_matches_status     CHECK (status IN ('SCHEDULED', 'PLAYED', 'POSTPONED', 'CANCELLED')),
    CONSTRAINT ck_matches_goals      CHECK (home_goals >= 0 AND away_goals >= 0),
    CONSTRAINT ck_matches_attendance CHECK (attendance >= 0),
    CONSTRAINT ck_matches_played     CHECK (status <> 'PLAYED'
                                            OR (home_goals IS NOT NULL AND away_goals IS NOT NULL))
);

CREATE INDEX ix_matches_season ON matches (season_id);
CREATE INDEX ix_matches_home   ON matches (home_club_id);
CREATE INDEX ix_matches_away   ON matches (away_club_id);
CREATE INDEX ix_matches_date   ON matches (match_date);

-- officials of each match: one person per role, one role per person
CREATE TABLE referee_appointments (
    match_id      NUMBER      NOT NULL,
    ref_role      VARCHAR2(6) NOT NULL,
    referee_id    NUMBER      NOT NULL,
    appointed_on  DATE DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_ref_appointments PRIMARY KEY (match_id, ref_role),
    CONSTRAINT uq_ref_app_person   UNIQUE (match_id, referee_id),
    CONSTRAINT fk_ref_app_match    FOREIGN KEY (match_id)   REFERENCES matches (match_id),
    CONSTRAINT fk_ref_app_referee  FOREIGN KEY (referee_id) REFERENCES referees (referee_id),
    CONSTRAINT ck_ref_app_role     CHECK (ref_role IN ('MAIN', 'VAR', 'AR1', 'AR2', 'FOURTH'))
);

CREATE INDEX ix_ref_app_referee ON referee_appointments (referee_id);

-- every player in a match squad + minutes (exposure to cards)
CREATE TABLE match_participation (
    match_id        NUMBER      NOT NULL,
    player_id       NUMBER      NOT NULL,
    club_id         NUMBER      NOT NULL,
    lineup_role     VARCHAR2(7) NOT NULL,
    position        VARCHAR2(30),
    shirt_number    NUMBER(2),
    is_captain      CHAR(1) DEFAULT 'N' NOT NULL,
    minutes_played  NUMBER(3),                    -- NULL = unknown (untracked club)
    minutes_source  VARCHAR2(7),
    CONSTRAINT pk_participation         PRIMARY KEY (match_id, player_id),
    CONSTRAINT fk_participation_match   FOREIGN KEY (match_id)  REFERENCES matches (match_id),
    CONSTRAINT fk_participation_player  FOREIGN KEY (player_id) REFERENCES players (player_id),
    CONSTRAINT fk_participation_club    FOREIGN KEY (club_id)   REFERENCES clubs (club_id),
    CONSTRAINT ck_participation_role    CHECK (lineup_role IN ('STARTER', 'BENCH')),
    CONSTRAINT ck_participation_captain CHECK (is_captain IN ('Y', 'N')),
    CONSTRAINT ck_participation_minutes CHECK (minutes_played BETWEEN 0 AND 130),
    CONSTRAINT ck_participation_source  CHECK (minutes_source IN ('TM', 'DERIVED'))
);

CREATE INDEX ix_participation_player ON match_participation (player_id);


-- ---------------------------------------------------------------------
-- 4. EVENTS AND THE REFEREE CARD LOG
-- ---------------------------------------------------------------------

CREATE TABLE match_events (
    event_id           NUMBER GENERATED BY DEFAULT AS IDENTITY,
    source_key         VARCHAR2(40),               -- Transfermarkt game_event_id (a text hash)
    match_id           NUMBER       NOT NULL,
    club_id            NUMBER       NOT NULL,
    player_id          NUMBER,                     -- NULL = staff or unknown
    event_type         VARCHAR2(8)  NOT NULL,
    minute             NUMBER(3),
    description        VARCHAR2(300),
    related_player_id  NUMBER,                     -- player in (subs) or assist (goals)
    CONSTRAINT pk_match_events       PRIMARY KEY (event_id),
    CONSTRAINT uq_match_events_src   UNIQUE (source_key),
    CONSTRAINT fk_events_match       FOREIGN KEY (match_id)          REFERENCES matches (match_id),
    CONSTRAINT fk_events_club        FOREIGN KEY (club_id)           REFERENCES clubs (club_id),
    CONSTRAINT fk_events_player      FOREIGN KEY (player_id)         REFERENCES players (player_id),
    CONSTRAINT fk_events_related     FOREIGN KEY (related_player_id) REFERENCES players (player_id),
    CONSTRAINT ck_events_type        CHECK (event_type IN ('GOAL', 'CARD', 'SUB', 'SHOOTOUT')),
    CONSTRAINT ck_events_minute      CHECK (minute BETWEEN 0 AND 130)
);

CREATE INDEX ix_events_match_type ON match_events (match_id, event_type);

-- one row per card a referee shows (filled by a trigger from Day 6)
-- referee_id and team_side are copied on purpose: one-table bias queries
CREATE TABLE referee_card_log (
    card_id             NUMBER GENERATED ALWAYS AS IDENTITY,
    event_id            NUMBER       NOT NULL,
    match_id            NUMBER       NOT NULL,
    referee_id          NUMBER       NOT NULL,
    player_id           NUMBER,
    club_id             NUMBER       NOT NULL,
    card_type           VARCHAR2(13) NOT NULL,
    reason_code         VARCHAR2(20) DEFAULT 'OTHER' NOT NULL,
    card_minute         NUMBER(3),
    match_period        VARCHAR2(2),
    team_side           VARCHAR2(4)  NOT NULL,
    score_diff_at_card  NUMBER(2),     -- carded team goals minus opponent goals at that minute
    logged_on           DATE DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_card_log         PRIMARY KEY (card_id),
    CONSTRAINT uq_card_log_event   UNIQUE (event_id),
    CONSTRAINT fk_card_log_event   FOREIGN KEY (event_id)    REFERENCES match_events (event_id) ON DELETE CASCADE,
    CONSTRAINT fk_card_log_match   FOREIGN KEY (match_id)    REFERENCES matches (match_id),
    CONSTRAINT fk_card_log_referee FOREIGN KEY (referee_id)  REFERENCES referees (referee_id),
    CONSTRAINT fk_card_log_player  FOREIGN KEY (player_id)   REFERENCES players (player_id),
    CONSTRAINT fk_card_log_club    FOREIGN KEY (club_id)     REFERENCES clubs (club_id),
    CONSTRAINT fk_card_log_reason  FOREIGN KEY (reason_code) REFERENCES card_reasons (reason_code),
    CONSTRAINT ck_card_log_type    CHECK (card_type IN ('YELLOW', 'SECOND_YELLOW', 'RED')),
    CONSTRAINT ck_card_log_minute  CHECK (card_minute BETWEEN 0 AND 130),
    CONSTRAINT ck_card_log_period  CHECK (match_period IN ('1H', '2H', 'ET')),
    CONSTRAINT ck_card_log_side    CHECK (team_side IN ('HOME', 'AWAY'))
);

CREATE INDEX ix_card_log_ref_club   ON referee_card_log (referee_id, club_id);
CREATE INDEX ix_card_log_ref_player ON referee_card_log (referee_id, player_id);
CREATE INDEX ix_card_log_match      ON referee_card_log (match_id);


-- ---------------------------------------------------------------------
-- 5. QUALITY AND AUDIT
-- ---------------------------------------------------------------------

-- every source row we rejected or repaired, and why
CREATE TABLE data_quality_log (
    issue_id      NUMBER GENERATED ALWAYS AS IDENTITY,
    source_table  VARCHAR2(30)  NOT NULL,
    source_key    VARCHAR2(60),
    issue_type    VARCHAR2(30)  NOT NULL,
    details       VARCHAR2(400),
    action_taken  VARCHAR2(10)  NOT NULL,
    logged_on     DATE DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_dq_log        PRIMARY KEY (issue_id),
    CONSTRAINT ck_dq_log_action CHECK (action_taken IN ('REJECTED', 'REPAIRED', 'STUBBED', 'FLAGGED'))
);

-- every change attempt on protected tables (filled by triggers from Day 7)
CREATE TABLE audit_log (
    audit_id      NUMBER GENERATED ALWAYS AS IDENTITY,
    db_user       VARCHAR2(30) DEFAULT USER    NOT NULL,
    table_name    VARCHAR2(30) NOT NULL,
    operation     VARCHAR2(6)  NOT NULL,
    row_key       VARCHAR2(60),
    status        VARCHAR2(7)  NOT NULL,
    message       VARCHAR2(400),
    action_time   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_audit_log    PRIMARY KEY (audit_id),
    CONSTRAINT ck_audit_op     CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    CONSTRAINT ck_audit_status CHECK (status IN ('ALLOWED', 'DENIED'))
);


-- ---------------------------------------------------------------------
-- 6. FIXED REFERENCE ROWS
-- ---------------------------------------------------------------------

INSERT INTO seasons VALUES (2022, '2022/23', 'GROUP_STAGE');
INSERT INTO seasons VALUES (2023, '2023/24', 'GROUP_STAGE');
INSERT INTO seasons VALUES (2024, '2024/25', 'LEAGUE_PHASE');
INSERT INTO seasons VALUES (2025, '2025/26', 'LEAGUE_PHASE');

INSERT INTO stages VALUES ('GROUP',   'Group stage',           'N', 1);
INSERT INTO stages VALUES ('LEAGUE',  'League phase',          'N', 2);
INSERT INTO stages VALUES ('PLAYOFF', 'Knockout play-offs',    'Y', 3);
INSERT INTO stages VALUES ('R16',     'Round of 16',           'Y', 4);
INSERT INTO stages VALUES ('QF',      'Quarter-finals',        'Y', 5);
INSERT INTO stages VALUES ('SF',      'Semi-finals',           'Y', 6);
INSERT INTO stages VALUES ('FINAL',   'Final',                 'Y', 7);

-- the 15 reasons found in the real data (Day 2 profiling) + OTHER
INSERT INTO card_reasons VALUES ('FOUL',               'Foul',                 'FOUL_PLAY');
INSERT INTO card_reasons VALUES ('REPEATED_FOUL',      'Repeated Foul',        'FOUL_PLAY');
INSERT INTO card_reasons VALUES ('TACTICAL_FOUL',      'Tactical foul',        'FOUL_PLAY');
INSERT INTO card_reasons VALUES ('PROFESSIONAL_FOUL',  'Professional foul',    'FOUL_PLAY');
INSERT INTO card_reasons VALUES ('SERIOUS_FOUL',       'Serious foul',         'FOUL_PLAY');
INSERT INTO card_reasons VALUES ('VIOLENT_CONDUCT',    'Violent conduct',      'FOUL_PLAY');
INSERT INTO card_reasons VALUES ('HANDBALL',           'Handball',             'FOUL_PLAY');
INSERT INTO card_reasons VALUES ('DISSENT',            'Dissent',              'BEHAVIOUR');
INSERT INTO card_reasons VALUES ('MASS_CONFRONTATION', 'Mass confrontation',   'BEHAVIOUR');
INSERT INTO card_reasons VALUES ('UNSPORTING',         'Unsporting behaviour', 'BEHAVIOUR');
INSERT INTO card_reasons VALUES ('DIVING',             'Diving',               'BEHAVIOUR');
INSERT INTO card_reasons VALUES ('TIME_WASTING',       'Time wasting',         'TIME_MANAGEMENT');
INSERT INTO card_reasons VALUES ('SHOOTING_BALL',      'Shooting ball',        'TIME_MANAGEMENT');
INSERT INTO card_reasons VALUES ('TAKING_OFF_SHIRT',   'Taking off shirt',     'CELEBRATION');
INSERT INTO card_reasons VALUES ('CLIMBING_FENCE',     'Climbing fence',       'CELEBRATION');
INSERT INTO card_reasons VALUES ('OTHER',              'Not stated',           'NOT_STATED');

COMMIT;


-- ---------------------------------------------------------------------
-- 7. QUICK CHECK: should list 17 tables
-- ---------------------------------------------------------------------
SELECT table_name FROM user_tables ORDER BY table_name;
