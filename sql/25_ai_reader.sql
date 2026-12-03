-- =====================================================================
--  25_ai_reader.sql
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  The read-only user for the local AI ("Ask the data" page).
--    AI_READER can only log in and SELECT from the v_ai_* views.
--    No tables, no packages, no INSERT / UPDATE / DELETE.
--
--  THIS FILE HAS 3 PARTS, RUN WITH 3 DIFFERENT CONNECTIONS:
--    PART 1  as SYSTEM  (SYSTEM_XEPDB1)  - create the user
--    PART 2  as FOOTREF                  - the views + the grants
--    PART 3  as AI_READER                - proof that it is read-only
--  Select a part and press F5 (Run Script).
-- =====================================================================


-- =====================================================================
-- PART 1 - run as SYSTEM
-- =====================================================================
BEGIN
    EXECUTE IMMEDIATE 'DROP USER ai_reader CASCADE';
EXCEPTION
    WHEN OTHERS THEN NULL;   -- first run: the user does not exist yet
END;
/

CREATE USER ai_reader IDENTIFIED BY "AiReader2026";

-- the ONLY system privilege: to log in
GRANT CREATE SESSION TO ai_reader;



-- =====================================================================
-- PART 2 - run as FOOTREF
--   Simple, flat views with clear column names: easy for the AI
--   to understand, and they hide every internal id and table.
-- =====================================================================

-- every match, with names instead of ids
CREATE OR REPLACE VIEW v_ai_matches AS
SELECT m.match_id,
       s.season_label                AS season,
       st.stage_name                 AS stage,
       m.match_date,
       h.club_name                   AS home_club,
       a.club_name                   AS away_club,
       m.home_goals,
       m.away_goals,
       m.attendance,
       sd.stadium_name               AS stadium,
       r.full_name                   AS referee,
       m.status,
       (SELECT COUNT(*) FROM referee_card_log l WHERE l.match_id = m.match_id) AS cards
FROM   matches m
JOIN   seasons s   ON s.season_id   = m.season_id
JOIN   stages st   ON st.stage_code = m.stage_code
JOIN   clubs h     ON h.club_id     = m.home_club_id
JOIN   clubs a     ON a.club_id     = m.away_club_id
LEFT   JOIN stadiums sd ON sd.stadium_id = m.stadium_id
LEFT   JOIN referee_appointments ra ON ra.match_id = m.match_id AND ra.ref_role = 'MAIN'
LEFT   JOIN referees r ON r.referee_id = ra.referee_id;


-- every card: who showed it, to whom, when and why
CREATE OR REPLACE VIEW v_ai_cards AS
SELECT s.season_label                AS season,
       st.stage_name                 AS stage,
       m.match_date,
       h.club_name                   AS home_club,
       a.club_name                   AS away_club,
       r.full_name                   AS referee,
       rc.country_name               AS referee_country,
       p.full_name                   AS player,
       c.club_name                   AS club,
       l.card_type,
       cr.reason_name                AS reason,
       cr.reason_group,
       l.card_minute                 AS minute,
       l.team_side
FROM   referee_card_log l
JOIN   matches m       ON m.match_id     = l.match_id
JOIN   seasons s       ON s.season_id    = m.season_id
JOIN   stages st       ON st.stage_code  = m.stage_code
JOIN   clubs h         ON h.club_id      = m.home_club_id
JOIN   clubs a         ON a.club_id      = m.away_club_id
JOIN   referees r      ON r.referee_id   = l.referee_id
LEFT   JOIN countries rc ON rc.country_id = r.country_id
LEFT   JOIN players p    ON p.player_id   = l.player_id
JOIN   clubs c         ON c.club_id      = l.club_id
JOIN   card_reasons cr ON cr.reason_code = l.reason_code;


-- how strict each referee is
-- only referees with enough matches (10+), so one heated game is not "strict"
CREATE OR REPLACE VIEW v_ai_referee_stats AS
SELECT referee, referee_country, matches, cards_per_match,
       league_cards_per_match, sendoffs, strictness_rank
FROM   v_referee_strictness
WHERE  enough_matches = 'Y';


-- each club's discipline per season
CREATE OR REPLACE VIEW v_ai_club_discipline AS
SELECT c.club_name, s.season_label AS season, d.matches, d.cards, d.sendoffs,
       d.cards_per_match, d.season_rank AS rank_most_cards
FROM   v_club_discipline d
JOIN   clubs c   ON c.club_id   = d.club_id
JOIN   seasons s ON s.season_id = d.season_id;


-- each player's discipline
CREATE OR REPLACE VIEW v_ai_player_discipline AS
SELECT player, position, appearances, cards, sendoffs, cards_per90
FROM   v_player_discipline;


-- referee x club card history (statistical flag, not proof)
CREATE OR REPLACE VIEW v_ai_referee_club_bias AS
SELECT referee, club_name, matches_together, observed_cards, expected_cards, bias_flag
FROM   v_referee_club_bias;


-- upcoming matches and the predicted number of cards
CREATE OR REPLACE VIEW v_ai_upcoming AS
SELECT m.match_id,
       m.match_date,
       h.club_name                   AS home_club,
       a.club_name                   AS away_club,
       r.full_name                   AS referee,
       CASE WHEN ra.referee_id IS NOT NULL
            THEN pkg_referee_analysis.predict_match_cards(ra.referee_id, m.match_id)
       END                           AS predicted_cards
FROM   matches m
JOIN   clubs h ON h.club_id = m.home_club_id
JOIN   clubs a ON a.club_id = m.away_club_id
LEFT   JOIN referee_appointments ra ON ra.match_id = m.match_id AND ra.ref_role = 'MAIN'
LEFT   JOIN referees r ON r.referee_id = ra.referee_id
WHERE  m.status = 'SCHEDULED';


-- the grants: SELECT on the v_ai_ views, nothing else
GRANT SELECT ON v_ai_matches           TO ai_reader;
GRANT SELECT ON v_ai_cards             TO ai_reader;
GRANT SELECT ON v_ai_referee_stats     TO ai_reader;
GRANT SELECT ON v_ai_club_discipline   TO ai_reader;
GRANT SELECT ON v_ai_player_discipline TO ai_reader;
GRANT SELECT ON v_ai_referee_club_bias TO ai_reader;
GRANT SELECT ON v_ai_upcoming          TO ai_reader;

-- check: 7 views, all VALID, and what AI_READER may do
SELECT object_name, status FROM user_objects
WHERE  object_name LIKE 'V\_AI\_%' ESCAPE '\' ORDER BY object_name;

SELECT grantee, table_name, privilege FROM user_tab_privs
WHERE  grantee = 'AI_READER' ORDER BY table_name;



-- =====================================================================
-- PART 3 - run as AI_READER  (new connection: user AI_READER,
--          password AiReader2026, service XEPDB1)
--   This is the proof for the demo video.
-- =====================================================================

-- who am I, and what may I do?
SELECT USER FROM dual;
SELECT * FROM session_privs;
SELECT table_name, privilege FROM user_tab_privs ORDER BY table_name;

-- allowed: read a v_ai_ view
SELECT season, home_club, away_club, home_goals, away_goals, referee, cards
FROM   footref.v_ai_matches
WHERE  status = 'PLAYED'
ORDER  BY match_date DESC
FETCH  FIRST 3 ROWS ONLY;

-- refused: a real table  -> ORA-00942 table or view does not exist
SELECT COUNT(*) FROM footref.matches;

-- refused: changing data  -> ORA-01031 insufficient privileges
DELETE FROM footref.v_ai_matches;
