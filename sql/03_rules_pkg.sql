-- =====================================================================
-- 03_rules_pkg.sql
-- Project : Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Run as  : NHTSA_PROJ (after 02_core_tables.sql)
-- Purpose : Enforces Role-Based Access Control (R1, R7), Custom Exceptions,
--           User Management, Threshold Configuration (R6), and Alert
--           Lifecycle Transitions (R5) inside PL/SQL.
-- =====================================================================

CREATE OR REPLACE PACKAGE nhtsa_rules_pkg AS

  -- Configurable Rule Constants (Easy to modify live in Step 14 demo)
  c_min_threshold_gap   CONSTANT NUMBER := 1;
  c_default_period_days CONSTANT NUMBER := 30;

  -- Custom Exceptions (ORA-20001 to ORA-20005)
  e_inactive_user             EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_inactive_user, -20001);

  e_unauthorized_role         EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_unauthorized_role, -20002);

  e_invalid_threshold         EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_invalid_threshold, -20003);

  e_invalid_alert_transition  EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_invalid_alert_transition, -20004);

  e_record_not_found          EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_record_not_found, -20005);

  -- 1. Central Security Check (Called first by every procedure in the system)
  PROCEDURE check_user_access(
    p_user_id       IN NUMBER,
    p_allowed_roles IN VARCHAR2
  );

  -- 2. Admin Procedures (Role: ADMIN)
  PROCEDURE create_user(
    p_admin_id  IN  NUMBER,
    p_username  IN  VARCHAR2,
    p_full_name IN  VARCHAR2,
    p_email     IN  VARCHAR2,
    p_role_name IN  VARCHAR2,
    p_user_id   OUT NUMBER
  );

  PROCEDURE set_user_status(
    p_admin_id       IN NUMBER,
    p_target_user_id IN NUMBER,
    p_new_status     IN VARCHAR2
  );

  -- 3. Threshold Management (Roles: SAFETY_ANALYST, ADMIN - Rule R6)
  PROCEDURE set_threshold(
    p_user_id        IN  NUMBER,
    p_model_id       IN  NUMBER,
    p_period_days    IN  NUMBER,
    p_watch_count    IN  NUMBER,
    p_warning_count  IN  NUMBER,
    p_critical_count IN  NUMBER,
    p_threshold_id   OUT NUMBER
  );

  -- 4. Alert Lifecycle Management (Roles: SAFETY_ANALYST, ADMIN - Rule R5)
  PROCEDURE acknowledge_alert(
    p_user_id  IN NUMBER,
    p_alert_id IN NUMBER
  );

  PROCEDURE resolve_alert(
    p_user_id     IN NUMBER,
    p_alert_id    IN NUMBER,
    p_status_note IN VARCHAR2
  );

  -- 5. Read-Only Guard for Consumer Advocates (Rule R7 demo helper)
  FUNCTION get_user_role(p_user_id IN NUMBER) RETURN VARCHAR2;

END nhtsa_rules_pkg;
/

CREATE OR REPLACE PACKAGE BODY nhtsa_rules_pkg AS

  -- -------------------------------------------------------------------
  -- 1. Central Security Check (Rules R1 & R7)
  -- -------------------------------------------------------------------
  PROCEDURE check_user_access(
    p_user_id       IN NUMBER,
    p_allowed_roles IN VARCHAR2
  ) IS
    v_role_name roles.role_name%TYPE;
    v_status    users.status%TYPE;
  BEGIN
    SELECT r.role_name, u.status
    INTO   v_role_name, v_status
    FROM   users u
    JOIN   roles r ON r.role_id = u.role_id
    WHERE  u.user_id = p_user_id;

    -- Rule R1: Inactive accounts cannot perform any action
    IF v_status <> 'ACTIVE' THEN
      RAISE_APPLICATION_ERROR(
        -20001,
        'Rule R1 Violation: User ID ' || p_user_id || ' is INACTIVE and cannot perform actions.'
      );
    END IF;

    -- Rule R1 & R7: Verify user role is in comma-separated allowed list
    IF INSTR(',' || UPPER(REPLACE(p_allowed_roles, ' ', '')) || ',', ',' || UPPER(v_role_name) || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(
        -20002,
        'Rule R1/R7 Violation: Role ' || v_role_name || ' is not authorized for this action. Allowed: ' || p_allowed_roles
      );
    END IF;

    -- Store application user_id in session context so audit triggers capture it
    DBMS_SESSION.SET_IDENTIFIER(TO_CHAR(p_user_id));

  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20005, 'User ID ' || NVL(TO_CHAR(p_user_id), 'NULL') || ' does not exist.');
  END check_user_access;

  -- -------------------------------------------------------------------
  -- 2A. Create User (ADMIN only)
  -- -------------------------------------------------------------------
  PROCEDURE create_user(
    p_admin_id  IN  NUMBER,
    p_username  IN  VARCHAR2,
    p_full_name IN  VARCHAR2,
    p_email     IN  VARCHAR2,
    p_role_name IN  VARCHAR2,
    p_user_id   OUT NUMBER
  ) IS
    v_role_id roles.role_id%TYPE;
  BEGIN
    check_user_access(p_admin_id, 'ADMIN');

    BEGIN
      SELECT role_id INTO v_role_id
      FROM   roles
      WHERE  UPPER(role_name) = UPPER(TRIM(p_role_name));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20005, 'Invalid role name: ' || p_role_name);
    END;

    INSERT INTO users (username, full_name, email, role_id, status)
    VALUES (LOWER(TRIM(p_username)), TRIM(p_full_name), TRIM(p_email), v_role_id, 'ACTIVE')
    RETURNING user_id INTO p_user_id;

    COMMIT;
  END create_user;

  -- -------------------------------------------------------------------
  -- 2B. Activate / Deactivate User (ADMIN only)
  -- -------------------------------------------------------------------
  PROCEDURE set_user_status(
    p_admin_id       IN NUMBER,
    p_target_user_id IN NUMBER,
    p_new_status     IN VARCHAR2
  ) IS
    v_status VARCHAR2(10) := UPPER(TRIM(p_new_status));
  BEGIN
    check_user_access(p_admin_id, 'ADMIN');

    IF v_status NOT IN ('ACTIVE', 'INACTIVE') THEN
      RAISE_APPLICATION_ERROR(-20003, 'Status must be ACTIVE or INACTIVE.');
    END IF;

    UPDATE users
    SET    status = v_status
    WHERE  user_id = p_target_user_id;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20005, 'Target user ID ' || p_target_user_id || ' not found.');
    END IF;

    COMMIT;
  END set_user_status;

  -- -------------------------------------------------------------------
  -- 3. Set or Update Safety Thresholds (SAFETY_ANALYST, ADMIN - Rule R6)
  -- -------------------------------------------------------------------
  PROCEDURE set_threshold(
    p_user_id        IN  NUMBER,
    p_model_id       IN  NUMBER,
    p_period_days    IN  NUMBER,
    p_watch_count    IN  NUMBER,
    p_warning_count  IN  NUMBER,
    p_critical_count IN  NUMBER,
    p_threshold_id   OUT NUMBER
  ) IS
    v_days NUMBER := NVL(p_period_days, c_default_period_days);
  BEGIN
    check_user_access(p_user_id, 'SAFETY_ANALYST,ADMIN');

    -- Rule R6: Positive counts and strictly ascending escalation tiers
    IF v_days <= 0 OR p_watch_count <= 0 OR p_warning_count <= 0 OR p_critical_count <= 0 THEN
      RAISE_APPLICATION_ERROR(
        -20003,
        'Rule R6 Violation: Period days and all threshold counts must be positive numbers (> 0).'
      );
    END IF;

    IF (p_warning_count - p_watch_count) < c_min_threshold_gap
       OR (p_critical_count - p_warning_count) < c_min_threshold_gap THEN
      RAISE_APPLICATION_ERROR(
        -20003,
        'Rule R6 Violation: Thresholds must increase strictly (Watch < Warning < Critical) by at least '
        || c_min_threshold_gap || '.'
      );
    END IF;

    -- Update existing threshold for model (or default NULL model) if present; else insert
    UPDATE thresholds
    SET    period_days    = v_days,
           watch_count    = p_watch_count,
           warning_count  = p_warning_count,
           critical_count = p_critical_count,
           set_by         = p_user_id,
           updated_at     = SYSTIMESTAMP
    WHERE  NVL(model_id, -1) = NVL(p_model_id, -1)
    RETURNING threshold_id INTO p_threshold_id;

    IF SQL%ROWCOUNT = 0 THEN
      INSERT INTO thresholds (
        model_id, period_days, watch_count, warning_count, critical_count, set_by
      ) VALUES (
        p_model_id, v_days, p_watch_count, p_warning_count, p_critical_count, p_user_id
      )
      RETURNING threshold_id INTO p_threshold_id;
    END IF;

    COMMIT;
  END set_threshold;

  -- -------------------------------------------------------------------
  -- 4A. Acknowledge Alert (NEW -> ACKNOWLEDGED - Rule R5)
  -- -------------------------------------------------------------------
  PROCEDURE acknowledge_alert(
    p_user_id  IN NUMBER,
    p_alert_id IN NUMBER
  ) IS
    v_status alerts.status%TYPE;
  BEGIN
    check_user_access(p_user_id, 'SAFETY_ANALYST,ADMIN');

    BEGIN
      SELECT status INTO v_status
      FROM   alerts
      WHERE  alert_id = p_alert_id
      FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20005, 'Alert ID ' || p_alert_id || ' does not exist.');
    END;

    -- Rule R5: Alerts can only move forward (NEW -> ACKNOWLEDGED)
    IF v_status <> 'NEW' THEN
      RAISE_APPLICATION_ERROR(
        -20004,
        'Rule R5 Violation: Only NEW alerts can be acknowledged. Current status is ' || v_status || '.'
      );
    END IF;

    UPDATE alerts
    SET    status          = 'ACKNOWLEDGED',
           acknowledged_by = p_user_id,
           acknowledged_at = SYSTIMESTAMP
    WHERE  alert_id = p_alert_id;

    COMMIT;
  END acknowledge_alert;

  -- -------------------------------------------------------------------
  -- 4B. Resolve Alert (ACKNOWLEDGED -> RESOLVED - Rule R5)
  -- -------------------------------------------------------------------
  PROCEDURE resolve_alert(
    p_user_id     IN NUMBER,
    p_alert_id    IN NUMBER,
    p_status_note IN VARCHAR2
  ) IS
    v_status  alerts.status%TYPE;
    v_ack_by  alerts.acknowledged_by%TYPE;
  BEGIN
    check_user_access(p_user_id, 'SAFETY_ANALYST,ADMIN');

    BEGIN
      SELECT status, acknowledged_by
      INTO   v_status, v_ack_by
      FROM   alerts
      WHERE  alert_id = p_alert_id
      FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20005, 'Alert ID ' || p_alert_id || ' does not exist.');
    END;

    -- Rule R5a: Must already be ACKNOWLEDGED
IF v_status <> 'ACKNOWLEDGED' THEN
RAISE_APPLICATION_ERROR(
-20004,
'Rule R5 Violation: Alert must be ACKNOWLEDGED before resolving. Current status is ' || v_status || '.'
);
END IF;
-- Rule R5b: Must be resolved by the SAME analyst who acknowledged it
IF v_ack_by <> p_user_id THEN
RAISE_APPLICATION_ERROR(
-20004,
'Rule R5 Violation: Alert can only be closed by the user (ID ' || v_ack_by || ') who acknowledged it.'
);
END IF;
-- Rule R5c: Status note is mandatory
IF p_status_note IS NULL OR LENGTH(TRIM(p_status_note)) < 5 THEN
RAISE_APPLICATION_ERROR(
-20004,
'Rule R5 Violation: A meaningful status note (at least 5 characters) is required to resolve an alert.'
);
END IF;
UPDATE alerts
SET    status      = 'RESOLVED',
resolved_by = p_user_id,
resolved_at = SYSTIMESTAMP,
status_note = TRIM(p_status_note)
WHERE  alert_id = p_alert_id;
COMMIT;
END resolve_alert;
-- 5. Helper: Return Role Name for an Active User
FUNCTION get_user_role(p_user_id IN NUMBER) RETURN VARCHAR2 IS
v_role roles.role_name%TYPE;
BEGIN
SELECT r.role_name
INTO   v_role
FROM   users u
JOIN   roles r ON r.role_id = u.role_id
WHERE  u.user_id = p_user_id;
RETURN v_role;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'UNKNOWN';
END get_user_role;
END nhtsa_rules_pkg;
/
-- =====================================================================
-- SEED INITIAL USERS (1 per role) & DEFAULT GLOBAL THRESHOLD
-- =====================================================================
-- Each insert only runs if the row is not already there, so this file can be re-run safely
INSERT INTO users (username, full_name, email, role_id, status)
SELECT 'admin_alice', 'Alice Uwase', 'alice@nhtsa-tracker.org', 1, 'ACTIVE' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username = 'admin_alice');
INSERT INTO users (username, full_name, email, role_id, status)
SELECT 'analyst_bob', 'Bob Mugisha', 'bob@nhtsa-tracker.org', 2, 'ACTIVE' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username = 'analyst_bob');
INSERT INTO users (username, full_name, email, role_id, status)
SELECT 'steward_claire', 'Claire Ingabire', 'claire@nhtsa-tracker.org', 3, 'ACTIVE' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username = 'steward_claire');
INSERT INTO users (username, full_name, email, role_id, status)
SELECT 'advocate_david', 'David Ndayisaba', 'david@nhtsa-tracker.org', 4, 'ACTIVE' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username = 'advocate_david');
INSERT INTO users (username, full_name, email, role_id, status)
SELECT 'analyst_inactive', 'Eric Habimana', 'eric@nhtsa-tracker.org', 2, 'INACTIVE' FROM dual
WHERE NOT EXISTS (SELECT 1 FROM users WHERE username = 'analyst_inactive');

-- Global default threshold (model_id IS NULL): Watch=10, Warning=25, Critical=50 in 30 days
INSERT INTO thresholds (model_id, period_days, watch_count, warning_count, critical_count, set_by)
SELECT NULL, 30, 10, 25, 50, (SELECT user_id FROM users WHERE username = 'admin_alice') FROM dual
WHERE NOT EXISTS (SELECT 1 FROM thresholds WHERE model_id IS NULL);
COMMIT;
