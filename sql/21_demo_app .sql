-- =====================================================================
--  21_demo_app.sql   (run as FOOTREF - after 20)
--  The whole system through pkg_app, one role after another.
--  FOOTREF "acts as" each user, so the demo runs in one window.
--  (In the real demo you can also open one SQL Developer connection
--   per user - U_VIEWER etc. - and call footref.pkg_app.help.)
--
--  Story: Barcelona v Inter on 8 Dec, then Barcelona v Bayern on 15 Dec.
--  The demo fixtures are removed at the end.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    v_f1      NUMBER;     -- Barcelona v Inter
    v_f2      NUMBER;     -- Barcelona v Bayern
    v_player  NUMBER;     -- a Barcelona starter

    -- run a call that SHOULD be refused, and print only the first line of the error
    PROCEDURE refused (p_label VARCHAR2, p_sqlerrm VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('REFUSED (' || p_label || '): '
                             || REGEXP_SUBSTR(p_sqlerrm, '^[^' || CHR(10) || ']+'));
    END;
BEGIN
    -- ============ 1. VIEWER: can read, cannot change ============
    pkg_security.act_as('U_VIEWER');
    pkg_app.help;
    pkg_app.results(2025, 5);
    pkg_app.top_referees(5);
    BEGIN
        pkg_app.schedule_match('Barcelona', 'Inter', DATE '2026-12-08');
    EXCEPTION
        WHEN pkg_security.e_not_allowed THEN refused('viewer schedules a match', SQLERRM);
    END;

    -- ============ 2. INACTIVE ACCOUNT: can do nothing ============
    pkg_security.act_as('U_OLD_ANALYST');
    BEGIN
        pkg_app.results(2025, 5);
    EXCEPTION
        WHEN pkg_security.e_inactive THEN refused('inactive analyst reads results', SQLERRM);
    END;

    -- ============ 3. LEAGUE ADMIN: schedules the fixtures ============
    pkg_security.act_as('U_LEAGUE_ADMIN');
    pkg_app.schedule_match('Barcelona', '46', DATE '2026-12-08');   -- a club id works too (46 = Inter)
    SELECT MAX(match_id) INTO v_f1 FROM matches WHERE match_id >= 900000000;
    pkg_app.schedule_match('Barcelona', 'Bayern', DATE '2026-12-15');
    SELECT MAX(match_id) INTO v_f2 FROM matches WHERE match_id >= 900000000;

    -- ============ 4. REFEREE MANAGER: appoints referees ============
    pkg_security.act_as('U_REF_MANAGER');
    pkg_app.suggest_referees(v_f1, 5);
    pkg_app.check_referee('Anthony Taylor', v_f1);
    pkg_app.appoint('Gil Manzano', v_f1);          -- Spanish: refused by neutrality rule R1
    pkg_app.appoint('Slavko Vincic', v_f1);        -- OK
    pkg_app.appoint('Danny Makkelie', v_f2);       -- OK
    pkg_app.upcoming_matches;

    -- ============ 5. LEAGUE ADMIN: match day ============
    pkg_security.act_as('U_LEAGUE_ADMIN');

    SELECT player_id INTO v_player
    FROM  (SELECT p.player_id FROM match_participation p JOIN matches m ON m.match_id = p.match_id
           WHERE  p.club_id = 131 AND p.lineup_role = 'STARTER'
           ORDER  BY m.match_date DESC, p.player_id)
    FETCH FIRST 1 ROW ONLY;

    pkg_app.add_to_squad(v_f1, v_player);
    pkg_app.record_card(v_f1, v_player, 55, 'RED', 'Violent conduct');   -- -> suspension + alert
    pkg_app.record_result(v_f1, 1, 0, 50000);

    BEGIN
        pkg_app.add_to_squad(v_f2, v_player);     -- suspended: refused by R6
    EXCEPTION
        WHEN OTHERS THEN refused('suspended player in next squad', SQLERRM);
    END;

    -- ============ 6. CLUB ANALYST (Barcelona): own club only ============
    pkg_security.act_as('U_CLUB_ANALYST');
    pkg_app.my_alerts;
    pkg_app.my_suspension_watch;
    pkg_app.my_club_summary;
    pkg_app.my_club_referees;
    BEGIN
        pkg_app.bias_review;                       -- the full bias list is for staff
    EXCEPTION
        WHEN pkg_security.e_not_allowed THEN refused('analyst opens the bias review', SQLERRM);
    END;

    -- ============ 7. REFEREE MANAGER: bias review ============
    pkg_security.act_as('U_REF_MANAGER');
    pkg_app.bias_review;

    -- ============ 8. LEAGUE ADMIN: history and load report ============
    pkg_security.act_as('U_LEAGUE_ADMIN');
    pkg_app.show_history(12);
    pkg_app.load_report;

    -- ============ clean up ============
    pkg_security.act_as(NULL);
    DELETE FROM match_events         WHERE match_id IN (v_f1, v_f2);
    DELETE FROM match_participation  WHERE match_id IN (v_f1, v_f2);
    DELETE FROM referee_appointments WHERE match_id IN (v_f1, v_f2);
    DELETE FROM matches              WHERE match_id IN (v_f1, v_f2);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '(demo fixtures removed)');

EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('UNEXPECTED ERROR: ' || SQLERRM);
        pkg_security.act_as(NULL);
        DELETE FROM match_events         WHERE match_id IN (v_f1, v_f2);
        DELETE FROM match_participation  WHERE match_id IN (v_f1, v_f2);
        DELETE FROM referee_appointments WHERE match_id IN (v_f1, v_f2);
        DELETE FROM matches              WHERE match_id IN (v_f1, v_f2);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('(demo fixtures removed)');
END;
/
