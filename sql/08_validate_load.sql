-- =====================================================================
--  08_validate_load.sql   (run as FOOTREF - after EXEC pkg_etl.run_all)
--  The validation gates from the plan. Every line must say PASS.
--  Then: row counts, the data quality log, and a first look at real results.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    v_n     NUMBER;
    v_m     NUMBER;
    v_pass  NUMBER := 0;
    v_fail  NUMBER := 0;

    PROCEDURE check_value (p_name VARCHAR2, p_ok BOOLEAN, p_info VARCHAR2) IS
    BEGIN
        IF p_ok THEN
            v_pass := v_pass + 1;
            DBMS_OUTPUT.PUT_LINE('PASS  ' || p_name || '  (' || p_info || ')');
        ELSE
            v_fail := v_fail + 1;
            DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_name || '  (' || p_info || ')');
        END IF;
    END;
BEGIN
    -- G1. every game in staging became a match
    SELECT COUNT(*) INTO v_n FROM matches;
    SELECT COUNT(*) INTO v_m FROM stg_games;
    check_value('all games loaded as matches', v_n = v_m, v_n || ' of ' || v_m);

    -- G2. every played match has exactly one MAIN referee
    SELECT COUNT(*) INTO v_n
    FROM   matches m
    WHERE  m.status = 'PLAYED'
    AND    (SELECT COUNT(*) FROM referee_appointments ra
            WHERE ra.match_id = m.match_id AND ra.ref_role = 'MAIN') <> 1;
    check_value('every played match has 1 MAIN referee', v_n = 0, v_n || ' without');

    -- G3. every event loaded
    SELECT COUNT(*) INTO v_n FROM match_events;
    SELECT COUNT(*) INTO v_m FROM stg_game_events;
    check_value('all events loaded', v_n = v_m, v_n || ' of ' || v_m);

    -- G4. every card event has exactly one card log row
    SELECT COUNT(*) INTO v_n FROM match_events WHERE event_type = 'CARD';
    SELECT COUNT(*) INTO v_m FROM referee_card_log;
    check_value('every card is in referee_card_log', v_n = v_m, v_m || ' logged of ' || v_n);

    -- G5. every event belongs to one of the two clubs of its match
    SELECT COUNT(*) INTO v_n
    FROM   match_events e JOIN matches m ON m.match_id = e.match_id
    WHERE  e.club_id NOT IN (m.home_club_id, m.away_club_id);
    check_value('events belong to a club of their match', v_n = 0, v_n || ' wrong');

    -- G6. goal events rebuild the final score (own goals credited to the opponent)
    SELECT COUNT(*) INTO v_n
    FROM   matches m
    WHERE  m.status = 'PLAYED'
    AND    m.home_goals + m.away_goals <> (SELECT COUNT(*) FROM match_events e
                                           WHERE e.match_id = m.match_id AND e.event_type = 'GOAL');
    check_value('goal events = total goals in score', v_n <= 6, v_n || ' matches differ (6 allowed)');

    -- G7. yellow cards agree with appearances.csv (for players that file covers)
    SELECT COUNT(*),
           SUM(CASE WHEN NVL(l.yellows, 0) = TO_NUMBER(a.yellow_cards DEFAULT 0 ON CONVERSION ERROR)
                    THEN 1 ELSE 0 END)
    INTO   v_m, v_n
    FROM   stg_appearances a
    JOIN   matches m ON m.match_id = TO_NUMBER(a.game_id)
    LEFT   JOIN (SELECT match_id, player_id, COUNT(*) AS yellows
                 FROM   referee_card_log
                 WHERE  card_type IN ('YELLOW', 'SECOND_YELLOW')
                 GROUP  BY match_id, player_id) l
           ON l.match_id = m.match_id AND l.player_id = TO_NUMBER(a.player_id);
    check_value('yellows agree with appearances >= 98%', v_n >= 0.98 * v_m,
                ROUND(100 * v_n / NULLIF(v_m, 0), 2) || '% of ' || v_m || ' player-matches');

    -- G8. every card reason was recognised (OTHER only when no reason was written)
    SELECT COUNT(*) INTO v_n
    FROM   referee_card_log l JOIN match_events e ON e.event_id = l.event_id
    WHERE  l.reason_code = 'OTHER' AND INSTR(e.description, ',') > 0;
    check_value('all written card reasons recognised', v_n = 0, v_n || ' unrecognised');

    -- G9. the project minimum
    SELECT (SELECT COUNT(*) FROM matches) + (SELECT COUNT(*) FROM match_events)
         + (SELECT COUNT(*) FROM match_participation) + (SELECT COUNT(*) FROM referee_card_log)
         + (SELECT COUNT(*) FROM players) + (SELECT COUNT(*) FROM clubs)
         + (SELECT COUNT(*) FROM referees) + (SELECT COUNT(*) FROM referee_appointments)
    INTO   v_n FROM dual;
    check_value('more than 10,000 rows in core tables', v_n > 10000, v_n || ' rows');

    DBMS_OUTPUT.PUT_LINE('---------------------------------');
    DBMS_OUTPUT.PUT_LINE('PASSED: ' || v_pass || '   FAILED: ' || v_fail);
END;
/


-- ---------------------------------------------------------------------
-- Row counts per core table (screenshot this for the report)
-- ---------------------------------------------------------------------
SELECT 'countries' AS table_name, COUNT(*) AS row_count FROM countries
UNION ALL SELECT 'clubs',                COUNT(*) FROM clubs
UNION ALL SELECT 'stadiums',             COUNT(*) FROM stadiums
UNION ALL SELECT 'referees',             COUNT(*) FROM referees
UNION ALL SELECT 'players',              COUNT(*) FROM players
UNION ALL SELECT 'matches',              COUNT(*) FROM matches
UNION ALL SELECT 'referee_appointments', COUNT(*) FROM referee_appointments
UNION ALL SELECT 'match_participation',  COUNT(*) FROM match_participation
UNION ALL SELECT 'match_events',         COUNT(*) FROM match_events
UNION ALL SELECT 'referee_card_log',     COUNT(*) FROM referee_card_log
UNION ALL SELECT 'data_quality_log',     COUNT(*) FROM data_quality_log;

-- What the loader repaired, stubbed or flagged
SELECT issue_type, action_taken, COUNT(*) AS n
FROM   data_quality_log
GROUP  BY issue_type, action_taken
ORDER  BY n DESC;

-- Matches per season and stage (2025/26 has no Final yet in the source)
SELECT m.season_id, s.stage_name, COUNT(*) AS matches
FROM   matches m JOIN stages s ON s.stage_code = m.stage_code
GROUP  BY m.season_id, s.stage_name, s.stage_order
ORDER  BY m.season_id, s.stage_order;


-- ---------------------------------------------------------------------
-- FIRST REAL RESULTS
-- ---------------------------------------------------------------------

-- Strictest referees (10+ matches): cards per match vs the average
SELECT r.full_name                                         AS referee,
       COUNT(DISTINCT ra.match_id)                         AS matches,
       COUNT(l.card_id)                                    AS cards,
       ROUND(COUNT(l.card_id) / COUNT(DISTINCT ra.match_id), 2) AS cards_per_match
FROM   referees r
JOIN   referee_appointments ra ON ra.referee_id = r.referee_id AND ra.ref_role = 'MAIN'
LEFT   JOIN referee_card_log l ON l.match_id = ra.match_id
GROUP  BY r.full_name
HAVING COUNT(DISTINCT ra.match_id) >= 10
ORDER  BY cards_per_match DESC;

-- Cards by reason group
SELECT cr.reason_group, COUNT(*) AS cards,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct
FROM   referee_card_log l JOIN card_reasons cr ON cr.reason_code = l.reason_code
GROUP  BY cr.reason_group
ORDER  BY cards DESC;

-- Home vs away cards (finals excluded)
SELECT l.team_side, COUNT(*) AS cards,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct
FROM   referee_card_log l JOIN matches m ON m.match_id = l.match_id
WHERE  m.is_neutral = 'N'
GROUP  BY l.team_side;

-- Cards by score state: is the trailing team carded more?
SELECT CASE WHEN score_diff_at_card > 0 THEN 'LEADING'
            WHEN score_diff_at_card < 0 THEN 'TRAILING'
            ELSE 'LEVEL' END AS state_of_carded_team,
       COUNT(*) AS cards
FROM   referee_card_log
GROUP  BY CASE WHEN score_diff_at_card > 0 THEN 'LEADING'
               WHEN score_diff_at_card < 0 THEN 'TRAILING'
               ELSE 'LEVEL' END;
