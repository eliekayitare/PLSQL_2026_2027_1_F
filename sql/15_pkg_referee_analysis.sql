-- =====================================================================
--  15_pkg_referee_analysis.sql   (run as FOOTREF - Days 11-12 + 14)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  pkg_referee_analysis: the tools a referee manager uses
--    predict_match_cards   expected cards, using ONLY matches before kick-off
--    run_backtest          proves whether the prediction beats a plain average
--    robust_flag           does a bias flag survive removing its worst match?
--    check_appointment     neutrality, rest, history, prediction -> advice
--    suggest_referees      eligible referees for a fixture, best first
--    appoint_referee       the real appointment (triggers enforce the rules)
--    referee_report        one-page profile of a referee
--    rate_diff_z           significance of a difference between two rates
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED


-- ---------------------------------------------------------------------
-- 1. Table that keeps the backtest results (evidence for the report)
-- ---------------------------------------------------------------------
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE prediction_backtest PURGE';
EXCEPTION
    WHEN OTHERS THEN NULL;   -- first run: table does not exist yet
END;
/

CREATE TABLE prediction_backtest (
    match_id         NUMBER       NOT NULL,
    season_id        NUMBER(4)    NOT NULL,
    referee_id       NUMBER       NOT NULL,
    predicted_cards  NUMBER(5,2),
    naive_cards      NUMBER(5,2),
    actual_cards     NUMBER(3),
    run_on           DATE         DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_backtest         PRIMARY KEY (match_id),
    CONSTRAINT fk_backtest_match   FOREIGN KEY (match_id)   REFERENCES matches (match_id),
    CONSTRAINT fk_backtest_referee FOREIGN KEY (referee_id) REFERENCES referees (referee_id)
);


-- ---------------------------------------------------------------------
-- 2. PACKAGE SPEC
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_referee_analysis AS

    c_prior_matches CONSTANT NUMBER := 5;    -- shrinkage: weight of the league average

    FUNCTION  league_rate         (p_as_of DATE) RETURN NUMBER;
    FUNCTION  referee_rate        (p_referee_id NUMBER, p_as_of DATE) RETURN NUMBER;
    FUNCTION  club_rate           (p_club_id NUMBER,    p_as_of DATE) RETURN NUMBER;
    FUNCTION  predict_match_cards (p_referee_id NUMBER, p_match_id NUMBER) RETURN NUMBER;

    FUNCTION  bias_flag           (p_referee_id NUMBER, p_club_id NUMBER) RETURN VARCHAR2;
    FUNCTION  robust_flag         (p_referee_id NUMBER, p_club_id NUMBER) RETURN VARCHAR2;
    FUNCTION  rate_diff_z         (p_cards1 NUMBER, p_n1 NUMBER,
                                   p_cards2 NUMBER, p_n2 NUMBER) RETURN NUMBER;

    PROCEDURE run_backtest        (p_test_season NUMBER DEFAULT 2025);
    PROCEDURE check_appointment   (p_referee_id NUMBER, p_match_id NUMBER);
    PROCEDURE suggest_referees    (p_match_id NUMBER, p_top NUMBER DEFAULT 5);
    PROCEDURE appoint_referee     (p_referee_id NUMBER, p_match_id NUMBER,
                                   p_role VARCHAR2 DEFAULT 'MAIN');
    PROCEDURE referee_report      (p_referee_id NUMBER);

END pkg_referee_analysis;
/


-- ---------------------------------------------------------------------
-- 3. PACKAGE BODY
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_referee_analysis AS

    -- average cards per TEAM per match, in matches before p_as_of
    FUNCTION league_rate (p_as_of DATE) RETURN NUMBER IS
        v_rate NUMBER;
    BEGIN
        SELECT AVG(cards) INTO v_rate
        FROM   v_club_match_cards
        WHERE  match_date < p_as_of;
        RETURN NVL(v_rate, 2);          -- no history yet: about 2 per team
    END;


    -- referee's cards per MATCH before p_as_of, pulled towards the league
    -- average when he has few matches (5 "virtual" average matches)
    FUNCTION referee_rate (p_referee_id NUMBER, p_as_of DATE) RETURN NUMBER IS
        v_cards   NUMBER;
        v_matches NUMBER;
        v_league  NUMBER := 2 * league_rate(p_as_of);   -- per match = 2 teams
    BEGIN
        SELECT NVL(SUM(cards), 0), COUNT(DISTINCT match_id)
        INTO   v_cards, v_matches
        FROM   v_club_match_cards
        WHERE  referee_id = p_referee_id
        AND    match_date < p_as_of;

        RETURN (v_cards + c_prior_matches * v_league) / (v_matches + c_prior_matches);
    END;


    -- club's cards received per match before p_as_of, also shrunk
    FUNCTION club_rate (p_club_id NUMBER, p_as_of DATE) RETURN NUMBER IS
        v_cards   NUMBER;
        v_matches NUMBER;
        v_league  NUMBER := league_rate(p_as_of);
    BEGIN
        SELECT NVL(SUM(cards), 0), COUNT(*)
        INTO   v_cards, v_matches
        FROM   v_club_match_cards
        WHERE  club_id = p_club_id
        AND    match_date < p_as_of;

        RETURN (v_cards + c_prior_matches * v_league) / (v_matches + c_prior_matches);
    END;


    -- expected cards in a match = both clubs' usual cards x referee strictness
    -- everything is computed "as of" kick-off: no future data (no leakage)
    FUNCTION predict_match_cards (p_referee_id NUMBER, p_match_id NUMBER) RETURN NUMBER IS
        v_date  DATE;
        v_home  NUMBER;
        v_away  NUMBER;
    BEGIN
        SELECT match_date, home_club_id, away_club_id
        INTO   v_date, v_home, v_away
        FROM   matches WHERE match_id = p_match_id;

        RETURN ROUND( (club_rate(v_home, v_date) + club_rate(v_away, v_date))
                      * referee_rate(p_referee_id, v_date)
                      / (2 * league_rate(v_date)), 2);
    END;


    FUNCTION bias_flag (p_referee_id NUMBER, p_club_id NUMBER) RETURN VARCHAR2 IS
        v_flag VARCHAR2(30);
    BEGIN
        SELECT bias_flag INTO v_flag
        FROM   v_referee_club_bias
        WHERE  referee_id = p_referee_id AND club_id = p_club_id;
        RETURN v_flag;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN 'NO HISTORY';
    END;


    -- a flag is ROBUST only if it survives removing the single most extreme match
    FUNCTION robust_flag (p_referee_id NUMBER, p_club_id NUMBER) RETURN VARCHAR2 IS
        v_flag  VARCHAR2(30);
        v_o     NUMBER;
        v_e     NUMBER;
        v_n     NUMBER;
        v_drop  NUMBER;
        v_z     NUMBER;
    BEGIN
        SELECT bias_flag, observed_cards, expected_cards, matches_together
        INTO   v_flag, v_o, v_e, v_n
        FROM   v_referee_club_bias
        WHERE  referee_id = p_referee_id AND club_id = p_club_id;

        IF v_flag NOT LIKE 'REVIEW%' THEN
            RETURN v_flag;
        END IF;

        -- harsher: drop the match with most cards; softer: the one with fewest
        SELECT CASE WHEN v_flag LIKE '%HARSHER' THEN MAX(cards) ELSE MIN(cards) END
        INTO   v_drop
        FROM   v_club_match_cards
        WHERE  referee_id = p_referee_id AND club_id = p_club_id;

        v_o := v_o - v_drop;
        v_e := v_e * (v_n - 1) / v_n;           -- expected for one match fewer
        v_z := (v_o - v_e) / SQRT(v_e);

        IF ABS(v_z) >= 2.5 THEN
            RETURN v_flag || ' (ROBUST)';
        ELSE
            RETURN 'NORMAL - FLAG CAME FROM ONE MATCH';
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN 'NO HISTORY';
    END;


    -- z for "is rate 1 different from rate 2?" (cards per match, Poisson)
    FUNCTION rate_diff_z (p_cards1 NUMBER, p_n1 NUMBER,
                          p_cards2 NUMBER, p_n2 NUMBER) RETURN NUMBER IS
        r1 NUMBER := p_cards1 / p_n1;
        r2 NUMBER := p_cards2 / p_n2;
    BEGIN
        RETURN ROUND((r1 - r2) / SQRT(r1 / p_n1 + r2 / p_n2), 2);
    END;


    -- predict every match of one season using only earlier matches,
    -- and compare with the naive guess "league average"
    PROCEDURE run_backtest (p_test_season NUMBER DEFAULT 2025) IS
        TYPE t_rows IS TABLE OF prediction_backtest%ROWTYPE;
        v_rows  t_rows;
        v_mae_model NUMBER;
        v_mae_naive NUMBER;
        v_better    NUMBER;
        v_date      DATE;
    BEGIN
        -- 1. the matches to predict, in one round trip (BULK COLLECT)
        SELECT m.match_id, m.season_id, ra.referee_id,
               NULL, NULL,
               (SELECT COUNT(*) FROM referee_card_log l WHERE l.match_id = m.match_id),
               SYSDATE
        BULK   COLLECT INTO v_rows
        FROM   matches m
        JOIN   referee_appointments ra ON ra.match_id = m.match_id AND ra.ref_role = 'MAIN'
        WHERE  m.season_id = p_test_season
        AND    m.status = 'PLAYED'
        ORDER  BY m.match_date;

        -- 2. predictions, each with only the past
        FOR i IN 1 .. v_rows.COUNT LOOP
            SELECT match_date INTO v_date FROM matches WHERE match_id = v_rows(i).match_id;
            v_rows(i).predicted_cards := predict_match_cards(v_rows(i).referee_id, v_rows(i).match_id);
            v_rows(i).naive_cards     := ROUND(2 * league_rate(v_date), 2);
        END LOOP;

        -- 3. save all rows at once (FORALL)
        DELETE FROM prediction_backtest WHERE season_id = p_test_season;
        FORALL i IN 1 .. v_rows.COUNT
            INSERT INTO prediction_backtest VALUES v_rows(i);
        COMMIT;

        -- 4. score: mean absolute error, lower is better
        SELECT ROUND(AVG(ABS(predicted_cards - actual_cards)), 3),
               ROUND(AVG(ABS(naive_cards     - actual_cards)), 3),
               ROUND(100 * AVG(CASE WHEN ABS(predicted_cards - actual_cards)
                                       < ABS(naive_cards - actual_cards) THEN 1 ELSE 0 END), 1)
        INTO   v_mae_model, v_mae_naive, v_better
        FROM   prediction_backtest
        WHERE  season_id = p_test_season;

        DBMS_OUTPUT.PUT_LINE('Backtest season ' || p_test_season || ': ' || v_rows.COUNT || ' matches');
        DBMS_OUTPUT.PUT_LINE('  Model error (MAE) ........ ' || v_mae_model || ' cards per match');
        DBMS_OUTPUT.PUT_LINE('  League-average error ..... ' || v_mae_naive || ' cards per match');
        DBMS_OUTPUT.PUT_LINE('  Improvement .............. '
                             || ROUND(100 * (v_mae_naive - v_mae_model) / v_mae_naive, 1) || '%');
        DBMS_OUTPUT.PUT_LINE('  Model closer in .......... ' || v_better || '% of matches');
    END;


    -- everything the referee manager should know before appointing
    PROCEDURE check_appointment (p_referee_id NUMBER, p_match_id NUMBER) IS
        v_ref_name   referees.full_name%TYPE;
        v_ref_cty    countries.country_name%TYPE;
        v_ref_cid    referees.country_id%TYPE;
        v_home       clubs.club_name%TYPE;
        v_away       clubs.club_name%TYPE;
        v_home_id    NUMBER;
        v_away_id    NUMBER;
        v_home_cid   NUMBER;
        v_away_cid   NUMBER;
        v_date       DATE;
        v_clash      NUMBER;
        v_flag_h     VARCHAR2(40);
        v_flag_a     VARCHAR2(40);
        v_problem    VARCHAR2(200);
    BEGIN
        SELECT r.full_name, c.country_name, r.country_id
        INTO   v_ref_name, v_ref_cty, v_ref_cid
        FROM   referees r LEFT JOIN countries c ON c.country_id = r.country_id
        WHERE  r.referee_id = p_referee_id;

        SELECT h.club_name, a.club_name, m.home_club_id, m.away_club_id,
               h.country_id, a.country_id, m.match_date
        INTO   v_home, v_away, v_home_id, v_away_id, v_home_cid, v_away_cid, v_date
        FROM   matches m
        JOIN   clubs h ON h.club_id = m.home_club_id
        JOIN   clubs a ON a.club_id = m.away_club_id
        WHERE  m.match_id = p_match_id;

        SELECT COUNT(*) INTO v_clash
        FROM   referee_appointments ra JOIN matches m ON m.match_id = ra.match_id
        WHERE  ra.referee_id = p_referee_id
        AND    ra.match_id  <> p_match_id
        AND    ABS(m.match_date - v_date) < 3;

        v_flag_h := robust_flag(p_referee_id, v_home_id);
        v_flag_a := robust_flag(p_referee_id, v_away_id);

        IF v_ref_cid IS NULL THEN
            v_problem := 'nationality unknown';
        ELSIF v_ref_cid IN (v_home_cid, v_away_cid) THEN
            v_problem := 'not neutral';
        ELSIF v_clash > 0 THEN
            v_problem := 'another match within 3 days';
        END IF;

        DBMS_OUTPUT.PUT_LINE('Match   : ' || v_home || ' v ' || v_away || '  (' || TO_CHAR(v_date, 'YYYY-MM-DD') || ')');
        DBMS_OUTPUT.PUT_LINE('Referee : ' || v_ref_name || ' (' || NVL(v_ref_cty, 'unknown') || ')');
        DBMS_OUTPUT.PUT_LINE('  Neutral .............. ' || CASE WHEN v_ref_cid IN (v_home_cid, v_away_cid)
                                                                  THEN 'NO' ELSE 'YES' END);
        DBMS_OUTPUT.PUT_LINE('  Rested (3+ days) ..... ' || CASE WHEN v_clash > 0 THEN 'NO' ELSE 'YES' END);
        DBMS_OUTPUT.PUT_LINE('  History v ' || RPAD(v_home, 20) || ' ' || v_flag_h);
        DBMS_OUTPUT.PUT_LINE('  History v ' || RPAD(v_away, 20) || ' ' || v_flag_a);
        DBMS_OUTPUT.PUT_LINE('  Predicted cards ...... ' || predict_match_cards(p_referee_id, p_match_id)
                             || '  (league average ' || ROUND(2 * league_rate(v_date), 2) || ')');

        IF v_problem IS NOT NULL THEN
            DBMS_OUTPUT.PUT_LINE('  ADVICE: DO NOT APPOINT - ' || v_problem);
        ELSIF v_flag_h LIKE '%ROBUST%' OR v_flag_a LIKE '%ROBUST%' THEN
            DBMS_OUTPUT.PUT_LINE('  ADVICE: POSSIBLE, BUT REVIEW the card history with this club first');
        ELSE
            DBMS_OUTPUT.PUT_LINE('  ADVICE: OK TO APPOINT');
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20011, 'Referee ' || p_referee_id
                                    || ' or match ' || p_match_id || ' does not exist.');
    END;


    -- eligible referees for a fixture: neutral, rested, no robust flag; most experienced first
    PROCEDURE suggest_referees (p_match_id NUMBER, p_top NUMBER DEFAULT 5) IS
        v_home_id  NUMBER;
        v_away_id  NUMBER;
        v_home_cid NUMBER;
        v_away_cid NUMBER;
        v_date     DATE;
        v_shown    NUMBER := 0;

        CURSOR c_candidates (cp_home_cid NUMBER, cp_away_cid NUMBER, cp_date DATE) IS
            SELECT r.referee_id, r.full_name, co.country_name, NVL(s.matches, 0) AS matches
            FROM   referees r
            JOIN   countries co ON co.country_id = r.country_id
            LEFT   JOIN v_referee_strictness s ON s.referee_id = r.referee_id
            WHERE  r.country_id NOT IN (NVL(cp_home_cid, -1), NVL(cp_away_cid, -1))
            AND    NOT EXISTS (SELECT 1
                               FROM   referee_appointments ra
                               JOIN   matches m ON m.match_id = ra.match_id
                               WHERE  ra.referee_id = r.referee_id
                               AND    ra.match_id  <> p_match_id
                               AND    ABS(m.match_date - cp_date) < 3)
            ORDER  BY NVL(s.matches, 0) DESC, r.full_name;
    BEGIN
        SELECT m.home_club_id, m.away_club_id, h.country_id, a.country_id, m.match_date
        INTO   v_home_id, v_away_id, v_home_cid, v_away_cid, v_date
        FROM   matches m
        JOIN   clubs h ON h.club_id = m.home_club_id
        JOIN   clubs a ON a.club_id = m.away_club_id
        WHERE  m.match_id = p_match_id;

        DBMS_OUTPUT.PUT_LINE(RPAD('Referee', 30) || RPAD('Country', 15) || RPAD('UCL games', 11) || 'Predicted cards');
        FOR r IN c_candidates(v_home_cid, v_away_cid, v_date) LOOP
            -- skip referees with a robust flag against either club
            IF robust_flag(r.referee_id, v_home_id) NOT LIKE '%ROBUST%'
               AND robust_flag(r.referee_id, v_away_id) NOT LIKE '%ROBUST%' THEN
                DBMS_OUTPUT.PUT_LINE(RPAD(r.full_name, 30) || RPAD(r.country_name, 15)
                                     || RPAD(r.matches, 11)
                                     || predict_match_cards(r.referee_id, p_match_id));
                v_shown := v_shown + 1;
                EXIT WHEN v_shown >= p_top;
            END IF;
        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20011, 'Match ' || p_match_id || ' does not exist.');
    END;


    -- the real appointment: advice first, then the insert (triggers have the last word)
    PROCEDURE appoint_referee (p_referee_id NUMBER, p_match_id NUMBER,
                               p_role VARCHAR2 DEFAULT 'MAIN') IS
    BEGIN
        check_appointment(p_referee_id, p_match_id);

        INSERT INTO referee_appointments (match_id, ref_role, referee_id)
        VALUES (p_match_id, p_role, p_referee_id);
        COMMIT;

        DBMS_OUTPUT.PUT_LINE('RESULT: appointed as ' || p_role || '.');
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK;
            DBMS_OUTPUT.PUT_LINE('RESULT: refused - role already filled or referee already in this match.');
        WHEN OTHERS THEN
            ROLLBACK;
            IF SQLCODE BETWEEN -20005 AND -20001 THEN
                DBMS_OUTPUT.PUT_LINE('RESULT: refused by business rule - ' || SQLERRM);
            ELSE
                RAISE;
            END IF;
    END;


    -- one-page profile
    PROCEDURE referee_report (p_referee_id NUMBER) IS
        v_s  v_referee_strictness%ROWTYPE;
        v_ha v_referee_home_away%ROWTYPE;
    BEGIN
        SELECT * INTO v_s FROM v_referee_strictness WHERE referee_id = p_referee_id;

        BEGIN
            SELECT * INTO v_ha FROM v_referee_home_away WHERE referee_id = p_referee_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN NULL;   -- no home/away data: fields stay empty
        END;

        DBMS_OUTPUT.PUT_LINE('Referee ............. ' || v_s.referee || ' (' || v_s.referee_country || ')');
        DBMS_OUTPUT.PUT_LINE('UCL matches ......... ' || v_s.matches);
        DBMS_OUTPUT.PUT_LINE('Cards per match ..... ' || v_s.cards_per_match
                             || '  (league ' || v_s.league_cards_per_match
                             || ', rank ' || v_s.strictness_rank || ')');
        DBMS_OUTPUT.PUT_LINE('Behaviour cards/match ' || v_s.behaviour_per_match);
        DBMS_OUTPUT.PUT_LINE('Sendings-off ........ ' || v_s.sendoffs);
        DBMS_OUTPUT.PUT_LINE('Cards to away teams . ' || v_ha.pct_to_away || '%  (league '
                             || v_ha.league_pct_to_away || '%, ' || v_ha.home_away_flag || ')');
        DBMS_OUTPUT.PUT_LINE('--- Clubs met 4+ times ---');

        FOR c IN (SELECT club_id, club_name, matches_together, observed_cards, expected_cards
                  FROM   v_referee_club_bias
                  WHERE  referee_id = p_referee_id AND matches_together >= 4
                  ORDER  BY observed_cards - expected_cards DESC) LOOP
            DBMS_OUTPUT.PUT_LINE('  ' || RPAD(c.club_name, 25) || c.matches_together || ' games, '
                                 || c.observed_cards || ' cards vs ' || c.expected_cards
                                 || ' expected  -> ' || robust_flag(p_referee_id, c.club_id));
        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('No matches found for referee ' || p_referee_id);
    END;

END pkg_referee_analysis;
/

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('PKG_REFEREE_ANALYSIS', 'PREDICTION_BACKTEST') ORDER BY object_type;
