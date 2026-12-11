-- =====================================================================
--  31_demo_video.sql   (run as FOOTREF, one step at a time)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  For each step: select its lines, press F5, then clear the output.
--  Steps 1, 2, 3, 10, 12 and 13 are outside SQL Developer.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED


-- =====================================================================
-- CHECK - run once BEFORE recording (not in the video)
-- =====================================================================
PURGE RECYCLEBIN;

SELECT away_club_id FROM matches WHERE match_id = 900000019;   -- expect 418 (Real Madrid)
SELECT full_name FROM players WHERE player_id = 342229;          -- expect Kylian Mbappe
SELECT s.capacity FROM matches m JOIN stadiums s ON s.stadium_id = m.stadium_id
WHERE  m.match_id = 900000019;                                   -- expect about 60000 (Emirates Stadium)








-- ---------------------------------------------------------------------
-- STEP 4 - every table has its keys and checks
-- ---------------------------------------------------------------------
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END) AS pk,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END) AS fk,
       COUNT(CASE WHEN constraint_type = 'C' THEN 1 END) AS chk
FROM   user_constraints
WHERE  table_name NOT LIKE 'STG%'
GROUP  BY table_name
ORDER  BY table_name;















-- ---------------------------------------------------------------------
-- STEP 5 - the live load 
-- ---------------------------------------------------------------------
EXEC pkg_load.run_load(p_user_id => 1);

-- bad rows are kept, with the reason
SELECT issue_type, source_key, details
FROM   data_quality_log
WHERE  action_taken = 'REJECTED' AND ROWNUM <= 3;

SELECT issue_type, source_key, details
FROM   data_quality_log
WHERE  ROWNUM <= 3;




















-- ---------------------------------------------------------------------
-- STEP 6 - break two rules
-- ---------------------------------------------------------------------
-- R1: the referee may not come from the same country as a club (trg_appointment_rules)
EXEC pkg_security.act_as('U_REF_MANAGER');
EXEC pkg_app.appoint('Felix Zwayer', 900000029);

-- the right way: a neutral referee passes every check
EXEC pkg_app.check_referee('Danny Makkelie', 900000029);

-- R8: only a league admin may change a confirmed result (trg_match_checks)
UPDATE matches SET home_goals = 5 WHERE match_id = 900000019;

















-- ---------------------------------------------------------------------
-- STEP 7 - an inactive account and a wrong role are stopped
-- ---------------------------------------------------------------------
EXEC pkg_security.act_as('U_OLD_ANALYST');
EXEC pkg_app.my_club_summary;

EXEC pkg_security.act_as('U_VIEWER');
EXEC pkg_app.bias_review;

-- the right user: the club analyst sees his own club
EXEC pkg_security.act_as('U_CLUB_ANALYST');
EXEC pkg_app.my_club_summary;















-- ---------------------------------------------------------------------
-- STEP 8 - triggers
-- ---------------------------------------------------------------------
-- trg_card_discipline: a red card creates a suspension for the next match
EXEC pkg_security.act_as('FOOTREF');

INSERT INTO match_events (match_id, club_id, player_id, event_type, minute, description)
VALUES (900000019, 418, 342229, 'CARD', 88, 'Red card , Violent conduct');   -- Mbappe, Real Madrid

SELECT player_id, reason, status FROM player_suspensions WHERE source_match_id = 900000019;

ROLLBACK;   -- only a demo

-- all the triggers of the system
SELECT trigger_name, triggering_event, table_name FROM user_triggers ORDER BY table_name;

















-- ---------------------------------------------------------------------
-- STEP 9 - the history: who, what, when
-- ---------------------------------------------------------------------
SELECT action_time, app_user, operation, table_name, status, message
FROM   audit_log
ORDER  BY audit_id DESC
FETCH  FIRST 5 ROWS ONLY;



















-- ---------------------------------------------------------------------
-- STEP 11 - predictions
-- ---------------------------------------------------------------------
-- two methods on Matchday 6: our model vs the league average
EXEC pkg_security.act_as('U_REF_MANAGER');
EXEC pkg_predict.compare('TEST');

-- Matchday 7 forecasts, saved before kick-off
SELECT fixture, model_cards, naive_cards, made_on
FROM   v_prediction_results
WHERE  kind = 'FORECAST';

-- a saved forecast can never be changed (trg_prediction_lock)
UPDATE match_predictions SET model_cards = 0;


















-- ---------------------------------------------------------------------
-- STEP 14 - change a rule live
-- ---------------------------------------------------------------------
--"change rule R7 from 100% to 90% of the stadium"
EXEC pkg_security.act_as('FOOTREF');

UPDATE matches SET attendance = 58000 WHERE match_id = 900000019;   -- about 95% full: accepted
ROLLBACK;

CREATE OR REPLACE PACKAGE pkg_rules AS
    c_min_rest_days      CONSTANT NUMBER := 3;
    c_max_fill_pct       CONSTANT NUMBER := 100;    -- was 100 (rule R7)
    c_high_forecast_pct  CONSTANT NUMBER := 125;
END pkg_rules;
/

UPDATE matches SET attendance = 58000 WHERE match_id = 900000019;   -- now refused: ORA-20007









