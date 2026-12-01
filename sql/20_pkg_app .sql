-- =====================================================================
--  20_pkg_app.sql   (run as FOOTREF - after 19)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  OPTION B - "a PL/SQL package with one procedure for each user action,
--  run in SQL Developer, that prints clear results with DBMS_OUTPUT".
--
--  Every procedure starts with pkg_security.require_role(...), so the
--  role is checked whether it is called from SQL Developer or a website.
--  A club analyst only ever sees his own club.
--
--  WHO CAN DO WHAT
--  everyone ........ help, results, upcoming_matches, top_referees, top_carded_players
--  LEAGUE_ADMIN .... add_user, set_user_active, schedule_match, add_to_squad,
--                    record_card, record_result, show_history, load_report, my_alerts
--  REF_MANAGER ..... add_referee, suggest_referees, check_referee, appoint,
--                    referee_report, bias_review, my_alerts
--  CLUB_ANALYST .... my_club_summary, my_suspension_watch, my_club_referees, my_alerts
--
--  Error codes: -20120 not found   -20121 wrong input   (-201xx access: pkg_security)
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED


-- ---------------------------------------------------------------------
-- 1. SPEC
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_app AS

    e_not_found  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_found, -20120);
    e_bad_input  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_bad_input, -20121);

    -- everyone
    PROCEDURE help;
    PROCEDURE results            (p_season NUMBER DEFAULT 2025, p_rows NUMBER DEFAULT 15);
    PROCEDURE upcoming_matches;
    PROCEDURE top_referees       (p_rows NUMBER DEFAULT 10);
    PROCEDURE top_carded_players (p_rows NUMBER DEFAULT 10);

    -- league admin
    PROCEDURE add_user        (p_username VARCHAR2, p_full_name VARCHAR2,
                               p_role VARCHAR2, p_club VARCHAR2 DEFAULT NULL);
    PROCEDURE set_user_active (p_username VARCHAR2, p_active VARCHAR2);
    PROCEDURE schedule_match  (p_home VARCHAR2, p_away VARCHAR2, p_date DATE,
                               p_stage VARCHAR2 DEFAULT 'LEAGUE');
    PROCEDURE add_to_squad    (p_match_id NUMBER, p_player_id NUMBER,
                               p_starter VARCHAR2 DEFAULT 'Y');
    PROCEDURE record_card     (p_match_id NUMBER, p_player_id NUMBER, p_minute NUMBER,
                               p_card VARCHAR2 DEFAULT 'YELLOW', p_reason VARCHAR2 DEFAULT 'Foul');
    PROCEDURE record_result   (p_match_id NUMBER, p_home_goals NUMBER, p_away_goals NUMBER,
                               p_attendance NUMBER DEFAULT NULL);
    PROCEDURE show_history    (p_rows NUMBER DEFAULT 15);
    PROCEDURE load_report;

    -- referee manager
    PROCEDURE add_referee      (p_name VARCHAR2, p_country VARCHAR2);
    PROCEDURE suggest_referees (p_match_id NUMBER, p_top NUMBER DEFAULT 5);
    PROCEDURE check_referee    (p_referee VARCHAR2, p_match_id NUMBER);
    PROCEDURE appoint          (p_referee VARCHAR2, p_match_id NUMBER, p_role VARCHAR2 DEFAULT 'MAIN');
    PROCEDURE referee_report   (p_referee VARCHAR2);
    PROCEDURE bias_review;

    -- club analyst (own club only)
    PROCEDURE my_club_summary;
    PROCEDURE my_suspension_watch;
    PROCEDURE my_club_referees;

    -- admin, referee manager, club analyst
    PROCEDURE my_alerts;

END pkg_app;
/


-- ---------------------------------------------------------------------
-- 2. BODY
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_app AS

    c_all CONSTANT VARCHAR2(60) := 'LEAGUE_ADMIN,REF_MANAGER,CLUB_ANALYST,VIEWER';

    -- =================================================================
    -- small helpers
    -- =================================================================
    PROCEDURE say (p_text VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_text);
    END;

    PROCEDURE title (p_text VARCHAR2) IS
    BEGIN
        say(CHR(10) || '=== ' || UPPER(p_text) || ' ===   (' || pkg_security.current_username
            || ', ' || pkg_security.current_role || ')');
    END;

    -- club by id or name: '131', 'FC Barcelona', 'Barcelona', 'Inter'
    -- tries: id -> exact name -> name starts with -> name contains
    FUNCTION find_club (p_name VARCHAR2) RETURN NUMBER IS
        v_text VARCHAR2(100) := UPPER(TRIM(p_name));
        v_id   NUMBER;
        v_n    NUMBER;
    BEGIN
        -- 1. a number = the club id
        v_id := TO_NUMBER(v_text DEFAULT NULL ON CONVERSION ERROR);
        IF v_id IS NOT NULL THEN
            SELECT COUNT(*) INTO v_n FROM clubs WHERE club_id = v_id;
            IF v_n = 1 THEN RETURN v_id; END IF;
        END IF;

        -- 2-4. by name, from the strictest match to the loosest
        FOR step IN 1 .. 3 LOOP
            SELECT COUNT(*), MIN(club_id) INTO v_n, v_id
            FROM   clubs
            WHERE  (step = 1 AND UPPER(club_name) = v_text)
            OR     (step = 2 AND UPPER(club_name) LIKE v_text || '%')
            OR     (step = 3 AND UPPER(club_name) LIKE '%' || v_text || '%');

            IF v_n = 1 THEN
                RETURN v_id;
            ELSIF v_n > 1 THEN
                RAISE_APPLICATION_ERROR(-20121, 'Several clubs match "' || p_name
                                        || '". Type more of the name, or the club id.');
            END IF;
        END LOOP;

        RAISE_APPLICATION_ERROR(-20120, 'No club matches "' || p_name || '".');
    END;

    -- referee by full name, spelling variant, or a unique part of the name
    FUNCTION find_referee (p_name VARCHAR2) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT referee_id INTO v_id
        FROM  (SELECT referee_id FROM referees WHERE UPPER(full_name) = UPPER(TRIM(p_name))
               UNION
               SELECT referee_id FROM referee_aliases WHERE UPPER(alias_name) = UPPER(TRIM(p_name)));
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            BEGIN
                SELECT referee_id INTO v_id FROM referees
                WHERE  UPPER(full_name) LIKE '%' || UPPER(TRIM(p_name)) || '%';
                RETURN v_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    RAISE_APPLICATION_ERROR(-20120, 'No referee matches "' || p_name || '".');
                WHEN TOO_MANY_ROWS THEN
                    RAISE_APPLICATION_ERROR(-20121, 'Several referees match "' || p_name
                                            || '". Type the full name.');
            END;
    END;

    FUNCTION club_name (p_id NUMBER) RETURN VARCHAR2 IS
        v clubs.club_name%TYPE;
    BEGIN
        SELECT club_name INTO v FROM clubs WHERE club_id = p_id;
        RETURN v;
    END;

    PROCEDURE check_match (p_match_id NUMBER) IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n FROM matches WHERE match_id = p_match_id;
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20120, 'Match ' || p_match_id || ' does not exist.');
        END IF;
    END;


    -- =================================================================
    -- EVERYONE
    -- =================================================================
    PROCEDURE help IS
        v_role VARCHAR2(15);
    BEGIN
        pkg_security.require_role('HELP', c_all);
        v_role := pkg_security.current_role;
        title('what you can do');

        say('  EXEC footref.pkg_app.results(2025)          latest results of a season');
        say('  EXEC footref.pkg_app.upcoming_matches        scheduled matches and referees');
        say('  EXEC footref.pkg_app.top_referees            strictest referees');
        say('  EXEC footref.pkg_app.top_carded_players      most carded players');

        IF v_role = 'LEAGUE_ADMIN' THEN
            say('  EXEC footref.pkg_app.add_user(''U_NEW'', ''Name'', ''VIEWER'')');
            say('  EXEC footref.pkg_app.set_user_active(''U_NEW'', ''N'')');
            say('  EXEC footref.pkg_app.schedule_match(''Barcelona'', ''Inter'', DATE ''2026-12-08'')');
            say('  EXEC footref.pkg_app.add_to_squad(match_id, player_id)');
            say('  EXEC footref.pkg_app.record_card(match_id, player_id, 55, ''YELLOW'', ''Foul'')');
            say('  EXEC footref.pkg_app.record_result(match_id, 2, 1, 48000)');
            say('  EXEC footref.pkg_app.show_history');
            say('  EXEC footref.pkg_app.load_report');
        ELSIF v_role = 'REF_MANAGER' THEN
            say('  EXEC footref.pkg_app.add_referee(''Name'', ''Country'')');
            say('  EXEC footref.pkg_app.suggest_referees(match_id)');
            say('  EXEC footref.pkg_app.check_referee(''Anthony Taylor'', match_id)');
            say('  EXEC footref.pkg_app.appoint(''Slavko Vincic'', match_id)');
            say('  EXEC footref.pkg_app.referee_report(''Anthony Taylor'')');
            say('  EXEC footref.pkg_app.bias_review');
        ELSIF v_role = 'CLUB_ANALYST' THEN
            say('  EXEC footref.pkg_app.my_club_summary');
            say('  EXEC footref.pkg_app.my_suspension_watch');
            say('  EXEC footref.pkg_app.my_club_referees');
        END IF;

        IF v_role <> 'VIEWER' THEN
            say('  EXEC footref.pkg_app.my_alerts');
        END IF;
    END;


    -- club analysts see only their own club's results
    PROCEDURE results (p_season NUMBER DEFAULT 2025, p_rows NUMBER DEFAULT 15) IS
        v_club NUMBER;
    BEGIN
        pkg_security.require_role('READ_RESULTS', c_all);
        v_club := pkg_security.current_club;
        title('results ' || p_season || CASE WHEN v_club IS NOT NULL
                                             THEN ' - ' || club_name(v_club) END);

        FOR r IN (SELECT m.match_date, s.stage_name, h.club_name AS home, a.club_name AS away,
                         m.home_goals, m.away_goals, m.attendance
                  FROM   matches m
                  JOIN   stages s ON s.stage_code = m.stage_code
                  JOIN   clubs  h ON h.club_id    = m.home_club_id
                  JOIN   clubs  a ON a.club_id    = m.away_club_id
                  WHERE  m.season_id = p_season
                  AND    m.status    = 'PLAYED'
                  AND   (v_club IS NULL OR v_club IN (m.home_club_id, m.away_club_id))
                  ORDER  BY m.match_date DESC
                  FETCH  FIRST p_rows ROWS ONLY) LOOP
            say(TO_CHAR(r.match_date, 'YYYY-MM-DD') || '  ' || RPAD(r.stage_name, 20)
                || LPAD(SUBSTR(r.home, 1, 25), 25) || '  ' || r.home_goals || '-' || r.away_goals
                || '  ' || RPAD(SUBSTR(r.away, 1, 25), 26) || NVL(TO_CHAR(r.attendance), '-'));
        END LOOP;
    END;


    PROCEDURE upcoming_matches IS
        v_club NUMBER;
        v_role VARCHAR2(15);
        v_pred VARCHAR2(10);
    BEGIN
        pkg_security.require_role('READ_UPCOMING', c_all);
        v_club := pkg_security.current_club;
        v_role := pkg_security.current_role;
        title('upcoming matches');

        FOR r IN (SELECT m.match_id, m.match_date, h.club_name AS home, a.club_name AS away,
                         ra.referee_id, rf.full_name AS referee
                  FROM   matches m
                  JOIN   clubs h ON h.club_id = m.home_club_id
                  JOIN   clubs a ON a.club_id = m.away_club_id
                  LEFT   JOIN referee_appointments ra ON ra.match_id = m.match_id AND ra.ref_role = 'MAIN'
                  LEFT   JOIN referees rf            ON rf.referee_id = ra.referee_id
                  WHERE  m.status = 'SCHEDULED'
                  AND   (v_club IS NULL OR v_club IN (m.home_club_id, m.away_club_id))
                  ORDER  BY m.match_date) LOOP
            -- the card prediction is for staff, not for the public
            v_pred := CASE WHEN r.referee_id IS NOT NULL AND v_role <> 'VIEWER'
                           THEN TO_CHAR(pkg_referee_analysis.predict_match_cards(r.referee_id, r.match_id))
                      END;
            say(RPAD(r.match_id, 11) || TO_CHAR(r.match_date, 'YYYY-MM-DD') || '  '
                || RPAD(SUBSTR(r.home || ' v ' || r.away, 1, 50), 52)
                || RPAD(NVL(r.referee, '-- no referee yet --'), 28)
                || CASE WHEN v_pred IS NOT NULL THEN 'expected cards ' || v_pred END);
        END LOOP;
    END;


    PROCEDURE top_referees (p_rows NUMBER DEFAULT 10) IS
        v_pos NUMBER := 0;
    BEGIN
        pkg_security.require_role('READ_STATISTICS', c_all);
        title('strictest referees (10+ matches)');
        say(RPAD('#', 4) || RPAD('Referee', 30) || RPAD('Country', 15) || RPAD('Matches', 9)
            || RPAD('Cards/match', 13) || 'League');

        FOR r IN (SELECT referee, referee_country, matches, cards_per_match, league_cards_per_match
                  FROM   v_referee_strictness
                  WHERE  enough_matches = 'Y'
                  ORDER  BY cards_per_match DESC
                  FETCH  FIRST p_rows ROWS ONLY) LOOP
            v_pos := v_pos + 1;
            say(RPAD(v_pos, 4) || RPAD(r.referee, 30) || RPAD(NVL(r.referee_country, '?'), 15)
                || RPAD(r.matches, 9) || RPAD(r.cards_per_match, 13) || r.league_cards_per_match);
        END LOOP;
    END;


    PROCEDURE top_carded_players (p_rows NUMBER DEFAULT 10) IS
    BEGIN
        pkg_security.require_role('READ_STATISTICS', c_all);
        title('most carded players (10+ appearances)');
        say(RPAD('Player', 28) || RPAD('Position', 20) || RPAD('Games', 7) || RPAD('Cards', 7)
            || RPAD('Red', 5) || 'Cards/90');

        FOR r IN (SELECT player, position, appearances, cards, sendoffs, cards_per90
                  FROM   v_player_discipline
                  WHERE  appearances >= 10
                  ORDER  BY cards DESC, cards_per90 DESC
                  FETCH  FIRST p_rows ROWS ONLY) LOOP
            say(RPAD(SUBSTR(r.player, 1, 27), 28) || RPAD(NVL(r.position, '-'), 20) || RPAD(r.appearances, 7)
                || RPAD(r.cards, 7) || RPAD(r.sendoffs, 5) || NVL(TO_CHAR(r.cards_per90), '-'));
        END LOOP;
    END;


    -- =================================================================
    -- LEAGUE ADMIN
    -- =================================================================
    PROCEDURE add_user (p_username VARCHAR2, p_full_name VARCHAR2,
                        p_role VARCHAR2, p_club VARCHAR2 DEFAULT NULL) IS
        v_club NUMBER;
        v_n    NUMBER;
    BEGIN
        pkg_security.require_role('ADD_USER', 'LEAGUE_ADMIN');

        SELECT COUNT(*) INTO v_n FROM app_roles WHERE role_code = UPPER(p_role);
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20121, 'Unknown role ' || p_role
                || '. Use LEAGUE_ADMIN, REF_MANAGER, CLUB_ANALYST or VIEWER.');
        END IF;

        IF p_club IS NOT NULL THEN
            v_club := find_club(p_club);
        END IF;

        -- the table's check constraint enforces "analyst <=> club"
        INSERT INTO app_users (username, full_name, role_code, club_id)
        VALUES (UPPER(p_username), p_full_name, UPPER(p_role), v_club);

        pkg_security.log_action('ADD_USER', UPPER(p_username) || ' as ' || UPPER(p_role));
        COMMIT;
        say('User ' || UPPER(p_username) || ' created as ' || UPPER(p_role)
            || CASE WHEN v_club IS NOT NULL THEN ' for ' || club_name(v_club) END || '.');
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20121, 'User ' || UPPER(p_username) || ' already exists.');
    END;


    PROCEDURE set_user_active (p_username VARCHAR2, p_active VARCHAR2) IS
    BEGIN
        pkg_security.require_role('SET_USER_ACTIVE', 'LEAGUE_ADMIN');

        IF UPPER(p_active) NOT IN ('Y', 'N') THEN
            RAISE_APPLICATION_ERROR(-20121, 'Active must be Y or N.');
        END IF;
        IF UPPER(p_username) = pkg_security.current_username THEN
            RAISE_APPLICATION_ERROR(-20121, 'You cannot deactivate your own account.');
        END IF;

        UPDATE app_users SET is_active = UPPER(p_active) WHERE username = UPPER(p_username);
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20120, 'User ' || UPPER(p_username) || ' does not exist.');
        END IF;

        pkg_security.log_action('SET_USER_ACTIVE', UPPER(p_username) || ' active = ' || UPPER(p_active));
        COMMIT;
        say('User ' || UPPER(p_username) || ' is now '
            || CASE UPPER(p_active) WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END || '.');
    END;


    PROCEDURE schedule_match (p_home VARCHAR2, p_away VARCHAR2, p_date DATE,
                              p_stage VARCHAR2 DEFAULT 'LEAGUE') IS
        v_home    NUMBER;
        v_away    NUMBER;
        v_id      NUMBER;
        v_season  NUMBER;
        v_stadium NUMBER;
    BEGIN
        pkg_security.require_role('SCHEDULE_MATCH', 'LEAGUE_ADMIN');   -- always first

        v_home := find_club(p_home);
        v_away := find_club(p_away);
        v_id   := seq_local_match_id.NEXTVAL;

        -- a season starts in July: 8 Dec 2026 belongs to season 2026 (2026/27)
        v_season := CASE WHEN EXTRACT(MONTH FROM p_date) >= 7
                         THEN EXTRACT(YEAR FROM p_date) ELSE EXTRACT(YEAR FROM p_date) - 1 END;

        SELECT home_stadium_id INTO v_stadium FROM clubs WHERE club_id = v_home;

        INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                             home_club_id, away_club_id, stadium_id)
        VALUES (v_id, v_season, UPPER(p_stage), 'Scheduled by ' || pkg_security.current_username,
                p_date, v_home, v_away, v_stadium);
        COMMIT;

        say('Match ' || v_id || ' scheduled: ' || club_name(v_home) || ' v ' || club_name(v_away)
            || ' on ' || TO_CHAR(p_date, 'YYYY-MM-DD') || '. Next: appoint a referee.');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            IF SQLCODE = -2291 THEN   -- foreign key: season or stage unknown
                RAISE_APPLICATION_ERROR(-20121, 'Unknown season ' || v_season
                                        || ' or stage ' || p_stage || '.');
            ELSIF SQLCODE = -2290 THEN   -- check: same club twice
                RAISE_APPLICATION_ERROR(-20121, 'A club cannot play against itself.');
            ELSE
                RAISE;
            END IF;
    END;


    -- the player's club = the club he played for most recently
    PROCEDURE add_to_squad (p_match_id NUMBER, p_player_id NUMBER,
                            p_starter VARCHAR2 DEFAULT 'Y') IS
        v_club  NUMBER;
        v_home  NUMBER;
        v_away  NUMBER;
        v_name  players.full_name%TYPE;
    BEGIN
        pkg_security.require_role('ADD_TO_SQUAD', 'LEAGUE_ADMIN');
        check_match(p_match_id);

        BEGIN
            SELECT full_name INTO v_name FROM players WHERE player_id = p_player_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20120, 'Player ' || p_player_id || ' does not exist.');
        END;

        SELECT home_club_id, away_club_id INTO v_home, v_away
        FROM   matches WHERE match_id = p_match_id;

        SELECT MAX(p.club_id) KEEP (DENSE_RANK LAST ORDER BY m.match_date) INTO v_club
        FROM   match_participation p JOIN matches m ON m.match_id = p.match_id
        WHERE  p.player_id = p_player_id;

        IF v_club IS NULL OR v_club NOT IN (v_home, v_away) THEN
            RAISE_APPLICATION_ERROR(-20121, v_name || ' does not play for either club of match '
                                    || p_match_id || '.');
        END IF;

        -- trg_block_suspended refuses a suspended player here (-20006)
        INSERT INTO match_participation (match_id, player_id, club_id, lineup_role)
        VALUES (p_match_id, p_player_id, v_club,
                CASE WHEN UPPER(p_starter) = 'Y' THEN 'STARTER' ELSE 'BENCH' END);
        COMMIT;
        say(v_name || ' added to the ' || club_name(v_club) || ' squad for match ' || p_match_id || '.');
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20121, v_name || ' is already in this squad.');
    END;


    PROCEDURE record_card (p_match_id NUMBER, p_player_id NUMBER, p_minute NUMBER,
                           p_card VARCHAR2 DEFAULT 'YELLOW', p_reason VARCHAR2 DEFAULT 'Foul') IS
        v_club     NUMBER;
        v_reason   card_reasons.reason_name%TYPE;
        v_text     VARCHAR2(100);
        v_list     VARCHAR2(400);
    BEGIN
        pkg_security.require_role('RECORD_CARD', 'LEAGUE_ADMIN');
        check_match(p_match_id);

        IF UPPER(p_card) NOT IN ('YELLOW', 'SECOND_YELLOW', 'RED') THEN
            RAISE_APPLICATION_ERROR(-20121, 'Card must be YELLOW, SECOND_YELLOW or RED.');
        END IF;

        -- the reason must be one the system knows
        BEGIN
            SELECT reason_name INTO v_reason FROM card_reasons
            WHERE  UPPER(reason_name) = UPPER(TRIM(p_reason));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                SELECT LISTAGG(reason_name, ', ') WITHIN GROUP (ORDER BY reason_name)
                INTO   v_list FROM card_reasons WHERE reason_code <> 'OTHER';
                RAISE_APPLICATION_ERROR(-20121, 'Unknown reason "' || p_reason || '". Use: ' || v_list);
        END;

        -- a card is only for a player who is in the squad
        BEGIN
            SELECT club_id INTO v_club FROM match_participation
            WHERE  match_id = p_match_id AND player_id = p_player_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20121, 'Player ' || p_player_id
                                        || ' is not in the squad of match ' || p_match_id
                                        || '. Use add_to_squad first.');
        END;

        -- same text format as the Transfermarkt data, so trg_log_card reads it
        v_text := CASE UPPER(p_card) WHEN 'YELLOW'        THEN 'Yellow card'
                                     WHEN 'SECOND_YELLOW' THEN 'Second yellow'
                                     ELSE 'Red card' END || ' , ' || v_reason;

        INSERT INTO match_events (match_id, club_id, player_id, event_type, minute, description)
        VALUES (p_match_id, v_club, p_player_id, 'CARD', p_minute, v_text);
        COMMIT;

        say('Card recorded: ' || v_text || ', minute ' || p_minute || '.');

        -- show what the triggers did automatically
        FOR a IN (SELECT alert_type, message FROM alerts
                  WHERE  match_id = p_match_id AND player_id = p_player_id
                  AND    created_on >= SYSDATE - 1 / 1440
                  ORDER  BY alert_id) LOOP
            say('  ALERT ' || a.alert_type || ': ' || a.message);
        END LOOP;
    END;


    PROCEDURE record_result (p_match_id NUMBER, p_home_goals NUMBER, p_away_goals NUMBER,
                             p_attendance NUMBER DEFAULT NULL) IS
        v_status matches.status%TYPE;
    BEGIN
        pkg_security.require_role('RECORD_RESULT', 'LEAGUE_ADMIN');
        check_match(p_match_id);

        SELECT status INTO v_status FROM matches WHERE match_id = p_match_id;

        -- triggers check capacity (R7), lock (R8), and serve suspensions
        UPDATE matches
        SET    home_goals = p_home_goals,
               away_goals = p_away_goals,
               attendance = NVL(p_attendance, attendance),
               status     = 'PLAYED'
        WHERE  match_id   = p_match_id;
        COMMIT;

        say(CASE WHEN v_status = 'PLAYED'
                 THEN 'Result CORRECTED (old and new values are in the history): '
                 ELSE 'Result confirmed: ' END
            || p_home_goals || '-' || p_away_goals || ' in match ' || p_match_id || '.');
    END;


    PROCEDURE show_history (p_rows NUMBER DEFAULT 15) IS
    BEGIN
        pkg_security.require_role('SHOW_HISTORY', 'LEAGUE_ADMIN');
        title('history (latest ' || p_rows || ')');

        FOR h IN (SELECT action_time, app_user, table_name, operation, status, message
                  FROM   audit_log
                  ORDER  BY audit_id DESC
                  FETCH  FIRST p_rows ROWS ONLY) LOOP
            say(TO_CHAR(h.action_time, 'YYYY-MM-DD HH24:MI') || '  ' || RPAD(NVL(h.app_user, '-'), 16)
                || RPAD(h.table_name, 22) || RPAD(h.operation, 8) || RPAD(h.status, 9) || h.message);
        END LOOP;
    END;


    PROCEDURE load_report IS
    BEGIN
        pkg_security.require_role('LOAD_REPORT', 'LEAGUE_ADMIN');
        title('data load report');

        say('Rows loaded:');
        FOR r IN (SELECT 'matches' AS t, COUNT(*) AS n FROM matches
                  UNION ALL SELECT 'match_participation', COUNT(*) FROM match_participation
                  UNION ALL SELECT 'match_events',        COUNT(*) FROM match_events
                  UNION ALL SELECT 'referee_card_log',    COUNT(*) FROM referee_card_log
                  UNION ALL SELECT 'players',             COUNT(*) FROM players
                  UNION ALL SELECT 'clubs',               COUNT(*) FROM clubs
                  UNION ALL SELECT 'referees',            COUNT(*) FROM referees
                  UNION ALL SELECT 'stadiums',            COUNT(*) FROM stadiums) LOOP
            say('  ' || RPAD(r.t, 25, '.') || LPAD(r.n, 8));
        END LOOP;

        say('Rejected, repaired or flagged (data_quality_log):');
        FOR r IN (SELECT action_taken, issue_type, COUNT(*) AS n
                  FROM   data_quality_log
                  GROUP  BY action_taken, issue_type
                  ORDER  BY action_taken, n DESC) LOOP
            say('  ' || RPAD(r.action_taken, 10) || RPAD(r.issue_type, 30, '.') || LPAD(r.n, 7));
        END LOOP;
    END;


    -- =================================================================
    -- REFEREE MANAGER
    -- =================================================================
    PROCEDURE add_referee (p_name VARCHAR2, p_country VARCHAR2) IS
        v_country NUMBER;
    BEGIN
        pkg_security.require_role('ADD_REFEREE', 'REF_MANAGER,LEAGUE_ADMIN');

        BEGIN
            SELECT country_id INTO v_country FROM countries
            WHERE  UPPER(country_name) = UPPER(TRIM(p_country));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20120, 'Unknown country "' || p_country || '".');
        END;

        INSERT INTO referees (full_name, country_id, country_src)
        VALUES (TRIM(p_name), v_country, 'Added by ' || pkg_security.current_username);

        pkg_security.log_action('ADD_REFEREE', TRIM(p_name) || ' (' || p_country || ')');
        COMMIT;
        say('Referee ' || TRIM(p_name) || ' (' || p_country || ') added.');
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20121, 'Referee ' || TRIM(p_name) || ' already exists.');
    END;


    PROCEDURE suggest_referees (p_match_id NUMBER, p_top NUMBER DEFAULT 5) IS
    BEGIN
        pkg_security.require_role('SUGGEST_REFEREES', 'REF_MANAGER');
        check_match(p_match_id);
        title('eligible referees for match ' || p_match_id);
        pkg_referee_analysis.suggest_referees(p_match_id, p_top);
    END;


    PROCEDURE check_referee (p_referee VARCHAR2, p_match_id NUMBER) IS
    BEGIN
        pkg_security.require_role('CHECK_REFEREE', 'REF_MANAGER');
        check_match(p_match_id);
        title('appointment check');
        pkg_referee_analysis.check_appointment(find_referee(p_referee), p_match_id);
    END;


    -- business rules R1-R5 are enforced by trg_appointment_rules
    PROCEDURE appoint (p_referee VARCHAR2, p_match_id NUMBER, p_role VARCHAR2 DEFAULT 'MAIN') IS
    BEGIN
        pkg_security.require_role('APPOINT_REFEREE', 'REF_MANAGER');
        check_match(p_match_id);
        title('appointment');
        pkg_referee_analysis.appoint_referee(find_referee(p_referee), p_match_id, UPPER(p_role));

        -- alerts the appointment created automatically
        FOR a IN (SELECT alert_type, message FROM alerts
                  WHERE  match_id = p_match_id
                  AND    alert_type IN ('HIGH_CARD_FORECAST', 'REFEREE_REVIEW')
                  AND    created_on >= SYSDATE - 1 / 1440) LOOP
            say('  ALERT ' || a.alert_type || ': ' || a.message);
        END LOOP;
    END;


    PROCEDURE referee_report (p_referee VARCHAR2) IS
    BEGIN
        pkg_security.require_role('REFEREE_REPORT', 'REF_MANAGER,LEAGUE_ADMIN');
        title('referee report');
        pkg_referee_analysis.referee_report(find_referee(p_referee));
    END;


    PROCEDURE bias_review IS
        v_n NUMBER := 0;
    BEGIN
        pkg_security.require_role('BIAS_REVIEW', 'REF_MANAGER,LEAGUE_ADMIN');
        title('referee-club pairs to review');
        say('Flag = statistical signal, not proof (needs 4+ matches and |z| >= 2.5).');
        say(RPAD('Referee', 28) || RPAD('Club', 28) || RPAD('Games', 7) || RPAD('Cards', 7)
            || RPAD('Expected', 10) || RPAD('z', 7) || 'After removing worst match');

        FOR r IN (SELECT referee_id, referee, club_id, club_name, matches_together,
                         observed_cards, expected_cards, z_adjusted
                  FROM   v_referee_club_bias
                  WHERE  bias_flag LIKE 'REVIEW%'
                  ORDER  BY ABS(z_adjusted) DESC) LOOP
            v_n := v_n + 1;
            say(RPAD(r.referee, 28) || RPAD(SUBSTR(r.club_name, 1, 27), 28) || RPAD(r.matches_together, 7)
                || RPAD(r.observed_cards, 7) || RPAD(r.expected_cards, 10) || RPAD(r.z_adjusted, 7)
                || pkg_referee_analysis.robust_flag(r.referee_id, r.club_id));
        END LOOP;

        IF v_n = 0 THEN
            say('No pair is flagged.');
        END IF;
    END;


    -- =================================================================
    -- CLUB ANALYST (own club only: the club comes from the account)
    -- =================================================================
    PROCEDURE my_club_summary IS
        v_club NUMBER;
    BEGIN
        pkg_security.require_role('READ_MY_CLUB', 'CLUB_ANALYST');
        v_club := pkg_security.current_club;
        title('discipline of ' || club_name(v_club));
        say(RPAD('Season', 9) || RPAD('Games', 7) || RPAD('Cards', 7) || RPAD('Red', 5)
            || RPAD('Cards/game', 12) || RPAD('Last season', 13) || 'Rank (1 = most cards)');

        FOR r IN (SELECT season_id, matches, cards, sendoffs, cards_per_match,
                         prev_cards_per_match, season_rank
                  FROM   v_club_discipline
                  WHERE  club_id = v_club
                  ORDER  BY season_id) LOOP
            say(RPAD(r.season_id, 9) || RPAD(r.matches, 7) || RPAD(r.cards, 7) || RPAD(r.sendoffs, 5)
                || RPAD(r.cards_per_match, 12) || RPAD(NVL(TO_CHAR(r.prev_cards_per_match), '-'), 13)
                || r.season_rank);
        END LOOP;
    END;


    PROCEDURE my_suspension_watch IS
        v_club NUMBER;
        v_name clubs.club_name%TYPE;
    BEGIN
        pkg_security.require_role('READ_MY_CLUB', 'CLUB_ANALYST');
        v_club := pkg_security.current_club;
        v_name := club_name(v_club);
        title('suspension watch - ' || v_name);

        say('Active suspensions:');
        FOR s IN (SELECT p.full_name, s.reason, s.source_match_date
                  FROM   player_suspensions s JOIN players p ON p.player_id = s.player_id
                  WHERE  s.club_id = v_club AND s.status = 'ACTIVE') LOOP
            say('  ' || RPAD(s.full_name, 28) || RPAD(s.reason, 22)
                || 'since ' || TO_CHAR(s.source_match_date, 'YYYY-MM-DD'));
        END LOOP;

        say('Yellow cards, latest season (players 1 yellow from a ban first):');
        FOR w IN (SELECT player, phase, yellows, yellows_to_next_ban, bans_triggered
                  FROM   v_suspension_watch
                  WHERE  club_name = v_name
                  AND    season_id = (SELECT MAX(season_id) FROM v_suspension_watch)
                  ORDER  BY yellows_to_next_ban, yellows DESC) LOOP
            say('  ' || RPAD(w.player, 28) || RPAD(w.phase, 22) || RPAD(w.yellows || ' yellow', 11)
                || CASE WHEN w.yellows_to_next_ban = 1 THEN 'ONE MORE = BAN'
                        ELSE w.yellows_to_next_ban || ' to next ban' END);
        END LOOP;
    END;


    PROCEDURE my_club_referees IS
        v_club NUMBER;
    BEGIN
        pkg_security.require_role('READ_MY_CLUB', 'CLUB_ANALYST');
        v_club := pkg_security.current_club;
        title('referees met by ' || club_name(v_club) || ' (2+ matches)');
        say(RPAD('Referee', 30) || RPAD('Games', 7) || RPAD('Cards to us', 13)
            || RPAD('Expected', 10) || 'Flag');

        FOR r IN (SELECT referee, matches_together, observed_cards, expected_cards, bias_flag
                  FROM   v_referee_club_bias
                  WHERE  club_id = v_club AND matches_together >= 2
                  ORDER  BY observed_cards - expected_cards DESC) LOOP
            say(RPAD(r.referee, 30) || RPAD(r.matches_together, 7) || RPAD(r.observed_cards, 13)
                || RPAD(NVL(TO_CHAR(r.expected_cards), '-'), 10) || r.bias_flag);
        END LOOP;
    END;


    -- =================================================================
    -- ALERTS: each role sees the alerts that concern it
    -- =================================================================
    PROCEDURE my_alerts IS
        v_role VARCHAR2(15);
        v_club NUMBER;
        v_n    NUMBER := 0;

        CURSOR c_alerts (cp_role VARCHAR2, cp_club NUMBER) IS
            SELECT alert_id, created_on, alert_type, severity, message
            FROM   alerts
            WHERE  is_read = 'N'
            AND   (cp_role = 'LEAGUE_ADMIN'
                   OR (cp_role = 'REF_MANAGER'  AND alert_type IN ('HIGH_CARD_FORECAST', 'REFEREE_REVIEW'))
                   OR (cp_role = 'CLUB_ANALYST' AND club_id = cp_club))
            ORDER  BY created_on DESC;
    BEGIN
        pkg_security.require_role('READ_ALERTS', 'LEAGUE_ADMIN,REF_MANAGER,CLUB_ANALYST');
        v_role := pkg_security.current_role;
        v_club := pkg_security.current_club;
        title('unread alerts');

        FOR a IN c_alerts(v_role, v_club) LOOP
            v_n := v_n + 1;
            say(TO_CHAR(a.created_on, 'YYYY-MM-DD HH24:MI') || '  ' || RPAD(a.severity, 6)
                || RPAD(a.alert_type, 20) || a.message);
        END LOOP;

        IF v_n = 0 THEN
            say('No unread alerts.');
        END IF;
    END;

END pkg_app;
/


-- ---------------------------------------------------------------------
-- 3. ACCESS: the 4 Oracle roles may only EXECUTE the package.
--    They have no direct rights on any table, so every action has to go
--    through pkg_app and therefore through require_role.
-- ---------------------------------------------------------------------
GRANT EXECUTE ON pkg_app TO role_league_admin, role_ref_manager, role_club_analyst, role_viewer;


-- ---------------------------------------------------------------------
-- 4. CHECK
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'PKG_APP' ORDER BY object_type;
