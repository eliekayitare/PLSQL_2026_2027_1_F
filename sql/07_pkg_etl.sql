-- =====================================================================
--  07_pkg_etl.sql   (run as FOOTREF - Days 4-6)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  1. trg_log_card : every CARD event is copied into referee_card_log
--  2. pkg_etl      : moves the staging data into the core tables,
--                    converts text safely and logs every problem
--
--  Run order:  01_core_schema.sql -> 06_reference_data.sql -> this file
--  Then:       SET SERVEROUTPUT ON
--              EXEC pkg_etl.run_all;
--  run_all is safe to run again: rows that already exist are skipped.
--  Data problems are never deleted: each run ADDS its rows to
--  data_quality_log (script 23 tags them with the load run).
--  For the demo, use the checked entry point of script 23:
--              EXEC pkg_load.run_load(p_user_id => 1);
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. TRIGGER: one referee_card_log row for every card event
--    Statement-level on purpose: a row-level trigger cannot read
--    match_events during a multi-row insert (ORA-04091 mutating table).
--    This version runs once per INSERT statement and logs every card
--    that has no log row yet - works for one live card or 2,476 at once.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_log_card
AFTER INSERT ON match_events
DECLARE
    v_missing NUMBER;
BEGIN
    -- a card without a main referee cannot be analysed, so we refuse it
    SELECT COUNT(*) INTO v_missing
    FROM   match_events e
    WHERE  e.event_type = 'CARD'
    AND    NOT EXISTS (SELECT 1 FROM referee_card_log l WHERE l.event_id = e.event_id)
    AND    NOT EXISTS (SELECT 1 FROM referee_appointments ra
                       WHERE  ra.match_id = e.match_id AND ra.ref_role = 'MAIN');

    IF v_missing > 0 THEN
        RAISE_APPLICATION_ERROR(-20010,
            v_missing || ' card(s) belong to a match with no MAIN referee appointed.');
    END IF;

    INSERT INTO referee_card_log
        (event_id, match_id, referee_id, player_id, club_id, card_type,
         reason_code, card_minute, match_period, team_side)
    SELECT e.event_id,
           e.match_id,
           ra.referee_id,
           e.player_id,
           e.club_id,
           -- "Second yellow , Foul" / "Red card , Handball" / "3. Yellow card , Foul"
           CASE WHEN UPPER(e.description) LIKE '%SECOND YELLOW%' THEN 'SECOND_YELLOW'
                WHEN UPPER(e.description) LIKE '%RED CARD%'      THEN 'RED'
                ELSE 'YELLOW' END,
           -- reason = text after the comma, matched to card_reasons
           NVL(cr.reason_code, 'OTHER'),
           e.minute,
           CASE WHEN e.minute <= 45 THEN '1H'
                WHEN e.minute <= 90 THEN '2H'
                WHEN e.minute >  90 THEN 'ET' END,
           CASE WHEN e.club_id = m.home_club_id THEN 'HOME' ELSE 'AWAY' END
    FROM   match_events e
    JOIN   matches m               ON m.match_id  = e.match_id
    JOIN   referee_appointments ra ON ra.match_id = e.match_id AND ra.ref_role = 'MAIN'
    LEFT   JOIN card_reasons cr
           ON  INSTR(e.description, ',') > 0
           AND UPPER(cr.reason_name) = UPPER(TRIM(SUBSTR(e.description, INSTR(e.description, ',') + 1)))
    WHERE  e.event_type = 'CARD'
    AND    NOT EXISTS (SELECT 1 FROM referee_card_log l WHERE l.event_id = e.event_id);
END;
/


-- ---------------------------------------------------------------------
-- 2. PACKAGE SPEC
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_etl AS
    PROCEDURE run_all;                  -- everything below, in the right order

    PROCEDURE load_countries;
    PROCEDURE load_clubs;
    PROCEDURE load_stadiums;
    PROCEDURE apply_stadium_capacities; -- run again after Day 3 enrichment
    PROCEDURE load_referees;
    PROCEDURE apply_referee_countries;  -- run again after Day 3 enrichment
    PROCEDURE load_players;
    PROCEDURE load_matches;
    PROCEDURE load_appointments;
    PROCEDURE load_participation;
    PROCEDURE load_events;
    PROCEDURE compute_score_state;
END pkg_etl;
/


-- ---------------------------------------------------------------------
-- 3. PACKAGE BODY
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_etl AS

    -- print one progress line
    PROCEDURE say (p_step VARCHAR2, p_rows NUMBER) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(RPAD(p_step, 40, '.') || ' ' || p_rows || ' rows');
    END;


    -- 1. every country name we will need (clubs, players, referees)
    PROCEDURE load_countries IS
    BEGIN
        INSERT INTO countries (country_name)
        SELECT DISTINCT TRIM(cname)
        FROM  (SELECT country_name AS cname FROM stg_competitions
               UNION SELECT country_of_citizenship FROM stg_players
               UNION SELECT country_name FROM stg_club_country
               UNION SELECT country_name FROM stg_referee_country)
        WHERE  TRIM(cname) IS NOT NULL
        AND    NOT EXISTS (SELECT 1 FROM countries c WHERE c.country_name = TRIM(cname));

        say('countries', SQL%ROWCOUNT);
    END;


    -- 2. clubs from clubs.csv, then stub clubs for the ones missing
    PROCEDURE load_clubs IS
        v_country NUMBER;

        -- clubs that play in games.csv but are not in clubs.csv
        CURSOR c_missing IS
            SELECT g.club_id, MAX(g.club_name) AS club_name
            FROM  (SELECT home_club_id AS club_id, home_club_name AS club_name FROM stg_games
                   UNION ALL
                   SELECT away_club_id, away_club_name FROM stg_games) g
            WHERE  NOT EXISTS (SELECT 1 FROM clubs x WHERE x.club_id = TO_NUMBER(g.club_id))
            GROUP  BY g.club_id;
    BEGIN
        INSERT INTO clubs (club_id, club_name, country_id, is_stub)
        SELECT TO_NUMBER(c.club_id), TRIM(c.name), co.country_id, 'N'
        FROM   stg_clubs c
        LEFT   JOIN stg_competitions comp ON comp.competition_id = c.domestic_competition_id
        LEFT   JOIN countries co          ON co.country_name     = TRIM(comp.country_name)
        WHERE  NOT EXISTS (SELECT 1 FROM clubs x WHERE x.club_id = TO_NUMBER(c.club_id));

        say('clubs (from clubs.csv)', SQL%ROWCOUNT);

        FOR r IN c_missing LOOP
            -- country from our manual file (NULL if not filled yet)
            BEGIN
                SELECT co.country_id INTO v_country
                FROM   stg_club_country s
                JOIN   countries co ON co.country_name = TRIM(s.country_name)
                WHERE  s.club_id = r.club_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN v_country := NULL;
            END;

            INSERT INTO clubs (club_id, club_name, country_id, is_stub)
            VALUES (TO_NUMBER(r.club_id), r.club_name, v_country, 'Y');

            INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
            VALUES ('STG_GAMES', r.club_id, 'CLUB_NOT_IN_CLUBS_CSV',
                    r.club_name || CASE WHEN v_country IS NULL THEN ' (no country yet)' END,
                    'STUBBED');

            say('  stub club ' || r.club_name, 1);
        END LOOP;
    END;


    -- 3. stadiums used in games + each club's usual home stadium
    PROCEDURE load_stadiums IS
    BEGIN
        -- country = country of a club that played at home there (finals excluded)
        INSERT INTO stadiums (stadium_name, country_id)
        SELECT TRIM(g.stadium),
               MIN(CASE WHEN UPPER(g.round) <> 'FINAL' THEN cl.country_id END)
        FROM   stg_games g
        JOIN   clubs cl ON cl.club_id = TO_NUMBER(g.home_club_id)
        WHERE  g.stadium IS NOT NULL
        AND    NOT EXISTS (SELECT 1 FROM stadiums s WHERE s.stadium_name = TRIM(g.stadium))
        GROUP  BY TRIM(g.stadium);

        say('stadiums', SQL%ROWCOUNT);

        -- home stadium = where the club played most of its home games
        MERGE INTO clubs c
        USING (SELECT club_id, stadium_id
               FROM  (SELECT TO_NUMBER(g.home_club_id) AS club_id, s.stadium_id,
                             ROW_NUMBER() OVER (PARTITION BY g.home_club_id
                                                ORDER BY COUNT(*) DESC) AS rn
                      FROM   stg_games g
                      JOIN   stadiums s ON s.stadium_name = TRIM(g.stadium)
                      WHERE  UPPER(g.round) <> 'FINAL'
                      GROUP  BY g.home_club_id, s.stadium_id)
               WHERE  rn = 1) h
        ON (c.club_id = h.club_id)
        WHEN MATCHED THEN UPDATE SET c.home_stadium_id = h.stadium_id;

        say('clubs given a home stadium', SQL%ROWCOUNT);

        apply_stadium_capacities;
    END;


    -- capacity: our manual file first, otherwise clubs.csv seats
    PROCEDURE apply_stadium_capacities IS
    BEGIN
        MERGE INTO stadiums s
        USING (SELECT TRIM(stadium_name) AS sname,
                      MAX(TO_NUMBER(REPLACE(capacity, ',', '') DEFAULT NULL ON CONVERSION ERROR)) AS cap
               FROM   stg_stadium_capacity
               GROUP  BY TRIM(stadium_name)) x
        ON (s.stadium_name = x.sname)
        WHEN MATCHED THEN UPDATE SET s.capacity = x.cap WHERE x.cap > 0;

        say('capacities from manual file', SQL%ROWCOUNT);

        MERGE INTO stadiums s
        USING (SELECT TRIM(stadium_name) AS sname,
                      MAX(TO_NUMBER(stadium_seats DEFAULT NULL ON CONVERSION ERROR)) AS cap
               FROM   stg_clubs
               GROUP  BY TRIM(stadium_name)) x
        ON (s.stadium_name = x.sname)
        WHEN MATCHED THEN UPDATE SET s.capacity = x.cap WHERE s.capacity IS NULL AND x.cap > 0;

        say('capacities from clubs.csv', SQL%ROWCOUNT);
    END;


    -- 4. referees: one row per distinct name (aliases are mapped, not duplicated)
    PROCEDURE load_referees IS
    BEGIN
        INSERT INTO referees (full_name)
        SELECT DISTINCT TRIM(g.referee)
        FROM   stg_games g
        WHERE  g.referee IS NOT NULL
        AND    NOT EXISTS (SELECT 1 FROM referees r        WHERE r.full_name  = TRIM(g.referee))
        AND    NOT EXISTS (SELECT 1 FROM referee_aliases a WHERE a.alias_name = TRIM(g.referee));

        say('referees', SQL%ROWCOUNT);

        apply_referee_countries;
    END;


    -- nationality from our manual file; referees still without one are flagged
    PROCEDURE apply_referee_countries IS
    BEGIN
        load_countries;   -- new country names may come with the manual file

        MERGE INTO referees r
        USING (SELECT TRIM(s.referee_name) AS rname, MAX(co.country_id) AS country_id,
                      MAX(s.source_url) AS src
               FROM   stg_referee_country s
               JOIN   countries co ON co.country_name = TRIM(s.country_name)
               GROUP  BY TRIM(s.referee_name)) x
        ON (r.full_name = x.rname)
        WHEN MATCHED THEN UPDATE SET r.country_id = x.country_id, r.country_src = x.src;

        say('referee nationalities set', SQL%ROWCOUNT);

        -- flag (never delete): each run records who is still missing
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        SELECT 'REFEREES', full_name, 'REFEREE_NO_NATIONALITY',
               'Fill referee_country_template.csv', 'FLAGGED'
        FROM   referees
        WHERE  country_id IS NULL;

        say('referees still without nationality', SQL%ROWCOUNT);
    END;


    -- 5. players from players.csv, then stubs for every other id we meet
    PROCEDURE load_players IS
    BEGIN
        INSERT INTO players (player_id, full_name, position, country_id, date_of_birth, is_stub)
        SELECT TO_NUMBER(p.player_id), TRIM(p.name), SUBSTR(p.position, 1, 30), co.country_id,
               TO_DATE(SUBSTR(p.date_of_birth, 1, 10) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD'),
               'N'
        FROM   stg_players p
        LEFT   JOIN countries co ON co.country_name = TRIM(p.country_of_citizenship)
        WHERE  NOT EXISTS (SELECT 1 FROM players x WHERE x.player_id = TO_NUMBER(p.player_id));

        say('players (from players.csv)', SQL%ROWCOUNT);

        -- any player id in lineups or events that we do not know yet
        INSERT INTO players (player_id, full_name, is_stub)
        SELECT ids.pid, NVL(MAX(TRIM(l.player_name)), 'Unknown player ' || ids.pid), 'Y'
        FROM  (SELECT TO_NUMBER(player_id DEFAULT NULL ON CONVERSION ERROR) AS pid FROM stg_game_lineups
               UNION SELECT TO_NUMBER(player_id        DEFAULT NULL ON CONVERSION ERROR) FROM stg_game_events
               UNION SELECT TO_NUMBER(player_in_id     DEFAULT NULL ON CONVERSION ERROR) FROM stg_game_events
               UNION SELECT TO_NUMBER(player_assist_id DEFAULT NULL ON CONVERSION ERROR) FROM stg_game_events) ids
        LEFT   JOIN stg_game_lineups l
               ON TO_NUMBER(l.player_id DEFAULT NULL ON CONVERSION ERROR) = ids.pid
        WHERE  ids.pid IS NOT NULL
        AND    NOT EXISTS (SELECT 1 FROM players x WHERE x.player_id = ids.pid)
        GROUP  BY ids.pid;

        say('stub players (name from lineups)', SQL%ROWCOUNT);

        -- record (never delete): every player we only know from lineups
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        SELECT 'PLAYERS', player_id, 'PLAYER_NOT_IN_PLAYERS_CSV', full_name, 'STUBBED'
        FROM   players
        WHERE  is_stub = 'Y';
    END;


    -- 6. matches: stage from round_map, leg from the round text, final = neutral venue
    PROCEDURE load_matches IS
    BEGIN
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        SELECT 'STG_GAMES', g.game_id, 'UNMAPPED_ROUND', g.round, 'REJECTED'
        FROM   stg_games g
        WHERE  NOT EXISTS (SELECT 1 FROM round_map rm WHERE rm.raw_round = UPPER(TRIM(g.round)));

        INSERT INTO matches
            (match_id, season_id, stage_code, round_label, leg_no, match_date,
             home_club_id, away_club_id, stadium_id, attendance,
             home_goals, away_goals, is_neutral, status, source_url)
        SELECT TO_NUMBER(g.game_id),
               TO_NUMBER(g.season),
               rm.stage_code,
               TRIM(g.round),
               CASE WHEN UPPER(g.round) LIKE '%1ST LEG%' THEN 1
                    WHEN UPPER(g.round) LIKE '%2ND LEG%' THEN 2 END,
               TO_DATE(g.game_date, 'YYYY-MM-DD'),
               TO_NUMBER(g.home_club_id),
               TO_NUMBER(g.away_club_id),
               s.stadium_id,
               NULLIF(TO_NUMBER(g.attendance DEFAULT NULL ON CONVERSION ERROR), 0),
               TO_NUMBER(g.home_club_goals DEFAULT NULL ON CONVERSION ERROR),
               TO_NUMBER(g.away_club_goals DEFAULT NULL ON CONVERSION ERROR),
               CASE WHEN rm.stage_code = 'FINAL' THEN 'Y' ELSE 'N' END,
               CASE WHEN g.home_club_goals IS NOT NULL THEN 'PLAYED' ELSE 'SCHEDULED' END,
               g.url
        FROM   stg_games g
        JOIN   round_map rm ON rm.raw_round = UPPER(TRIM(g.round))
        LEFT   JOIN stadiums s ON s.stadium_name = TRIM(g.stadium)
        WHERE  NOT EXISTS (SELECT 1 FROM matches x WHERE x.match_id = TO_NUMBER(g.game_id));

        say('matches', SQL%ROWCOUNT);
    END;


    -- 7. main referee of every match (via the alias table when a name varies)
    PROCEDURE load_appointments IS
    BEGIN
        INSERT INTO referee_appointments (match_id, ref_role, referee_id)
        SELECT m.match_id, 'MAIN', COALESCE(a.referee_id, r.referee_id)
        FROM   stg_games g
        JOIN   matches m ON m.match_id = TO_NUMBER(g.game_id)
        LEFT   JOIN referee_aliases a ON a.alias_name = TRIM(g.referee)
        LEFT   JOIN referees r        ON r.full_name  = TRIM(g.referee)
        WHERE  COALESCE(a.referee_id, r.referee_id) IS NOT NULL
        AND    NOT EXISTS (SELECT 1 FROM referee_appointments x
                           WHERE  x.match_id = m.match_id AND x.ref_role = 'MAIN');

        say('main referee appointments', SQL%ROWCOUNT);
    END;


    -- 8. squads: lineups + minutes from appearances (NULL when the club is untracked)
    PROCEDURE load_participation IS
    BEGIN
        -- a lineup row whose club is not one of the two match clubs
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        SELECT 'STG_GAME_LINEUPS', l.game_lineups_id, 'CLUB_NOT_IN_MATCH',
               'game ' || l.game_id || ' club ' || l.club_id, 'REJECTED'
        FROM   stg_game_lineups l
        JOIN   matches m ON m.match_id = TO_NUMBER(l.game_id)
        WHERE  TO_NUMBER(l.club_id) NOT IN (m.home_club_id, m.away_club_id);

        INSERT INTO match_participation
            (match_id, player_id, club_id, lineup_role, position, shirt_number,
             is_captain, minutes_played, minutes_source)
        SELECT match_id, player_id, club_id, lineup_role, position, shirt_number,
               is_captain, minutes_played,
               CASE WHEN minutes_played IS NOT NULL THEN 'TM' END
        FROM  (SELECT TO_NUMBER(l.game_id)   AS match_id,
                      TO_NUMBER(l.player_id) AS player_id,
                      TO_NUMBER(l.club_id)   AS club_id,
                      CASE WHEN l.type = 'starting_lineup' THEN 'STARTER' ELSE 'BENCH' END AS lineup_role,
                      SUBSTR(l.position, 1, 30) AS position,
                      CASE WHEN TO_NUMBER(l.shirt_number DEFAULT NULL ON CONVERSION ERROR) BETWEEN 0 AND 99
                           THEN TO_NUMBER(l.shirt_number DEFAULT NULL ON CONVERSION ERROR) END AS shirt_number,
                      CASE WHEN l.team_captain = '1' THEN 'Y' ELSE 'N' END AS is_captain,
                      CASE WHEN TO_NUMBER(a.minutes_played DEFAULT NULL ON CONVERSION ERROR) BETWEEN 0 AND 130
                           THEN TO_NUMBER(a.minutes_played DEFAULT NULL ON CONVERSION ERROR) END AS minutes_played,
                      -- keep one row per player per match (the starter row first)
                      ROW_NUMBER() OVER (PARTITION BY l.game_id, l.player_id ORDER BY l.type) AS rn
               FROM   stg_game_lineups l
               JOIN   matches m ON m.match_id = TO_NUMBER(l.game_id)
               LEFT   JOIN stg_appearances a
                      ON a.game_id = l.game_id AND a.player_id = l.player_id
               WHERE  TO_NUMBER(l.club_id) IN (m.home_club_id, m.away_club_id)) src
        WHERE  rn = 1
        AND    NOT EXISTS (SELECT 1 FROM match_participation x
                           WHERE  x.match_id = src.match_id AND x.player_id = src.player_id);

        say('match participation', SQL%ROWCOUNT);
    END;


    -- 9. events (the trigger fills referee_card_log for every card)
    PROCEDURE load_events IS
    BEGIN
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        SELECT 'STG_GAME_EVENTS', e.game_event_id, 'CLUB_NOT_IN_MATCH',
               'game ' || e.game_id || ' club ' || e.club_id, 'REJECTED'
        FROM   stg_game_events e
        JOIN   matches m ON m.match_id = TO_NUMBER(e.game_id)
        WHERE  TO_NUMBER(e.club_id) NOT IN (m.home_club_id, m.away_club_id);

        -- minutes outside 0-130 (shootouts use -1 on purpose, so they are not logged)
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        SELECT 'STG_GAME_EVENTS', e.game_event_id, 'BAD_MINUTE',
               e.type || ' minute ' || e.minute || ' stored as NULL', 'REPAIRED'
        FROM   stg_game_events e
        WHERE  e.type <> 'Shootout'
        AND    NVL(TO_NUMBER(e.minute DEFAULT NULL ON CONVERSION ERROR), -1) NOT BETWEEN 0 AND 130;

        INSERT INTO match_events
            (source_key, match_id, club_id, player_id, event_type, minute, description, related_player_id)
        SELECT e.game_event_id,
               TO_NUMBER(e.game_id),
               TO_NUMBER(e.club_id),
               TO_NUMBER(e.player_id DEFAULT NULL ON CONVERSION ERROR),
               CASE e.type WHEN 'Cards'         THEN 'CARD'
                           WHEN 'Goals'         THEN 'GOAL'
                           WHEN 'Substitutions' THEN 'SUB'
                           WHEN 'Shootout'      THEN 'SHOOTOUT' END,
               CASE WHEN TO_NUMBER(e.minute DEFAULT NULL ON CONVERSION ERROR) BETWEEN 0 AND 130
                    THEN TO_NUMBER(e.minute DEFAULT NULL ON CONVERSION ERROR) END,
               SUBSTR(TRIM(e.description), 1, 300),
               CASE e.type WHEN 'Substitutions' THEN TO_NUMBER(e.player_in_id     DEFAULT NULL ON CONVERSION ERROR)
                           WHEN 'Goals'         THEN TO_NUMBER(e.player_assist_id DEFAULT NULL ON CONVERSION ERROR)
               END
        FROM   stg_game_events e
        JOIN   matches m ON m.match_id = TO_NUMBER(e.game_id)
        WHERE  e.type IN ('Cards', 'Goals', 'Substitutions', 'Shootout')
        AND    TO_NUMBER(e.club_id) IN (m.home_club_id, m.away_club_id)
        AND    NOT EXISTS (SELECT 1 FROM match_events x WHERE x.source_key = e.game_event_id);

        say('match events', SQL%ROWCOUNT);
    END;


    -- 10. score at the moment of each card (carded team goals minus opponent goals)
    --     The data decides how own goals are recorded: we try both rules and
    --     keep the one that rebuilds more final scores correctly.
    PROCEDURE compute_score_state IS
        v_rule_a  NUMBER;   -- goal counts for the club on the event
        v_rule_b  NUMBER;   -- own goal counts for the OTHER club
        v_played  NUMBER;
        v_flip    CHAR(1);
    BEGIN
        SELECT COUNT(*) INTO v_played FROM matches WHERE status = 'PLAYED';

        SELECT COUNT(*) INTO v_rule_a
        FROM   matches m
        WHERE  m.status = 'PLAYED'
        AND    m.home_goals = (SELECT COUNT(*) FROM match_events e
                               WHERE e.match_id = m.match_id AND e.event_type = 'GOAL'
                               AND   e.club_id = m.home_club_id)
        AND    m.away_goals = (SELECT COUNT(*) FROM match_events e
                               WHERE e.match_id = m.match_id AND e.event_type = 'GOAL'
                               AND   e.club_id = m.away_club_id);

        SELECT COUNT(*) INTO v_rule_b
        FROM   matches m
        WHERE  m.status = 'PLAYED'
        AND    m.home_goals = (SELECT COUNT(*) FROM match_events e
                               WHERE e.match_id = m.match_id AND e.event_type = 'GOAL'
                               AND ((e.club_id = m.home_club_id AND UPPER(e.description) NOT LIKE '%OWN-GOAL%')
                                 OR (e.club_id = m.away_club_id AND UPPER(e.description) LIKE '%OWN-GOAL%')))
        AND    m.away_goals = (SELECT COUNT(*) FROM match_events e
                               WHERE e.match_id = m.match_id AND e.event_type = 'GOAL'
                               AND ((e.club_id = m.away_club_id AND UPPER(e.description) NOT LIKE '%OWN-GOAL%')
                                 OR (e.club_id = m.home_club_id AND UPPER(e.description) LIKE '%OWN-GOAL%')));

        v_flip := CASE WHEN v_rule_b > v_rule_a THEN 'Y' ELSE 'N' END;

        DBMS_OUTPUT.PUT_LINE('Own-goal rule A (as recorded) rebuilds ' || v_rule_a || ' / ' || v_played || ' scores');
        DBMS_OUTPUT.PUT_LINE('Own-goal rule B (to opponent) rebuilds ' || v_rule_b || ' / ' || v_played || ' scores');
        DBMS_OUTPUT.PUT_LINE('Using rule ' || CASE v_flip WHEN 'Y' THEN 'B' ELSE 'A' END);

        UPDATE referee_card_log l
        SET    score_diff_at_card =
               (SELECT NVL(SUM(CASE WHEN (CASE WHEN v_flip = 'Y' AND UPPER(e.description) LIKE '%OWN-GOAL%'
                                               THEN CASE WHEN e.club_id = m.home_club_id
                                                         THEN m.away_club_id ELSE m.home_club_id END
                                               ELSE e.club_id END) = l.club_id
                                    THEN 1 ELSE -1 END), 0)
                FROM   match_events e
                JOIN   matches m ON m.match_id = e.match_id
                WHERE  e.match_id   = l.match_id
                AND    e.event_type = 'GOAL'
                AND    e.minute     < l.card_minute)
        WHERE  l.card_minute IS NOT NULL;

        say('cards given a score state', SQL%ROWCOUNT);
    END;


    -- run everything in order; on any error undo the whole load
    PROCEDURE run_all IS
        v_step VARCHAR2(40);
    BEGIN
        -- tell the rule triggers this is the historical load (rules apply to new work only)
        DBMS_APPLICATION_INFO.SET_CLIENT_INFO('ETL');

        -- data_quality_log is NOT emptied: problems of every run are kept

        v_step := 'countries';      load_countries;
        v_step := 'clubs';          load_clubs;
        v_step := 'stadiums';       load_stadiums;
        v_step := 'referees';       load_referees;
        v_step := 'players';        load_players;
        v_step := 'matches';        load_matches;
        v_step := 'appointments';   load_appointments;
        v_step := 'participation';  load_participation;
        v_step := 'events';         load_events;
        v_step := 'score state';    compute_score_state;

        COMMIT;
        DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);
        DBMS_OUTPUT.PUT_LINE('LOAD COMPLETE');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);
            DBMS_OUTPUT.PUT_LINE('LOAD FAILED at step: ' || v_step);
            RAISE;
    END;

END pkg_etl;
/

-- compile check: both lines should say VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('PKG_ETL', 'TRG_LOG_CARD')
ORDER  BY object_type;
