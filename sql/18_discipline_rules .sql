-- =====================================================================
--  18_discipline_rules.sql   (run as FOOTREF - after 17)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  The proposal rules that were still missing, as AUTOMATIC ACTIONS:
--
--  Trigger                  Event                     Action                      Code
--  trg_card_discipline      card logged               create suspension + alert   -
--  trg_block_suspended      player added to a squad   block if suspended          -20006
--  trg_serve_suspensions    match becomes PLAYED      suspension -> SERVED        -
--  trg_match_checks         match inserted/updated    attendance <= capacity      -20007
--                                                     locked result: admin only   -20008
--  trg_appointment_alerts   referee appointed         alert: high card forecast,  -
--                                                     referee under review
--
--  Same principle as script 10: the historical load (CLIENT_INFO = 'ETL')
--  is exempt - the rules govern new work, the past is kept as it happened.
-- =====================================================================

SET SERVEROUTPUT ON


-- ---------------------------------------------------------------------
-- 0. Clean start
-- ---------------------------------------------------------------------
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE player_suspensions CASCADE CONSTRAINTS PURGE';
EXCEPTION
    WHEN OTHERS THEN NULL;   -- first run: table does not exist yet
END;
/


-- ---------------------------------------------------------------------
-- 1. TABLE: suspensions created by the card trigger
-- ---------------------------------------------------------------------
CREATE TABLE player_suspensions (
    suspension_id      NUMBER GENERATED ALWAYS AS IDENTITY,
    player_id          NUMBER       NOT NULL,
    club_id            NUMBER       NOT NULL,
    season_id          NUMBER(4)    NOT NULL,
    reason             VARCHAR2(20) NOT NULL,
    source_match_id    NUMBER       NOT NULL,
    source_match_date  DATE         NOT NULL,   -- copied: the matches trigger must not read matches
    status             VARCHAR2(6)  DEFAULT 'ACTIVE' NOT NULL,
    served_match_id    NUMBER,                  -- no FK on purpose: set from a trigger on MATCHES
    created_on         DATE         DEFAULT SYSDATE  NOT NULL,
    CONSTRAINT pk_suspensions        PRIMARY KEY (suspension_id),
    CONSTRAINT uq_suspensions        UNIQUE (player_id, source_match_id, reason),
    CONSTRAINT fk_suspensions_player FOREIGN KEY (player_id) REFERENCES players (player_id),
    CONSTRAINT fk_suspensions_club   FOREIGN KEY (club_id)   REFERENCES clubs (club_id),
    CONSTRAINT fk_suspensions_season FOREIGN KEY (season_id) REFERENCES seasons (season_id),
    CONSTRAINT fk_suspensions_match  FOREIGN KEY (source_match_id)
                                     REFERENCES matches (match_id) ON DELETE CASCADE,
    CONSTRAINT ck_suspensions_reason CHECK (reason IN ('RED_CARD', 'YELLOW_ACCUMULATION')),
    CONSTRAINT ck_suspensions_status CHECK (status IN ('ACTIVE', 'SERVED'))
);

CREATE INDEX ix_suspensions_player ON player_suspensions (player_id, status);


-- ---------------------------------------------------------------------
-- 2. AUTOMATIC ACTION 1: a card can create a suspension and an alert
--    Red / second yellow  -> banned for the next match
--    3rd, 5th, 7th yellow -> banned for the next match (UEFA rule)
--    2nd, 4th, 6th yellow -> warning: one yellow from a ban
--    Compound trigger: the yellow count reads REFEREE_CARD_LOG itself,
--    which is only allowed AFTER the statement (no ORA-04091).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_card_discipline
FOR INSERT ON referee_card_log
COMPOUND TRIGGER

    TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    g_cards  t_ids;
    g_n      PLS_INTEGER := 0;

    -- one suspension + one HIGH alert
    PROCEDURE add_suspension (p_card referee_card_log%ROWTYPE, p_season NUMBER,
                              p_date DATE, p_reason VARCHAR2, p_text VARCHAR2) IS
    BEGIN
        INSERT INTO player_suspensions
            (player_id, club_id, season_id, reason, source_match_id, source_match_date)
        VALUES (p_card.player_id, p_card.club_id, p_season, p_reason, p_card.match_id, p_date);

        INSERT INTO alerts (alert_type, severity, match_id, player_id, club_id, referee_id, message)
        VALUES ('SUSPENSION', 'HIGH', p_card.match_id, p_card.player_id, p_card.club_id,
                p_card.referee_id, p_text || ': suspended for the next match');
    END;

    AFTER EACH ROW IS
    BEGIN
        IF NOT pkg_security.is_etl AND :NEW.player_id IS NOT NULL THEN
            g_n := g_n + 1;
            g_cards(g_n) := :NEW.card_id;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_card     referee_card_log%ROWTYPE;
        v_season   NUMBER;
        v_date     DATE;
        v_name     players.full_name%TYPE;
        v_yellows  NUMBER;
    BEGIN
        FOR i IN 1 .. g_n LOOP
            SELECT * INTO v_card FROM referee_card_log WHERE card_id = g_cards(i);
            SELECT season_id, match_date INTO v_season, v_date
            FROM   matches WHERE match_id = v_card.match_id;
            SELECT full_name INTO v_name FROM players WHERE player_id = v_card.player_id;

            IF v_card.card_type IN ('RED', 'SECOND_YELLOW') THEN
                add_suspension(v_card, v_season, v_date, 'RED_CARD', v_name || ' sent off');
            ELSE
                -- yellows this season (not those from a match where he got a second yellow)
                SELECT COUNT(*) INTO v_yellows
                FROM   referee_card_log l
                JOIN   matches m ON m.match_id = l.match_id
                WHERE  l.player_id = v_card.player_id
                AND    m.season_id = v_season
                AND    l.card_type = 'YELLOW'
                AND    NOT EXISTS (SELECT 1 FROM referee_card_log x
                                   WHERE  x.match_id  = l.match_id
                                   AND    x.player_id = l.player_id
                                   AND    x.card_type = 'SECOND_YELLOW');

                IF v_yellows >= 3 AND MOD(v_yellows, 2) = 1 THEN
                    add_suspension(v_card, v_season, v_date, 'YELLOW_ACCUMULATION',
                                   v_name || ' reached ' || v_yellows || ' yellow cards');
                ELSIF v_yellows >= 2 THEN
                    INSERT INTO alerts (alert_type, severity, match_id, player_id, club_id, message)
                    VALUES ('SUSPENSION_RISK', 'WARN', v_card.match_id, v_card.player_id,
                            v_card.club_id, v_name || ' has ' || v_yellows
                            || ' yellow cards: one more means a suspension');
                END IF;
            END IF;
        END LOOP;
    END AFTER STATEMENT;

END trg_card_discipline;
/


-- ---------------------------------------------------------------------
-- 3. AUTOMATIC ACTION 2 (R6): a suspended player cannot be put in a squad
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_block_suspended
BEFORE INSERT ON match_participation
FOR EACH ROW
DECLARE
    v_date  DATE;
    v_bans  NUMBER;
BEGIN
    IF NOT pkg_security.is_etl THEN
        SELECT match_date INTO v_date FROM matches WHERE match_id = :NEW.match_id;

        SELECT COUNT(*) INTO v_bans
        FROM   player_suspensions
        WHERE  player_id = :NEW.player_id
        AND    status = 'ACTIVE'
        AND    source_match_date < v_date;

        IF v_bans > 0 THEN
            log_denied('MATCH_PARTICIPATION', 'INSERT', :NEW.match_id || '/' || :NEW.player_id,
                       'R6 player is suspended');
            RAISE_APPLICATION_ERROR(-20006,
                'Player ' || :NEW.player_id || ' is suspended and cannot play in match '
                || :NEW.match_id || '.');
        END IF;
    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 4. AUTOMATIC ACTION 3: when a club's next match is played,
--    its players' active suspensions are SERVED
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_serve_suspensions
AFTER UPDATE OF status ON matches
FOR EACH ROW
WHEN (NEW.status = 'PLAYED' AND OLD.status <> 'PLAYED')
BEGIN
    UPDATE player_suspensions
    SET    status          = 'SERVED',
           served_match_id = :NEW.match_id
    WHERE  status = 'ACTIVE'
    AND    club_id IN (:NEW.home_club_id, :NEW.away_club_id)
    AND    source_match_date < :NEW.match_date;
END;
/


-- ---------------------------------------------------------------------
-- 5. AUTOMATIC ACTION 4 (R7, R8): checks on every new or changed match
--    R7 attendance cannot be bigger than the stadium capacity
--    R8 a PLAYED (confirmed) result can only be changed by a league admin
--       (old and new values go to AUDIT_LOG through trg_audit_matches)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_match_checks
BEFORE INSERT OR UPDATE ON matches
FOR EACH ROW
DECLARE
    v_capacity  stadiums.capacity%TYPE;
    v_op        VARCHAR2(6);

    -- TRUE when a value really changed (two NULLs count as "no change")
    FUNCTION changed (p_old NUMBER, p_new NUMBER) RETURN BOOLEAN IS
    BEGIN
        RETURN (p_old <> p_new)
            OR (p_old IS NULL AND p_new IS NOT NULL)
            OR (p_old IS NOT NULL AND p_new IS NULL);
    END;
BEGIN
    v_op := CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END;

    IF NOT pkg_security.is_etl THEN

        -- R7 (on update only when attendance or stadium really changes,
        --     so the 10 flagged historical matches can still be corrected)
        IF :NEW.attendance IS NOT NULL AND :NEW.stadium_id IS NOT NULL
           AND (INSERTING
                OR changed(:OLD.attendance, :NEW.attendance)
                OR changed(:OLD.stadium_id, :NEW.stadium_id)) THEN
            SELECT capacity INTO v_capacity FROM stadiums WHERE stadium_id = :NEW.stadium_id;

            IF :NEW.attendance > v_capacity THEN
                log_denied('MATCHES', v_op, :NEW.match_id, 'R7 attendance above capacity');
                RAISE_APPLICATION_ERROR(-20007,
                    'Attendance ' || :NEW.attendance || ' is bigger than the stadium capacity ('
                    || v_capacity || ').');
            END IF;
        END IF;

        -- R8 locked result: only a league admin may change a PLAYED match
        IF UPDATING AND :OLD.status = 'PLAYED'
           AND (   changed(:OLD.home_goals, :NEW.home_goals)
                OR changed(:OLD.away_goals, :NEW.away_goals)
                OR changed(:OLD.attendance, :NEW.attendance)
                OR :OLD.status <> :NEW.status)
           AND NVL(pkg_security.current_role, '-') <> 'LEAGUE_ADMIN' THEN
            log_denied('MATCHES', 'UPDATE', :NEW.match_id, 'R8 locked result, not a league admin');
            RAISE_APPLICATION_ERROR(-20008,
                'Match ' || :NEW.match_id || ' has a confirmed result: only a league admin can change it.');
        END IF;

    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 6. AUTOMATIC ACTION 5: the prediction warns the referee manager
--    After a MAIN referee is appointed:
--      predicted cards >= 125% of the league average -> HIGH_CARD_FORECAST
--      robust bias flag with either club              -> REFEREE_REVIEW
--    AFTER STATEMENT because the prediction reads REFEREE_APPOINTMENTS.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_appointment_alerts
FOR INSERT ON referee_appointments
COMPOUND TRIGGER

    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    g_ref    t_num;
    g_match  t_num;
    g_n      PLS_INTEGER := 0;

    AFTER EACH ROW IS
    BEGIN
        IF NOT pkg_security.is_etl AND :NEW.ref_role = 'MAIN' THEN
            g_n := g_n + 1;
            g_ref(g_n)   := :NEW.referee_id;
            g_match(g_n) := :NEW.match_id;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_home       NUMBER;
        v_away       NUMBER;
        v_date       DATE;
        v_predicted  NUMBER;
        v_league     NUMBER;
        v_flag       VARCHAR2(60);
    BEGIN
        FOR i IN 1 .. g_n LOOP
            SELECT home_club_id, away_club_id, match_date INTO v_home, v_away, v_date
            FROM   matches WHERE match_id = g_match(i);

            v_predicted := pkg_referee_analysis.predict_match_cards(g_ref(i), g_match(i));
            v_league    := ROUND(2 * pkg_referee_analysis.league_rate(v_date), 2);

            IF v_predicted >= 1.25 * v_league THEN
                INSERT INTO alerts (alert_type, severity, match_id, referee_id, message)
                VALUES ('HIGH_CARD_FORECAST', 'WARN', g_match(i), g_ref(i),
                        'Expected ' || v_predicted || ' cards (league average ' || v_league
                        || '): plan for a heated match');
            END IF;

            -- check both clubs
            FOR c IN (SELECT v_home AS club_id FROM dual UNION ALL SELECT v_away FROM dual) LOOP
                v_flag := pkg_referee_analysis.robust_flag(g_ref(i), c.club_id);
                IF v_flag LIKE '%ROBUST%' THEN
                    INSERT INTO alerts (alert_type, severity, match_id, club_id, referee_id, message)
                    VALUES ('REFEREE_REVIEW', 'HIGH', g_match(i), c.club_id, g_ref(i),
                            'Appointed referee has a robust card-history flag with this club: ' || v_flag);
                END IF;
            END LOOP;
        END LOOP;
    END AFTER STATEMENT;

END trg_appointment_alerts;
/


-- ---------------------------------------------------------------------
-- 7. CHECK: everything VALID
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('PLAYER_SUSPENSIONS', 'TRG_CARD_DISCIPLINE', 'TRG_BLOCK_SUSPENDED',
                       'TRG_SERVE_SUSPENSIONS', 'TRG_MATCH_CHECKS', 'TRG_APPOINTMENT_ALERTS')
ORDER  BY object_type, object_name;

-- all triggers of the project
SELECT trigger_name, table_name, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;
