-- =====================================================================
--  23_pkg_load.sql   (run as FOOTREF - after 22, and again after 27)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  The load you run in front of the instructor:
--      SET SERVEROUTPUT ON
--      EXEC pkg_load.run_load(p_user_id => 1);
--
--  What run_load does
--    1. checks the user: must exist, be ACTIVE and be a LEAGUE_ADMIN
--    2. opens a load run (LOAD_RUNS) - the run is recorded even if it fails
--    3. fresh mode: removes the old match facts (events, squads, cards)
--    4. calls pkg_etl.run_all (script 07): converts, cleans, inserts,
--       then pkg_uefa.load_2026 (script 27): the current season 2026/27
--    5. prints a short report: rows read, loaded, rejected, problems by type
--
--  Bad rows are NEVER deleted: every problem stays in DATA_QUALITY_LOG,
--  tagged with the load run that found it (trigger trg_dq_log_run).
--
--  Mixed data: the CSV columns are structured; the card descriptions
--  ("Second yellow , Foul") are free text that trg_log_card turns into
--  a card type + a reason.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED


-- ---------------------------------------------------------------------
-- 1. TABLE: one row per load run
--    (re-running this setup file starts the run history again)
-- ---------------------------------------------------------------------
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE load_runs CASCADE CONSTRAINTS PURGE';
EXCEPTION
    WHEN OTHERS THEN NULL;   -- first run: table does not exist yet
END;
/

CREATE TABLE load_runs (
    run_id         NUMBER GENERATED ALWAYS AS IDENTITY,
    run_by         NUMBER      NOT NULL,                -- app_users.user_id
    started_on     DATE        DEFAULT SYSDATE   NOT NULL,
    finished_on    DATE,
    status         VARCHAR2(7) DEFAULT 'RUNNING' NOT NULL,
    rows_read      NUMBER,
    rows_loaded    NUMBER,
    rows_rejected  NUMBER,
    CONSTRAINT pk_load_runs        PRIMARY KEY (run_id),
    CONSTRAINT fk_load_runs_user   FOREIGN KEY (run_by) REFERENCES app_users (user_id),
    CONSTRAINT ck_load_runs_status CHECK (status IN ('RUNNING', 'DONE', 'FAILED'))
);


-- ---------------------------------------------------------------------
-- 2. Every data problem remembers its load run
-- ---------------------------------------------------------------------
DECLARE
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tab_columns
    WHERE  table_name = 'DATA_QUALITY_LOG' AND column_name = 'LOAD_RUN_ID';

    IF v_n = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE data_quality_log ADD load_run_id NUMBER';
    END IF;

    -- old rows point to runs that no longer exist (setup re-run)
    EXECUTE IMMEDIATE 'UPDATE data_quality_log SET load_run_id = NULL';
    COMMIT;
END;
/

ALTER TABLE data_quality_log ADD CONSTRAINT fk_dq_log_run
    FOREIGN KEY (load_run_id) REFERENCES load_runs (run_id);


-- ---------------------------------------------------------------------
-- 3. PACKAGE SPEC
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_load AS

    -- the run in progress (NULL when no load is running)
    FUNCTION current_run_id RETURN NUMBER;

    -- p_fresh = 'Y': remove and reload the match facts (default)
    -- p_fresh = 'N': only add what is new
    PROCEDURE run_load (p_user_id NUMBER, p_fresh VARCHAR2 DEFAULT 'Y');

END pkg_load;
/


-- ---------------------------------------------------------------------
-- 4. PACKAGE BODY
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_load AS

    g_run_id NUMBER;


    FUNCTION current_run_id RETURN NUMBER IS
    BEGIN
        RETURN g_run_id;
    END;


    -- print "label ........ number"
    PROCEDURE line (p_label VARCHAR2, p_n NUMBER) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(RPAD(p_label || ' ', 42, '.') || ' ' || p_n);
    END;


    -- rows in the source files (staging tables)
    FUNCTION staging_rows RETURN NUMBER IS
        v NUMBER;
    BEGIN
        SELECT (SELECT COUNT(*) FROM stg_games)
             + (SELECT COUNT(*) FROM stg_game_events)
             + (SELECT COUNT(*) FROM stg_game_lineups)
             + (SELECT COUNT(*) FROM stg_appearances)
             + (SELECT COUNT(*) FROM stg_clubs)
             + (SELECT COUNT(*) FROM stg_players)
             + (SELECT COUNT(*) FROM stg_competitions)
        INTO   v FROM dual;
        RETURN v;
    END;


    -- rows in the core tables the load fills
    FUNCTION core_rows RETURN NUMBER IS
        v NUMBER;
    BEGIN
        SELECT (SELECT COUNT(*) FROM countries)
             + (SELECT COUNT(*) FROM clubs)
             + (SELECT COUNT(*) FROM stadiums)
             + (SELECT COUNT(*) FROM referees)
             + (SELECT COUNT(*) FROM players)
             + (SELECT COUNT(*) FROM matches)
             + (SELECT COUNT(*) FROM referee_appointments)
             + (SELECT COUNT(*) FROM match_participation)
             + (SELECT COUNT(*) FROM match_events)
             + (SELECT COUNT(*) FROM referee_card_log)
        INTO   v FROM dual;
        RETURN v;
    END;


    -- only an ACTIVE LEAGUE_ADMIN may load; returns the username
    FUNCTION check_user (p_user_id NUMBER) RETURN VARCHAR2 IS
        v_user    app_users.username%TYPE;
        v_role    app_users.role_code%TYPE;
        v_active  app_users.is_active%TYPE;
    BEGIN
        BEGIN
            SELECT username, role_code, is_active INTO v_user, v_role, v_active
            FROM   app_users WHERE user_id = p_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_denied('LOAD_RUNS', 'ACTION', p_user_id, 'no user ' || p_user_id);
                RAISE_APPLICATION_ERROR(-20101, 'Access denied: user ' || p_user_id || ' does not exist.');
        END;

        IF v_active = 'N' THEN
            log_denied('LOAD_RUNS', 'ACTION', p_user_id, v_user || ' is inactive');
            RAISE_APPLICATION_ERROR(-20102, 'Access denied: the account ' || v_user || ' is inactive.');
        END IF;

        IF v_role <> 'LEAGUE_ADMIN' THEN
            log_denied('LOAD_RUNS', 'ACTION', p_user_id, v_role || ' tried RUN_LOAD');
            RAISE_APPLICATION_ERROR(-20103,
                'Access denied: a ' || v_role || ' cannot run the data load. Allowed: LEAGUE_ADMIN.');
        END IF;

        RETURN v_user;
    END;


    PROCEDURE run_load (p_user_id NUMBER, p_fresh VARCHAR2 DEFAULT 'Y') IS
        v_user      app_users.username%TYPE;
        v_start     DATE := SYSDATE;
        v_read      NUMBER;
        v_before    NUMBER;
        v_removed   NUMBER := 0;
        v_loaded    NUMBER;
        v_rejected  NUMBER;
    BEGIN
        -- 1. who is loading?
        v_user := check_user(p_user_id);

        -- 2. open the run and commit it, so even a failed run is recorded
        INSERT INTO load_runs (run_by) VALUES (p_user_id)
        RETURNING run_id INTO g_run_id;
        COMMIT;

        -- 3. fresh mode: remove the historical match facts
        --    (cards go too: ON DELETE CASCADE from match_events)
        --    matches created inside the system (id 900000000+) are kept
        IF UPPER(p_fresh) = 'Y' THEN
            DELETE FROM match_events        WHERE match_id < 900000000;
            v_removed := SQL%ROWCOUNT;
            DELETE FROM match_participation WHERE match_id < 900000000;
            v_removed := v_removed + SQL%ROWCOUNT;
        END IF;

        v_read   := staging_rows;
        v_before := core_rows;

        -- 4. the real work. Step-by-step lines are hidden, so the report stays short.
        --    a) Transfermarkt history 2022-2025 (script 07)
        --    b) the current season 2026/27 from the live feed + UEFA.com (script 27)
        DBMS_OUTPUT.DISABLE;
        pkg_etl.run_all;
        v_read := v_read + pkg_uefa.load_2026;
        DBMS_OUTPUT.ENABLE(NULL);

        -- 5. count and close the run
        v_loaded := core_rows - v_before;

        SELECT COUNT(*) INTO v_rejected
        FROM   data_quality_log
        WHERE  load_run_id = g_run_id AND action_taken = 'REJECTED';

        UPDATE load_runs
        SET    finished_on = SYSDATE, status = 'DONE',
               rows_read = v_read, rows_loaded = v_loaded, rows_rejected = v_rejected
        WHERE  run_id = g_run_id;

        pkg_security.log_action('RUN_LOAD', 'load run ' || g_run_id || ' by ' || v_user);
        COMMIT;

        -- 6. the report
        DBMS_OUTPUT.PUT_LINE('Load run ' || g_run_id || ' by ' || v_user || ', started '
                             || TO_CHAR(v_start, 'DD-MON-YYYY HH24:MI:SS'));
        line('Rows read from staging', v_read);
        IF UPPER(p_fresh) = 'Y' THEN
            line('Old match facts removed (fresh load)', v_removed);
        END IF;
        line('Rows loaded into core tables', v_loaded);
        line('Rows rejected (kept, never deleted)', v_rejected);

        DBMS_OUTPUT.PUT_LINE('Problems found and how they were handled:');
        FOR r IN (SELECT issue_type, action_taken, COUNT(*) AS n
                  FROM   data_quality_log
                  WHERE  load_run_id = g_run_id
                  GROUP  BY issue_type, action_taken
                  ORDER  BY n DESC) LOOP
            line('  ' || r.issue_type || ' -> ' || r.action_taken, r.n);
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('Load finished in ' || ROUND((SYSDATE - v_start) * 86400) || ' s');
        g_run_id := NULL;

    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.ENABLE(NULL);
            ROLLBACK;
            -- mark the run as failed (when it was opened)
            IF g_run_id IS NOT NULL THEN
                UPDATE load_runs SET status = 'FAILED', finished_on = SYSDATE
                WHERE  run_id = g_run_id;
                COMMIT;
                DBMS_OUTPUT.PUT_LINE('Load run ' || g_run_id || ' FAILED: ' || SQLERRM);
            END IF;
            g_run_id := NULL;
            RAISE;
    END;

END pkg_load;
/


-- ---------------------------------------------------------------------
-- 5. TRIGGER: tag every new data problem with the running load
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_dq_log_run
BEFORE INSERT ON data_quality_log
FOR EACH ROW
BEGIN
    :NEW.load_run_id := NVL(:NEW.load_run_id, pkg_load.current_run_id);
END;
/


-- ---------------------------------------------------------------------
-- 6. CHECKS
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('PKG_LOAD', 'TRG_DQ_LOG_RUN', 'LOAD_RUNS')
ORDER  BY object_type, object_name;

-- who is who? (user_id 1 should be FOOTREF, the league admin)
SELECT user_id, username, role_code, is_active FROM app_users ORDER BY user_id;

-- refused: a viewer is not allowed to load
DECLARE
    v_id NUMBER;
BEGIN
    SELECT user_id INTO v_id FROM app_users WHERE username = 'U_VIEWER';
    pkg_load.run_load(p_user_id => v_id);
    DBMS_OUTPUT.PUT_LINE('WRONG: the viewer was allowed');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK, refused: ' || SQLERRM);
END;
/

-- the real load (the demo command)
EXEC pkg_load.run_load(p_user_id => 1);

-- 3 of the rejected rows, with their reason
SELECT issue_type, source_table, source_key, details
FROM   data_quality_log
WHERE  load_run_id = (SELECT MAX(run_id) FROM load_runs)
AND    action_taken = 'REJECTED'
FETCH  FIRST 3 ROWS ONLY;

-- the run history
SELECT * FROM load_runs ORDER BY run_id;
