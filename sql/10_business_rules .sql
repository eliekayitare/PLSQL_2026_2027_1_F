-- =====================================================================
--  10_business_rules.sql   (run as FOOTREF - Day 7)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  Business rules enforced INSIDE the database, plus auditing.
--
--  Rule                                              Error code
--  R1 Referee may not share a country with either club  -20001
--  R2 Appointments only for SCHEDULED matches           -20002
--  R3 An event's club must be one of the match clubs    -20003
--  R4 A referee needs 3+ days between two matches       -20004
--  R5 Referee nationality must be known to appoint      -20005
--
--  Every change on REFEREE_APPOINTMENTS and MATCHES goes to AUDIT_LOG
--  (ALLOWED), and every refused attempt too (DENIED).
--  The historical load (pkg_etl.run_all) is exempt: the rules govern
--  new work, the past is recorded as it happened.
-- =====================================================================

SET SERVEROUTPUT ON


-- ---------------------------------------------------------------------
-- 0. Season 2026/27, so new matches can be scheduled
-- ---------------------------------------------------------------------
INSERT INTO seasons (season_id, season_label, format)
SELECT 2026, '2026/27', 'LEAGUE_PHASE' FROM dual
WHERE  NOT EXISTS (SELECT 1 FROM seasons WHERE season_id = 2026);
COMMIT;


-- ---------------------------------------------------------------------
-- 1. AUDIT HELPER: writes a DENIED row that survives the rollback
--    of the refused statement (autonomous transaction)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE log_denied (
    p_table  VARCHAR2,
    p_op     VARCHAR2,
    p_key    VARCHAR2,
    p_msg    VARCHAR2
) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
BEGIN
    INSERT INTO audit_log (table_name, operation, row_key, status, message)
    VALUES (p_table, p_op, p_key, 'DENIED', SUBSTR(p_msg, 1, 400));
    COMMIT;
END;
/


-- ---------------------------------------------------------------------
-- 2. COMPOUND TRIGGER on REFEREE_APPOINTMENTS  (R1, R2, R4, R5 + audit)
--    BEFORE EACH ROW : checks that only need other tables
--    AFTER EACH ROW  : remembers the new rows
--    AFTER STATEMENT : rest-day check (needs this same table, which a
--                      row trigger may not read: ORA-04091) + audit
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

    -- TRUE during the historical load
    FUNCTION is_etl RETURN BOOLEAN IS
    BEGIN
        RETURN NVL(SYS_CONTEXT('USERENV', 'CLIENT_INFO'), '-') = 'ETL';
    END;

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
        IF NOT is_etl THEN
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
                    || ': appointments can only be made before kick-off.');
            END IF;

            -- R5: we cannot check neutrality without a nationality
            IF v_ref_country IS NULL THEN
                log_denied('REFEREE_APPOINTMENTS', g_op, v_key, 'R5 referee nationality unknown');
                RAISE_APPLICATION_ERROR(-20005,
                    'Referee ' || :NEW.referee_id || ' has no nationality: neutrality cannot be checked.');
            END IF;

            -- R1: neutrality
            IF v_ref_country = v_home_country OR v_ref_country = v_away_country THEN
                log_denied('REFEREE_APPOINTMENTS', g_op, v_key, 'R1 referee shares a country with a club');
                RAISE_APPLICATION_ERROR(-20001,
                    'Referee ' || :NEW.referee_id || ' is from the same country as one of the clubs.');
            END IF;
        END IF;
    END BEFORE EACH ROW;

    AFTER EACH ROW IS
    BEGIN
        IF NOT is_etl THEN
            g_n := g_n + 1;
            g_ref(g_n)   := :NEW.referee_id;
            g_match(g_n) := :NEW.match_id;
            g_role(g_n)  := :NEW.ref_role;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_ref    NUMBER;
        v_match  NUMBER;
        v_clash  NUMBER;
    BEGIN
        FOR i IN 1 .. g_n LOOP
            v_ref   := g_ref(i);
            v_match := g_match(i);

            -- R4: another match for this referee less than 3 days away
            SELECT COUNT(*) INTO v_clash
            FROM   referee_appointments ra
            JOIN   matches other ON other.match_id = ra.match_id
            JOIN   matches cur   ON cur.match_id   = v_match
            WHERE  ra.referee_id = v_ref
            AND    ra.match_id  <> v_match
            AND    ABS(other.match_date - cur.match_date) < 3;

            IF v_clash > 0 THEN
                log_denied('REFEREE_APPOINTMENTS', g_op, v_match || '/' || g_role(i),
                           'R4 referee has another match within 3 days');
                RAISE_APPLICATION_ERROR(-20004,
                    'Referee ' || v_ref || ' already has a match within 3 days of match ' || v_match || '.');
            END IF;

            INSERT INTO audit_log (table_name, operation, row_key, status, message)
            VALUES ('REFEREE_APPOINTMENTS', g_op, v_match || '/' || g_role(i), 'ALLOWED',
                    'referee ' || v_ref || ' appointed');
        END LOOP;
    END AFTER STATEMENT;

END trg_appointment_rules;
/


-- removing an appointment is audited too
CREATE OR REPLACE TRIGGER trg_appointment_delete
AFTER DELETE ON referee_appointments
FOR EACH ROW
BEGIN
    IF NVL(SYS_CONTEXT('USERENV', 'CLIENT_INFO'), '-') <> 'ETL' THEN
        INSERT INTO audit_log (table_name, operation, row_key, status, message)
        VALUES ('REFEREE_APPOINTMENTS', 'DELETE', :OLD.match_id || '/' || :OLD.ref_role, 'ALLOWED',
                'referee ' || :OLD.referee_id || ' removed');
    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 3. AUDIT every change to MATCHES (new fixtures, results, deletions)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_matches
AFTER INSERT OR UPDATE OR DELETE ON matches
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_key  NUMBER;
    v_msg  VARCHAR2(400);
BEGIN
    IF NVL(SYS_CONTEXT('USERENV', 'CLIENT_INFO'), '-') <> 'ETL' THEN
        IF INSERTING THEN
            v_op := 'INSERT';  v_key := :NEW.match_id;
            v_msg := 'fixture ' || :NEW.home_club_id || ' v ' || :NEW.away_club_id
                     || ' on ' || TO_CHAR(:NEW.match_date, 'YYYY-MM-DD');
        ELSIF UPDATING THEN
            v_op := 'UPDATE';  v_key := :NEW.match_id;
            v_msg := 'status ' || :OLD.status || ' -> ' || :NEW.status
                     || ', score ' || :OLD.home_goals || '-' || :OLD.away_goals
                     || ' -> ' || :NEW.home_goals || '-' || :NEW.away_goals;
        ELSE
            v_op := 'DELETE';  v_key := :OLD.match_id;
            v_msg := 'fixture removed';
        END IF;

        INSERT INTO audit_log (table_name, operation, row_key, status, message)
        VALUES ('MATCHES', v_op, v_key, 'ALLOWED', v_msg);
    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 4. R3: an event's club must be one of the two match clubs
--    (applies always, also during loads)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_event_club_check
BEFORE INSERT OR UPDATE OF club_id, match_id ON match_events
FOR EACH ROW
DECLARE
    v_ok NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_ok
    FROM   matches
    WHERE  match_id = :NEW.match_id
    AND    :NEW.club_id IN (home_club_id, away_club_id);

    IF v_ok = 0 THEN
        RAISE_APPLICATION_ERROR(-20003,
            'Club ' || :NEW.club_id || ' does not play in match ' || :NEW.match_id || '.');
    END IF;
END;
/


-- ---------------------------------------------------------------------
-- 5. DATA QUALITY FLAG: attendance more than 105% of capacity
--    (wrong stadium in the source, or capacity changed over time)
-- ---------------------------------------------------------------------
DELETE FROM data_quality_log WHERE issue_type = 'ATTENDANCE_OVER_CAPACITY';

INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
SELECT 'MATCHES', m.match_id, 'ATTENDANCE_OVER_CAPACITY',
       s.stadium_name || ': ' || m.attendance || ' fans, ' || s.capacity
       || ' seats - excluded from crowd analysis', 'FLAGGED'
FROM   matches m JOIN stadiums s ON s.stadium_id = m.stadium_id
WHERE  m.attendance > 1.05 * s.capacity;

COMMIT;


-- ---------------------------------------------------------------------
-- 6. CHECKS
-- ---------------------------------------------------------------------

-- all 5 triggers + the procedure must be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('LOG_DENIED', 'TRG_APPOINTMENT_RULES', 'TRG_APPOINTMENT_DELETE',
                       'TRG_AUDIT_MATCHES', 'TRG_EVENT_CLUB_CHECK', 'TRG_LOG_CARD')
ORDER  BY object_name;

-- did UEFA itself follow the neutrality rule in 627 real matches? (finding for the report)
SELECT m.match_id, m.match_date, r.full_name AS referee, c.country_name
FROM   referee_appointments ra
JOIN   referees r  ON r.referee_id = ra.referee_id
JOIN   matches  m  ON m.match_id   = ra.match_id
JOIN   clubs    h  ON h.club_id    = m.home_club_id
JOIN   clubs    a  ON a.club_id    = m.away_club_id
JOIN   countries c ON c.country_id = r.country_id
WHERE  r.country_id IN (h.country_id, a.country_id);

-- shortest gaps between two Champions League matches of the same referee
SELECT r.full_name, MIN(m2.match_date - m1.match_date) AS min_days_between
FROM   referee_appointments a1
JOIN   referee_appointments a2 ON a2.referee_id = a1.referee_id AND a2.match_id <> a1.match_id
JOIN   matches m1 ON m1.match_id = a1.match_id
JOIN   matches m2 ON m2.match_id = a2.match_id AND m2.match_date >= m1.match_date
JOIN   referees r ON r.referee_id = a1.referee_id
GROUP  BY r.full_name
ORDER  BY min_days_between
FETCH  FIRST 5 ROWS ONLY;

-- matches flagged for impossible crowds
SELECT source_key AS match_id, details FROM data_quality_log
WHERE  issue_type = 'ATTENDANCE_OVER_CAPACITY';
