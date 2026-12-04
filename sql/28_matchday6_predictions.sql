-- =====================================================================
--  28_matchday6_predictions.sql   (run as FOOTREF - after 27)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  REAL PREDICTIONS for Champions League Matchday 6 (8-9 Dec 2026).
--  Replaces script 26 (invented fixtures).
--
--  PART A (run now)
--    1. MATCH_PREDICTIONS: every prediction with the time it was made.
--       A trigger stamps the time itself, refuses a prediction after
--       kick-off (-20011) and refuses any change or delete (-20012),
--       so nobody can "fix" a prediction after the result is known.
--    2. pkg_predict
--         save_predictions  - predicts every scheduled match that has a
--                             MAIN referee, with TWO methods:
--                               model = clubs' card history x referee strictness
--                               naive = league average (the simple guess)
--         compare           - after the matches: predicted vs actual,
--                             average error of each method, the winner
--    3. the league admin schedules the 18 real fixtures (pkg_app.schedule_match)
--
--  PART B is script 29 (run on 6-7 Dec, when UEFA names the referees):
--    the referee manager appoints the real referees (pkg_app.appoint,
--    so rules R1-R5 are checked) and saves the predictions
--
--  Kick-off times are CET, as published by UEFA. Kigali is 1 hour later,
--  so the "before kick-off" check is 1 hour stricter here: safe side.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED


-- ---------------------------------------------------------------------
-- 1. TABLE: one prediction per match (+ the referee it was made for)
-- ---------------------------------------------------------------------
-- created only once: a re-run of this file never deletes saved predictions
DECLARE
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'MATCH_PREDICTIONS';
    IF v_n = 0 THEN
        EXECUTE IMMEDIATE 'CREATE TABLE match_predictions (
    prediction_id  NUMBER GENERATED ALWAYS AS IDENTITY,
    match_id       NUMBER       NOT NULL,
    referee_id     NUMBER       NOT NULL,
    model_cards    NUMBER(4,2)  NOT NULL,   -- method 1: our model
    naive_cards    NUMBER(4,2)  NOT NULL,   -- method 2: league average
    kickoff        DATE         NOT NULL,   -- copied from the match
    predicted_on   DATE         NOT NULL,   -- set by the trigger, never typed
    predicted_by   VARCHAR2(30) NOT NULL,   -- set by the trigger
    CONSTRAINT pk_match_predictions   PRIMARY KEY (prediction_id),
    CONSTRAINT uq_match_predictions   UNIQUE (match_id),
    CONSTRAINT fk_predictions_match   FOREIGN KEY (match_id)   REFERENCES matches (match_id),
    CONSTRAINT fk_predictions_referee FOREIGN KEY (referee_id) REFERENCES referees (referee_id),
    CONSTRAINT ck_predictions_cards   CHECK (model_cards >= 0 AND naive_cards >= 0),
    CONSTRAINT ck_predictions_before  CHECK (predicted_on < kickoff)
)';
    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 2. TRIGGER: a prediction is made before kick-off and never changed
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_prediction_lock
BEFORE INSERT OR UPDATE OR DELETE ON match_predictions
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        -- the time and the author come from the system, not from the caller
        :NEW.predicted_on := SYSDATE;
        :NEW.predicted_by := pkg_security.current_username;

        IF :NEW.predicted_on >= :NEW.kickoff THEN
            log_denied('MATCH_PREDICTIONS', 'INSERT', :NEW.match_id, 'prediction after kick-off');
            RAISE_APPLICATION_ERROR(-20011,
                'Match ' || :NEW.match_id || ' has already kicked off: too late to predict.');
        END IF;
    ELSE
        log_denied('MATCH_PREDICTIONS', CASE WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                   :OLD.match_id, 'predictions are locked');
        RAISE_APPLICATION_ERROR(-20012,
            'Predictions are locked: the one for match ' || :OLD.match_id
            || ' was saved on ' || TO_CHAR(:OLD.predicted_on, 'DD-MON HH24:MI') || '.');
    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 3. VIEW: each prediction next to what really happened
--    actual = cards in the card log (NULL until the match is PLAYED)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_prediction_results AS
SELECT p.match_id,
       m.match_date,
       h.club_name || ' v ' || a.club_name AS fixture,
       r.full_name                         AS referee,
       p.model_cards,
       p.naive_cards,
       p.predicted_on,
       p.predicted_by,
       m.status,
       CASE WHEN m.status = 'PLAYED'
            THEN (SELECT COUNT(*) FROM referee_card_log l WHERE l.match_id = p.match_id)
       END AS actual_cards
FROM   match_predictions p
JOIN   matches  m ON m.match_id   = p.match_id
JOIN   clubs    h ON h.club_id    = m.home_club_id
JOIN   clubs    a ON a.club_id    = m.away_club_id
JOIN   referees r ON r.referee_id = p.referee_id;


-- ---------------------------------------------------------------------
-- 4. PACKAGE
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_predict AS

    -- predict every SCHEDULED match that has a MAIN referee and no prediction yet
    PROCEDURE save_predictions;

    -- predicted vs actual for the matches already played
    PROCEDURE compare;

END pkg_predict;
/


CREATE OR REPLACE PACKAGE BODY pkg_predict AS

    PROCEDURE say (p_text VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_text);
    END;


    PROCEDURE save_predictions IS
        v_model NUMBER;
        v_naive NUMBER;
        v_n     NUMBER := 0;
    BEGIN
        pkg_security.require_role('SAVE_PREDICTIONS', 'REF_MANAGER,LEAGUE_ADMIN');

        say(RPAD('Match', 11) || RPAD('Kick-off (CET)', 18) || RPAD('Fixture', 46)
            || RPAD('Referee', 24) || RPAD('Model', 7) || 'League avg');

        FOR m IN (SELECT m.match_id, m.match_date, ra.referee_id, rf.full_name AS referee,
                         h.club_name || ' v ' || a.club_name AS fixture
                  FROM   matches m
                  JOIN   referee_appointments ra ON ra.match_id = m.match_id AND ra.ref_role = 'MAIN'
                  JOIN   referees rf ON rf.referee_id = ra.referee_id
                  JOIN   clubs h     ON h.club_id     = m.home_club_id
                  JOIN   clubs a     ON a.club_id     = m.away_club_id
                  WHERE  m.status = 'SCHEDULED'
                  AND    NOT EXISTS (SELECT 1 FROM match_predictions p WHERE p.match_id = m.match_id)
                  ORDER  BY m.match_date, m.match_id) LOOP

            -- both methods use only matches played before kick-off
            v_model := pkg_referee_analysis.predict_match_cards(m.referee_id, m.match_id);
            v_naive := ROUND(2 * pkg_referee_analysis.league_rate(m.match_date), 2);

            -- trg_prediction_lock stamps the time and refuses a late prediction
            INSERT INTO match_predictions (match_id, referee_id, model_cards, naive_cards, kickoff)
            VALUES (m.match_id, m.referee_id, v_model, v_naive, m.match_date);
            v_n := v_n + 1;

            say(RPAD(m.match_id, 11) || RPAD(TO_CHAR(m.match_date, 'DD-MON HH24:MI'), 18)
                || RPAD(SUBSTR(m.fixture, 1, 45), 46) || RPAD(SUBSTR(m.referee, 1, 23), 24)
                || RPAD(v_model, 7) || v_naive);
        END LOOP;

        pkg_security.log_action('SAVE_PREDICTIONS', v_n || ' predictions saved');
        COMMIT;
        say(v_n || ' prediction(s) saved on ' || TO_CHAR(SYSDATE, 'DD-MON-YYYY HH24:MI')
            || '. They are locked from now on.');
    END;


    PROCEDURE compare IS
        v_n          NUMBER := 0;
        v_err_model  NUMBER := 0;
        v_err_naive  NUMBER := 0;
        v_wins       NUMBER := 0;
    BEGIN
        pkg_security.require_role('COMPARE_PREDICTIONS', 'REF_MANAGER,LEAGUE_ADMIN,CLUB_ANALYST');

        say(RPAD('Fixture', 46) || RPAD('Referee', 24) || RPAD('Model', 7)
            || RPAD('Lg avg', 8) || RPAD('Actual', 8) || 'Closer');

        FOR r IN (SELECT * FROM v_prediction_results
                  WHERE  actual_cards IS NOT NULL
                  ORDER  BY match_date, match_id) LOOP
            v_n         := v_n + 1;
            v_err_model := v_err_model + ABS(r.model_cards - r.actual_cards);
            v_err_naive := v_err_naive + ABS(r.naive_cards - r.actual_cards);
            IF ABS(r.model_cards - r.actual_cards) < ABS(r.naive_cards - r.actual_cards) THEN
                v_wins := v_wins + 1;
            END IF;

            say(RPAD(SUBSTR(r.fixture, 1, 45), 46) || RPAD(SUBSTR(r.referee, 1, 23), 24)
                || RPAD(r.model_cards, 7) || RPAD(r.naive_cards, 8) || RPAD(r.actual_cards, 8)
                || CASE WHEN ABS(r.model_cards - r.actual_cards) < ABS(r.naive_cards - r.actual_cards)
                        THEN 'model'
                        WHEN ABS(r.model_cards - r.actual_cards) > ABS(r.naive_cards - r.actual_cards)
                        THEN 'league avg'
                        ELSE 'tie' END);
        END LOOP;

        IF v_n = 0 THEN
            say('No predicted match has been played yet.');
            RETURN;
        END IF;

        -- MAE = mean absolute error: on average, how many cards off
        say('Matches compared ................ ' || v_n);
        say('Average error, model ............ ' || ROUND(v_err_model / v_n, 2) || ' cards');
        say('Average error, league average ... ' || ROUND(v_err_naive / v_n, 2) || ' cards');
        say('Model closer in ................. ' || v_wins || ' of ' || v_n || ' matches');
    END;

END pkg_predict;
/

GRANT SELECT ON v_prediction_results TO role_league_admin, role_ref_manager;


-- ---------------------------------------------------------------------
-- 5. THE LEAGUE ADMIN SCHEDULES THE 18 REAL FIXTURES
--    (official UEFA schedule, League phase Matchday 6, times CET)
--    Clubs are looked up through UEFA_CLUB_MAP (script 27), so each name
--    gives exactly one club. Safe to re-run: a fixture already there is skipped.
-- ---------------------------------------------------------------------
DECLARE
    TYPE t_fixture IS RECORD (home VARCHAR2(60), away VARCHAR2(60), kickoff VARCHAR2(16));
    TYPE t_list    IS TABLE OF t_fixture;

    v_list t_list := t_list(
        -- Tuesday 8 December
        t_fixture('Viking FK',           'Feyenoord Rotterdam',  '2026-12-08 18:45'),
        t_fixture('Villarreal CF',       'Sabah Masazir',        '2026-12-08 18:45'),
        t_fixture('AEK Athens',          'Galatasaray Istanbul', '2026-12-08 21:00'),
        t_fixture('AS Roma',             'Sporting CP',          '2026-12-08 21:00'),
        t_fixture('Aston Villa',         'Paris Saint-Germain',  '2026-12-08 21:00'),
        t_fixture('FC Barcelona',        'Manchester City',      '2026-12-08 21:00'),
        t_fixture('Bayern Munich',       'Slavia Prague',        '2026-12-08 21:00'),
        t_fixture('Manchester United',   'RB Leipzig',           '2026-12-08 21:00'),
        t_fixture('SSC Napoli',          'Club Brugge',          '2026-12-08 21:00'),
        -- Wednesday 9 December
        t_fixture('Real Betis Seville',  'Como 1907',            '2026-12-09 18:45'),
        t_fixture('SK Slovan Bratislava','FC Shakhtar Donetsk',  '2026-12-09 18:45'),
        t_fixture('Arsenal FC',          'Real Madrid',          '2026-12-09 21:00'),
        t_fixture('Borussia Dortmund',   'Inter Milano',         '2026-12-09 21:00'),
        t_fixture('LASK Linz',           'Fenerbahce Istanbul',  '2026-12-09 21:00'),
        t_fixture('Liverpool FC',        'FC Porto',             '2026-12-09 21:00'),
        t_fixture('Racing Club De Lens', 'Bodoe/Glimt',          '2026-12-09 21:00'),
        t_fixture('PSV Eindhoven',       'Atletico Madrid',      '2026-12-09 21:00'),
        t_fixture('VfB Stuttgart',       'Lille OSC',            '2026-12-09 21:00'));

    v_home  NUMBER;
    v_away  NUMBER;
    v_date  DATE;
    v_n     NUMBER;
BEGIN
    FOR i IN 1 .. v_list.COUNT LOOP
        SELECT club_id INTO v_home FROM uefa_club_map WHERE club_name = v_list(i).home;
        SELECT club_id INTO v_away FROM uefa_club_map WHERE club_name = v_list(i).away;
        v_date := TO_DATE(v_list(i).kickoff, 'YYYY-MM-DD HH24:MI');

        SELECT COUNT(*) INTO v_n FROM matches
        WHERE  home_club_id = v_home AND away_club_id = v_away AND TRUNC(match_date) = TRUNC(v_date);

        IF v_n = 0 THEN
            -- the normal user action (role check, season, home stadium)
            pkg_app.schedule_match(TO_CHAR(v_home), TO_CHAR(v_away), v_date);
        ELSE
            DBMS_OUTPUT.PUT_LINE('Already scheduled: ' || v_list(i).home || ' v ' || v_list(i).away);
        END IF;
    END LOOP;

    -- the official round name
    UPDATE matches
    SET    round_label = 'League phase - Matchday 6'
    WHERE  season_id = 2026 AND status = 'SCHEDULED'
    AND    TRUNC(match_date) IN (DATE '2026-12-08', DATE '2026-12-09');
    COMMIT;
END;
/

-- the 18 fixtures, no referee yet
EXEC pkg_app.upcoming_matches;


-- ---------------------------------------------------------------------
-- 6. CHECKS
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('MATCH_PREDICTIONS', 'TRG_PREDICTION_LOCK', 'V_PREDICTION_RESULTS', 'PKG_PREDICT')
ORDER  BY object_type, object_name;

-- should be 18 rows, all SCHEDULED
SELECT m.match_id, TO_CHAR(m.match_date, 'DD-MON HH24:MI') AS kickoff_cet,
       h.club_name AS home, a.club_name AS away, m.round_label
FROM   matches m
JOIN   clubs h ON h.club_id = m.home_club_id
JOIN   clubs a ON a.club_id = m.away_club_id
WHERE  m.round_label = 'League phase - Matchday 6'
ORDER  BY m.match_date, m.match_id;
