-- =====================================================================
--  29_matchday6_referees.sql   (run as FOOTREF - on 6-7 Dec 2026, after 28)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  When UEFA names the Matchday 6 referees:
--    1. the referee manager appoints them (pkg_app.appoint: R1-R5 checked)
--    2. the predictions are saved and locked BEFORE kick-off
--
--  Before running:
--    - fill in the 18 referee names below ('?' = skipped for now)
--    - a referee the system does not know yet: add him first, e.g.
--        EXEC pkg_security.act_as('U_REF_MANAGER');
--        EXEC pkg_app.add_referee('Full Name', 'Country');
--  Safe to re-run: a match that already has its referee is skipped,
--  and a match is never predicted twice.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

EXEC pkg_security.act_as('U_REF_MANAGER');

DECLARE
    TYPE t_pair IS RECORD (home VARCHAR2(60), referee VARCHAR2(60));
    TYPE t_list IS TABLE OF t_pair;

    v_list t_list := t_list(
        t_pair('Viking FK',            '?'),
        t_pair('Villarreal CF',        '?'),
        t_pair('AEK Athens',           '?'),
        t_pair('AS Roma',              '?'),
        t_pair('Aston Villa',          '?'),
        t_pair('FC Barcelona',         '?'),
        t_pair('Bayern Munich',        '?'),
        t_pair('Manchester United',    '?'),
        t_pair('SSC Napoli',           '?'),
        t_pair('Real Betis Seville',   '?'),
        t_pair('SK Slovan Bratislava', '?'),
        t_pair('Arsenal FC',           '?'),
        t_pair('Borussia Dortmund',    '?'),
        t_pair('LASK Linz',            '?'),
        t_pair('Liverpool FC',         '?'),
        t_pair('Racing Club De Lens',  '?'),
        t_pair('PSV Eindhoven',        '?'),
        t_pair('VfB Stuttgart',        '?'));

    v_match NUMBER;
    v_done  NUMBER;
BEGIN
    FOR i IN 1 .. v_list.COUNT LOOP
        IF v_list(i).referee <> '?' THEN
            SELECT m.match_id INTO v_match
            FROM   matches m JOIN uefa_club_map c ON c.club_id = m.home_club_id
            WHERE  c.club_name = v_list(i).home
            AND    m.round_label = 'League phase - Matchday 6';

            SELECT COUNT(*) INTO v_done FROM referee_appointments
            WHERE  match_id = v_match AND ref_role = 'MAIN';

            -- the normal user action: rules R1-R5 are checked by the trigger
            IF v_done = 0 THEN
                pkg_app.appoint(v_list(i).referee, v_match);
            END IF;
        END IF;
    END LOOP;
END;
/

-- predictions, saved and locked BEFORE kick-off
EXEC pkg_predict.save_predictions;

-- proof: a saved prediction cannot be changed (expect ORA-20012)
UPDATE match_predictions SET model_cards = 0 WHERE ROWNUM = 1;

EXEC pkg_security.act_as('FOOTREF');

-- check: 18 locked predictions, each made before its kick-off
SELECT fixture, referee, model_cards, naive_cards,
       TO_CHAR(predicted_on, 'DD-MON HH24:MI') AS predicted_on,
       TO_CHAR(match_date,   'DD-MON HH24:MI') AS kickoff_cet
FROM   v_prediction_results
ORDER  BY match_date, match_id;
