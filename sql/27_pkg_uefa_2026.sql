-- =====================================================================
--  27_pkg_uefa_2026.sql   (run as FOOTREF - after 26)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  SECOND DATA SOURCE: the current season, 2026/27 (Matchdays 1-5).
--  The Kaggle Transfermarkt dataset stopped updating on 6 July 2026,
--  so the 90 league-phase matches played since September come from:
--    - a live sports-data feed: scores and every card (player, minute)
--    - UEFA.com "Who is the referee?": the official referee of each match
--  Three CSV files (one source link per match):
--    uefa_2026_clubs.csv    36 clubs  (name, match key, country)
--    uefa_2026_matches.csv  90 matches (date, score, crowd, referee)
--    uefa_2026_cards.csv    324 cards (club, person, minute, type, staff?)
--
--  HOW TO USE
--    1. run this file (creates the staging tables and pkg_uefa),
--       then run 23_pkg_load.sql again (run_load now calls pkg_uefa)
--    2. SQL Developer: right-click each STG_UEFA_ table > Import Data
--       (file encoding UTF-8, header row = yes)
--    3. EXEC pkg_load.run_load(p_user_id => 1);   -- loads BOTH sources
--       (or alone: EXEC pkg_uefa.run;)
--
--  WHAT pkg_uefa DOES (every decision goes to DATA_QUALITY_LOG)
--    clubs    matched by a key word (e.g. 'BARCELONA'); new clubs added
--    referees matched by name, spelling variant or surname + country;
--             new referees added with their nationality
--    players  matched by name; unknown names added as stub players
--    matches  season 2026, league phase, status PLAYED  (+ MAIN referee)
--    cards    loaded match by match in date order, so trg_card_discipline
--             counts yellow cards correctly and creates the real
--             suspensions of this season; cards shown to coaches are
--             kept in staging but not counted (FLAGGED)
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED


-- ---------------------------------------------------------------------
-- 1. STAGING TABLES (created only if missing, so imported rows survive
--    a re-run of this file). All text, like the other staging tables.
-- ---------------------------------------------------------------------
DECLARE
    PROCEDURE create_if_missing (p_table VARCHAR2, p_ddl VARCHAR2) IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = p_table;
        IF v_n = 0 THEN
            EXECUTE IMMEDIATE p_ddl;
            DBMS_OUTPUT.PUT_LINE(p_table || ' created');
        ELSE
            DBMS_OUTPUT.PUT_LINE(p_table || ' already exists (rows kept)');
        END IF;
    END;
BEGIN
    create_if_missing('STG_UEFA_CLUBS',
        'CREATE TABLE stg_uefa_clubs (club_name VARCHAR2(60), uefa_name VARCHAR2(60),
            match_key VARCHAR2(30), country_name VARCHAR2(60), country_alt VARCHAR2(60))');

    create_if_missing('STG_UEFA_MATCHES',
        'CREATE TABLE stg_uefa_matches (source_id VARCHAR2(20), matchday VARCHAR2(2),
            match_date VARCHAR2(10), home_club VARCHAR2(60), away_club VARCHAR2(60),
            home_goals VARCHAR2(3), away_goals VARCHAR2(3), attendance VARCHAR2(10),
            referee VARCHAR2(60), referee_country VARCHAR2(60), referee_country_alt VARCHAR2(60),
            source_url VARCHAR2(300))');

    create_if_missing('STG_UEFA_CARDS',
        'CREATE TABLE stg_uefa_cards (source_id VARCHAR2(20), club_name VARCHAR2(60),
            person_name VARCHAR2(100), minute VARCHAR2(5), card_type VARCHAR2(13),
            is_staff VARCHAR2(1))');
END;
/


-- ---------------------------------------------------------------------
-- 2. MAPPING TABLES: which of our ids each source name became
--    (kept, so a re-load gives the same ids and can be checked)
-- ---------------------------------------------------------------------
DECLARE
    v_n      NUMBER;
    v_start  NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'UEFA_CLUB_MAP';
    IF v_n = 0 THEN
        EXECUTE IMMEDIATE 'CREATE TABLE uefa_club_map (
            club_name  VARCHAR2(60) NOT NULL,
            club_id    NUMBER       NOT NULL,
            how        VARCHAR2(7)  NOT NULL,
            CONSTRAINT pk_uefa_club_map      PRIMARY KEY (club_name),
            CONSTRAINT fk_uefa_club_map_club FOREIGN KEY (club_id) REFERENCES clubs (club_id),
            CONSTRAINT ck_uefa_club_map_how  CHECK (how IN (''MATCHED'', ''NEW'')))';
    END IF;

    SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'UEFA_PLAYER_MAP';
    IF v_n = 0 THEN
        EXECUTE IMMEDIATE 'CREATE TABLE uefa_player_map (
            person_name  VARCHAR2(100) NOT NULL,
            club_name    VARCHAR2(60)  NOT NULL,
            player_id    NUMBER        NOT NULL,
            how          VARCHAR2(7)   NOT NULL,
            CONSTRAINT pk_uefa_player_map        PRIMARY KEY (person_name, club_name),
            CONSTRAINT fk_uefa_player_map_player FOREIGN KEY (player_id) REFERENCES players (player_id),
            CONSTRAINT ck_uefa_player_map_how    CHECK (how IN (''MATCHED'', ''NEW'')))';
    END IF;

    -- ids for clubs and players new in 2026/27: above every id we already have
    -- (Transfermarkt ids are far below 990000000)
    SELECT COUNT(*) INTO v_n FROM user_sequences WHERE sequence_name = 'SEQ_UEFA_NEW_ID';
    IF v_n = 0 THEN
        SELECT GREATEST(990000000, NVL(MAX(id), 0) + 1) INTO v_start
        FROM  (SELECT MAX(club_id) AS id FROM clubs UNION ALL SELECT MAX(player_id) FROM players);
        EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_uefa_new_id START WITH ' || v_start || ' NOCACHE';
    END IF;
END;
/

-- the new season (season_id = start year, like the others)
INSERT INTO seasons (season_id, season_label, format)
SELECT 2026, '2026/27', 'LEAGUE_PHASE' FROM dual
WHERE  NOT EXISTS (SELECT 1 FROM seasons WHERE season_id = 2026);
COMMIT;


-- ---------------------------------------------------------------------
-- 3. PACKAGE SPEC
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_uefa AS

    -- helpers (public because SQL statements use them)
    FUNCTION plain   (p_text VARCHAR2) RETURN VARCHAR2;   -- 'Fenerbahçe' -> 'FENERBAHCE'
    FUNCTION surname (p_name VARCHAR2) RETURN VARCHAR2;   -- 'Halil Umut Meler' -> 'MELER'

    -- load the 2026/27 files; returns the number of staging rows read
    -- (called by pkg_load.run_load; does not commit)
    FUNCTION load_2026 RETURN NUMBER;

    -- the same, on its own, with a short report and a commit
    PROCEDURE run;

END pkg_uefa;
/


-- ---------------------------------------------------------------------
-- 4. PACKAGE BODY
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_uefa AS

    c_season CONSTANT NUMBER := 2026;

    -- text without accents, in capitals: 'Fenerbahçe' -> 'FENERBAHCE'
    FUNCTION plain (p_text VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN UPPER(TRIM(CONVERT(p_text, 'US7ASCII')));
    END;

    -- last word of a name: 'Halil Umut Meler' -> 'MELER'
    FUNCTION surname (p_name VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN pkg_uefa.plain(REGEXP_SUBSTR(TRIM(p_name), '[^ ]+$'));
    END;

    PROCEDURE log_issue (p_table VARCHAR2, p_key VARCHAR2, p_type VARCHAR2,
                         p_details VARCHAR2, p_action VARCHAR2) IS
    BEGIN
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        VALUES (p_table, SUBSTR(p_key, 1, 60), p_type, SUBSTR(p_details, 1, 400), p_action);
    END;


    -- country by name (or its other spelling); added when we do not know it yet
    FUNCTION find_country (p_name VARCHAR2, p_alt VARCHAR2) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT MIN(country_id) INTO v_id FROM countries
        WHERE  pkg_uefa.plain(country_name) IN (pkg_uefa.plain(p_name), pkg_uefa.plain(NVL(p_alt, p_name)));

        IF v_id IS NULL AND p_name IS NOT NULL THEN
            INSERT INTO countries (country_name) VALUES (TRIM(p_name))
            RETURNING country_id INTO v_id;
            log_issue('STG_UEFA', p_name, 'NEW_COUNTRY', 'country added', 'REPAIRED');
        END IF;
        RETURN v_id;
    END;


    -- 1. clubs: key word match, the club with most matches wins a tie
    PROCEDURE map_clubs IS
        v_id      NUMBER;
        v_country NUMBER;
    BEGIN
        FOR c IN (SELECT * FROM stg_uefa_clubs s
                  WHERE  NOT EXISTS (SELECT 1 FROM uefa_club_map m WHERE m.club_name = s.club_name)) LOOP
            BEGIN
                SELECT club_id INTO v_id
                FROM  (SELECT cl.club_id
                       FROM   clubs cl
                       WHERE  pkg_uefa.plain(cl.club_name) LIKE '%' || c.match_key || '%'
                       ORDER  BY (SELECT COUNT(*) FROM matches m
                                  WHERE  cl.club_id IN (m.home_club_id, m.away_club_id)) DESC,
                                 cl.club_id)
                WHERE  ROWNUM = 1;

                INSERT INTO uefa_club_map VALUES (c.club_name, v_id, 'MATCHED');
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    -- a club new to the competition
                    v_id      := seq_uefa_new_id.NEXTVAL;
                    v_country := find_country(c.country_name, c.country_alt);
                    INSERT INTO clubs (club_id, club_name, country_id, is_stub)
                    VALUES (v_id, c.club_name, v_country, 'Y');
                    INSERT INTO uefa_club_map VALUES (c.club_name, v_id, 'NEW');
                    log_issue('STG_UEFA_CLUBS', c.club_name, 'NEW_CLUB_2026',
                              'new in the competition, country ' || c.country_name, 'STUBBED');
            END;
        END LOOP;
    END;


    -- 2. referee by name, spelling variant, then surname + nationality
    FUNCTION find_referee (p_name VARCHAR2, p_country NUMBER) RETURN NUMBER IS
        v_id NUMBER;
        v_n  NUMBER;
    BEGIN
        SELECT MIN(referee_id) INTO v_id
        FROM  (SELECT referee_id FROM referees WHERE pkg_uefa.plain(full_name) = pkg_uefa.plain(p_name)
               UNION
               SELECT referee_id FROM referee_aliases WHERE pkg_uefa.plain(alias_name) = pkg_uefa.plain(p_name));
        IF v_id IS NOT NULL THEN
            RETURN v_id;
        END IF;

        -- 'Vasilios Fotias' and 'Vassilis Fotias' are the same Greek referee
        SELECT COUNT(*), MIN(referee_id) INTO v_n, v_id
        FROM   referees
        WHERE  pkg_uefa.surname(full_name) = pkg_uefa.surname(p_name)
        AND    (country_id = p_country OR country_id IS NULL);

        IF v_n = 1 THEN
            INSERT INTO referee_aliases (alias_name, referee_id)
            SELECT TRIM(p_name), v_id FROM dual
            WHERE  NOT EXISTS (SELECT 1 FROM referee_aliases WHERE alias_name = TRIM(p_name));
            log_issue('STG_UEFA_MATCHES', p_name, 'REFEREE_SPELLING',
                      'matched to referee ' || v_id || ' by surname + country', 'REPAIRED');
            RETURN v_id;
        END IF;

        -- a referee who never did a Champions League match in our data
        INSERT INTO referees (full_name, country_id, country_src)
        VALUES (TRIM(p_name), p_country, 'UEFA.com referee appointments 2026/27')
        RETURNING referee_id INTO v_id;
        log_issue('STG_UEFA_MATCHES', p_name, 'NEW_REFEREE_2026', 'referee added', 'STUBBED');
        RETURN v_id;
    END;


    -- 3. players: same name, accents ignored (one INSERT for all of them);
    --    namesakes: the one who played most recently. The rest become stubs.
    PROCEDURE map_players IS
        v_id NUMBER;
    BEGIN
        INSERT INTO uefa_player_map (person_name, club_name, player_id, how)
        SELECT person_name, club_name, player_id, 'MATCHED'
        FROM  (SELECT s.person_name, s.club_name, p.player_id,
                      ROW_NUMBER() OVER (PARTITION BY s.person_name, s.club_name
                                         ORDER BY lp.last_played DESC NULLS LAST, p.player_id) AS rn
               FROM  (SELECT DISTINCT TRIM(person_name) AS person_name, club_name
                      FROM   stg_uefa_cards WHERE is_staff = 'N') s
               JOIN   players p
                      ON UPPER(TRIM(CONVERT(p.full_name, 'US7ASCII')))
                       = UPPER(TRIM(CONVERT(s.person_name, 'US7ASCII')))
               LEFT JOIN (SELECT mp.player_id, MAX(m.match_date) AS last_played
                          FROM   match_participation mp JOIN matches m ON m.match_id = mp.match_id
                          GROUP  BY mp.player_id) lp ON lp.player_id = p.player_id
               WHERE  NOT EXISTS (SELECT 1 FROM uefa_player_map x
                                  WHERE  x.person_name = s.person_name AND x.club_name = s.club_name))
        WHERE  rn = 1;

        FOR p IN (SELECT DISTINCT TRIM(c.person_name) AS person_name, c.club_name
                  FROM   stg_uefa_cards c
                  WHERE  c.is_staff = 'N'
                  AND    NOT EXISTS (SELECT 1 FROM uefa_player_map m
                                     WHERE  m.person_name = TRIM(c.person_name)
                                     AND    m.club_name   = c.club_name)) LOOP
            v_id := seq_uefa_new_id.NEXTVAL;
            INSERT INTO players (player_id, full_name, is_stub) VALUES (v_id, p.person_name, 'Y');
            INSERT INTO uefa_player_map VALUES (p.person_name, p.club_name, v_id, 'NEW');
            log_issue('STG_UEFA_CARDS', p.person_name, 'PLAYER_NEW_2026',
                      p.club_name || ': not in players.csv', 'STUBBED');
        END LOOP;
    END;


    -- 4. matches + their MAIN referee (historical load: rule triggers stay quiet)
    PROCEDURE load_matches IS
        v_ref NUMBER;
    BEGIN
        DBMS_APPLICATION_INFO.SET_CLIENT_INFO('ETL');

        INSERT INTO matches
            (match_id, season_id, stage_code, round_label, match_date, home_club_id, away_club_id,
             stadium_id, attendance, home_goals, away_goals, is_neutral, status, source_url)
        SELECT TO_NUMBER(s.source_id), c_season, 'LEAGUE',
               'League phase - Matchday ' || s.matchday,
               TO_DATE(s.match_date, 'YYYY-MM-DD'),
               h.club_id, a.club_id,
               hc.home_stadium_id,                                      -- played at home
               TO_NUMBER(s.attendance DEFAULT NULL ON CONVERSION ERROR),
               TO_NUMBER(s.home_goals), TO_NUMBER(s.away_goals),
               'N', 'PLAYED', s.source_url
        FROM   stg_uefa_matches s
        JOIN   uefa_club_map h ON h.club_name = s.home_club
        JOIN   uefa_club_map a ON a.club_name = s.away_club
        JOIN   clubs hc        ON hc.club_id  = h.club_id
        WHERE  NOT EXISTS (SELECT 1 FROM matches x WHERE x.match_id = TO_NUMBER(s.source_id));

        FOR s IN (SELECT * FROM stg_uefa_matches m
                  WHERE  NOT EXISTS (SELECT 1 FROM referee_appointments ra
                                     WHERE  ra.match_id = TO_NUMBER(m.source_id)
                                     AND    ra.ref_role = 'MAIN')) LOOP
            v_ref := find_referee(s.referee, find_country(s.referee_country, s.referee_country_alt));
            INSERT INTO referee_appointments (match_id, ref_role, referee_id)
            VALUES (TO_NUMBER(s.source_id), 'MAIN', v_ref);
        END LOOP;

        DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);
    END;


    -- 5. cards, ONE MATCH AT A TIME in date order, as NEW data:
    --    trg_log_card fills the card log, trg_card_discipline counts this
    --    season's yellows and creates suspensions and alerts
    PROCEDURE load_cards IS
        v_new NUMBER;
    BEGIN
        DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);

        FOR m IN (SELECT TO_NUMBER(source_id) AS match_id, source_id
                  FROM   stg_uefa_matches
                  ORDER  BY match_date, TO_NUMBER(source_id)) LOOP

            SELECT COUNT(*) INTO v_new FROM match_events
            WHERE  match_id = m.match_id AND event_type = 'CARD';

            IF v_new = 0 THEN
                -- cards are (re)loaded: remove what earlier loads derived from them
                DELETE FROM alerts
                WHERE  match_id = m.match_id AND alert_type IN ('SUSPENSION', 'SUSPENSION_RISK');
                DELETE FROM player_suspensions WHERE source_match_id = m.match_id;

                INSERT INTO match_events
                    (source_key, match_id, club_id, player_id, event_type, minute, description)
                SELECT 'U' || c.source_id || '-'
                           || ROW_NUMBER() OVER (ORDER BY TO_NUMBER(c.minute), c.person_name),
                       m.match_id,
                       cm.club_id,
                       pm.player_id,
                       'CARD',
                       LEAST(TO_NUMBER(c.minute), 130),
                       CASE c.card_type WHEN 'YELLOW'        THEN 'Yellow card'
                                        WHEN 'SECOND_YELLOW' THEN 'Second yellow'
                                        ELSE 'Red card' END || ' , Not stated'
                FROM   stg_uefa_cards c
                JOIN   uefa_club_map cm   ON cm.club_name   = c.club_name
                JOIN   uefa_player_map pm ON pm.person_name = TRIM(c.person_name)
                                         AND pm.club_name   = c.club_name
                WHERE  c.source_id = m.source_id
                AND    c.is_staff  = 'N';
            END IF;
        END LOOP;

        -- cards shown to coaches: kept in staging, not counted as player cards
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        SELECT 'STG_UEFA_CARDS', source_id, 'STAFF_CARD',
               person_name || ' (' || club_name || '), minute ' || minute, 'FLAGGED'
        FROM   stg_uefa_cards
        WHERE  is_staff = 'Y';
    END;


    -- 6. a ban is SERVED once the club has played its next match
    PROCEDURE serve_past_bans IS
    BEGIN
        UPDATE player_suspensions s
        SET    status = 'SERVED',
               served_match_id =
                   (SELECT MIN(m.match_id) KEEP (DENSE_RANK FIRST ORDER BY m.match_date)
                    FROM   matches m
                    WHERE  m.status = 'PLAYED'
                    AND    s.club_id IN (m.home_club_id, m.away_club_id)
                    AND    m.match_date > s.source_match_date)
        WHERE  s.status = 'ACTIVE'
        AND    s.season_id = c_season
        AND    EXISTS (SELECT 1 FROM matches m
                       WHERE  m.status = 'PLAYED'
                       AND    s.club_id IN (m.home_club_id, m.away_club_id)
                       AND    m.match_date > s.source_match_date);
    END;


    FUNCTION load_2026 RETURN NUMBER IS
        v_read NUMBER;
    BEGIN
        SELECT (SELECT COUNT(*) FROM stg_uefa_clubs)
             + (SELECT COUNT(*) FROM stg_uefa_matches)
             + (SELECT COUNT(*) FROM stg_uefa_cards)
        INTO   v_read FROM dual;

        IF v_read > 0 THEN
            map_clubs;
            map_players;
            load_matches;
            load_cards;
            serve_past_bans;
        END IF;
        RETURN v_read;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_APPLICATION_INFO.SET_CLIENT_INFO(NULL);
            RAISE;
    END;


    PROCEDURE run IS
        v_read NUMBER;
    BEGIN
        v_read := load_2026;
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('2026/27 staging rows read ..... ' || v_read);
        FOR r IN (SELECT how, COUNT(*) AS n FROM uefa_club_map GROUP BY how) LOOP
            DBMS_OUTPUT.PUT_LINE('  clubs ' || RPAD(r.how, 8) || r.n);
        END LOOP;
        FOR r IN (SELECT how, COUNT(*) AS n FROM uefa_player_map GROUP BY how) LOOP
            DBMS_OUTPUT.PUT_LINE('  players ' || RPAD(r.how, 6) || r.n);
        END LOOP;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END;

END pkg_uefa;
/


-- ---------------------------------------------------------------------
-- 5. CHECKS (run these after the import + the load)
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('PKG_UEFA', 'UEFA_CLUB_MAP', 'UEFA_PLAYER_MAP', 'SEQ_UEFA_NEW_ID')
ORDER  BY object_type, object_name;

-- staging row counts: should be 36 / 90 / 324 after the import
SELECT 'stg_uefa_clubs' AS tbl, COUNT(*) AS n FROM stg_uefa_clubs
UNION ALL SELECT 'stg_uefa_matches', COUNT(*) FROM stg_uefa_matches
UNION ALL SELECT 'stg_uefa_cards',   COUNT(*) FROM stg_uefa_cards;

-- CHECK ONCE BY EYE: every source club -> the club it became
SELECT m.club_name AS source_name, c.club_name AS our_club, m.club_id, m.how
FROM   uefa_club_map m JOIN clubs c ON c.club_id = m.club_id
ORDER  BY m.how, m.club_name;

-- the season so far: matches and cards per matchday
SELECT m.round_label, COUNT(DISTINCT m.match_id) AS matches, COUNT(l.card_id) AS cards
FROM   matches m LEFT JOIN referee_card_log l ON l.match_id = m.match_id
WHERE  m.season_id = 2026 AND m.status = 'PLAYED'
GROUP  BY m.round_label ORDER BY m.round_label;

-- real suspension watch for Matchday 6: active bans and players one yellow away
SELECT p.full_name, c.club_name, s.reason, s.status
FROM   player_suspensions s
JOIN   players p ON p.player_id = s.player_id
JOIN   clubs c   ON c.club_id   = s.club_id
WHERE  s.season_id = 2026
ORDER  BY s.status, c.club_name;
