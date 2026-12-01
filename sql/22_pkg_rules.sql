-- =====================================================================
--  22_pkg_rules.sql   (run as FOOTREF - after 21)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  ALL RULE LIMITS IN ONE PLACE.
--  To change a rule (also live, in front of the instructor):
--    1. change the number in pkg_rules below
--    2. run the package (select it + F5, or run this whole file)
--    3. try the action again: the new limit is used at once
--
--  Limit                    Rule  Used by                   Error
--  c_min_rest_days    = 3   R4    trg_appointment_rules     -20004
--  c_max_fill_pct     = 100 R7    trg_match_checks          -20007
--  c_high_forecast_pct= 125 alert trg_appointment_alerts    (alert)
--
--  The 3 triggers below replace the versions of scripts 10 and 18:
--  same logic, but they read their limit from pkg_rules.
-- =====================================================================

SET SERVEROUTPUT ON


-- ---------------------------------------------------------------------
-- 1. THE RULES PACKAGE (constants only, so no package body is needed)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rules AS

    -- R4: days a referee must rest between two of his matches
    c_min_rest_days      CONSTANT NUMBER := 3;

    -- R7: attendance may be at most this % of the stadium capacity
    c_max_fill_pct       CONSTANT NUMBER := 100;

    -- alert: predicted cards at or above this % of the league average
    c_high_forecast_pct  CONSTANT NUMBER := 125;

END pkg_rules;
/


-- ---------------------------------------------------------------------
-- 2. R1, R2, R4, R5 on REFEREE_APPOINTMENTS (R4 now uses pkg_rules)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_appointment_rules
FOR INSERT OR UPDATE ON referee_appointments
COMPOUND TRIGGER

    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    TYPE t_txt IS TABLE OF VARCHAR2(6) INDEX BY PLS_INTEGER;
    g_ref    t_num;
    g_match  t_num;
    g_role   t_txt;
    g_n      PLS_INTEGER := 0;
    g_op     VARCHAR2(6);       -- INSERT or UPDATE

    BEFORE STATEMENT IS
    BEGIN
        g_op := CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END;
    END BEFORE STATEMENT;

    BEFORE EACH ROW IS
        v_ref_country   NUMBER;
        v_home_country  NUMBER;
        v_away_country  NUMBER;
        v_status        VARCHAR2(10);
        v_key           VARCHAR2(60);
    BEGIN
        IF NOT pkg_security.is_etl THEN
            v_key := :NEW.match_id || '/' || :NEW.ref_role;

            SELECT country_id INTO v_ref_country
            FROM   referees WHERE referee_id = :NEW.referee_id;

            SELECT m.status, h.country_id, a.country_id
            INTO   v_status, v_home_country, v_away_country
            FROM   matches m
            JOIN   clubs h ON h.club_id = m.home_club_id
            JOIN   clubs a ON a.club_id = m.away_club_id
            WHERE  m.match_id = :NEW.match_id;

            -- R2: only before kick-off
            IF v_status <> 'SCHEDULED' THEN
                log_denied('REFEREE_APPOINTMENTS', g_op, v_key, 'R2 match is ' || v_status);
                RAISE_APPLICATION_ERROR(-20002,
                    'Match ' || :NEW.match_id || ' is ' || v_status
                    || ': appointments can only be made before kick-off (rule R2).');
            END IF;

            -- R5: we cannot check neutrality without a nationality
            IF v_ref_country IS NULL THEN
                log_denied('REFEREE_APPOINTMENTS', g_op, v_key, 'R5 referee nationality unknown');
                RAISE_APPLICATION_ERROR(-20005,
                    'Referee ' || :NEW.referee_id || ' has no nationality: neutrality cannot be checked (rule R5).');
            END IF;

            -- R1: neutrality
            IF v_ref_country = v_home_country OR v_ref_country = v_away_country THEN
                log_denied('REFEREE_APPOINTMENTS', g_op, v_key, 'R1 referee shares a country with a club');
                RAISE_APPLICATION_ERROR(-20001,
                    'Referee ' || :NEW.referee_id || ' is from the same country as one of the clubs (rule R1).');
            END IF;
        END IF;
    END BEFORE EACH ROW;

    AFTER EACH ROW IS
    BEGIN
        IF NOT pkg_security.is_etl THEN
            g_n := g_n + 1;
            g_ref(g_n)   := :NEW.referee_id;
            g_match(g_n) := :NEW.match_id;
            g_role(g_n)  := :NEW.ref_role;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_clash  NUMBER;
    BEGIN
        FOR i IN 1 .. g_n LOOP

            -- R4: another match for this referee too close in time
            SELECT COUNT(*) INTO v_clash
            FROM   referee_appointments ra
            JOIN   matches other ON other.match_id = ra.match_id
            JOIN   matches cur   ON cur.match_id   = g_match(i)
            WHERE  ra.referee_id = g_ref(i)
            AND    ra.match_id  <> g_match(i)
            AND    ABS(other.match_date - cur.match_date) < pkg_rules.c_min_rest_days;

            IF v_clash > 0 THEN
                log_denied('REFEREE_APPOINTMENTS', g_op, g_match(i) || '/' || g_role(i),
                           'R4 referee has another match within ' || pkg_rules.c_min_rest_days || ' days');
                RAISE_APPLICATION_ERROR(-20004,
                    'Referee ' || g_ref(i) || ' already has a match within '
                    || pkg_rules.c_min_rest_days || ' days of match ' || g_match(i) || ' (rule R4).');
            END IF;

            INSERT INTO audit_log (table_name, operation, row_key, status, message)
            VALUES ('REFEREE_APPOINTMENTS', g_op, g_match(i) || '/' || g_role(i), 'ALLOWED',
                    'referee ' || g_ref(i) || ' appointed');
        END LOOP;
    END AFTER STATEMENT;

END trg_appointment_rules;
/


-- ---------------------------------------------------------------------
-- 3. R7 and R8 on MATCHES (R7 now uses pkg_rules)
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

        -- R7: crowd cannot be bigger than the allowed % of the capacity
        IF :NEW.attendance IS NOT NULL AND :NEW.stadium_id IS NOT NULL
           AND (INSERTING
                OR changed(:OLD.attendance, :NEW.attendance)
                OR changed(:OLD.stadium_id, :NEW.stadium_id)) THEN
            SELECT capacity INTO v_capacity FROM stadiums WHERE stadium_id = :NEW.stadium_id;

            IF :NEW.attendance > v_capacity * pkg_rules.c_max_fill_pct / 100 THEN
                log_denied('MATCHES', v_op, :NEW.match_id, 'R7 attendance above capacity');
                RAISE_APPLICATION_ERROR(-20007,
                    'Attendance ' || :NEW.attendance || ' is more than ' || pkg_rules.c_max_fill_pct
                    || '% of the stadium capacity (' || v_capacity || ') (rule R7).');
            END IF;
        END IF;

        -- R8: only a league admin may change a PLAYED (confirmed) match
        IF UPDATING AND :OLD.status = 'PLAYED'
           AND (   changed(:OLD.home_goals, :NEW.home_goals)
                OR changed(:OLD.away_goals, :NEW.away_goals)
                OR changed(:OLD.attendance, :NEW.attendance)
                OR :OLD.status <> :NEW.status)
           AND NVL(pkg_security.current_role, '-') <> 'LEAGUE_ADMIN' THEN
            log_denied('MATCHES', 'UPDATE', :NEW.match_id, 'R8 locked result, not a league admin');
            RAISE_APPLICATION_ERROR(-20008,
                'Match ' || :NEW.match_id || ' has a confirmed result: only a league admin can change it (rule R8).');
        END IF;

    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 4. Alerts after a MAIN referee is appointed (limit from pkg_rules)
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

            -- heated match expected?
            IF v_predicted >= v_league * pkg_rules.c_high_forecast_pct / 100 THEN
                INSERT INTO alerts (alert_type, severity, match_id, referee_id, message)
                VALUES ('HIGH_CARD_FORECAST', 'WARN', g_match(i), g_ref(i),
                        'Expected ' || v_predicted || ' cards (league average ' || v_league
                        || '): plan for a heated match');
            END IF;

            -- robust bias flag with either club?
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
-- 5. CHECKS: everything VALID, and the current limits
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('PKG_RULES', 'TRG_APPOINTMENT_RULES', 'TRG_MATCH_CHECKS', 'TRG_APPOINTMENT_ALERTS')
ORDER  BY object_type, object_name;

BEGIN
    DBMS_OUTPUT.PUT_LINE('R4 rest days between matches ...... ' || pkg_rules.c_min_rest_days);
    DBMS_OUTPUT.PUT_LINE('R7 max stadium fill (%) ........... ' || pkg_rules.c_max_fill_pct);
    DBMS_OUTPUT.PUT_LINE('High card forecast alert (%) ...... ' || pkg_rules.c_high_forecast_pct);
END;
/
