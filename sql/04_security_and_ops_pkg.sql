SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- ============================================================================
-- 1. SECURITY_PKG: Active User Verification, Role-Based Access & User Context
-- ============================================================================
CREATE OR REPLACE PACKAGE security_pkg AS
  -- Session context variable read by trg_flights_audit_history (Day 5)
  g_current_user_id NUMBER := 1;

  PROCEDURE set_current_user(p_user_id IN NUMBER);
  FUNCTION  get_current_user RETURN NUMBER;

  -- Validates user exists, is_active = 'Y', and holds an allowed role
  PROCEDURE assert_authorized(
    p_user_id       IN NUMBER,
    p_allowed_roles IN VARCHAR2, -- e.g. 'ADMIN,AIRPORT_OFFICER'
    p_user_role     OUT VARCHAR2,
    p_user_airport  OUT VARCHAR2
  );

  -- Admin-only user management procedures
  PROCEDURE create_user(
    p_admin_user_id IN NUMBER,
    p_user_id       IN NUMBER,
    p_username      IN VARCHAR2,
    p_full_name     IN VARCHAR2,
    p_role_id       IN NUMBER,
    p_airport_code  IN VARCHAR2 DEFAULT NULL
  );

  PROCEDURE set_user_active_status(
    p_admin_user_id  IN NUMBER,
    p_target_user_id IN NUMBER,
    p_is_active      IN CHAR
  );
END security_pkg;
/

CREATE OR REPLACE PACKAGE BODY security_pkg AS

  PROCEDURE set_current_user(p_user_id IN NUMBER) IS
  BEGIN
    g_current_user_id := NVL(p_user_id, 1);
  END set_current_user;

  FUNCTION get_current_user RETURN NUMBER IS
  BEGIN
    RETURN NVL(g_current_user_id, 1);
  END get_current_user;

  PROCEDURE assert_authorized(
    p_user_id       IN NUMBER,
    p_allowed_roles IN VARCHAR2,
    p_user_role     OUT VARCHAR2,
    p_user_airport  OUT VARCHAR2
  ) IS
    v_is_active APP_USERS.is_active%TYPE;
  BEGIN
    BEGIN
      SELECT UPPER(TRIM(r.role_name)), UPPER(TRIM(u.airport_code)), UPPER(TRIM(u.is_active))
      INTO p_user_role, p_user_airport, v_is_active
      FROM APP_USERS u
      JOIN ROLES r ON u.role_id = r.role_id
      WHERE u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Auth Error: User ID ' || NVL(TO_CHAR(p_user_id), 'NULL') || ' does not exist.');
    END;

    IF v_is_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20002, 'Auth Error: User ID ' || p_user_id || ' is deactivated (is_active <> Y).');
    END IF;

    IF INSTR(',' || UPPER(REPLACE(p_allowed_roles, ' ', '')) || ',', ',' || p_user_role || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Access Denied: Role ' || p_user_role || ' is not permitted for this operation.');
    END IF;

    -- Bind authenticated user to session context for audit triggers
    g_current_user_id := p_user_id;
  END assert_authorized;

  PROCEDURE create_user(
    p_admin_user_id IN NUMBER,
    p_user_id       IN NUMBER,
    p_username      IN VARCHAR2,
    p_full_name     IN VARCHAR2,
    p_role_id       IN NUMBER,
    p_airport_code  IN VARCHAR2 DEFAULT NULL
  ) IS
    v_role    VARCHAR2(30);
    v_airport VARCHAR2(10);
  BEGIN
    assert_authorized(p_admin_user_id, 'ADMIN', v_role, v_airport);

    IF p_role_id = 2 AND TRIM(p_airport_code) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20004, 'Validation Error: AIRPORT_OFFICER must be assigned an airport_code.');
    END IF;

    INSERT INTO APP_USERS (user_id, username, full_name, role_id, airport_code, is_active, created_at)
    VALUES (p_user_id, LOWER(TRIM(p_username)), TRIM(p_full_name), p_role_id, UPPER(TRIM(p_airport_code)), 'Y', SYSTIMESTAMP);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User created: ' || LOWER(TRIM(p_username)) || ' (Role ID ' || p_role_id || ')');
  END create_user;

  PROCEDURE set_user_active_status(
    p_admin_user_id  IN NUMBER,
    p_target_user_id IN NUMBER,
    p_is_active      IN CHAR
  ) IS
    v_role    VARCHAR2(30);
    v_airport VARCHAR2(10);
    v_flag    CHAR(1) := UPPER(TRIM(p_is_active));
  BEGIN
    assert_authorized(p_admin_user_id, 'ADMIN', v_role, v_airport);

    IF v_flag NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR(-20004, 'Validation Error: is_active must be Y or N.');
    END IF;

    UPDATE APP_USERS
    SET is_active = v_flag
    WHERE user_id = p_target_user_id;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20001, 'Target User ID ' || p_target_user_id || ' not found.');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ID ' || p_target_user_id || ' active status updated to ' || v_flag);
  END set_user_active_status;

END security_pkg;
/

-- ============================================================================
-- 2. FLIGHT_OPS_PKG: Core Flight Operations Enforcing All 6 Business Rules
-- ============================================================================
CREATE OR REPLACE PACKAGE flight_ops_pkg AS
  PROCEDURE schedule_flight(
    p_user_id        IN NUMBER,
    p_flight_date    IN DATE,
    p_flight_number  IN VARCHAR2,
    p_aircraft_reg   IN VARCHAR2,
    p_aircraft_type  IN VARCHAR2,
    p_origin_airport IN VARCHAR2,
    p_dest_airport   IN VARCHAR2,
    p_sched_dep_time IN VARCHAR2,
    p_sched_arr_time IN VARCHAR2,
    p_ops_remarks    IN VARCHAR2 DEFAULT NULL,
    p_new_flight_id  OUT NUMBER
  );

  PROCEDURE record_flight_delay(
    p_user_id         IN NUMBER,
    p_flight_id       IN NUMBER,
    p_actual_dep_time IN VARCHAR2,
    p_dep_delay_min   IN NUMBER,
    p_actual_arr_time IN VARCHAR2,
    p_arr_delay_min   IN NUMBER,
    p_cause_code      IN VARCHAR2 DEFAULT 'CARRIER',
    p_ops_remarks     IN VARCHAR2 DEFAULT NULL
  );

  PROCEDURE cancel_flight(
    p_user_id            IN NUMBER,
    p_flight_id          IN NUMBER,
    p_cancel_reason_code IN VARCHAR2,
    p_ops_remarks        IN VARCHAR2 DEFAULT NULL
  );

  PROCEDURE resolve_alert(
    p_user_id  IN NUMBER,
    p_alert_id IN NUMBER
  );
END flight_ops_pkg;
/

CREATE OR REPLACE PACKAGE BODY flight_ops_pkg AS

  PROCEDURE schedule_flight(
    p_user_id        IN NUMBER,
    p_flight_date    IN DATE,
    p_flight_number  IN VARCHAR2,
    p_aircraft_reg   IN VARCHAR2,
    p_aircraft_type  IN VARCHAR2,
    p_origin_airport IN VARCHAR2,
    p_dest_airport   IN VARCHAR2,
    p_sched_dep_time IN VARCHAR2,
    p_sched_arr_time IN VARCHAR2,
    p_ops_remarks    IN VARCHAR2 DEFAULT NULL,
    p_new_flight_id  OUT NUMBER
  ) IS
    v_role         VARCHAR2(30);
    v_user_airport VARCHAR2(10);
    v_orig         VARCHAR2(5) := UPPER(TRIM(p_origin_airport));
    v_dest         VARCHAR2(5) := UPPER(TRIM(p_dest_airport));
    v_fnum         VARCHAR2(15) := UPPER(TRIM(p_flight_number));
    v_cnt          NUMBER;
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRPORT_OFFICER', v_role, v_user_airport);

    -- Rule 5: Station-Scoped Officer Access
    IF v_role = 'AIRPORT_OFFICER' AND v_user_airport NOT IN (v_orig, v_dest) THEN
      RAISE_APPLICATION_ERROR(-20005, 'Rule 5 Violation: Officer at ' || v_user_airport || ' cannot schedule flights on ' || v_orig || '->' || v_dest);
    END IF;

    -- Rule 1: Valid Distinct Airports
    IF v_orig = v_dest THEN
      RAISE_APPLICATION_ERROR(-20006, 'Rule 1 Violation: Origin and destination airports cannot be identical (' || v_orig || ').');
    END IF;

    SELECT COUNT(*) INTO v_cnt FROM AIRPORTS WHERE airport_code IN (v_orig, v_dest);
    IF v_cnt < 2 THEN
      RAISE_APPLICATION_ERROR(-20006, 'Rule 1 Violation: Both origin (' || v_orig || ') and destination (' || v_dest || ') must exist in AIRPORTS.');
    END IF;

    -- Rule 2: Unique Daily Flight Schedule
    SELECT COUNT(*) INTO v_cnt
    FROM FLIGHTS
    WHERE flight_date = TRUNC(p_flight_date)
      AND flight_number = v_fnum
      AND origin_airport = v_orig;

    IF v_cnt > 0 THEN
      RAISE_APPLICATION_ERROR(-20007, 'Rule 2 Violation: Flight ' || v_fnum || ' from ' || v_orig || ' already exists on ' || TO_CHAR(p_flight_date, 'YYYY-MM-DD'));
    END IF;

    p_new_flight_id := seq_flights.NEXTVAL;

    INSERT INTO FLIGHTS (
      flight_id, flight_date, airline_code, flight_number,
      aircraft_reg, aircraft_type, origin_airport, dest_airport,
      sched_dep_time, sched_arr_time, dep_delay_min, arr_delay_min,
      status, ops_remarks
    ) VALUES (
      p_new_flight_id, TRUNC(p_flight_date), 'ZZ', v_fnum,
      UPPER(TRIM(p_aircraft_reg)), TRIM(p_aircraft_type), v_orig, v_dest,
      TRIM(p_sched_dep_time), TRIM(p_sched_arr_time), 0, 0,
      'ON_TIME', TRIM(p_ops_remarks)
    );

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Scheduled Flight ID ' || p_new_flight_id || ' (' || v_fnum || ' ' || v_orig || '->' || v_dest || ')');
  END schedule_flight;

  PROCEDURE record_flight_delay(
    p_user_id         IN NUMBER,
    p_flight_id       IN NUMBER,
    p_actual_dep_time IN VARCHAR2,
    p_dep_delay_min   IN NUMBER,
    p_actual_arr_time IN VARCHAR2,
    p_arr_delay_min   IN NUMBER,
    p_cause_code      IN VARCHAR2 DEFAULT 'CARRIER',
    p_ops_remarks     IN VARCHAR2 DEFAULT NULL
  ) IS
    v_role         VARCHAR2(30);
    v_user_airport VARCHAR2(10);
    v_orig         FLIGHTS.origin_airport%TYPE;
    v_dest         FLIGHTS.dest_airport%TYPE;
    v_cur_status   FLIGHTS.status%TYPE;
    v_new_status   VARCHAR2(15);
    v_cause        VARCHAR2(20) := UPPER(TRIM(NVL(p_cause_code, 'CARRIER')));
    v_cnt          NUMBER;
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRPORT_OFFICER', v_role, v_user_airport);

    BEGIN
      SELECT origin_airport, dest_airport, status
      INTO v_orig, v_dest, v_cur_status
      FROM FLIGHTS
      WHERE flight_id = p_flight_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20008, 'Flight ID ' || p_flight_id || ' does not exist.');
    END;

    -- Rule 5: Station-Scoped Officer Access
    IF v_role = 'AIRPORT_OFFICER' AND v_user_airport NOT IN (v_orig, v_dest) THEN
      RAISE_APPLICATION_ERROR(-20005, 'Rule 5 Violation: Airport Officer (' || v_user_airport || ') cannot modify flight ' || p_flight_id || ' (' || v_orig || '->' || v_dest || ').');
    END IF;

    IF v_cur_status = 'CANCELLED' THEN
      RAISE_APPLICATION_ERROR(-20008, 'Rule 3 Violation: Cannot record departure/delay on a CANCELLED flight.');
    END IF;

    -- Rule 4: Realistic Delay Bounds (-60 to 1440 minutes)
    IF p_dep_delay_min < -60 OR p_dep_delay_min > 1440 OR p_arr_delay_min < -60 OR p_arr_delay_min > 1440 THEN
      RAISE_APPLICATION_ERROR(-20008, 'Rule 4 Violation: Delay minutes must be between -60 and 1440.');
    END IF;

    -- Rule 6: Automatic Delay Classification (> 15 mins -> DELAYED)
    v_new_status := CASE WHEN NVL(p_dep_delay_min, 0) > 15 THEN 'DELAYED' ELSE 'ON_TIME' END;

    UPDATE FLIGHTS
    SET actual_dep_time = TRIM(p_actual_dep_time),
        dep_delay_min   = p_dep_delay_min,
        actual_arr_time = TRIM(p_actual_arr_time),
        arr_delay_min   = p_arr_delay_min,
        status          = v_new_status,
        ops_remarks     = NVL(TRIM(p_ops_remarks), ops_remarks)
    WHERE flight_id = p_flight_id;

    IF v_new_status = 'DELAYED' THEN
      SELECT COUNT(*) INTO v_cnt FROM DELAY_CAUSES WHERE cause_code = v_cause;
      IF v_cnt = 0 THEN
        v_cause := 'CARRIER';
      END IF;

      MERGE INTO FLIGHT_DELAYS fd
      USING (SELECT p_flight_id AS flight_id, v_cause AS cause_code, p_dep_delay_min AS delay_minutes FROM DUAL) src
      ON (fd.flight_id = src.flight_id AND fd.cause_code = src.cause_code)
      WHEN MATCHED THEN
        UPDATE SET fd.delay_minutes = src.delay_minutes
      WHEN NOT MATCHED THEN
        INSERT (flight_id, cause_code, delay_minutes)
        VALUES (src.flight_id, src.cause_code, src.delay_minutes);
    ELSE
      DELETE FROM FLIGHT_DELAYS WHERE flight_id = p_flight_id;
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Flight ID ' || p_flight_id || ' updated -> Status: ' || v_new_status || ' (Dep Delay: ' || p_dep_delay_min || ' min)');
  END record_flight_delay;

  PROCEDURE cancel_flight(
    p_user_id            IN NUMBER,
    p_flight_id          IN NUMBER,
    p_cancel_reason_code IN VARCHAR2,
    p_ops_remarks        IN VARCHAR2 DEFAULT NULL
  ) IS
    v_role         VARCHAR2(30);
    v_user_airport VARCHAR2(10);
    v_orig         FLIGHTS.origin_airport%TYPE;
    v_dest         FLIGHTS.dest_airport%TYPE;
    v_code         VARCHAR2(10) := UPPER(TRIM(p_cancel_reason_code));
    v_cnt          NUMBER;
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRPORT_OFFICER', v_role, v_user_airport);

    BEGIN
      SELECT origin_airport, dest_airport
      INTO v_orig, v_dest
      FROM FLIGHTS
      WHERE flight_id = p_flight_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20008, 'Flight ID ' || p_flight_id || ' does not exist.');
    END;

    -- Rule 5: Station-Scoped Officer Access
    IF v_role = 'AIRPORT_OFFICER' AND v_user_airport NOT IN (v_orig, v_dest) THEN
      RAISE_APPLICATION_ERROR(-20005, 'Rule 5 Violation: Airport Officer (' || v_user_airport || ') cannot cancel flight ' || p_flight_id);
    END IF;

    -- Rule 3: Cancellation Data Integrity
    SELECT COUNT(*) INTO v_cnt FROM CANCEL_REASONS WHERE reason_code = v_code;
    IF v_code IS NULL OR v_cnt = 0 THEN
      RAISE_APPLICATION_ERROR(-20008, 'Rule 3 Violation: Invalid or missing cancel_reason_code (' || NVL(v_code, 'NULL') || ').');
    END IF;

    UPDATE FLIGHTS
    SET status             = 'CANCELLED',
        cancel_reason_code = v_code,
        actual_dep_time    = NULL,
        actual_arr_time    = NULL,
        dep_delay_min      = NULL,
        arr_delay_min      = NULL,
        ops_remarks        = NVL(TRIM(p_ops_remarks), ops_remarks)
    WHERE flight_id = p_flight_id;

    DELETE FROM FLIGHT_DELAYS WHERE flight_id = p_flight_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Flight ID ' || p_flight_id || ' marked CANCELLED (Reason: ' || v_code || ')');
  END cancel_flight;

  PROCEDURE resolve_alert(
    p_user_id  IN NUMBER,
    p_alert_id IN NUMBER
  ) IS
    v_role         VARCHAR2(30);
    v_user_airport VARCHAR2(10);
    v_alert_ap     FLIGHT_ALERTS.airport_code%TYPE;
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRPORT_OFFICER', v_role, v_user_airport);

    BEGIN
      SELECT airport_code INTO v_alert_ap FROM FLIGHT_ALERTS WHERE alert_id = p_alert_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20008, 'Alert ID ' || p_alert_id || ' not found.');
    END;

    IF v_role = 'AIRPORT_OFFICER' AND v_user_airport <> v_alert_ap THEN
      RAISE_APPLICATION_ERROR(-20005, 'Rule 5 Violation: Officer at ' || v_user_airport || ' cannot resolve alerts for ' || v_alert_ap);
    END IF;

    UPDATE FLIGHT_ALERTS
    SET is_resolved = 'Y'
    WHERE alert_id = p_alert_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ID ' || p_alert_id || ' marked resolved.');
  END resolve_alert;

END flight_ops_pkg;
/