-- =====================================================================
-- EV Charge Watch  |  04_pkg_load.sql
-- PKG_LOAD: moves the staged CSV data into the core tables.
--
-- run_load
--   1. Creates the reference rows the sessions depend on, using MERGE so
--      existing rows are kept: SITES (one per station group), CHARGERS
--      (one per MAC address and port) and APP_USERS (one driver per
--      "User ID" in the file).
--   2. Reads the staging table in batches with BULK COLLECT ... LIMIT,
--      validates every row, and inserts the valid rows with FORALL.
--      Invalid rows go to LOAD_REJECTS with a reason; nothing is lost.
--   3. Records the run in LOAD_RUNS and AUDIT_LOG and prints a report.
-- clear_loaded_data
--   Removes the sessions that came from the file, keeping LOAD_RUNS and
--   LOAD_REJECTS as history, so the load can be repeated on a clean base.
-- Usage:  EXEC pkg_load.run_load(p_user_id => 1);
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- ---------------------------------------------------------------------
-- 1. PKG_LOAD spec
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_load AS
  -- Moves every staging row into the core tables, or into LOAD_REJECTS.
  PROCEDURE run_load (p_user_id IN app_users.user_id%TYPE);

  -- Removes sessions loaded from the file (keeps LOAD_RUNS and
  -- LOAD_REJECTS as history), so the load can be repeated.
  PROCEDURE clear_loaded_data (p_user_id IN app_users.user_id%TYPE);

  -- Helpers, public so SQL can call them
  FUNCTION hms_to_minutes (p_hms IN VARCHAR2) RETURN NUMBER DETERMINISTIC;   -- '3:03:32' -> 183.53
  FUNCTION site_name_of  (p_station IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC; -- 'X / HAMILTON #1', 'X / SHERMAN 8' -> 'X / HAMILTON', 'X / SHERMAN'
END pkg_load;
/

-- ---------------------------------------------------------------------
-- 2. PKG_LOAD body
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_load AS

  e_bulk_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT (e_bulk_errors, -24381);   -- FORALL ... SAVE EXCEPTIONS

  -- -------------------------------------------------------------------
  FUNCTION hms_to_minutes (p_hms IN VARCHAR2) RETURN NUMBER DETERMINISTIC IS
    l_h NUMBER; l_m NUMBER; l_s NUMBER;
  BEGIN
    IF p_hms IS NULL OR NOT REGEXP_LIKE(p_hms, '^[0-9]+:[0-9]{1,2}:[0-9]{1,2}$') THEN
      RETURN NULL;
    END IF;
    l_h := TO_NUMBER(REGEXP_SUBSTR(p_hms, '[0-9]+', 1, 1));
    l_m := TO_NUMBER(REGEXP_SUBSTR(p_hms, '[0-9]+', 1, 2));
    l_s := TO_NUMBER(REGEXP_SUBSTR(p_hms, '[0-9]+', 1, 3));
    IF l_m > 59 OR l_s > 59 THEN
      RETURN NULL;
    END IF;
    RETURN ROUND(l_h * 60 + l_m + l_s / 60, 2);
  END hms_to_minutes;

  -- -------------------------------------------------------------------
  FUNCTION site_name_of (p_station IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    -- strips a trailing port number with or without '#':
    -- 'X / HAMILTON #1' -> 'X / HAMILTON', 'X / SHERMAN 8' -> 'X / SHERMAN'
    RETURN SUBSTR(TRIM(REGEXP_REPLACE(p_station, '\s*#?\s*[0-9]+\s*$', '')), 1, 100);
  END site_name_of;

  -- -------------------------------------------------------------------
  -- Access check: delegates to the shared rule in pkg_security
  PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_user_id, p_action);
  END check_access;

  -- -------------------------------------------------------------------
  PROCEDURE refresh_site_totals IS
  BEGIN
    UPDATE sites s
    SET (total_kwh, total_revenue) =
        (SELECT NVL(SUM(cs.energy_kwh), 0), NVL(SUM(cs.fee_billed), 0)
         FROM   charging_sessions cs
         JOIN   chargers c ON c.charger_id = cs.charger_id
         WHERE  c.site_id = s.site_id);
  END refresh_site_totals;

  -- -------------------------------------------------------------------
  PROCEDURE run_load (p_user_id IN app_users.user_id%TYPE) IS

    -- Converts every text value; a bad value becomes NULL instead of an error,
    -- and the checks below turn it into a reject with a reason.
    CURSOR c_stg IS
      SELECT s.station_name,
             s.mac_address,
             s.port_number      AS raw_port,
             s.start_date       AS raw_start,
             s.end_date         AS raw_end,
             s.charging_time    AS raw_charging,
             s.energy_kwh       AS raw_energy,
             s.fee              AS raw_fee,
             s.user_id          AS raw_user,
             s.ended_by,
             ch.charger_id,
             ch.max_kw,
             u.user_id          AS app_user_id,
             TO_TIMESTAMP(s.start_date DEFAULT NULL ON CONVERSION ERROR, 'MM/DD/YYYY HH24:MI:SS') AS start_ts,
             TO_TIMESTAMP(s.end_date   DEFAULT NULL ON CONVERSION ERROR, 'MM/DD/YYYY HH24:MI:SS') AS end_ts,
             TO_NUMBER(s.energy_kwh DEFAULT NULL ON CONVERSION ERROR)        AS energy_num,
             TO_NUMBER(NVL(s.fee, '0') DEFAULT NULL ON CONVERSION ERROR)     AS fee_num,
             pkg_load.hms_to_minutes(s.total_duration)                       AS total_min,
             pkg_load.hms_to_minutes(s.charging_time)                        AS charging_min,
             TO_NUMBER(s.ghg_savings_kg   DEFAULT NULL ON CONVERSION ERROR)  AS ghg_num,
             TO_NUMBER(s.gasoline_savings DEFAULT NULL ON CONVERSION ERROR)  AS gas_num
      FROM   stg_sessions_ext s
      LEFT   JOIN chargers ch
             ON  ch.evse_id     = s.mac_address
             AND ch.port_number = TO_NUMBER(s.port_number DEFAULT NULL ON CONVERSION ERROR)
      LEFT   JOIN app_users u
             ON  u.external_user_id = s.user_id;

    TYPE t_stg_tab     IS TABLE OF c_stg%ROWTYPE;
    TYPE t_session_tab IS TABLE OF charging_sessions%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_reject_tab  IS TABLE OF load_rejects%ROWTYPE      INDEX BY PLS_INTEGER;
    TYPE t_idx_tab     IS TABLE OF PLS_INTEGER               INDEX BY PLS_INTEGER;

    l_rows         t_stg_tab;
    l_good         t_session_tab;   -- rows that passed every check
    l_src          t_idx_tab;       -- l_good(j) came from l_rows(l_src(j))
    l_bad          t_reject_tab;    -- rejects in this batch

    l_run_id       load_runs.load_run_id%TYPE;
    l_file         load_runs.file_name%TYPE;
    l_started      TIMESTAMP := SYSTIMESTAMP;
    l_elapsed      INTERVAL DAY TO SECOND;
    l_seconds      NUMBER;
    l_read         PLS_INTEGER := 0;
    l_loaded       PLS_INTEGER := 0;
    l_rejected     PLS_INTEGER := 0;
    l_new_sites    PLS_INTEGER := 0;
    l_new_chargers PLS_INTEGER := 0;
    l_new_drivers  PLS_INTEGER := 0;
    l_driver_role  roles.role_id%TYPE;
    l_reason       load_rejects.reason%TYPE;
    l_detail       load_rejects.detail%TYPE;
    l_end          TIMESTAMP;
    l_errors       PLS_INTEGER;
    l_err_idx      PLS_INTEGER;
    l_msg          VARCHAR2(1000);
    j              PLS_INTEGER;

    PROCEDURE add_reject (r IN c_stg%ROWTYPE, p_reason IN VARCHAR2, p_detail IN VARCHAR2) IS
      i PLS_INTEGER := l_bad.COUNT + 1;
    BEGIN
      l_bad(i).load_run_id       := l_run_id;
      l_bad(i).reason            := p_reason;
      l_bad(i).detail            := SUBSTR(p_detail, 1, 300);
      l_bad(i).raw_station       := SUBSTR(r.station_name, 1, 200);
      l_bad(i).raw_evse_id       := SUBSTR(r.mac_address, 1, 100);
      l_bad(i).raw_port_number   := SUBSTR(r.raw_port, 1, 20);
      l_bad(i).raw_start_date    := SUBSTR(r.raw_start, 1, 50);
      l_bad(i).raw_end_date      := SUBSTR(r.raw_end, 1, 50);
      l_bad(i).raw_charging_time := SUBSTR(r.raw_charging, 1, 50);
      l_bad(i).raw_energy_kwh    := SUBSTR(r.raw_energy, 1, 50);
      l_bad(i).raw_fee           := SUBSTR(r.raw_fee, 1, 50);
      l_bad(i).raw_user_id       := SUBSTR(r.raw_user, 1, 50);
      l_bad(i).rejected_at       := SYSTIMESTAMP;
    END add_reject;

  BEGIN
    check_access(p_user_id, 'RUN_LOAD');

    -- The file uses '.' for decimals; make sure TO_NUMBER agrees
    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,']';

    BEGIN
      SELECT location INTO l_file
      FROM   user_external_locations
      WHERE  table_name = 'STG_SESSIONS_EXT' AND ROWNUM = 1;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN l_file := 'unknown';
    END;

    INSERT INTO load_runs (started_by, file_name, status)
    VALUES (p_user_id, l_file, 'RUNNING')
    RETURNING load_run_id INTO l_run_id;
    COMMIT;   -- keep the run row even if the load fails

    SELECT role_id INTO l_driver_role FROM roles WHERE role_name = 'DRIVER';

    -- 1) SITES: one per station group ("... / HAMILTON #1", "#2" -> "... / HAMILTON")
    MERGE INTO sites t
    USING (SELECT pkg_load.site_name_of(station_name)                             AS site_name,
                  MAX(address1)                                                   AS address,
                  MAX(city)                                                       AS city,
                  ROUND(AVG(TO_NUMBER(latitude  DEFAULT NULL ON CONVERSION ERROR)), 6) AS lat,
                  ROUND(AVG(TO_NUMBER(longitude DEFAULT NULL ON CONVERSION ERROR)), 6) AS lon
           FROM   stg_sessions_ext
           WHERE  station_name IS NOT NULL
           GROUP  BY pkg_load.site_name_of(station_name)) s
    ON (t.site_name = s.site_name)
    WHEN NOT MATCHED THEN
      INSERT (site_name, address, city, latitude, longitude)
      VALUES (s.site_name, SUBSTR(s.address, 1, 200), SUBSTR(s.city, 1, 60), s.lat, s.lon);
    l_new_sites := SQL%ROWCOUNT;

    -- 2) CHARGERS: one per MAC address + port number
    MERGE INTO chargers t
    USING (SELECT g.evse_id, g.port_number, g.station_name, g.port_type, g.plug_type, si.site_id
           FROM  (SELECT mac_address                                   AS evse_id,
                         port_no                                       AS port_number,
                         MAX(station_name)                             AS station_name,
                         MAX(UPPER(port_type))                         AS port_type,
                         MAX(plug_type)                                AS plug_type
                  FROM  (SELECT mac_address, station_name, port_type, plug_type,
                                TO_NUMBER(port_number DEFAULT NULL ON CONVERSION ERROR) AS port_no
                         FROM   stg_sessions_ext)
                  WHERE  mac_address IS NOT NULL
                  AND    station_name IS NOT NULL
                  AND    port_no BETWEEN 1 AND 99
                  GROUP  BY mac_address, port_no) g
           JOIN   sites si ON si.site_name = pkg_load.site_name_of(g.station_name)) s
    ON (t.evse_id = s.evse_id AND t.port_number = s.port_number)
    WHEN NOT MATCHED THEN
      INSERT (site_id, station_name, evse_id, port_number, port_level, plug_type, max_kw, status)
      VALUES (s.site_id,
              SUBSTR(s.station_name, 1, 100),
              SUBSTR(s.evse_id, 1, 40),
              s.port_number,
              CASE WHEN s.port_type LIKE '%DC%' OR s.port_type LIKE '%FAST%' THEN 'DC_FAST'
                   WHEN s.port_type LIKE '%1%'                               THEN 'LEVEL_1'
                   ELSE 'LEVEL_2' END,
              SUBSTR(s.plug_type, 1, 20),
              CASE WHEN s.port_type LIKE '%DC%' OR s.port_type LIKE '%FAST%' THEN pkg_rules.c_dcfast_kw
                   WHEN s.port_type LIKE '%1%'                               THEN pkg_rules.c_level1_kw
                   ELSE pkg_rules.c_level2_kw END,
              'ACTIVE');
    l_new_chargers := SQL%ROWCOUNT;

    -- 3) APP_USERS: one DRIVER per "User ID" in the file
    MERGE INTO app_users t
    USING (SELECT DISTINCT user_id AS ext_id
           FROM   stg_sessions_ext
           WHERE  user_id IS NOT NULL AND LENGTH(user_id) <= 40) s
    ON (t.external_user_id = s.ext_id)
    WHEN NOT MATCHED THEN
      INSERT (username, full_name, role_id, status, external_user_id)
      VALUES ('driver_' || s.ext_id, 'Driver ' || s.ext_id, l_driver_role, 'ACTIVE', s.ext_id);
    l_new_drivers := SQL%ROWCOUNT;

    -- 4) CHARGING_SESSIONS: BULK COLLECT in batches, check, FORALL insert
    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO l_rows LIMIT pkg_rules.c_bulk_limit;
      EXIT WHEN l_rows.COUNT = 0;
      l_read := l_read + l_rows.COUNT;

      l_good.DELETE; l_src.DELETE; l_bad.DELETE;

      FOR i IN 1 .. l_rows.COUNT LOOP
        l_reason := NULL;
        l_detail := NULL;
        l_end    := l_rows(i).end_ts;

        IF l_rows(i).station_name IS NULL OR l_rows(i).mac_address IS NULL THEN
          l_reason := 'MISSING_STATION';
          l_detail := 'No station name or MAC address';

        ELSIF l_rows(i).start_ts IS NULL OR l_rows(i).end_ts IS NULL
           OR EXTRACT(YEAR FROM l_rows(i).start_ts)
              NOT BETWEEN pkg_rules.c_first_valid_year AND pkg_rules.c_last_valid_year THEN
          l_reason := 'BAD_DATE_FORMAT';
          l_detail := 'Start or end date is not a valid MM/DD/YYYY HH24:MI date';

        ELSIF l_rows(i).charger_id IS NULL THEN
          l_reason := 'BAD_NUMBER';
          l_detail := 'Port number is not a number';

        ELSIF l_rows(i).energy_num IS NULL OR l_rows(i).fee_num IS NULL
           OR l_rows(i).total_min  IS NULL OR l_rows(i).charging_min IS NULL THEN
          l_reason := 'BAD_NUMBER';
          l_detail := 'Energy, fee or a duration is not a valid number';

        ELSIF l_rows(i).fee_num < 0 THEN
          l_reason := 'NEGATIVE_FEE';
          l_detail := 'Fee ' || l_rows(i).fee_num || ' is below 0';

        ELSIF l_rows(i).end_ts < l_rows(i).start_ts THEN
          l_reason := 'END_BEFORE_START';
          l_detail := 'End time is before start time (rule R2)';

        ELSIF l_rows(i).charging_min > l_rows(i).total_min THEN
          l_reason := 'END_BEFORE_START';
          l_detail := 'Charging time is longer than plugged-in time (rule R2)';

        ELSIF l_rows(i).energy_num < 0
           OR l_rows(i).energy_num > l_rows(i).max_kw * (l_rows(i).charging_min / 60)
                                     * pkg_rules.c_energy_margin
                                     + pkg_rules.c_energy_abs_tolerance THEN
          l_reason := 'IMPOSSIBLE_ENERGY';
          l_detail := ROUND(l_rows(i).energy_num, 3) || ' kWh in ' || l_rows(i).charging_min
                      || ' min on a ' || l_rows(i).max_kw || ' kW port (rule R1)';
        END IF;

        -- Dates in the file have no seconds, so a short session can start and
        -- end in the same minute: use start + plugged-in duration as the end.
        IF l_reason IS NULL AND l_end = l_rows(i).start_ts THEN
          IF l_rows(i).total_min > 0 THEN
            l_end := l_rows(i).start_ts + NUMTODSINTERVAL(l_rows(i).total_min, 'MINUTE');
          ELSE
            l_reason := 'END_BEFORE_START';
            l_detail := 'Session has zero length (rule R2)';
          END IF;
        END IF;

        IF l_reason IS NOT NULL THEN
          add_reject(l_rows(i), l_reason, l_detail);
        ELSE
          j := l_good.COUNT + 1;
          l_good(j).charger_id           := l_rows(i).charger_id;
          l_good(j).user_id              := l_rows(i).app_user_id;
          l_good(j).start_time           := l_rows(i).start_ts;
          l_good(j).end_time             := l_end;
          l_good(j).total_minutes        := l_rows(i).total_min;
          l_good(j).charging_minutes     := l_rows(i).charging_min;
          l_good(j).idle_minutes         := l_rows(i).total_min - l_rows(i).charging_min;
          l_good(j).energy_kwh           := ROUND(l_rows(i).energy_num, 3);
          l_good(j).fee_billed           := ROUND(l_rows(i).fee_num, 2);
          l_good(j).ended_by             := SUBSTR(l_rows(i).ended_by, 1, 60);
          l_good(j).ghg_savings_kg       := ROUND(l_rows(i).ghg_num, 3);
          l_good(j).gasoline_savings_gal := ROUND(l_rows(i).gas_num, 3);
          l_src(j) := i;
        END IF;
      END LOOP;

      -- Valid rows: one FORALL per batch. A duplicate (same port and start
      -- time) violates uq_sessions_chg_start; SAVE EXCEPTIONS lets the rest
      -- of the batch through, and each failed row is recorded as a reject.
      IF l_good.COUNT > 0 THEN
        BEGIN
          FORALL k IN 1 .. l_good.COUNT SAVE EXCEPTIONS
            INSERT INTO charging_sessions
              (charger_id, user_id, start_time, end_time, total_minutes, charging_minutes,
               idle_minutes, energy_kwh, fee_billed, currency, ended_by, ghg_savings_kg,
               gasoline_savings_gal, status, source, load_run_id)
            VALUES
              (l_good(k).charger_id, l_good(k).user_id, l_good(k).start_time, l_good(k).end_time,
               l_good(k).total_minutes, l_good(k).charging_minutes, l_good(k).idle_minutes,
               l_good(k).energy_kwh, l_good(k).fee_billed, 'USD', l_good(k).ended_by,
               l_good(k).ghg_savings_kg, l_good(k).gasoline_savings_gal, 'VALID', 'LOAD', l_run_id);
          l_loaded := l_loaded + l_good.COUNT;
        EXCEPTION
          WHEN e_bulk_errors THEN
            l_errors := SQL%BULK_EXCEPTIONS.COUNT;
            l_loaded := l_loaded + l_good.COUNT - l_errors;
            FOR e IN 1 .. l_errors LOOP
              l_err_idx := SQL%BULK_EXCEPTIONS(e).ERROR_INDEX;
              IF SQL%BULK_EXCEPTIONS(e).ERROR_CODE = 1 THEN          -- ORA-00001
                add_reject(l_rows(l_src(l_err_idx)), 'DUPLICATE_SESSION',
                           'Same charger port and start time already loaded');
              ELSE
                add_reject(l_rows(l_src(l_err_idx)), 'BAD_NUMBER',
                           SQLERRM(-SQL%BULK_EXCEPTIONS(e).ERROR_CODE));
              END IF;
            END LOOP;
        END;
      END IF;

      -- Bad rows: one FORALL per batch
      IF l_bad.COUNT > 0 THEN
        FORALL k IN 1 .. l_bad.COUNT
          INSERT INTO load_rejects
            (load_run_id, reason, detail, raw_station, raw_evse_id, raw_port_number,
             raw_start_date, raw_end_date, raw_charging_time, raw_energy_kwh, raw_fee,
             raw_user_id, rejected_at)
          VALUES
            (l_bad(k).load_run_id, l_bad(k).reason, l_bad(k).detail, l_bad(k).raw_station,
             l_bad(k).raw_evse_id, l_bad(k).raw_port_number, l_bad(k).raw_start_date,
             l_bad(k).raw_end_date, l_bad(k).raw_charging_time, l_bad(k).raw_energy_kwh,
             l_bad(k).raw_fee, l_bad(k).raw_user_id, l_bad(k).rejected_at);
        l_rejected := l_rejected + l_bad.COUNT;
      END IF;
    END LOOP;
    CLOSE c_stg;

    refresh_site_totals;

    UPDATE load_runs
    SET    finished_at   = SYSTIMESTAMP,
           rows_read     = l_read,
           rows_loaded   = l_loaded,
           rows_rejected = l_rejected,
           status        = 'SUCCESS'
    WHERE  load_run_id = l_run_id;

    INSERT INTO audit_log (changed_by, action, table_name, record_id, new_value)
    VALUES (p_user_id, 'LOAD', 'CHARGING_SESSIONS', l_run_id,
            l_loaded || ' loaded, ' || l_rejected || ' rejected from ' || l_file);

    COMMIT;

    -- Load report
    l_elapsed := SYSTIMESTAMP - l_started;
    l_seconds := EXTRACT(DAY FROM l_elapsed) * 86400 + EXTRACT(HOUR FROM l_elapsed) * 3600
               + EXTRACT(MINUTE FROM l_elapsed) * 60 + EXTRACT(SECOND FROM l_elapsed);

    DBMS_OUTPUT.PUT_LINE('Load run ' || l_run_id || ' started '
                         || TO_CHAR(l_started, 'DD-MON-YYYY HH24:MI:SS') || ' (file ' || l_file || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows read from staging ', 32, '.') || ' ' || TO_CHAR(l_read,     'FM999,999,990'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows loaded into SESSIONS ', 32, '.') || ' ' || TO_CHAR(l_loaded,   'FM999,999,990'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows rejected ', 32, '.')          || ' ' || TO_CHAR(l_rejected, 'FM999,999,990'));
    DBMS_OUTPUT.PUT_LINE('Rejected by reason:');
    FOR r IN (SELECT reason, COUNT(*) AS n
              FROM   load_rejects
              WHERE  load_run_id = l_run_id
              GROUP  BY reason
              ORDER  BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.reason || ' ', 30, '.') || ' ' || TO_CHAR(r.n, 'FM999,999,990'));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('New sites / chargers / drivers .. ' || l_new_sites || ' / '
                         || l_new_chargers || ' / ' || l_new_drivers);
    DBMS_OUTPUT.PUT_LINE('Load finished in ' || ROUND(l_seconds) || ' s (BULK COLLECT LIMIT '
                         || pkg_rules.c_bulk_limit || ', FORALL)');

  EXCEPTION
    WHEN OTHERS THEN
      l_msg := SUBSTR(SQLERRM, 1, 1000);
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      IF l_run_id IS NOT NULL THEN
        UPDATE load_runs
        SET    status = 'FAILED', finished_at = SYSTIMESTAMP, error_message = l_msg
        WHERE  load_run_id = l_run_id;
        COMMIT;
      END IF;
      RAISE;
  END run_load;

  -- -------------------------------------------------------------------
  PROCEDURE clear_loaded_data (p_user_id IN app_users.user_id%TYPE) IS
    l_sessions PLS_INTEGER;
  BEGIN
    check_access(p_user_id, 'RUN_LOAD');

    DELETE FROM billing_disputes
    WHERE  session_id IN (SELECT session_id FROM charging_sessions WHERE source = 'LOAD');
    DELETE FROM billing_checks
    WHERE  session_id IN (SELECT session_id FROM charging_sessions WHERE source = 'LOAD');
    DELETE FROM charging_sessions WHERE source = 'LOAD';
    l_sessions := SQL%ROWCOUNT;

    refresh_site_totals;

    INSERT INTO audit_log (changed_by, action, table_name, new_value)
    VALUES (p_user_id, 'DELETE', 'CHARGING_SESSIONS', l_sessions || ' loaded sessions cleared');
    COMMIT;

    DBMS_OUTPUT.PUT_LINE(l_sessions || ' loaded sessions removed. LOAD_RUNS and LOAD_REJECTS kept as history.');
  END clear_loaded_data;

END pkg_load;
/

SHOW ERRORS PACKAGE BODY pkg_load

-- ---------------------------------------------------------------------
-- 3. Usage and verification
-- ---------------------------------------------------------------------
-- EXEC pkg_load.run_load(p_user_id => 1);
--
-- SELECT reason, raw_station, raw_start_date, raw_energy_kwh, raw_fee, detail
-- FROM   load_rejects
-- WHERE  load_run_id = (SELECT MAX(load_run_id) FROM load_runs)
-- FETCH FIRST 5 ROWS ONLY;
--
-- SELECT COUNT(*) sessions, MIN(start_time) first_session, MAX(start_time) last_session,
--        SUM(CASE WHEN fee_billed > 0 THEN 1 ELSE 0 END) paid_sessions
-- FROM   charging_sessions;
--
-- Remove the loaded sessions to repeat the load:
-- EXEC pkg_load.clear_loaded_data(p_user_id => 1);
