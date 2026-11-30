-- =====================================================================
-- Tactical Intelligence System
-- Phase 2 / Task 2.8 : Player and squad tables (subject area 2)
--
--   PLAYERS, PLAYER_APPEARANCES, MATCH_EVENTS, SUSPENSIONS, INJURIES,
--   FITNESS_ASSESSMENTS, SCOUT_REPORTS, FORMATIONS, FORMATION_SLOTS,
--   LINEUPS, LINEUP_PLAYERS
--
-- Constraint values come from profiling the real Transfermarkt data
-- (docs/evidence/phase2/data_profile.md): 13 detailed positions,
-- 3 card types, event minute -1 = unknown, a 17 cm height error, ...
--
-- Seeds the 11 formations used most often in the real data (4-2-3-1 is
-- used 51,041 times) with their 11 slots. No players, injuries or
-- lineups are created: those come from the ETL and from the app.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase2/03_create_squad_tables.sql
--     SQL> @sql/tests/test_squad_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN table_name      FORMAT A20
COLUMN constraint_name FORMAT A32
COLUMN con_type        FORMAT A11
COLUMN col_list        FORMAT A40
COLUMN ref_table       FORMAT A18
COLUMN rule_text       FORMAT A60 WORD_WRAPPED
COLUMN index_name      FORMAT A30
COLUMN formation_code  FORMAT A16
COLUMN lineup          FORMAT A60
COLUMN column_expression FORMAT A70

SPOOL docs/evidence/phase2/phase2_step08_squad_tables.txt

-- ---------------------------------------------------------------------
-- 1. Safety check: right account, right container.
-- ---------------------------------------------------------------------
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2. PLAYERS
-- ---------------------------------------------------------------------
CREATE TABLE players (
  player_id          NUMBER(8)     GENERATED ALWAYS AS IDENTITY
                                   CONSTRAINT pk_players PRIMARY KEY,
  tm_player_id       NUMBER(10)    CONSTRAINT nn_players_tm_id NOT NULL
                                   CONSTRAINT uk_players_tm_id UNIQUE,
  full_name          VARCHAR2(100) CONSTRAINT nn_players_name NOT NULL,
  date_of_birth      DATE          CONSTRAINT ck_players_dob CHECK (date_of_birth >= DATE '1940-01-01'),
  position           VARCHAR2(12)  CONSTRAINT ck_players_position
                                     CHECK (position IN ('GOALKEEPER', 'DEFENDER', 'MIDFIELD', 'ATTACK')),
  sub_position       VARCHAR2(30)  CONSTRAINT ck_players_sub_position
                                     CHECK (sub_position IN ('Goalkeeper', 'Centre-Back', 'Left-Back', 'Right-Back',
                                       'Defensive Midfield', 'Central Midfield', 'Attacking Midfield',
                                       'Left Midfield', 'Right Midfield', 'Left Winger', 'Right Winger',
                                       'Centre-Forward', 'Second Striker')),
  preferred_foot     VARCHAR2(5)   CONSTRAINT ck_players_foot CHECK (preferred_foot IN ('LEFT', 'RIGHT', 'BOTH')),
  height_cm          NUMBER(3)     CONSTRAINT ck_players_height CHECK (height_cm BETWEEN 140 AND 220),
  nationality        VARCHAR2(60),
  current_team_id    NUMBER(6)     CONSTRAINT fk_players_current_team REFERENCES teams (team_id),
  status             VARCHAR2(10)  DEFAULT 'AVAILABLE'
                                   CONSTRAINT nn_players_status NOT NULL
                                   CONSTRAINT ck_players_status CHECK (status IN ('AVAILABLE', 'INJURED', 'SUSPENDED')),
  status_changed_at  TIMESTAMP,
  created_at         TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE INDEX ix_players_current_team ON players (current_team_id);
CREATE INDEX ix_players_status       ON players (status);

COMMENT ON TABLE  players              IS 'Real players (source: Transfermarkt datasets, CC0)';
COMMENT ON COLUMN players.date_of_birth IS 'NULL for the few players whose birth date the source does not publish';
COMMENT ON COLUMN players.sub_position IS 'Detailed position, same vocabulary as FORMATION_SLOTS.sub_position';
COMMENT ON COLUMN players.status       IS 'AVAILABLE, INJURED or SUSPENDED. Set by triggers and by the coach';

-- ---------------------------------------------------------------------
-- 3. PLAYER_APPEARANCES : one player in one match.
-- ---------------------------------------------------------------------
CREATE TABLE player_appearances (
  appearance_id     NUMBER(10)   GENERATED ALWAYS AS IDENTITY
                                 CONSTRAINT pk_player_appearances PRIMARY KEY,
  match_id          NUMBER(10)   CONSTRAINT nn_appearances_match NOT NULL
                                 CONSTRAINT fk_appearances_match REFERENCES matches (match_id),
  player_id         NUMBER(8)    CONSTRAINT nn_appearances_player NOT NULL
                                 CONSTRAINT fk_appearances_player REFERENCES players (player_id),
  team_id           NUMBER(6)    CONSTRAINT nn_appearances_team NOT NULL
                                 CONSTRAINT fk_appearances_team REFERENCES teams (team_id),
  started           CHAR(1)      CONSTRAINT ck_appearances_started CHECK (started IN ('Y', 'N')),
  minutes_played    NUMBER(3)    CONSTRAINT nn_appearances_minutes NOT NULL
                                 CONSTRAINT ck_appearances_minutes CHECK (minutes_played BETWEEN 0 AND 120),
  goals             NUMBER(2)    DEFAULT 0 CONSTRAINT nn_appearances_goals NOT NULL
                                 CONSTRAINT ck_appearances_goals CHECK (goals >= 0),
  assists           NUMBER(2)    DEFAULT 0 CONSTRAINT nn_appearances_assists NOT NULL
                                 CONSTRAINT ck_appearances_assists CHECK (assists >= 0),
  yellow_cards      NUMBER(1)    DEFAULT 0 CONSTRAINT nn_appearances_yellow NOT NULL
                                 CONSTRAINT ck_appearances_yellow CHECK (yellow_cards BETWEEN 0 AND 2),
  red_cards         NUMBER(1)    DEFAULT 0 CONSTRAINT nn_appearances_red NOT NULL
                                 CONSTRAINT ck_appearances_red CHECK (red_cards BETWEEN 0 AND 1),
  tm_appearance_id  VARCHAR2(30) CONSTRAINT uk_appearances_tm_id UNIQUE,
  CONSTRAINT uk_appearances_match_player UNIQUE (match_id, player_id)
);

CREATE INDEX ix_appearances_player ON player_appearances (player_id);
CREATE INDEX ix_appearances_team   ON player_appearances (team_id);

COMMENT ON TABLE  player_appearances         IS 'One player in one match: minutes, goals, assists, cards. Feeds Rule 4 (suspensions) and Rule 6 (workload)';
COMMENT ON COLUMN player_appearances.started IS 'Y = in the starting XI, N = came on as substitute, NULL = lineup not published';

-- ---------------------------------------------------------------------
-- 4. MATCH_EVENTS : structured facts parsed from unstructured text.
-- ---------------------------------------------------------------------
CREATE TABLE match_events (
  event_id            NUMBER(10)    GENERATED ALWAYS AS IDENTITY
                                    CONSTRAINT pk_match_events PRIMARY KEY,
  match_id            NUMBER(10)    CONSTRAINT nn_match_events_match NOT NULL
                                    CONSTRAINT fk_match_events_match REFERENCES matches (match_id),
  team_id             NUMBER(6)     CONSTRAINT fk_match_events_team REFERENCES teams (team_id),
  player_id           NUMBER(8)     CONSTRAINT fk_match_events_player REFERENCES players (player_id),
  player_in_id        NUMBER(8)     CONSTRAINT fk_match_events_player_in REFERENCES players (player_id),
  event_minute        NUMBER(3)     CONSTRAINT ck_match_events_minute CHECK (event_minute BETWEEN 0 AND 130),
  event_type          VARCHAR2(12)  CONSTRAINT nn_match_events_type NOT NULL
                                    CONSTRAINT ck_match_events_type
                                      CHECK (event_type IN ('GOAL', 'CARD', 'SUBSTITUTION', 'SHOOTOUT')),
  description_raw     VARCHAR2(200),
  card_type           VARCHAR2(13)  CONSTRAINT ck_match_events_card_type
                                      CHECK (card_type IN ('YELLOW', 'SECOND_YELLOW', 'RED')),
  card_reason         VARCHAR2(40),
  season_card_number  NUMBER(2)     CONSTRAINT ck_match_events_card_number CHECK (season_card_number >= 1),
  tm_event_id         VARCHAR2(40)  CONSTRAINT uk_match_events_tm_id UNIQUE,
  -- the parsed card columns are only meaningful for CARD events
  CONSTRAINT ck_match_events_card_fields CHECK (
       (event_type = 'CARD' AND card_type IS NOT NULL)
    OR (event_type <> 'CARD' AND card_type IS NULL AND card_reason IS NULL AND season_card_number IS NULL)),
  CONSTRAINT ck_match_events_player_in CHECK (player_in_id IS NULL OR event_type = 'SUBSTITUTION')
);

CREATE INDEX ix_match_events_match  ON match_events (match_id);
CREATE INDEX ix_match_events_player ON match_events (player_id);

COMMENT ON TABLE  match_events                    IS 'Goals, cards, substitutions, shoot-out kicks (Transfermarkt). Free text kept and parsed';
COMMENT ON COLUMN match_events.description_raw    IS 'Unstructured source text, e.g. "5. Yellow card  , Foul" - kept unchanged';
COMMENT ON COLUMN match_events.card_type          IS 'Parsed from description_raw: YELLOW, SECOND_YELLOW or RED';
COMMENT ON COLUMN match_events.card_reason        IS 'Parsed from description_raw: Foul, Dissent, Time wasting ...';
COMMENT ON COLUMN match_events.season_card_number IS 'Parsed from description_raw: the 5 in "5. Yellow card"';
COMMENT ON COLUMN match_events.event_minute       IS 'NULL when the source minute is -1 (unknown)';

-- ---------------------------------------------------------------------
-- 5. SUSPENSIONS : created by the card trigger (Rule 4, Phase 6).
-- ---------------------------------------------------------------------
CREATE TABLE suspensions (
  suspension_id   NUMBER(8)    GENERATED ALWAYS AS IDENTITY
                               CONSTRAINT pk_suspensions PRIMARY KEY,
  player_id       NUMBER(8)    CONSTRAINT nn_suspensions_player NOT NULL
                               CONSTRAINT fk_suspensions_player REFERENCES players (player_id),
  appearance_id   NUMBER(10)   CONSTRAINT nn_suspensions_appearance NOT NULL
                               CONSTRAINT fk_suspensions_appearance REFERENCES player_appearances (appearance_id),
  season_id       NUMBER(4)    CONSTRAINT nn_suspensions_season NOT NULL
                               CONSTRAINT fk_suspensions_season REFERENCES seasons (season_id),
  reason          VARCHAR2(12) CONSTRAINT nn_suspensions_reason NOT NULL
                               CONSTRAINT ck_suspensions_reason CHECK (reason IN ('YELLOW_LIMIT', 'RED_CARD')),
  matches_banned  NUMBER(2)    CONSTRAINT nn_suspensions_banned NOT NULL
                               CONSTRAINT ck_suspensions_banned CHECK (matches_banned BETWEEN 1 AND 20),
  matches_served  NUMBER(2)    DEFAULT 0 CONSTRAINT nn_suspensions_served NOT NULL,
  status          VARCHAR2(6)  DEFAULT 'ACTIVE' CONSTRAINT nn_suspensions_status NOT NULL
                               CONSTRAINT ck_suspensions_status CHECK (status IN ('ACTIVE', 'SERVED')),
  created_at      TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uk_suspensions_trigger      UNIQUE (appearance_id, reason),
  CONSTRAINT ck_suspensions_served_range CHECK (matches_served BETWEEN 0 AND matches_banned),
  -- SERVED exactly when every banned match has been served
  CONSTRAINT ck_suspensions_status_served CHECK (
       (status = 'SERVED' AND matches_served = matches_banned)
    OR (status = 'ACTIVE' AND matches_served < matches_banned))
);

CREATE INDEX ix_suspensions_player ON suspensions (player_id, status);

COMMENT ON TABLE suspensions IS 'Bans created automatically when a card limit from BUSINESS_RULES is reached (Rule 4)';

-- ---------------------------------------------------------------------
-- 6. INJURIES and FITNESS_ASSESSMENTS : entered by the coach.
-- ---------------------------------------------------------------------
CREATE TABLE injuries (
  injury_id        NUMBER(8)     GENERATED ALWAYS AS IDENTITY
                                 CONSTRAINT pk_injuries PRIMARY KEY,
  player_id        NUMBER(8)     CONSTRAINT nn_injuries_player NOT NULL
                                 CONSTRAINT fk_injuries_player REFERENCES players (player_id),
  injury_type      VARCHAR2(60)  CONSTRAINT nn_injuries_type NOT NULL,
  start_date       DATE          CONSTRAINT nn_injuries_start NOT NULL,
  expected_return  DATE,
  end_date         DATE,
  notes            VARCHAR2(500),
  recorded_by      NUMBER(6)     CONSTRAINT nn_injuries_recorded_by NOT NULL
                                 CONSTRAINT fk_injuries_recorded_by REFERENCES app_users (user_id),
  recorded_at      TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_injuries_expected_return CHECK (expected_return >= start_date),
  CONSTRAINT ck_injuries_end_date        CHECK (end_date >= start_date)
);

CREATE INDEX ix_injuries_player      ON injuries (player_id);
CREATE INDEX ix_injuries_recorded_by ON injuries (recorded_by);
-- at most ONE open injury (end_date IS NULL) per player.
-- Closed injuries give NULL here and are not indexed, so history is unlimited.
CREATE UNIQUE INDEX ux_injuries_one_open ON injuries (CASE WHEN end_date IS NULL THEN player_id END);

COMMENT ON TABLE  injuries          IS 'Injuries recorded by coaching staff (no public injury data exists - nothing is imported)';
COMMENT ON COLUMN injuries.end_date IS 'NULL = injury still open (player unavailable)';

CREATE TABLE fitness_assessments (
  assessment_id    NUMBER(8)     GENERATED ALWAYS AS IDENTITY
                                 CONSTRAINT pk_fitness_assessments PRIMARY KEY,
  player_id        NUMBER(8)     CONSTRAINT nn_fitness_player NOT NULL
                                 CONSTRAINT fk_fitness_player REFERENCES players (player_id),
  assessment_date  DATE          CONSTRAINT nn_fitness_date NOT NULL,
  -- NUMBER without scale + integer check: 72.5 is rejected instead of silently rounded
  fitness_score    NUMBER        CONSTRAINT nn_fitness_score NOT NULL
                                 CONSTRAINT ck_fitness_score
                                   CHECK (fitness_score BETWEEN 0 AND 100 AND fitness_score = TRUNC(fitness_score)),
  notes            VARCHAR2(500),
  recorded_by      NUMBER(6)     CONSTRAINT nn_fitness_recorded_by NOT NULL
                                 CONSTRAINT fk_fitness_recorded_by REFERENCES app_users (user_id),
  recorded_at      TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uk_fitness_player_date UNIQUE (player_id, assessment_date)
);

CREATE INDEX ix_fitness_recorded_by ON fitness_assessments (recorded_by);

COMMENT ON TABLE fitness_assessments IS 'Fitness score 0-100 per player per day, recorded by coaching staff (injury-risk input)';

-- ---------------------------------------------------------------------
-- 7. SCOUT_REPORTS : post-match grades 1-10.
-- ---------------------------------------------------------------------
CREATE TABLE scout_reports (
  report_id   NUMBER(8)      GENERATED ALWAYS AS IDENTITY
                             CONSTRAINT pk_scout_reports PRIMARY KEY,
  player_id   NUMBER(8)      CONSTRAINT nn_scout_reports_player NOT NULL
                             CONSTRAINT fk_scout_reports_player REFERENCES players (player_id),
  match_id    NUMBER(10)     CONSTRAINT fk_scout_reports_match REFERENCES matches (match_id),
  scout_id    NUMBER(6)      CONSTRAINT nn_scout_reports_scout NOT NULL
                             CONSTRAINT fk_scout_reports_scout REFERENCES app_users (user_id),
  grade       NUMBER         CONSTRAINT nn_scout_reports_grade NOT NULL
                             CONSTRAINT ck_scout_reports_grade CHECK (grade BETWEEN 1 AND 10 AND grade = TRUNC(grade)),
  comments    VARCHAR2(1000),
  created_at  TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uk_scout_reports UNIQUE (scout_id, player_id, match_id)
);

CREATE INDEX ix_scout_reports_player ON scout_reports (player_id);
CREATE INDEX ix_scout_reports_match  ON scout_reports (match_id);

COMMENT ON TABLE scout_reports IS 'Post-match player grades (1-10) submitted by scouts';

-- ---------------------------------------------------------------------
-- 8. FORMATIONS and FORMATION_SLOTS
-- ---------------------------------------------------------------------
CREATE TABLE formations (
  formation_code  VARCHAR2(20)  CONSTRAINT pk_formations PRIMARY KEY,
  description     VARCHAR2(200) CONSTRAINT nn_formations_description NOT NULL
);

CREATE TABLE formation_slots (
  formation_code  VARCHAR2(20)  CONSTRAINT fk_formation_slots_formation REFERENCES formations (formation_code),
  slot_no         NUMBER(2)     CONSTRAINT ck_formation_slots_no CHECK (slot_no BETWEEN 1 AND 11),
  slot_label      VARCHAR2(3)   CONSTRAINT nn_formation_slots_label NOT NULL,
  sub_position    VARCHAR2(30)  CONSTRAINT nn_formation_slots_position NOT NULL
                                CONSTRAINT ck_formation_slots_position
                                  CHECK (sub_position IN ('Goalkeeper', 'Centre-Back', 'Left-Back', 'Right-Back',
                                    'Defensive Midfield', 'Central Midfield', 'Attacking Midfield',
                                    'Left Midfield', 'Right Midfield', 'Left Winger', 'Right Winger',
                                    'Centre-Forward', 'Second Striker')),
  CONSTRAINT pk_formation_slots PRIMARY KEY (formation_code, slot_no)
);

COMMENT ON TABLE formations      IS 'Tactical formations (named as in the Transfermarkt data)';
COMMENT ON TABLE formation_slots IS 'The 11 positions of each formation, used by the Starting XI optimiser';

-- ---------------------------------------------------------------------
-- 9. LINEUPS and LINEUP_PLAYERS : the coach's Starting XI.
-- ---------------------------------------------------------------------
CREATE TABLE lineups (
  lineup_id       NUMBER(8)     GENERATED ALWAYS AS IDENTITY
                                CONSTRAINT pk_lineups PRIMARY KEY,
  team_id         NUMBER(6)     CONSTRAINT nn_lineups_team NOT NULL
                                CONSTRAINT fk_lineups_team REFERENCES teams (team_id),
  match_id        NUMBER(10)    CONSTRAINT fk_lineups_match REFERENCES matches (match_id),
  formation_code  VARCHAR2(20)  CONSTRAINT nn_lineups_formation NOT NULL
                                CONSTRAINT fk_lineups_formation REFERENCES formations (formation_code),
  status          VARCHAR2(10)  DEFAULT 'DRAFT' CONSTRAINT nn_lineups_status NOT NULL
                                CONSTRAINT ck_lineups_status CHECK (status IN ('DRAFT', 'CONFIRMED')),
  notes           VARCHAR2(500),
  created_by      NUMBER(6)     CONSTRAINT nn_lineups_created_by NOT NULL
                                CONSTRAINT fk_lineups_created_by REFERENCES app_users (user_id),
  created_at      TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  confirmed_at    TIMESTAMP,
  -- a confirmed lineup is for a specific match and has a confirmation time
  CONSTRAINT ck_lineups_confirmed CHECK (
       (status = 'DRAFT')
    OR (status = 'CONFIRMED' AND match_id IS NOT NULL AND confirmed_at IS NOT NULL))
);

CREATE INDEX ix_lineups_team       ON lineups (team_id);
CREATE INDEX ix_lineups_match      ON lineups (match_id);
CREATE INDEX ix_lineups_created_by ON lineups (created_by);
-- one CONFIRMED lineup per team per match (any number of drafts)
CREATE UNIQUE INDEX ux_lineups_one_confirmed ON lineups (
  CASE WHEN status = 'CONFIRMED' THEN team_id  END,
  CASE WHEN status = 'CONFIRMED' THEN match_id END);

CREATE TABLE lineup_players (
  lineup_id   NUMBER(8)  CONSTRAINT fk_lineup_players_lineup REFERENCES lineups (lineup_id),
  player_id   NUMBER(8)  CONSTRAINT fk_lineup_players_player REFERENCES players (player_id),
  is_starter  CHAR(1)    CONSTRAINT nn_lineup_players_starter NOT NULL
                         CONSTRAINT ck_lineup_players_starter CHECK (is_starter IN ('Y', 'N')),
  slot_no     NUMBER(2),
  CONSTRAINT pk_lineup_players PRIMARY KEY (lineup_id, player_id),
  -- starters fill a slot 1-11; substitutes have no slot.
  -- "slot_no IS NOT NULL" is required: NULL BETWEEN 1 AND 11 is UNKNOWN, and a
  -- CHECK only rejects FALSE (bug found by the tests, fixed in 03b).
  CONSTRAINT ck_lineup_players_slot CHECK (
       (is_starter = 'Y' AND slot_no IS NOT NULL AND slot_no BETWEEN 1 AND 11)
    OR (is_starter = 'N' AND slot_no IS NULL))
);

CREATE INDEX ix_lineup_players_player ON lineup_players (player_id);
-- each slot used once per lineup -> at most 11 starters.
-- (a normal UNIQUE (lineup_id, slot_no) would treat two substitutes with
--  NULL slots as duplicates; this index ignores rows without a slot)
CREATE UNIQUE INDEX ux_lineup_players_slot ON lineup_players (
  CASE WHEN slot_no IS NOT NULL THEN lineup_id END, slot_no);

COMMENT ON TABLE lineups        IS 'Starting XI plans built by coaches (DRAFT or CONFIRMED)';
COMMENT ON TABLE lineup_players IS 'Players in a lineup. Rule 5 trigger (Phase 6) blocks SUSPENDED/INJURED players with ORA-20004';

-- ---------------------------------------------------------------------
-- 10. Seed the 11 formations used most in the real data (Transfermarkt
--     games.home/away_club_formation), each with its 11 slots.
-- ---------------------------------------------------------------------
DECLARE
  PROCEDURE add_formation(p_code VARCHAR2, p_description VARCHAR2, p_slots VARCHAR2) IS
    v_label VARCHAR2(3);
  BEGIN
    INSERT INTO formations (formation_code, description) VALUES (p_code, p_description);
    FOR i IN 1 .. 11 LOOP
      v_label := REGEXP_SUBSTR(p_slots, '[^,]+', 1, i);
      INSERT INTO formation_slots (formation_code, slot_no, slot_label, sub_position)
      VALUES (p_code, i, v_label,
              CASE v_label
                WHEN 'GK' THEN 'Goalkeeper'         WHEN 'CB' THEN 'Centre-Back'
                WHEN 'LB' THEN 'Left-Back'          WHEN 'RB' THEN 'Right-Back'
                WHEN 'DM' THEN 'Defensive Midfield' WHEN 'CM' THEN 'Central Midfield'
                WHEN 'AM' THEN 'Attacking Midfield' WHEN 'LM' THEN 'Left Midfield'
                WHEN 'RM' THEN 'Right Midfield'     WHEN 'LW' THEN 'Left Winger'
                WHEN 'RW' THEN 'Right Winger'       WHEN 'CF' THEN 'Centre-Forward'
                WHEN 'SS' THEN 'Second Striker'
              END);
    END LOOP;
  END;
BEGIN
  add_formation('4-2-3-1',         'Four defenders, two holding midfielders, three attacking midfielders, one striker',
                'GK,RB,CB,CB,LB,DM,DM,RW,AM,LW,CF');
  add_formation('4-3-3 Attacking', 'Four defenders, two central and one attacking midfielder, wingers and a striker',
                'GK,RB,CB,CB,LB,CM,CM,AM,RW,CF,LW');
  add_formation('4-4-2 double 6',  'Four defenders, two holding midfielders, two wide midfielders, two strikers',
                'GK,RB,CB,CB,LB,DM,DM,RM,LM,CF,CF');
  add_formation('4-1-4-1',         'Four defenders, one holding midfielder, a midfield four, one striker',
                'GK,RB,CB,CB,LB,DM,RM,CM,CM,LM,CF');
  add_formation('4-3-3 Defending', 'Four defenders, one holding and two central midfielders, wingers and a striker',
                'GK,RB,CB,CB,LB,DM,CM,CM,RW,CF,LW');
  add_formation('3-4-2-1',         'Three centre-backs, four midfielders, two attacking midfielders behind one striker',
                'GK,CB,CB,CB,RM,DM,DM,LM,AM,AM,CF');
  add_formation('4-4-2',           'Four defenders, a flat midfield four, two strikers',
                'GK,RB,CB,CB,LB,RM,CM,CM,LM,CF,CF');
  add_formation('3-5-2 flat',      'Three centre-backs, a flat midfield five, two strikers',
                'GK,CB,CB,CB,RM,CM,CM,CM,LM,CF,CF');
  add_formation('3-4-3',           'Three centre-backs, four midfielders, two wingers and a striker',
                'GK,CB,CB,CB,RM,CM,CM,LM,RW,CF,LW');
  add_formation('5-3-2',           'Five defenders (with wing-backs), three central midfielders, two strikers',
                'GK,RB,CB,CB,CB,LB,CM,CM,CM,CF,CF');
  add_formation('5-4-1',           'Five defenders (with wing-backs), a midfield four, one striker',
                'GK,RB,CB,CB,CB,LB,RM,CM,CM,LM,CF');
END;
/

COMMIT;

-- ---------------------------------------------------------------------
-- 11. Verification
-- ---------------------------------------------------------------------
-- 11a. Each formation: 11 slots, 1 goalkeeper, and its shape
SELECT f.formation_code,
       COUNT(*)                                                AS slots,
       SUM(CASE WHEN s.sub_position = 'Goalkeeper' THEN 1 END) AS goalkeepers,
       LISTAGG(s.slot_label, ' ') WITHIN GROUP (ORDER BY s.slot_no) AS lineup
FROM   formations f
JOIN   formation_slots s ON s.formation_code = f.formation_code
GROUP  BY f.formation_code
ORDER  BY f.formation_code;

-- 11b. Row counts: only the formation seed has rows
SELECT 'players' AS table_name, COUNT(*) AS row_count FROM players UNION ALL
SELECT 'player_appearances',  COUNT(*) FROM player_appearances  UNION ALL
SELECT 'match_events',        COUNT(*) FROM match_events        UNION ALL
SELECT 'suspensions',         COUNT(*) FROM suspensions         UNION ALL
SELECT 'injuries',            COUNT(*) FROM injuries            UNION ALL
SELECT 'fitness_assessments', COUNT(*) FROM fitness_assessments UNION ALL
SELECT 'scout_reports',       COUNT(*) FROM scout_reports       UNION ALL
SELECT 'formations',          COUNT(*) FROM formations          UNION ALL
SELECT 'formation_slots',     COUNT(*) FROM formation_slots     UNION ALL
SELECT 'lineups',             COUNT(*) FROM lineups             UNION ALL
SELECT 'lineup_players',      COUNT(*) FROM lineup_players;

-- 11c. Constraint inspection for the new tables
SELECT c.table_name,
       c.constraint_name,
       DECODE(c.constraint_type, 'P', 'PRIMARY KEY', 'R', 'FOREIGN KEY',
                                 'U', 'UNIQUE',      'C', 'CHECK', c.constraint_type) AS con_type,
       (SELECT LISTAGG(cc.column_name, ', ') WITHIN GROUP (ORDER BY cc.position)
        FROM   user_cons_columns cc
        WHERE  cc.constraint_name = c.constraint_name) AS col_list,
       (SELECT r.table_name FROM user_constraints r
        WHERE  r.constraint_name = c.r_constraint_name) AS ref_table,
       c.search_condition_vc AS rule_text
FROM   user_constraints c
WHERE  c.table_name IN ('PLAYERS', 'PLAYER_APPEARANCES', 'MATCH_EVENTS', 'SUSPENSIONS', 'INJURIES',
                        'FITNESS_ASSESSMENTS', 'SCOUT_REPORTS', 'FORMATIONS', 'FORMATION_SLOTS',
                        'LINEUPS', 'LINEUP_PLAYERS')
AND    c.constraint_name NOT LIKE 'SYS%'
AND    c.constraint_name NOT LIKE 'NN%'
ORDER  BY c.table_name, DECODE(c.constraint_type, 'P', 1, 'U', 2, 'R', 3, 4), c.constraint_name;

-- 11d. Function-based unique indexes (rules a plain constraint cannot express)
SELECT i.table_name, i.index_name, e.column_expression
FROM   user_indexes i
JOIN   user_ind_expressions e ON e.index_name = i.index_name
WHERE  i.index_name LIKE 'UX%'
ORDER  BY i.index_name, e.column_position;

-- 11e. Whole schema so far
SELECT COUNT(*) AS tables_in_schema FROM user_tables;
SELECT constraint_type, COUNT(*) AS how_many FROM user_constraints GROUP BY constraint_type ORDER BY 1;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_squad_tables.sql ===
