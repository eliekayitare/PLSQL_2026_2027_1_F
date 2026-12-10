-- =====================================================================
--  29_matchday6_results_md7_forecasts.sql   (run as FOOTREF - after 28)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  Matchday 6 was played while I had exams, so it is used as a TEST.
--  Run the whole file once with F5. Every step uses the system's own
--  procedures, so all rules, triggers and the audit log apply.
--
--  PART 1  predictions can now be made without a referee (forecasts far
--          ahead), and "test" predictions are kept apart from locked ones
--  PART 2  MATCHDAY 6 (played 8-9 Dec 2026) - a TEST on real games
--          a. the referee manager appoints the 18 official UEFA referees
--          b. the model predicts each match using ONLY matches played
--             before it (computed now, so NOT locked: shown as TEST)
--          c. the league admin records the 18 results and 83 cards
--             (source: live sports-data feed, file uefa_2026_md6_cards.csv)
--  PART 3  MATCHDAY 7 (19-20 Jan 2027) - REAL FORECASTS of the future
--          18 fixtures scheduled, forecasts saved and LOCKED today
--          (the referees are named only in January: average referee)
--  PART 4  results: predicted vs actual, and the locked forecasts
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED


-- =====================================================================
-- PART 1 - STRUCTURE
-- =====================================================================

-- 1a. a forecast made before the referee is known has no referee yet
DECLARE
    v_null VARCHAR2(1);
BEGIN
    SELECT nullable INTO v_null FROM user_tab_columns
    WHERE  table_name = 'MATCH_PREDICTIONS' AND column_name = 'REFEREE_ID';
    IF v_null = 'N' THEN
        EXECUTE IMMEDIATE 'ALTER TABLE match_predictions MODIFY referee_id NULL';
    END IF;
END;
/

-- 1b. TEST predictions: made after kick-off, with data from before kick-off.
--     Kept in their own table so they can never pass as locked forecasts.
DECLARE
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'PREDICTION_TESTS';
    IF v_n = 0 THEN
        EXECUTE IMMEDIATE '
        CREATE TABLE prediction_tests (
            match_id     NUMBER       NOT NULL,
            referee_id   NUMBER       NOT NULL,
            model_cards  NUMBER(4,2)  NOT NULL,
            naive_cards  NUMBER(4,2)  NOT NULL,
            computed_on  DATE DEFAULT SYSDATE NOT NULL,
            CONSTRAINT pk_prediction_tests PRIMARY KEY (match_id),
            CONSTRAINT fk_ptests_match     FOREIGN KEY (match_id)   REFERENCES matches (match_id),
            CONSTRAINT fk_ptests_referee   FOREIGN KEY (referee_id) REFERENCES referees (referee_id))';
    END IF;
END;
/

-- 1c. one view for both kinds: FORECAST (locked, before kick-off) and TEST
CREATE OR REPLACE VIEW v_prediction_results AS
SELECT 'FORECAST'                          AS kind,
       p.match_id, m.match_date, m.round_label,
       h.club_name || ' v ' || a.club_name AS fixture,
       NVL(r.full_name, '(not named yet)') AS referee,
       p.model_cards, p.naive_cards,
       p.predicted_on                      AS made_on,
       m.status,
       CASE WHEN m.status = 'PLAYED'
            THEN (SELECT COUNT(*) FROM referee_card_log l WHERE l.match_id = p.match_id)
       END                                 AS actual_cards
FROM   match_predictions p
JOIN   matches m ON m.match_id = p.match_id
JOIN   clubs   h ON h.club_id  = m.home_club_id
JOIN   clubs   a ON a.club_id  = m.away_club_id
LEFT   JOIN referees r ON r.referee_id = p.referee_id
UNION ALL
SELECT 'TEST',
       t.match_id, m.match_date, m.round_label,
       h.club_name || ' v ' || a.club_name,
       r.full_name,
       t.model_cards, t.naive_cards,
       t.computed_on,
       m.status,
       CASE WHEN m.status = 'PLAYED'
            THEN (SELECT COUNT(*) FROM referee_card_log l WHERE l.match_id = t.match_id)
       END
FROM   prediction_tests t
JOIN   matches  m ON m.match_id   = t.match_id
JOIN   clubs    h ON h.club_id    = m.home_club_id
JOIN   clubs    a ON a.club_id    = m.away_club_id
JOIN   referees r ON r.referee_id = t.referee_id;


-- 1d. pkg_predict, version 2
CREATE OR REPLACE PACKAGE pkg_predict AS

    -- LOCKED forecasts for every SCHEDULED match without one
    -- (with its referee if appointed, otherwise an average referee)
    PROCEDURE save_predictions;

    -- TEST predictions for the SCHEDULED matches of one round that have a
    -- referee, using only matches played before each kick-off
    PROCEDURE test_predictions (p_round VARCHAR2);

    -- predicted vs actual; p_kind = 'FORECAST', 'TEST' or NULL (both)
    PROCEDURE compare (p_kind VARCHAR2 DEFAULT NULL);

END pkg_predict;
/

CREATE OR REPLACE PACKAGE BODY pkg_predict AS

    PROCEDURE say (p_text VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_text);
    END;

    -- the model: with a referee -> clubs x referee; without -> clubs only
    FUNCTION model_cards (p_referee NUMBER, p_match NUMBER) RETURN NUMBER IS
        v_date DATE;  v_home NUMBER;  v_away NUMBER;
    BEGIN
        IF p_referee IS NOT NULL THEN
            RETURN pkg_referee_analysis.predict_match_cards(p_referee, p_match);
        END IF;
        SELECT match_date, home_club_id, away_club_id INTO v_date, v_home, v_away
        FROM   matches WHERE match_id = p_match;
        RETURN ROUND(pkg_referee_analysis.club_rate(v_home, v_date)
                   + pkg_referee_analysis.club_rate(v_away, v_date), 2);
    END;

    -- the simple guess: the league average per match
    FUNCTION naive_cards (p_match NUMBER) RETURN NUMBER IS
        v_date DATE;
    BEGIN
        SELECT match_date INTO v_date FROM matches WHERE match_id = p_match;
        RETURN ROUND(2 * pkg_referee_analysis.league_rate(v_date), 2);
    END;


    PROCEDURE save_predictions IS
        v_model NUMBER;  v_naive NUMBER;  v_n NUMBER := 0;
    BEGIN
        pkg_security.require_role('SAVE_PREDICTIONS', 'REF_MANAGER,LEAGUE_ADMIN');
        say(RPAD('Kick-off (CET)', 16) || RPAD('Fixture', 46) || RPAD('Referee', 22)
            || RPAD('Model', 7) || 'League avg');

        FOR m IN (SELECT m.match_id, m.match_date, ra.referee_id, rf.full_name AS referee,
                         h.club_name || ' v ' || a.club_name AS fixture
                  FROM   matches m
                  JOIN   clubs h ON h.club_id = m.home_club_id
                  JOIN   clubs a ON a.club_id = m.away_club_id
                  LEFT   JOIN referee_appointments ra ON ra.match_id = m.match_id AND ra.ref_role = 'MAIN'
                  LEFT   JOIN referees rf ON rf.referee_id = ra.referee_id
                  WHERE  m.status = 'SCHEDULED'
                  AND    NOT EXISTS (SELECT 1 FROM match_predictions p WHERE p.match_id = m.match_id)
                  ORDER  BY m.match_date, m.match_id) LOOP

            v_model := model_cards(m.referee_id, m.match_id);
            v_naive := naive_cards(m.match_id);

            -- trg_prediction_lock stamps the time and refuses a late one (-20011)
            INSERT INTO match_predictions (match_id, referee_id, model_cards, naive_cards, kickoff)
            VALUES (m.match_id, m.referee_id, v_model, v_naive, m.match_date);
            v_n := v_n + 1;

            say(RPAD(TO_CHAR(m.match_date, 'DD-MON HH24:MI'), 16) || RPAD(SUBSTR(m.fixture, 1, 45), 46)
                || RPAD(SUBSTR(NVL(m.referee, '(not named yet)'), 1, 21), 22)
                || RPAD(v_model, 7) || v_naive);
        END LOOP;

        pkg_security.log_action('SAVE_PREDICTIONS', v_n || ' forecasts saved');
        COMMIT;
        say(v_n || ' forecast(s) saved on ' || TO_CHAR(SYSDATE, 'DD-MON-YYYY HH24:MI')
            || ' - locked from now on.');
    END;


    PROCEDURE test_predictions (p_round VARCHAR2) IS
        v_n NUMBER := 0;
    BEGIN
        pkg_security.require_role('TEST_PREDICTIONS', 'REF_MANAGER,LEAGUE_ADMIN');

        -- only matches not played yet in the database: then no later data can leak in
        FOR m IN (SELECT m.match_id, ra.referee_id
                  FROM   matches m
                  JOIN   referee_appointments ra ON ra.match_id = m.match_id AND ra.ref_role = 'MAIN'
                  WHERE  m.round_label = p_round
                  AND    m.status = 'SCHEDULED'
                  AND    NOT EXISTS (SELECT 1 FROM prediction_tests t WHERE t.match_id = m.match_id)) LOOP
            INSERT INTO prediction_tests (match_id, referee_id, model_cards, naive_cards)
            VALUES (m.match_id, m.referee_id, model_cards(m.referee_id, m.match_id), naive_cards(m.match_id));
            v_n := v_n + 1;
        END LOOP;

        pkg_security.log_action('TEST_PREDICTIONS', v_n || ' test predictions for ' || p_round);
        COMMIT;
        say(v_n || ' test prediction(s) computed for ' || p_round || '.');
    END;


    PROCEDURE compare (p_kind VARCHAR2 DEFAULT NULL) IS
        v_n NUMBER := 0;  v_err_model NUMBER := 0;  v_err_naive NUMBER := 0;  v_wins NUMBER := 0;
        v_ties NUMBER := 0;
    BEGIN
        pkg_security.require_role('COMPARE_PREDICTIONS', 'REF_MANAGER,LEAGUE_ADMIN,CLUB_ANALYST');
        say(RPAD('Kind', 10) || RPAD('Fixture', 44) || RPAD('Referee', 22) || RPAD('Model', 7)
            || RPAD('Lg avg', 8) || RPAD('Actual', 8) || 'Closer');

        FOR r IN (SELECT * FROM v_prediction_results
                  WHERE  actual_cards IS NOT NULL
                  AND   (p_kind IS NULL OR kind = UPPER(p_kind))
                  ORDER  BY match_date, match_id) LOOP
            v_n         := v_n + 1;
            v_err_model := v_err_model + ABS(r.model_cards - r.actual_cards);
            v_err_naive := v_err_naive + ABS(r.naive_cards - r.actual_cards);

            say(RPAD(r.kind, 10) || RPAD(SUBSTR(r.fixture, 1, 43), 44) || RPAD(SUBSTR(r.referee, 1, 21), 22)
                || RPAD(r.model_cards, 7) || RPAD(r.naive_cards, 8) || RPAD(r.actual_cards, 8)
                || CASE WHEN ABS(r.model_cards - r.actual_cards) < ABS(r.naive_cards - r.actual_cards)
                        THEN 'model'
                        WHEN ABS(r.model_cards - r.actual_cards) > ABS(r.naive_cards - r.actual_cards)
                        THEN 'league avg'
                        ELSE 'tie' END);

            IF ABS(r.model_cards - r.actual_cards) < ABS(r.naive_cards - r.actual_cards) THEN
                v_wins := v_wins + 1;
            ELSIF ABS(r.model_cards - r.actual_cards) = ABS(r.naive_cards - r.actual_cards) THEN
                v_ties := v_ties + 1;
            END IF;
        END LOOP;

        IF v_n = 0 THEN
            say('No predicted match has been played yet.');
            RETURN;
        END IF;

        -- MAE = mean absolute error: on average, how many cards off
        say('Matches compared ................ ' || v_n);
        say('Average error, model ............ ' || ROUND(v_err_model / v_n, 2) || ' cards');
        say('Average error, league average ... ' || ROUND(v_err_naive / v_n, 2) || ' cards');
        say('Model closer in ................. ' || v_wins || ' of ' || v_n || ' matches'
            || CASE WHEN v_ties > 0 THEN ' (' || v_ties || ' ties)' END);
    END;

END pkg_predict;
/


-- =====================================================================
-- PART 2a - MATCHDAY 6: THE REFEREE MANAGER APPOINTS THE OFFICIAL REFEREES
--   (UEFA.com "Who is the referee?" - Matchday 6)
--   A referee new to the system is added first, with his nationality.
--   Rules R1 (neutral), R2 (before kick-off), R4 (rest days) and R5 are
--   checked by trg_appointment_rules as usual.
-- =====================================================================
EXEC pkg_security.act_as('U_REF_MANAGER');

DECLARE
    TYPE t_row  IS RECORD (home VARCHAR2(60), referee VARCHAR2(60), country VARCHAR2(80));
    TYPE t_list IS TABLE OF t_row;

    -- home club (as in UEFA_CLUB_MAP) | referee | country (other spellings after "/")
    v_list t_list := t_list(
        t_row('Viking FK',            'Andrea Colombo',      'Italy'),
        t_row('Villarreal CF',        'Irfan Peljto',        'Bosnia and Herzegovina/Bosnia-Herzegovina'),
        t_row('AEK Athens',           'Sandro Schärer',      'Switzerland'),
        t_row('AS Roma',              'István Kovács',       'Romania'),
        t_row('Aston Villa',          'Alejandro Hernández', 'Spain'),
        t_row('FC Barcelona',         'Clément Turpin',      'France'),
        t_row('Bayern Munich',        'Goga Kikacheishvili', 'Georgia'),
        t_row('Manchester United',    'Davide Massa',        'Italy'),
        t_row('SSC Napoli',           'Felix Zwayer',        'Germany'),
        t_row('Real Betis Seville',   'François Letexier',   'France'),
        t_row('SK Slovan Bratislava', 'Tobias Stieler',      'Germany'),
        t_row('Arsenal FC',           'Sven Jablonski',      'Germany'),
        t_row('Borussia Dortmund',    'Michael Oliver',      'England'),
        t_row('LASK Linz',            'João Pinheiro',       'Portugal'),
        t_row('Liverpool FC',         'Serdar Gözübüyük',    'Netherlands'),
        t_row('PSV Eindhoven',        'Umut Meler',          'Turkey/Türkiye'),
        t_row('Racing Club De Lens',  'Danny Makkelie',      'Netherlands'),
        t_row('VfB Stuttgart',        'Donatas Rumšas',      'Lithuania'));

    v_match    NUMBER;
    v_country  NUMBER;
    v_ref      NUMBER;
    v_name     referees.full_name%TYPE;
    v_cname    countries.country_name%TYPE;
    v_n        NUMBER;

    -- country by any of its spellings ("A/B"); added if we do not have it
    FUNCTION find_country (p_names VARCHAR2) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT MIN(country_id) INTO v_id FROM countries
        WHERE  '/' || pkg_uefa.plain(p_names) || '/' LIKE '%/' || pkg_uefa.plain(country_name) || '/%';
        IF v_id IS NULL THEN
            INSERT INTO countries (country_name) VALUES (REGEXP_SUBSTR(p_names, '[^/]+'))
            RETURNING country_id INTO v_id;
        END IF;
        RETURN v_id;
    END;
BEGIN
    FOR i IN 1 .. v_list.COUNT LOOP
        SELECT m.match_id INTO v_match
        FROM   matches m JOIN uefa_club_map c ON c.club_id = m.home_club_id
        WHERE  c.club_name = v_list(i).home AND m.round_label = 'League phase - Matchday 6';

        SELECT COUNT(*) INTO v_n FROM referee_appointments WHERE match_id = v_match AND ref_role = 'MAIN';

        IF v_n = 0 THEN
            v_country := find_country(v_list(i).country);

            -- the referee we already know: same name (accents ignored), a longer
            -- form of it ("Alejandro Hernandez Hernandez"), or same surname + country
            SELECT MIN(referee_id), COUNT(*) INTO v_ref, v_n
            FROM   referees
            WHERE  pkg_uefa.plain(full_name) LIKE '%' || pkg_uefa.plain(v_list(i).referee) || '%'
            OR     referee_id IN (SELECT referee_id FROM referee_aliases
                                  WHERE  pkg_uefa.plain(alias_name) = pkg_uefa.plain(v_list(i).referee))
            OR    (pkg_uefa.surname(full_name) = pkg_uefa.surname(v_list(i).referee)
                   AND country_id = v_country);

            IF v_n = 0 THEN
                -- new to the system: the normal user action
                SELECT country_name INTO v_cname FROM countries WHERE country_id = v_country;
                pkg_app.add_referee(v_list(i).referee, v_cname);
                SELECT referee_id INTO v_ref FROM referees WHERE full_name = v_list(i).referee;
            END IF;

            SELECT full_name INTO v_name FROM referees WHERE referee_id = v_ref;
            pkg_app.appoint(v_name, v_match);
        END IF;
    END LOOP;
END;
/


-- =====================================================================
-- PART 2b - MATCHDAY 6: TEST PREDICTIONS
--   Computed now, BEFORE the results are entered, from matches played
--   before each kick-off only. Not locked (made after kick-off): TEST.
-- =====================================================================
EXEC pkg_predict.test_predictions('League phase - Matchday 6');


-- =====================================================================
-- PART 2c - MATCHDAY 6: THE LEAGUE ADMIN RECORDS RESULTS AND CARDS
--   Cards go in as new data, so trg_log_card fills the card log and
--   trg_card_discipline creates the real suspensions for Matchday 7.
--   Cards shown to staff are not player cards: flagged, not loaded.
-- =====================================================================
EXEC pkg_security.act_as('FOOTREF');

-- the 83 card rows of uefa_2026_md6_cards.csv (source_id = feed match id)
CREATE GLOBAL TEMPORARY TABLE tmp_md6_cards (
    source_id VARCHAR2(20), club_name VARCHAR2(60), person_name VARCHAR2(100),
    minute NUMBER, card_type VARCHAR2(13), is_staff VARCHAR2(1)
) ON COMMIT PRESERVE ROWS;

INSERT INTO tmp_md6_cards VALUES ('74166050','Feyenoord Rotterdam','Charles Vanhoutte',61,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166050','Viking FK','Gianni Stensness',75,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166050','Feyenoord Rotterdam','Oussama Targhalline',80,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166050','Feyenoord Rotterdam','Luciano Valente',89,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166052','Villarreal CF','Sergi Cardona',11,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166052','Villarreal CF','Carlos Romero',60,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166052','Villarreal CF','Tani Oluwaseyi',69,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166052','Villarreal CF','Carlos Romero',88,'SECOND_YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166052','Sabah Masazir','Junior Almeida',95,'RED','N');
INSERT INTO tmp_md6_cards VALUES ('74166054','AEK Athens','Harold Moukoudi',22,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166054','Galatasaray Istanbul','Davinson Sanchez',24,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166054','Galatasaray Istanbul','Roland Sallai',35,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166054','AEK Athens','Filipe Relvas',61,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166054','Galatasaray Istanbul','Eren Elmali',91,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166054','AEK Athens','Lazaros Rota',94,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166054','AEK Athens','Lazaros Rota',98,'SECOND_YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','Sporting CP','Eduardo Felicissimo',16,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','AS Roma','Mario Hermoso',19,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','Sporting CP','Maxi Araujo',41,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','AS Roma','Leonardo Balerdi',46,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','Sporting CP','Ibrahima Ba',57,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','AS Roma','Donyell Malen',73,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','AS Roma','Emanuele Lulli',85,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','Sporting CP','Joao Pedro Simoes',89,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166056','Sporting CP','Sergi Altimira',92,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166058','Paris Saint-Germain','Willian Pacho',60,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166058','Aston Villa','John McGinn',65,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166058','Aston Villa','Boubacar Kamara',90,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166058','Paris Saint-Germain','Vitinha',94,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166060','Manchester City','Elliot Anderson',16,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166060','Manchester City','Enzo Fernandez',30,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166064','Manchester United','Luke Shaw',52,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166064','Manchester United','Noussair Mazraoui',56,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166064','RB Leipzig','Ezechiel Banzuzi',65,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166064','RB Leipzig','Christoph Baumgartner',79,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166064','RB Leipzig','David Raum',86,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166066','Club Brugge','Felix Lemarechal',7,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166066','SSC Napoli','Scott Mctominay',65,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166066','SSC Napoli','Rasmus Hojlund',69,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166066','Club Brugge','Brandon Mechele',84,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166066','SSC Napoli','Costantino Favasuli',94,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166066','Club Brugge','Joaquin Seys',95,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166068','Real Betis Seville','Aitor Ruibal',24,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166068','Como 1907','Nico Paz',43,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166068','Como 1907','Assane Diao',55,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166068','Como 1907','Ivan Smolcic',74,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166068','Real Betis Seville','Abde Ezzalzouli',79,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166068','Real Betis Seville','Cucho Hernandez',93,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166068','Real Betis Seville','Facundo Bernal',98,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166070','FC Shakhtar Donetsk','Alisson',44,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166072','Arsenal FC','Myles Lewis-Skelly',25,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166072','Real Madrid','Aurelien Tchouameni',41,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166072','Arsenal FC','Bruno Guimaraes',60,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166072','Arsenal FC','Martin Odegaard',64,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166072','Real Madrid','Denzel Dumfries',91,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166074','Inter Milano','Manuel Akanji',42,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166074','Borussia Dortmund','Joey Veerman',45,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166074','Inter Milano','Josep Martinez',60,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166074','Inter Milano','Nicolo Barella',61,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166076','LASK Linz','Melayro Bogarde',32,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166076','LASK Linz','Alemao',37,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166076','LASK Linz','Yvan Dibango',45,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166076','Fenerbahce Istanbul','Fenerbahce staff member (not named)',65,'YELLOW','Y');
INSERT INTO tmp_md6_cards VALUES ('74166076','Fenerbahce Istanbul','Matteo Guendouzi',79,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166076','Fenerbahce Istanbul','Archie Brown',92,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166078','Liverpool FC','Jeremy Jacquet',16,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166078','FC Porto','Pablo Rosario',39,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166078','Liverpool FC','Rio Ngumoha',64,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166078','FC Porto','Jakub Kiwior',73,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166078','FC Porto','Alberto Costa',78,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166078','FC Porto','Borja Sainz',90,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166078','Liverpool FC','Alisson',90,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166080','PSV Eindhoven','Matej Kovar',19,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166080','PSV Eindhoven','Ruben van Bommel',38,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166080','Atletico Madrid','Pablo Barrios',68,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166080','Atletico Madrid','Giuliano Simeone',71,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166080','PSV Eindhoven','Sergino Dest',94,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166082','Bodoe/Glimt','Odin Luras Bjortuft',39,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166084','VfB Stuttgart','Josha Vagnoman',41,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166084','VfB Stuttgart','Nikolas Nartey',44,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166084','Lille OSC','Nathan Ngoy',72,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166084','Lille OSC','Alexsandro Ribeiro',73,'YELLOW','N');
INSERT INTO tmp_md6_cards VALUES ('74166084','Lille OSC','Romain Perraud',75,'YELLOW','N');
COMMIT;

DECLARE
    TYPE t_res  IS RECORD (source_id VARCHAR2(20), home VARCHAR2(60), hg NUMBER, ag NUMBER);
    TYPE t_list IS TABLE OF t_res;

    -- the 18 results (feed match id | home club | score)
    v_list t_list := t_list(
        t_res('74166050', 'Viking FK',            3, 2),
        t_res('74166052', 'Villarreal CF',        4, 2),
        t_res('74166054', 'AEK Athens',           3, 3),
        t_res('74166056', 'AS Roma',              0, 0),
        t_res('74166058', 'Aston Villa',          1, 1),
        t_res('74166060', 'FC Barcelona',         2, 1),
        t_res('74166062', 'Bayern Munich',        3, 5),
        t_res('74166064', 'Manchester United',    1, 1),
        t_res('74166066', 'SSC Napoli',           2, 1),
        t_res('74166068', 'Real Betis Seville',   0, 0),
        t_res('74166070', 'SK Slovan Bratislava', 0, 3),
        t_res('74166072', 'Arsenal FC',           2, 4),
        t_res('74166074', 'Borussia Dortmund',    2, 1),
        t_res('74166076', 'LASK Linz',            2, 2),
        t_res('74166078', 'Liverpool FC',         1, 2),
        t_res('74166080', 'PSV Eindhoven',        1, 1),
        t_res('74166082', 'Racing Club De Lens',  4, 0),
        t_res('74166084', 'VfB Stuttgart',        0, 1));

    v_match  NUMBER;
    v_status VARCHAR2(10);
    v_id     NUMBER;
BEGIN
    -- 1. players: known name (accents ignored, most recent namesake) or a new stub
    INSERT INTO uefa_player_map (person_name, club_name, player_id, how)
    SELECT person_name, club_name, player_id, 'MATCHED'
    FROM  (SELECT s.person_name, s.club_name, p.player_id,
                  ROW_NUMBER() OVER (PARTITION BY s.person_name, s.club_name ORDER BY p.player_id DESC) AS rn
           FROM  (SELECT DISTINCT person_name, club_name FROM tmp_md6_cards WHERE is_staff = 'N') s
           JOIN   players p ON pkg_uefa.plain(p.full_name) = pkg_uefa.plain(s.person_name)
           WHERE  NOT EXISTS (SELECT 1 FROM uefa_player_map x
                              WHERE  x.person_name = s.person_name AND x.club_name = s.club_name))
    WHERE  rn = 1;

    FOR p IN (SELECT DISTINCT person_name, club_name FROM tmp_md6_cards c
              WHERE  is_staff = 'N'
              AND    NOT EXISTS (SELECT 1 FROM uefa_player_map m
                                 WHERE  m.person_name = c.person_name AND m.club_name = c.club_name)) LOOP
        v_id := seq_uefa_new_id.NEXTVAL;
        INSERT INTO players (player_id, full_name, is_stub) VALUES (v_id, p.person_name, 'Y');
        INSERT INTO uefa_player_map VALUES (p.person_name, p.club_name, v_id, 'NEW');
        INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
        VALUES ('UEFA_MD6_CARDS', p.person_name, 'PLAYER_NEW_2026', p.club_name || ': not in players.csv', 'STUBBED');
    END LOOP;
    COMMIT;

    -- 2. each match: its cards first, then the result (PLAYED)
    FOR i IN 1 .. v_list.COUNT LOOP
        SELECT m.match_id, m.status INTO v_match, v_status
        FROM   matches m JOIN uefa_club_map c ON c.club_id = m.home_club_id
        WHERE  c.club_name = v_list(i).home AND m.round_label = 'League phase - Matchday 6';

        IF v_status = 'SCHEDULED' THEN
            INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description)
            SELECT 'M6-' || c.source_id || '-' || ROW_NUMBER() OVER (ORDER BY c.minute, c.person_name),
                   v_match, cm.club_id, pm.player_id, 'CARD', c.minute,
                   CASE c.card_type WHEN 'YELLOW'        THEN 'Yellow card'
                                    WHEN 'SECOND_YELLOW' THEN 'Second yellow'
                                    ELSE 'Red card' END || ' , Not stated'
            FROM   tmp_md6_cards c
            JOIN   uefa_club_map cm   ON cm.club_name   = c.club_name
            JOIN   uefa_player_map pm ON pm.person_name = c.person_name AND pm.club_name = c.club_name
            WHERE  c.source_id = v_list(i).source_id AND c.is_staff = 'N';

            INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
            SELECT 'UEFA_MD6_CARDS', source_id, 'STAFF_CARD',
                   person_name || ' (' || club_name || '), minute ' || minute, 'FLAGGED'
            FROM   tmp_md6_cards
            WHERE  source_id = v_list(i).source_id AND is_staff = 'Y';

            -- the normal user action: R7/R8 checks, bans from Matchday 5 become SERVED
            pkg_app.record_result(v_match, v_list(i).hg, v_list(i).ag);
        END IF;
    END LOOP;
END;
/

TRUNCATE TABLE tmp_md6_cards;   -- a temporary table must be empty before DROP
DROP TABLE tmp_md6_cards PURGE;


-- =====================================================================
-- PART 3 - MATCHDAY 7 (19-20 Jan 2027): FIXTURES + LOCKED FORECASTS
--   Official UEFA schedule, times CET. Referees named in January.
-- =====================================================================
DECLARE
    TYPE t_fixture IS RECORD (home VARCHAR2(60), away VARCHAR2(60), kickoff VARCHAR2(16));
    TYPE t_list    IS TABLE OF t_fixture;

    v_list t_list := t_list(
        -- Tuesday 19 January
        t_fixture('Bodoe/Glimt',          'Atletico Madrid',      '2027-01-19 18:45'),
        t_fixture('Galatasaray Istanbul', 'Feyenoord Rotterdam',  '2027-01-19 18:45'),
        t_fixture('AEK Athens',           'AS Roma',              '2027-01-19 21:00'),
        t_fixture('Aston Villa',          'Borussia Dortmund',    '2027-01-19 21:00'),
        t_fixture('Inter Milano',         'Liverpool FC',         '2027-01-19 21:00'),
        t_fixture('FC Porto',             'Slavia Prague',        '2027-01-19 21:00'),
        t_fixture('Lille OSC',            'SK Slovan Bratislava', '2027-01-19 21:00'),
        t_fixture('Real Madrid',          'LASK Linz',            '2027-01-19 21:00'),
        t_fixture('VfB Stuttgart',        'Club Brugge',          '2027-01-19 21:00'),
        -- Wednesday 20 January
        t_fixture('Fenerbahce Istanbul',  'Villarreal CF',        '2027-01-20 18:45'),
        t_fixture('Sabah Masazir',        'SSC Napoli',           '2027-01-20 18:45'),
        t_fixture('Como 1907',            'Paris Saint-Germain',  '2027-01-20 21:00'),
        t_fixture('Manchester United',    'Bayern Munich',        '2027-01-20 21:00'),
        t_fixture('RB Leipzig',           'FC Shakhtar Donetsk',  '2027-01-20 21:00'),
        t_fixture('Racing Club De Lens',  'Manchester City',      '2027-01-20 21:00'),
        t_fixture('Real Betis Seville',   'Arsenal FC',           '2027-01-20 21:00'),
        t_fixture('Sporting CP',          'FC Barcelona',         '2027-01-20 21:00'),
        t_fixture('Viking FK',            'PSV Eindhoven',        '2027-01-20 21:00'));

    v_home NUMBER;  v_away NUMBER;  v_date DATE;  v_n NUMBER;
BEGIN
    FOR i IN 1 .. v_list.COUNT LOOP
        SELECT club_id INTO v_home FROM uefa_club_map WHERE club_name = v_list(i).home;
        SELECT club_id INTO v_away FROM uefa_club_map WHERE club_name = v_list(i).away;
        v_date := TO_DATE(v_list(i).kickoff, 'YYYY-MM-DD HH24:MI');

        SELECT COUNT(*) INTO v_n FROM matches
        WHERE  home_club_id = v_home AND away_club_id = v_away AND TRUNC(match_date) = TRUNC(v_date);

        IF v_n = 0 THEN
            pkg_app.schedule_match(TO_CHAR(v_home), TO_CHAR(v_away), v_date);
        END IF;
    END LOOP;

    UPDATE matches SET round_label = 'League phase - Matchday 7'
    WHERE  season_id = 2026 AND status = 'SCHEDULED'
    AND    TRUNC(match_date) IN (DATE '2027-01-19', DATE '2027-01-20');
    COMMIT;
END;
/

-- the forecasts, saved and locked today - five weeks before kick-off
EXEC pkg_predict.save_predictions;


-- =====================================================================
-- PART 4 - RESULTS
-- =====================================================================

-- Matchday 6: model vs league average on the 18 real games
EXEC pkg_predict.compare('TEST');

-- Matchday 7: the locked forecasts (actual cards come on 19-20 January)
SELECT fixture, model_cards, naive_cards, TO_CHAR(made_on, 'DD-MON-YYYY HH24:MI') AS saved_on,
       TO_CHAR(match_date, 'DD-MON HH24:MI') AS kickoff_cet
FROM   v_prediction_results
WHERE  kind = 'FORECAST' AND round_label = 'League phase - Matchday 7'
ORDER  BY match_date, model_cards DESC;

-- players suspended for Matchday 7 (created by the card trigger)
SELECT p.full_name, c.club_name, s.reason
FROM   player_suspensions s
JOIN   players p ON p.player_id = s.player_id
JOIN   clubs   c ON c.club_id   = s.club_id
WHERE  s.status = 'ACTIVE' AND s.season_id = 2026
ORDER  BY c.club_name;
