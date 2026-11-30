-- =====================================================================
-- Tactical Intelligence System
-- Validation rules for Transfermarkt rows (re-runnable source file)
--
--   V_TM_CLUBS_CHECKED        a club row is "loaded" when it is linked to a team
--   V_TM_GAMES_CHECKED        a game row is "loaded" when it is linked to a match
--   V_TM_PLAYERS_CHECKED      -> PLAYERS
--   V_TM_APPEARANCES_CHECKED  -> PLAYER_APPEARANCES (incl. Rule 3: age 15-45
--                                from BUSINESS_RULES, read at load time)
--   V_TM_LINEUPS_CHECKED      a lineup row is "loaded" when it sets
--                             PLAYER_APPEARANCES.started (Y/N)
--   V_TM_EVENTS_CHECKED       -> MATCH_EVENTS, card text parsed
--
-- Each row gets ONE reject_reason (first broken rule) or NULL = load it.
-- Duplicates are ranked within one run. Secondary values of a player
-- (birth date, height, position) only reject that value (*_issue).
-- Included by sql/phase3/12_create_tm_validation.sql.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Clubs
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_tm_clubs_checked AS
SELECT t.*,
       CASE
         WHEN t.parse_error IS NOT NULL THEN t.parse_error
         WHEN t.club_id IS NULL         THEN 'MISSING_KEY_FIELD'
         WHEN t.team_id IS NULL         THEN 'NOT_IN_SCOPE'
       END AS reject_reason
FROM (
  SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
         TO_NUMBER(TRIM(s.club_id) DEFAULT NULL ON CONVERSION ERROR) AS club_id,
         TRIM(s.club_name) AS club_name,
         (SELECT tm.team_id FROM teams tm
          WHERE  tm.tm_club_id = TO_NUMBER(TRIM(s.club_id) DEFAULT NULL ON CONVERSION ERROR)) AS team_id
  FROM   stg_tm_clubs s
) t;

-- ---------------------------------------------------------------------
-- Games (linked to MATCHES by script 10)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_tm_games_checked AS
SELECT g.run_id, g.source_file, g.source_line, g.raw_record, g.game_id,
       CASE
         WHEN g.parse_error IS NOT NULL THEN g.parse_error
         WHEN g.game_id IS NULL         THEN 'MISSING_KEY_FIELD'
         WHEN NOT EXISTS (SELECT 1 FROM matches m WHERE m.tm_game_id = g.game_id) THEN 'GAME_NOT_LINKED'
       END AS reject_reason
FROM   v_tm_games_typed g;

-- ---------------------------------------------------------------------
-- Players
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_tm_players_checked AS
SELECT t.*,
       CASE
         WHEN t.parse_error IS NOT NULL                    THEN t.parse_error
         WHEN t.tm_player_id IS NULL OR t.full_name IS NULL THEN 'MISSING_KEY_FIELD'
         WHEN ROW_NUMBER() OVER (PARTITION BY t.run_id, t.tm_player_id
                                 ORDER BY t.source_file, t.source_line) > 1 THEN 'DUPLICATE_PLAYER'
         WHEN EXISTS (SELECT 1 FROM players p WHERE p.tm_player_id = t.tm_player_id) THEN 'ALREADY_LOADED'
       END AS reject_reason,
       CASE WHEN t.dob_txt IS NOT NULL AND t.date_of_birth IS NULL         THEN 'INVALID_DATE_OF_BIRTH' END AS dob_issue,
       CASE WHEN t.height_txt IS NOT NULL AND t.height_cm IS NULL          THEN 'INVALID_HEIGHT'        END AS height_issue,
       CASE WHEN t.position_txt IS NOT NULL AND UPPER(t.position_txt) <> 'MISSING'
             AND (t.position IS NULL OR (t.sub_position_txt IS NOT NULL AND t.sub_position IS NULL))
                                                                           THEN 'UNKNOWN_POSITION'      END AS position_issue
FROM (
  SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
         TO_NUMBER(TRIM(s.player_id) DEFAULT NULL ON CONVERSION ERROR) AS tm_player_id,
         SUBSTR(TRIM(s.player_name), 1, 100)                            AS full_name,
         TRIM(s.date_of_birth)                                          AS dob_txt,
         -- a valid date from 1940 on (CK_PLAYERS_DOB); otherwise unknown
         CASE WHEN TO_DATE(SUBSTR(TRIM(s.date_of_birth), 1, 10) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD')
                   >= DATE '1940-01-01'
              THEN TO_DATE(SUBSTR(TRIM(s.date_of_birth), 1, 10) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD')
         END                                                            AS date_of_birth,
         TRIM(s.position)                                               AS position_txt,
         CASE UPPER(TRIM(s.position))
           WHEN 'GOALKEEPER' THEN 'GOALKEEPER' WHEN 'DEFENDER' THEN 'DEFENDER'
           WHEN 'MIDFIELD'   THEN 'MIDFIELD'   WHEN 'ATTACK'   THEN 'ATTACK'
         END                                                            AS position,
         TRIM(s.sub_position)                                           AS sub_position_txt,
         CASE WHEN TRIM(s.sub_position) IN ('Goalkeeper', 'Centre-Back', 'Left-Back', 'Right-Back',
                   'Defensive Midfield', 'Central Midfield', 'Attacking Midfield', 'Left Midfield',
                   'Right Midfield', 'Left Winger', 'Right Winger', 'Centre-Forward', 'Second Striker')
              THEN TRIM(s.sub_position) END                             AS sub_position,
         CASE UPPER(TRIM(s.foot)) WHEN 'LEFT' THEN 'LEFT' WHEN 'RIGHT' THEN 'RIGHT' WHEN 'BOTH' THEN 'BOTH' END
                                                                        AS preferred_foot,
         TRIM(s.height_in_cm)                                           AS height_txt,
         CASE WHEN etl_util_pkg.to_num(s.height_in_cm) BETWEEN 140 AND 220
              THEN ROUND(etl_util_pkg.to_num(s.height_in_cm)) END       AS height_cm,
         SUBSTR(TRIM(s.country_of_citizenship), 1, 60)                  AS nationality,
         (SELECT tm.team_id FROM teams tm
          WHERE  tm.tm_club_id = TO_NUMBER(TRIM(s.current_club_id) DEFAULT NULL ON CONVERSION ERROR)) AS current_team_id
  FROM   stg_tm_players s
) t;

-- ---------------------------------------------------------------------
-- Appearances (Rule 3: age at the match date, limits from BUSINESS_RULES)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_tm_appearances_checked AS
SELECT t.*,
       CASE
         WHEN t.parse_error IS NOT NULL                          THEN t.parse_error
         WHEN t.tm_game_id IS NULL OR t.tm_player_id IS NULL
           OR t.tm_club_id IS NULL                               THEN 'MISSING_KEY_FIELD'
         WHEN t.match_id IS NULL                                 THEN 'GAME_NOT_LINKED'
         WHEN t.player_id IS NULL                                THEN 'UNKNOWN_PLAYER'
         WHEN t.team_id IS NULL                                  THEN 'UNKNOWN_CLUB'
         WHEN t.team_id NOT IN (t.home_team_id, t.away_team_id)  THEN 'CLUB_NOT_IN_MATCH'
         WHEN t.minutes_ok = 0 OR t.minutes_played > 120         THEN 'INVALID_MINUTES'
         WHEN t.cards_ok = 0 OR t.yellow_cards > 2 OR t.red_cards > 1 THEN 'INVALID_CARDS'
         WHEN t.goals_ok = 0                                     THEN 'INVALID_SCORE'
         WHEN t.age_years < t.min_age OR t.age_years >= t.max_age + 1 THEN 'INVALID_AGE'
         WHEN ROW_NUMBER() OVER (PARTITION BY t.run_id, t.match_id, t.player_id
                                 ORDER BY t.source_file, t.source_line) > 1 THEN 'DUPLICATE_APPEARANCE'
         WHEN EXISTS (SELECT 1 FROM player_appearances pa
                      WHERE  pa.match_id = t.match_id AND pa.player_id = t.player_id) THEN 'ALREADY_LOADED'
       END AS reject_reason
FROM (
  SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
         SUBSTR(TRIM(s.appearance_id), 1, 30)                                AS tm_appearance_id,
         TO_NUMBER(TRIM(s.game_id)        DEFAULT NULL ON CONVERSION ERROR)  AS tm_game_id,
         TO_NUMBER(TRIM(s.player_id)      DEFAULT NULL ON CONVERSION ERROR)  AS tm_player_id,
         TO_NUMBER(TRIM(s.player_club_id) DEFAULT NULL ON CONVERSION ERROR)  AS tm_club_id,
         m.match_id, m.home_team_id, m.away_team_id, p.player_id, tm.team_id,
         etl_util_pkg.to_num(s.minutes_played) AS minutes_played,
         etl_util_pkg.to_num(s.goals)          AS goals,
         etl_util_pkg.to_num(s.assists)        AS assists,
         etl_util_pkg.to_num(s.yellow_cards)   AS yellow_cards,
         etl_util_pkg.to_num(s.red_cards)      AS red_cards,
         CASE WHEN TRIM(s.minutes_played) IS NULL THEN 0 ELSE etl_util_pkg.is_count(s.minutes_played) END AS minutes_ok,
         etl_util_pkg.is_count(s.yellow_cards) * etl_util_pkg.is_count(s.red_cards) AS cards_ok,
         etl_util_pkg.is_count(s.goals) * etl_util_pkg.is_count(s.assists)          AS goals_ok,
         MONTHS_BETWEEN(m.match_date, p.date_of_birth) / 12                         AS age_years,
         (SELECT rule_value FROM business_rules WHERE rule_code = 'MIN_PLAYER_AGE') AS min_age,
         (SELECT rule_value FROM business_rules WHERE rule_code = 'MAX_PLAYER_AGE') AS max_age
  FROM   stg_tm_appearances s
  LEFT   JOIN matches m  ON m.tm_game_id   = TO_NUMBER(TRIM(s.game_id)        DEFAULT NULL ON CONVERSION ERROR)
  LEFT   JOIN players p  ON p.tm_player_id = TO_NUMBER(TRIM(s.player_id)      DEFAULT NULL ON CONVERSION ERROR)
  LEFT   JOIN teams tm   ON tm.tm_club_id  = TO_NUMBER(TRIM(s.player_club_id) DEFAULT NULL ON CONVERSION ERROR)
) t;

-- ---------------------------------------------------------------------
-- Lineups: who started (Y) or came on (N)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_tm_lineups_checked AS
SELECT t.*,
       CASE
         WHEN t.parse_error IS NOT NULL                     THEN t.parse_error
         WHEN t.tm_game_id IS NULL OR t.tm_player_id IS NULL THEN 'MISSING_KEY_FIELD'
         WHEN t.match_id IS NULL                            THEN 'GAME_NOT_LINKED'
         WHEN t.player_id IS NULL                           THEN 'UNKNOWN_PLAYER'
         WHEN t.started IS NULL                             THEN 'INVALID_LINEUP_TYPE'
         WHEN t.appearance_id IS NULL AND t.started = 'Y'   THEN 'STARTER_WITHOUT_APPEARANCE'
         WHEN t.appearance_id IS NULL                       THEN 'NOT_PLAYED'
         WHEN ROW_NUMBER() OVER (PARTITION BY t.run_id, t.match_id, t.player_id
                                 ORDER BY t.source_file, t.source_line) > 1 THEN 'DUPLICATE_LINEUP'
       END AS reject_reason
FROM (
  SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
         TO_NUMBER(TRIM(s.game_id)   DEFAULT NULL ON CONVERSION ERROR) AS tm_game_id,
         TO_NUMBER(TRIM(s.player_id) DEFAULT NULL ON CONVERSION ERROR) AS tm_player_id,
         CASE TRIM(s.lineup_type) WHEN 'starting_lineup' THEN 'Y' WHEN 'substitutes' THEN 'N' END AS started,
         m.match_id, p.player_id, pa.appearance_id
  FROM   stg_tm_lineups s
  LEFT   JOIN matches m  ON m.tm_game_id   = TO_NUMBER(TRIM(s.game_id)   DEFAULT NULL ON CONVERSION ERROR)
  LEFT   JOIN players p  ON p.tm_player_id = TO_NUMBER(TRIM(s.player_id) DEFAULT NULL ON CONVERSION ERROR)
  LEFT   JOIN player_appearances pa ON pa.match_id = m.match_id AND pa.player_id = p.player_id
) t;

-- ---------------------------------------------------------------------
-- Match events: the free-text card description is parsed
--   "5. Yellow card  , Foul"  ->  YELLOW, season card no. 5, reason Foul
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_tm_events_checked AS
SELECT t.*,
       CASE
         WHEN t.parse_error IS NOT NULL                   THEN t.parse_error
         WHEN t.tm_event_id IS NULL OR t.tm_game_id IS NULL
           OR t.event_type_txt IS NULL                    THEN 'MISSING_KEY_FIELD'
         WHEN t.match_id IS NULL                          THEN 'GAME_NOT_LINKED'
         WHEN t.event_type IS NULL                        THEN 'UNKNOWN_EVENT_TYPE'
         WHEN (t.tm_player_id IS NOT NULL AND t.player_id IS NULL)
           OR (t.event_type = 'SUBSTITUTION'
               AND t.tm_player_in_id IS NOT NULL AND t.player_in_id IS NULL) THEN 'UNKNOWN_PLAYER'
         WHEN t.minute_txt IS NOT NULL AND t.minute_txt <> '-1'
          AND (etl_util_pkg.is_count(t.minute_txt) = 0 OR t.event_minute > 130) THEN 'INVALID_MINUTE'
         WHEN t.event_type = 'CARD' AND t.card_type IS NULL THEN 'UNPARSED_CARD'
         WHEN ROW_NUMBER() OVER (PARTITION BY t.run_id, t.tm_event_id
                                 ORDER BY t.source_file, t.source_line) > 1 THEN 'DUPLICATE_EVENT'
         WHEN EXISTS (SELECT 1 FROM match_events e WHERE e.tm_event_id = t.tm_event_id) THEN 'ALREADY_LOADED'
       END AS reject_reason
FROM (
  SELECT x.*,
         -- card parsing: only for CARD events
         CASE WHEN x.event_type = 'CARD' THEN
           CASE REGEXP_SUBSTR(x.desc_norm, '(Yellow card|Second yellow|Red card)')
             WHEN 'Yellow card'   THEN 'YELLOW'
             WHEN 'Second yellow' THEN 'SECOND_YELLOW'
             WHEN 'Red card'      THEN 'RED'
           END
         END AS card_type,
         CASE WHEN x.event_type = 'CARD' THEN
           SUBSTR(TRIM(REGEXP_SUBSTR(x.desc_norm, ',(.+)$', 1, 1, NULL, 1)), 1, 40)
         END AS card_reason,
         CASE WHEN x.event_type = 'CARD' THEN
           TO_NUMBER(REGEXP_SUBSTR(x.desc_norm, '^([0-9]+)\.', 1, 1, NULL, 1) DEFAULT NULL ON CONVERSION ERROR)
         END AS season_card_number
  FROM (
    SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
           SUBSTR(TRIM(s.game_event_id), 1, 40)                               AS tm_event_id,
           TO_NUMBER(TRIM(s.game_id)      DEFAULT NULL ON CONVERSION ERROR)   AS tm_game_id,
           TRIM(s.event_minute)                                               AS minute_txt,
           CASE WHEN TRIM(s.event_minute) = '-1' THEN NULL
                ELSE etl_util_pkg.to_num(s.event_minute) END                  AS event_minute,
           TRIM(s.event_type)                                                 AS event_type_txt,
           CASE TRIM(s.event_type) WHEN 'Goals' THEN 'GOAL' WHEN 'Cards' THEN 'CARD'
                WHEN 'Substitutions' THEN 'SUBSTITUTION' WHEN 'Shootout' THEN 'SHOOTOUT' END AS event_type,
           SUBSTR(TRIM(s.description), 1, 200)                                AS description_raw,
           REGEXP_REPLACE(TRIM(s.description), '[[:space:]]+', ' ')           AS desc_norm,
           TO_NUMBER(TRIM(s.player_id)    DEFAULT NULL ON CONVERSION ERROR)   AS tm_player_id,
           TO_NUMBER(TRIM(s.player_in_id) DEFAULT NULL ON CONVERSION ERROR)   AS tm_player_in_id,
           m.match_id,
           (SELECT tm.team_id   FROM teams tm   WHERE tm.tm_club_id   = TO_NUMBER(TRIM(s.club_id)      DEFAULT NULL ON CONVERSION ERROR)) AS team_id,
           (SELECT p.player_id  FROM players p  WHERE p.tm_player_id  = TO_NUMBER(TRIM(s.player_id)    DEFAULT NULL ON CONVERSION ERROR)) AS player_id,
           (SELECT p2.player_id FROM players p2 WHERE p2.tm_player_id = TO_NUMBER(TRIM(s.player_in_id) DEFAULT NULL ON CONVERSION ERROR)) AS player_in_id
    FROM   stg_tm_events s
    LEFT   JOIN matches m ON m.tm_game_id = TO_NUMBER(TRIM(s.game_id) DEFAULT NULL ON CONVERSION ERROR)
  ) x
) t;
