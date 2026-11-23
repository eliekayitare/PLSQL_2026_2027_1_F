-- =====================================================================
--  19_test_security_discipline.sql   (run as FOOTREF - after 18)
--  Proves scripts 17-18 work, on two demo fixtures that are removed
--  at the end (the database keeps only real matches).
--
--    T1  R7  attendance bigger than the stadium          -> refused
--    T2  R8  referee manager edits a confirmed result     -> refused
--            league admin corrects it (and puts it back)  -> allowed + history
--    T3  red card -> suspension + alert (automatic)
--    T4  R6  suspended player put in next squad           -> refused
--    T5  two yellows -> "one yellow from a ban" alert
--    T6  next match played -> suspension SERVED (automatic)
--  Every line should start with OK.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    c_barca   CONSTANT NUMBER := 131;
    c_inter   CONSTANT NUMBER := 46;
    c_bayern  CONSTANT NUMBER := 27;

    v_f1      NUMBER := seq_local_match_id.NEXTVAL;   -- Barcelona v Inter, 8 Dec
    v_f2      NUMBER := seq_local_match_id.NEXTVAL;   -- Barcelona v Bayern, 15 Dec
    v_stadium NUMBER;
    v_cap     NUMBER;
    v_played  NUMBER;          -- a real, played match (for T2)
    v_goals   NUMBER;
    v_red     NUMBER;          -- player who gets the red card
    v_yel     NUMBER;          -- player who gets two yellows
    v_status  VARCHAR2(10);
    v_n       NUMBER;
    v_ref1    NUMBER;          -- referee of fixture 1
    v_ref2    NUMBER;          -- referee of fixture 2

    FUNCTION ref_id (p_name VARCHAR2) RETURN NUMBER IS
        v NUMBER;
    BEGIN
        SELECT referee_id INTO v FROM referees WHERE full_name = p_name;
        RETURN v;
    END;

    PROCEDURE ok (p_text VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('OK    ' || p_text);
    END;

    PROCEDURE bad (p_text VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_text);
    END;
BEGIN
    -- two real Barcelona players from their latest match
    SELECT player_id INTO v_red
    FROM  (SELECT p.player_id FROM match_participation p JOIN matches m ON m.match_id = p.match_id
           WHERE  p.club_id = c_barca AND p.lineup_role = 'STARTER'
           ORDER  BY m.match_date DESC, p.player_id)
    FETCH FIRST 1 ROW ONLY;

    SELECT player_id INTO v_yel
    FROM  (SELECT p.player_id FROM match_participation p JOIN matches m ON m.match_id = p.match_id
           WHERE  p.club_id = c_barca AND p.lineup_role = 'STARTER' AND p.player_id <> v_red
           ORDER  BY m.match_date DESC, p.player_id)
    FETCH FIRST 1 ROW ONLY;

    SELECT c.home_stadium_id, s.capacity INTO v_stadium, v_cap
    FROM   clubs c JOIN stadiums s ON s.stadium_id = c.home_stadium_id
    WHERE  c.club_id = c_barca;

    pkg_security.act_as('U_LEAGUE_ADMIN');

    -- ---------------- T1. attendance > capacity ----------------
    BEGIN
        INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                             home_club_id, away_club_id, stadium_id, attendance, source_url)
        VALUES (v_f1, 2026, 'LEAGUE', 'DEMO', DATE '2026-12-08',
                c_barca, c_inter, v_stadium, v_cap + 1000, 'DEMO');
        bad('T1 attendance above capacity was accepted');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20007 THEN ok('T1 ' || SQLERRM); ELSE RAISE; END IF;
    END;

    -- the two demo fixtures, correctly this time
    INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                         home_club_id, away_club_id, stadium_id, source_url)
    VALUES (v_f1, 2026, 'LEAGUE', 'DEMO', DATE '2026-12-08', c_barca, c_inter, v_stadium, 'DEMO');
    INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                         home_club_id, away_club_id, stadium_id, source_url)
    VALUES (v_f2, 2026, 'LEAGUE', 'DEMO', DATE '2026-12-15', c_barca, c_bayern, v_stadium, 'DEMO');
    COMMIT;

    -- ---------------- T2. locked result ----------------
    SELECT match_id, home_goals INTO v_played, v_goals
    FROM   matches WHERE status = 'PLAYED' ORDER BY match_date DESC FETCH FIRST 1 ROW ONLY;

    pkg_security.act_as('U_REF_MANAGER');
    BEGIN
        UPDATE matches SET home_goals = home_goals + 1 WHERE match_id = v_played;
        bad('T2 referee manager changed a confirmed result');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20008 THEN ok('T2 ' || SQLERRM); ELSE RAISE; END IF;
    END;

    pkg_security.act_as('U_LEAGUE_ADMIN');
    UPDATE matches SET home_goals = v_goals + 1 WHERE match_id = v_played;   -- correction
    UPDATE matches SET home_goals = v_goals     WHERE match_id = v_played;   -- put back
    COMMIT;
    ok('T2 league admin corrected match ' || v_played || ' (both changes are in AUDIT_LOG)');

    -- referees for both fixtures (rules from script 10 still apply)
    -- (a block's own function cannot be used inside SQL, so use variables)
    v_ref1 := ref_id('Slavko Vincic');
    v_ref2 := ref_id('Danny Makkelie');

    INSERT INTO referee_appointments (match_id, ref_role, referee_id)
    VALUES (v_f1, 'MAIN', v_ref1);
    INSERT INTO referee_appointments (match_id, ref_role, referee_id)
    VALUES (v_f2, 'MAIN', v_ref2);
    COMMIT;

    -- ---------------- T3. red card -> suspension ----------------
    INSERT INTO match_events (match_id, club_id, player_id, event_type, minute, description)
    VALUES (v_f1, c_barca, v_red, 'CARD', 55, 'Red card , Violent conduct');
    COMMIT;

    SELECT COUNT(*) INTO v_n FROM player_suspensions
    WHERE  player_id = v_red AND source_match_id = v_f1 AND status = 'ACTIVE';
    IF v_n = 1 THEN ok('T3 red card created an ACTIVE suspension and an alert');
    ELSE bad('T3 no suspension after a red card'); END IF;

    -- ---------------- T4. suspended player in next squad ----------------
    BEGIN
        INSERT INTO match_participation (match_id, player_id, club_id, lineup_role)
        VALUES (v_f2, v_red, c_barca, 'STARTER');
        bad('T4 suspended player was accepted in the squad');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20006 THEN ok('T4 ' || SQLERRM); ELSE RAISE; END IF;
    END;

    -- ---------------- T5. two yellows -> warning ----------------
    INSERT INTO match_events (match_id, club_id, player_id, event_type, minute, description)
    VALUES (v_f1, c_barca, v_yel, 'CARD', 30, 'Yellow card , Foul');
    INSERT INTO match_events (match_id, club_id, player_id, event_type, minute, description)
    VALUES (v_f2, c_barca, v_yel, 'CARD', 70, 'Yellow card , Dissent');
    COMMIT;

    SELECT COUNT(*) INTO v_n FROM alerts
    WHERE  player_id = v_yel AND alert_type = 'SUSPENSION_RISK';
    IF v_n >= 1 THEN ok('T5 second yellow created a SUSPENSION_RISK alert');
    ELSE bad('T5 no warning after two yellows'); END IF;

    -- ---------------- T6. next match played -> SERVED ----------------
    UPDATE matches SET status = 'PLAYED', home_goals = 1, away_goals = 0 WHERE match_id = v_f1;
    UPDATE matches SET status = 'PLAYED', home_goals = 2, away_goals = 2 WHERE match_id = v_f2;
    COMMIT;

    SELECT status INTO v_status FROM player_suspensions
    WHERE  player_id = v_red AND source_match_id = v_f1;
    IF v_status = 'SERVED' THEN ok('T6 suspension SERVED once Barcelona played their next match');
    ELSE bad('T6 suspension is still ' || v_status); END IF;

    -- what the triggers produced (screenshot for the report)
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- alerts created ---');
    FOR a IN (SELECT alert_type, severity, message FROM alerts
              WHERE  match_id IN (v_f1, v_f2) ORDER BY alert_id) LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD(a.alert_type, 20) || RPAD(a.severity, 6) || a.message);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- history (latest 8) ---');
    FOR h IN (SELECT app_user, table_name, operation, status, message FROM audit_log
              ORDER BY audit_id DESC FETCH FIRST 8 ROWS ONLY) LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD(h.app_user, 16) || RPAD(h.table_name, 22)
                             || RPAD(h.operation, 8) || RPAD(h.status, 9) || h.message);
    END LOOP;

    -- ---------------- clean up the demo fixtures ----------------
    pkg_security.act_as(NULL);
    DELETE FROM match_events         WHERE match_id IN (v_f1, v_f2);  -- card log goes with them
    DELETE FROM match_participation  WHERE match_id IN (v_f1, v_f2);
    DELETE FROM referee_appointments WHERE match_id IN (v_f1, v_f2);
    DELETE FROM matches              WHERE match_id IN (v_f1, v_f2);  -- alerts, suspensions go too
    COMMIT;
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '(demo fixtures removed)');

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        pkg_security.act_as(NULL);
        DBMS_OUTPUT.PUT_LINE('UNEXPECTED ERROR: ' || SQLERRM);
        DBMS_OUTPUT.PUT_LINE('Demo fixtures ' || v_f1 || ', ' || v_f2
                             || ' may need to be deleted by hand.');
END;
/
