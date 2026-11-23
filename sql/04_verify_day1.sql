-- =====================================================================
--  04_verify_day1.sql   (run as FOOTREF - Day 1, after 01 and 03)
--  Prints PASS / FAIL for every check. Day 1 is done when all say PASS.
--  Part A: structure.  Part B: data checks.
--  Part C: bad rows that the constraints MUST reject.
--  Part D: first analytics preview.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    v_n     NUMBER;
    v_pass  NUMBER := 0;
    v_fail  NUMBER := 0;

    -- compare a number with what we expect
    PROCEDURE check_value (p_name VARCHAR2, p_actual NUMBER, p_expected NUMBER) IS
    BEGIN
        IF p_actual = p_expected THEN
            v_pass := v_pass + 1;
            DBMS_OUTPUT.PUT_LINE('PASS  ' || p_name);
        ELSE
            v_fail := v_fail + 1;
            DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_name || '  (got ' || p_actual
                                 || ', expected ' || p_expected || ')');
        END IF;
    END;

    -- run a bad statement; PASS only if Oracle rejects it with the expected error code
    PROCEDURE expect_error (p_name VARCHAR2, p_sql VARCHAR2, p_code NUMBER) IS
    BEGIN
        EXECUTE IMMEDIATE p_sql;
        ROLLBACK;
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_name || '  (bad row was ACCEPTED)');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            IF SQLCODE = p_code THEN
                v_pass := v_pass + 1;
                DBMS_OUTPUT.PUT_LINE('PASS  ' || p_name || '  -> ORA' || SQLCODE);
            ELSE
                v_fail := v_fail + 1;
                DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_name || '  (wrong error: ' || SQLERRM || ')');
            END IF;
    END;

BEGIN
    DBMS_OUTPUT.PUT_LINE('--- A. Structure ---');

    SELECT COUNT(*) INTO v_n FROM user_tables
    WHERE  table_name IN ('COUNTRIES', 'SEASONS', 'STAGES', 'ROUND_MAP', 'CARD_REASONS',
                          'STADIUMS', 'CLUBS', 'REFEREES', 'REFEREE_ALIASES', 'PLAYERS',
                          'MATCHES', 'REFEREE_APPOINTMENTS', 'MATCH_PARTICIPATION',
                          'MATCH_EVENTS', 'REFEREE_CARD_LOG', 'DATA_QUALITY_LOG', 'AUDIT_LOG');
    check_value('17 core tables exist', v_n, 17);

    SELECT COUNT(*) INTO v_n FROM user_objects WHERE status = 'INVALID';
    check_value('no invalid objects', v_n, 0);

    SELECT COUNT(*) INTO v_n FROM user_constraints
    WHERE  constraint_type = 'R' AND table_name NOT LIKE 'STG%';
    check_value('foreign keys created (27)', v_n, 27);

    SELECT COUNT(*) INTO v_n FROM seasons;       check_value('4 seasons', v_n, 4);
    SELECT COUNT(*) INTO v_n FROM stages;        check_value('7 stages', v_n, 7);
    SELECT COUNT(*) INTO v_n FROM card_reasons;  check_value('6 card reasons', v_n, 6);


    DBMS_OUTPUT.PUT_LINE('--- B. Test data ---');

    SELECT COUNT(*) INTO v_n FROM matches;              check_value('9 matches', v_n, 9);
    SELECT COUNT(*) INTO v_n FROM match_events WHERE event_type = 'CARD';
    check_value('15 card events', v_n, 15);

    SELECT COUNT(*) INTO v_n FROM referee_card_log;     check_value('15 cards logged', v_n, 15);

    -- every played match has exactly one MAIN referee
    SELECT COUNT(*) INTO v_n
    FROM   matches m
    WHERE  m.status = 'PLAYED'
    AND    (SELECT COUNT(*) FROM referee_appointments ra
            WHERE ra.match_id = m.match_id AND ra.ref_role = 'MAIN') <> 1;
    check_value('played matches without exactly 1 MAIN referee', v_n, 0);

    -- every event belongs to one of the two clubs of its match
    SELECT COUNT(*) INTO v_n
    FROM   match_events e JOIN matches m ON m.match_id = e.match_id
    WHERE  e.club_id NOT IN (m.home_club_id, m.away_club_id);
    check_value('events from a club not in the match', v_n, 0);

    -- goals from events = score stored on the match (only match 990000001 has goal events)
    SELECT COUNT(*) INTO v_n
    FROM   matches m
    WHERE  m.match_id = 990000001
    AND    m.home_goals + m.away_goals <> (SELECT COUNT(*) FROM match_events e
                                           WHERE e.match_id = m.match_id AND e.event_type = 'GOAL');
    check_value('goal events match the final score', v_n, 0);

    -- card parsing worked
    SELECT COUNT(*) INTO v_n FROM referee_card_log WHERE card_type = 'SECOND_YELLOW';
    check_value('1 second yellow parsed', v_n, 1);
    SELECT COUNT(*) INTO v_n FROM referee_card_log WHERE card_type = 'RED';
    check_value('1 straight red parsed', v_n, 1);
    SELECT COUNT(*) INTO v_n FROM referee_card_log WHERE player_id IS NULL;
    check_value('1 staff card kept without player', v_n, 1);

    -- the alias resolves to the real referee
    SELECT COUNT(*) INTO v_n
    FROM   referee_aliases a JOIN referees r ON r.referee_id = a.referee_id
    WHERE  a.alias_name = 'Danny Desmond Makkelie' AND r.full_name = 'Danny Makkelie';
    check_value('referee alias maps correctly', v_n, 1);


    DBMS_OUTPUT.PUT_LINE('--- C. Bad rows must be rejected ---');

    expect_error('club cannot play itself',
        q'[INSERT INTO matches (match_id, season_id, stage_code, match_date, home_club_id, away_club_id)
           VALUES (990000100, 2024, 'LEAGUE', SYSDATE, 418, 418)]', -2290);

    expect_error('PLAYED match needs a score',
        q'[INSERT INTO matches (match_id, season_id, stage_code, match_date, home_club_id, away_club_id, status)
           VALUES (990000101, 2024, 'LEAGUE', SYSDATE, 418, 11, 'PLAYED')]', -2290);

    expect_error('unknown stage is refused (FK)',
        q'[INSERT INTO matches (match_id, season_id, stage_code, match_date, home_club_id, away_club_id)
           VALUES (990000102, 2024, 'R32', SYSDATE, 418, 11)]', -2291);

    expect_error('only one MAIN referee per match',
        q'[INSERT INTO referee_appointments (match_id, ref_role, referee_id)
           SELECT 990000001, 'MAIN', referee_id FROM referees WHERE full_name = 'Anthony Taylor']', -1);

    expect_error('same referee cannot hold two roles in one match',
        q'[INSERT INTO referee_appointments (match_id, ref_role, referee_id)
           SELECT 990000001, 'VAR', referee_id FROM referees WHERE full_name = 'Szymon Marciniak']', -1);

    expect_error('event for a match that does not exist',
        q'[INSERT INTO match_events (match_id, club_id, event_type, minute)
           VALUES (123, 418, 'CARD', 10)]', -2291);

    expect_error('duplicate source event is refused',
        q'[INSERT INTO match_events (source_key, match_id, club_id, event_type, minute)
           VALUES ('TEST-01', 990000001, 11, 'CARD', 23)]', -1);

    expect_error('minute must be 0-130',
        q'[INSERT INTO match_events (match_id, club_id, event_type, minute)
           VALUES (990000001, 418, 'CARD', 150)]', -2290);

    expect_error('unknown card type is refused',
        q'[UPDATE referee_card_log SET card_type = 'ORANGE' WHERE ROWNUM = 1]', -2290);

    expect_error('stadium capacity cannot be 0',
        q'[INSERT INTO stadiums (stadium_name, capacity) VALUES ('Empty Ground', 0)]', -2290);

    expect_error('cannot delete a club that has matches',
        q'[DELETE FROM clubs WHERE club_id = 11]', -2292);


    DBMS_OUTPUT.PUT_LINE('---------------------------------');
    DBMS_OUTPUT.PUT_LINE('PASSED: ' || v_pass || '   FAILED: ' || v_fail);
    IF v_fail = 0 THEN
        DBMS_OUTPUT.PUT_LINE('DAY 1 MILESTONE MET');
    END IF;
END;
/


-- ---------------------------------------------------------------------
-- D. First analytics preview (what the real views will look like)
-- ---------------------------------------------------------------------

-- D1. How strict is each referee? (cards per match)
SELECT r.full_name                                          AS referee,
       COUNT(DISTINCT ra.match_id)                          AS matches,
       COUNT(l.card_id)                                     AS cards,
       ROUND(COUNT(l.card_id) / COUNT(DISTINCT ra.match_id), 2) AS cards_per_match
FROM   referees r
JOIN   referee_appointments ra ON ra.referee_id = r.referee_id AND ra.ref_role = 'MAIN'
LEFT   JOIN referee_card_log l ON l.match_id = ra.match_id
GROUP  BY r.full_name
ORDER  BY cards_per_match DESC;

-- D2. Cards each club received from each referee (the base of the bias check)
SELECT r.full_name AS referee, c.club_name AS club,
       COUNT(*)    AS cards,
       SUM(CASE WHEN l.team_side = 'AWAY' THEN 1 ELSE 0 END) AS as_away_team
FROM   referee_card_log l
JOIN   referees r ON r.referee_id = l.referee_id
JOIN   clubs    c ON c.club_id    = l.club_id
GROUP  BY r.full_name, c.club_name
ORDER  BY cards DESC;

-- D3. Why cards are shown, and when
SELECT reason_code, match_period, COUNT(*) AS cards
FROM   referee_card_log
GROUP  BY reason_code, match_period
ORDER  BY cards DESC;

-- D4. Repeat offenders (window function preview)
SELECT p.full_name, c.club_name,
       COUNT(*) AS cards,
       RANK() OVER (ORDER BY COUNT(*) DESC) AS rank_most_carded
FROM   referee_card_log l
JOIN   players p ON p.player_id = l.player_id
JOIN   clubs   c ON c.club_id   = l.club_id
GROUP  BY p.full_name, c.club_name;
