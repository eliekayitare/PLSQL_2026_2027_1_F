-- =====================================================================
--  11_test_rules.sql   (run as FOOTREF - Day 7, after 10_business_rules.sql)
--  Proves every business rule: good actions pass, bad ones are refused
--  with their own error code and appear in AUDIT_LOG as DENIED.
--  Uses 3 invented future fixtures and removes them at the end.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    v_pass  NUMBER := 0;
    v_fail  NUMBER := 0;
    m1      NUMBER;   -- Real Madrid v Bayern, 9 Dec 2026
    m2      NUMBER;   -- Arsenal v PSG,        10 Dec 2026 (next day)
    m3      NUMBER;   -- Inter v Man City,     16 Dec 2026 (a week later)
    v_played NUMBER;  -- a real match already played

    -- id of a referee by name
    FUNCTION ref_id (p_name VARCHAR2) RETURN NUMBER IS
        v NUMBER;
    BEGIN
        SELECT referee_id INTO v FROM referees WHERE full_name = p_name;
        RETURN v;
    END;

    -- a statement that must work
    PROCEDURE expect_ok (p_name VARCHAR2, p_sql VARCHAR2) IS
    BEGIN
        EXECUTE IMMEDIATE p_sql;
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || p_name || '  -> accepted');
    EXCEPTION
        WHEN OTHERS THEN
            v_fail := v_fail + 1;
            DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_name || '  (' || SQLERRM || ')');
    END;

    -- a statement that must be refused with p_code
    PROCEDURE expect_error (p_name VARCHAR2, p_sql VARCHAR2, p_code NUMBER) IS
    BEGIN
        EXECUTE IMMEDIATE p_sql;
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_name || '  (bad action was ACCEPTED)');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = p_code THEN
                v_pass := v_pass + 1;
                DBMS_OUTPUT.PUT_LINE('PASS  ' || p_name || '  -> ORA' || SQLCODE);
            ELSE
                v_fail := v_fail + 1;
                DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_name || '  (wrong error: ' || SQLERRM || ')');
            END IF;
    END;

BEGIN
    -- test fixtures (marked TEST in source_url so we can remove them)
    m1 := seq_local_match_id.NEXTVAL;
    m2 := seq_local_match_id.NEXTVAL;
    m3 := seq_local_match_id.NEXTVAL;

    INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                         home_club_id, away_club_id, source_url)
    VALUES (m1, 2026, 'LEAGUE', 'TEST', DATE '2026-12-09', 418, 27, 'TEST');
    INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                         home_club_id, away_club_id, source_url)
    VALUES (m2, 2026, 'LEAGUE', 'TEST', DATE '2026-12-10', 11, 583, 'TEST');
    INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                         home_club_id, away_club_id, source_url)
    VALUES (m3, 2026, 'LEAGUE', 'TEST', DATE '2026-12-16', 46, 281, 'TEST');
    COMMIT;

    SELECT MIN(match_id) INTO v_played FROM matches WHERE status = 'PLAYED';

    DBMS_OUTPUT.PUT_LINE('--- Referee appointments ---');

    expect_ok('neutral referee (Poland) for Real Madrid v Bayern',
        'INSERT INTO referee_appointments (match_id, ref_role, referee_id) VALUES ('
        || m1 || ', ''MAIN'', ' || ref_id('Szymon Marciniak') || ')');

    expect_error('R1 German referee for a Bayern match',
        'INSERT INTO referee_appointments (match_id, ref_role, referee_id) VALUES ('
        || m1 || ', ''VAR'', ' || ref_id('Felix Zwayer') || ')', -20001);

    expect_error('R1 English referee for an Arsenal match',
        'INSERT INTO referee_appointments (match_id, ref_role, referee_id) VALUES ('
        || m2 || ', ''MAIN'', ' || ref_id('Michael Oliver') || ')', -20001);

    expect_error('R4 same referee again the next day',
        'INSERT INTO referee_appointments (match_id, ref_role, referee_id) VALUES ('
        || m2 || ', ''MAIN'', ' || ref_id('Szymon Marciniak') || ')', -20004);

    expect_ok('R4 same referee a week later is fine',
        'INSERT INTO referee_appointments (match_id, ref_role, referee_id) VALUES ('
        || m3 || ', ''MAIN'', ' || ref_id('Szymon Marciniak') || ')');

    expect_error('R2 changing the referee of a match already played',
        'UPDATE referee_appointments SET referee_id = ' || ref_id('Glenn Nyberg')
        || ' WHERE match_id = ' || v_played || ' AND ref_role = ''MAIN''', -20002);

    DBMS_OUTPUT.PUT_LINE('--- Match events ---');

    expect_error('R3 card for a club not playing in the match',
        'INSERT INTO match_events (match_id, club_id, event_type, minute, description) VALUES ('
        || v_played || ', 999999, ''CARD'', 30, ''1. Yellow card  , Foul'')', -20003);

    COMMIT;   -- keep the ALLOWED audit rows as evidence

    DBMS_OUTPUT.PUT_LINE('--- Cleaning up test fixtures ---');
    DELETE FROM referee_appointments WHERE match_id IN (m1, m2, m3);
    DELETE FROM matches              WHERE match_id IN (m1, m2, m3);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('---------------------------------');
    DBMS_OUTPUT.PUT_LINE('PASSED: ' || v_pass || '   FAILED: ' || v_fail);
    IF v_fail = 0 THEN
        DBMS_OUTPUT.PUT_LINE('DAY 7 MILESTONE MET');
    END IF;
END;
/


-- What the audit trail recorded during the test (newest first)
SELECT TO_CHAR(action_time, 'HH24:MI:SS') AS at_time, table_name, operation,
       row_key, status, message
FROM   audit_log
ORDER  BY audit_id DESC
FETCH  FIRST 20 ROWS ONLY;
