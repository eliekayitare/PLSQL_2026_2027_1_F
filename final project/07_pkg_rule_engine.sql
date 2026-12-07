-- =====================================================================
-- EV Charge Watch  |  07_pkg_rules_engine.sql
-- The business-rule packages.
--
--   pkg_billing   R4 billing classification (also used by the triggers),
--                 R6 / R7 tariff proposals and approval, R8 refunds,
--                 dispute decisions
--   pkg_operator  recording a session (R1, R2, R3, R5), charger status
--   pkg_driver    a driver raising a billing dispute
--
-- Every public procedure starts with pkg_security.check_access and
-- reports rule violations with the ORA-20xxx codes declared there.
-- Thresholds come from pkg_rules. Test cases: 07_tests.sql.
-- =====================================================================

SET SERVEROUTPUT ON

-- Disputes get a column for the driver's reason (re-runnable)
DECLARE
  e_col_exists EXCEPTION;
  PRAGMA EXCEPTION_INIT (e_col_exists, -1430);
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE billing_disputes ADD (claim_reason VARCHAR2(300))';
EXCEPTION
  WHEN e_col_exists THEN NULL;
END;
/

-- =====================================================================
-- PKG_BILLING
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_billing AS

  -- Tariff in force for a charger at a start time (site tariff first,
  -- then the all-sites tariff). NULL if none.
  FUNCTION tariff_for (p_charger_id IN chargers.charger_id%TYPE,
                       p_start      IN TIMESTAMP) RETURN tariffs.tariff_id%TYPE;

  -- R4: what the fee should have been, and which of the 5 outcomes it is.
  -- Reads TARIFFS only, so the triggers on CHARGING_SESSIONS can call it.
  PROCEDURE classify (p_tariff_id    IN  tariffs.tariff_id%TYPE,
                      p_kwh          IN  NUMBER,
                      p_fee          IN  NUMBER,
                      p_idle_minutes IN  NUMBER,
                      o_expected     OUT NUMBER,
                      o_result       OUT VARCHAR2);

  -- TRUE for the outcomes that FLAG the session and open a dispute
  FUNCTION is_error (p_result IN VARCHAR2) RETURN BOOLEAN;

  -- Writes the BILLING_CHECKS row and, on an error, an AUTO_MISMATCH
  -- dispute. No COMMIT and no read of CHARGING_SESSIONS (trigger-safe).
  PROCEDURE record_check (p_session_id IN charging_sessions.session_id%TYPE,
                          p_tariff_id  IN tariffs.tariff_id%TYPE,
                          p_fee        IN NUMBER,
                          p_expected   IN NUMBER,
                          p_result     IN VARCHAR2);

  -- R6 + R7: a Billing Officer proposes a new tariff from a future date.
  PROCEDURE propose_tariff (p_user_id     IN app_users.user_id%TYPE,
                            p_rate        IN NUMBER,
                            p_valid_from  IN DATE,
                            p_idle_fee    IN NUMBER DEFAULT 0,
                            p_grace_min   IN NUMBER DEFAULT 0,
                            p_site_id     IN sites.site_id%TYPE DEFAULT NULL);

  -- R7: an Admin approves or rejects a PENDING_APPROVAL tariff.
  PROCEDURE decide_tariff (p_admin_id  IN app_users.user_id%TYPE,
                           p_tariff_id IN tariffs.tariff_id%TYPE,
                           p_decision  IN VARCHAR2);            -- 'APPROVE' | 'REJECT'

  -- R8: a Billing Officer approves a refund on an OPEN dispute.
  PROCEDURE approve_refund (p_user_id    IN app_users.user_id%TYPE,
                            p_dispute_id IN billing_disputes.dispute_id%TYPE,
                            p_amount     IN NUMBER,
                            p_note       IN VARCHAR2 DEFAULT NULL);

  -- A Billing Officer rejects a dispute or closes it without a refund
  -- (e.g. an underbilled session that is charged again).
  PROCEDURE resolve_dispute (p_user_id    IN app_users.user_id%TYPE,
                             p_dispute_id IN billing_disputes.dispute_id%TYPE,
                             p_decision   IN VARCHAR2,          -- 'REJECT' | 'CLOSE'
                             p_resolution IN VARCHAR2);
END pkg_billing;
/

CREATE OR REPLACE PACKAGE BODY pkg_billing AS

  -- -------------------------------------------------------------------
  FUNCTION tariff_for (p_charger_id IN chargers.charger_id%TYPE,
                       p_start      IN TIMESTAMP) RETURN tariffs.tariff_id%TYPE IS
    l_id tariffs.tariff_id%TYPE;
  BEGIN
    SELECT tariff_id INTO l_id
    FROM  (SELECT t.tariff_id
           FROM   tariffs t
           JOIN   chargers c ON c.charger_id = p_charger_id
           WHERE  t.status = 'ACTIVE'
           AND   (t.site_id = c.site_id OR t.site_id IS NULL)
           AND    p_start >= t.valid_from
           AND   (t.valid_to IS NULL OR p_start < t.valid_to)
           ORDER  BY CASE WHEN t.site_id IS NULL THEN 1 ELSE 0 END, t.valid_from DESC)
    WHERE  ROWNUM = 1;
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END tariff_for;

  -- -------------------------------------------------------------------
  PROCEDURE classify (p_tariff_id    IN  tariffs.tariff_id%TYPE,
                      p_kwh          IN  NUMBER,
                      p_fee          IN  NUMBER,
                      p_idle_minutes IN  NUMBER,
                      o_expected     OUT NUMBER,
                      o_result       OUT VARCHAR2) IS
    l_rate      tariffs.rate_per_kwh%TYPE;
    l_idle_fee  tariffs.idle_fee_per_hour%TYPE;
    l_grace     tariffs.idle_grace_minutes%TYPE;
    l_energy    NUMBER;
    l_overstay  NUMBER;
    l_tol       NUMBER;
    l_diff      NUMBER;
  BEGIN
    IF p_tariff_id IS NULL THEN
      o_expected := NULL;
      o_result   := 'NO_TARIFF';
      RETURN;
    END IF;

    SELECT rate_per_kwh, idle_fee_per_hour, idle_grace_minutes
    INTO   l_rate, l_idle_fee, l_grace
    FROM   tariffs WHERE tariff_id = p_tariff_id;

    l_energy   := ROUND(NVL(p_kwh, 0) * l_rate, 2);
    l_overstay := GREATEST(NVL(p_idle_minutes, 0) - l_grace, 0);       -- minutes past grace
    l_tol      := GREATEST(l_energy * pkg_rules.c_billing_tolerance_pct / 100,
                           pkg_rules.c_billing_tolerance_abs);
    l_diff     := NVL(p_fee, 0) - l_energy;

    IF l_diff < -l_tol THEN
      o_result   := 'UNDERBILLED';
      o_expected := l_energy;
    ELSIF l_diff <= l_tol THEN                                         -- energy billed right
      IF l_overstay > 0 AND l_idle_fee > 0 THEN
        o_result   := 'OVERSTAY_NOT_CHARGED';
        o_expected := ROUND(l_energy + l_overstay / 60 * l_idle_fee, 2);
      ELSE
        o_result   := 'OK';
        o_expected := l_energy;
      END IF;
    ELSE                                                               -- billed more than energy
      IF l_overstay > 0 AND l_idle_fee > 0 THEN
        o_result   := 'OVERSTAY_CHARGED';
        o_expected := ROUND(l_energy + l_overstay / 60 * l_idle_fee, 2);
      ELSE
        o_result   := 'OVERBILLED';
        o_expected := l_energy;
      END IF;
    END IF;
  END classify;

  -- -------------------------------------------------------------------
  FUNCTION is_error (p_result IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    RETURN p_result IN ('OVERBILLED', 'UNDERBILLED', 'OVERSTAY_NOT_CHARGED');
  END is_error;

  -- -------------------------------------------------------------------
  PROCEDURE record_check (p_session_id IN charging_sessions.session_id%TYPE,
                          p_tariff_id  IN tariffs.tariff_id%TYPE,
                          p_fee        IN NUMBER,
                          p_expected   IN NUMBER,
                          p_result     IN VARCHAR2) IS
    l_diff NUMBER;
    l_pct  NUMBER;
  BEGIN
    l_diff := CASE WHEN p_expected IS NOT NULL THEN p_fee - p_expected END;
    l_pct  := CASE WHEN p_expected > 0
                   THEN LEAST(GREATEST(ROUND(l_diff / p_expected * 100, 2), -99999), 99999) END;

    INSERT INTO billing_checks
      (session_id, tariff_id, expected_fee, billed_fee, difference, difference_pct, result, checked_at)
    VALUES
      (p_session_id, p_tariff_id, p_expected, p_fee, l_diff, l_pct, p_result, SYSTIMESTAMP);

    IF is_error(p_result) THEN
      INSERT INTO billing_disputes
        (session_id, raised_by, opened_reason, claimed_amount, status, opened_at, claim_reason)
      VALUES
        (p_session_id, NULL, 'AUTO_MISMATCH', ABS(l_diff), 'OPEN', SYSTIMESTAMP,
         'Billing check: ' || p_result || ' (expected ' || p_expected || ', billed ' || p_fee || ')');
    END IF;
  END record_check;

  -- -------------------------------------------------------------------
  PROCEDURE propose_tariff (p_user_id     IN app_users.user_id%TYPE,
                            p_rate        IN NUMBER,
                            p_valid_from  IN DATE,
                            p_idle_fee    IN NUMBER DEFAULT 0,
                            p_grace_min   IN NUMBER DEFAULT 0,
                            p_site_id     IN sites.site_id%TYPE DEFAULT NULL) IS
    l_conflict  tariffs.tariff_id%TYPE;
    l_cur_id    tariffs.tariff_id%TYPE;
    l_cur_rate  tariffs.rate_per_kwh%TYPE;
    l_rise_pct  NUMBER;
    l_status    tariffs.status%TYPE := 'ACTIVE';
    l_new_id    tariffs.tariff_id%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'PROPOSE_TARIFF');

    IF p_rate IS NULL OR p_rate < 0 OR NVL(p_idle_fee, 0) < 0 OR NVL(p_grace_min, 0) < 0
       OR p_valid_from IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'Rate, idle fee and grace minutes must be 0 or more, and a start date is required.');
    END IF;
    IF p_valid_from < TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'A new tariff cannot start in the past (' || TO_CHAR(p_valid_from, 'DD-MON-YYYY') || ').');
    END IF;

    -- R6: no other tariff for the same scope may start on/after this date,
    --     and only one proposal may wait for approval at a time
    SELECT MIN(tariff_id) INTO l_conflict
    FROM   tariffs
    WHERE  DECODE(site_id, p_site_id, 1, 0) = 1                 -- same site (NULL = NULL)
    AND    status IN ('ACTIVE', 'PENDING_APPROVAL')
    AND   (valid_from >= p_valid_from OR status = 'PENDING_APPROVAL');

    IF l_conflict IS NOT NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_tariff_overlap,
        'Tariff dates overlap tariff ' || l_conflict || ' (rule R6).');
    END IF;

    -- Current tariff for this scope on that date
    BEGIN
      SELECT tariff_id, rate_per_kwh INTO l_cur_id, l_cur_rate
      FROM   tariffs
      WHERE  DECODE(site_id, p_site_id, 1, 0) = 1
      AND    status = 'ACTIVE'
      AND    valid_from <= p_valid_from
      AND   (valid_to IS NULL OR valid_to > p_valid_from)
      AND    ROWNUM = 1;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN l_cur_id := NULL;
    END;

    -- R7: a big rise waits for an Admin
    IF l_cur_id IS NOT NULL AND l_cur_rate > 0 THEN
      l_rise_pct := (p_rate - l_cur_rate) / l_cur_rate * 100;
      IF l_rise_pct > pkg_rules.c_max_tariff_rise_pct THEN
        l_status := 'PENDING_APPROVAL';
      END IF;
    END IF;

    -- An ACTIVE tariff takes over now: the current one ends where it starts
    IF l_status = 'ACTIVE' AND l_cur_id IS NOT NULL THEN
      UPDATE tariffs SET valid_to = p_valid_from WHERE tariff_id = l_cur_id;
    END IF;

    INSERT INTO tariffs (site_id, rate_per_kwh, idle_fee_per_hour, idle_grace_minutes,
                         valid_from, valid_to, status, source, proposed_by, approved_by)
    VALUES (p_site_id, p_rate, NVL(p_idle_fee, 0), NVL(p_grace_min, 0),
            p_valid_from, NULL, l_status, 'MANUAL', p_user_id,
            CASE WHEN l_status = 'ACTIVE' THEN p_user_id END)
    RETURNING tariff_id INTO l_new_id;

    INSERT INTO audit_log (changed_by, action, table_name, record_id, new_value)
    VALUES (p_user_id, 'INSERT', 'TARIFFS', l_new_id,
            p_rate || ' USD/kWh from ' || TO_CHAR(p_valid_from, 'DD-MON-YYYY') || ', ' || l_status);

    COMMIT;

    IF l_status = 'PENDING_APPROVAL' THEN
      -- Saved, but the proposer must see clearly that it is not in force yet
      RAISE_APPLICATION_ERROR(pkg_security.c_err_tariff_rise,
        'New rate ' || p_rate || ' is ' || ROUND(l_rise_pct) || '% above ' || l_cur_rate
        || '. Saved as tariff ' || l_new_id || ' PENDING_APPROVAL: an Admin must approve it (rule R7).');
    END IF;

    DBMS_OUTPUT.PUT_LINE('Tariff ' || l_new_id || ' saved: ' || p_rate || ' USD/kWh from '
                         || TO_CHAR(p_valid_from, 'DD-MON-YYYY') || ', ACTIVE.'
                         || CASE WHEN l_cur_id IS NOT NULL
                                 THEN ' Tariff ' || l_cur_id || ' ends that day.' END);
  END propose_tariff;

  -- -------------------------------------------------------------------
  PROCEDURE decide_tariff (p_admin_id  IN app_users.user_id%TYPE,
                           p_tariff_id IN tariffs.tariff_id%TYPE,
                           p_decision  IN VARCHAR2) IS
    l_t tariffs%ROWTYPE;
  BEGIN
    pkg_security.check_access(p_admin_id, 'APPROVE_TARIFF');

    IF UPPER(p_decision) NOT IN ('APPROVE', 'REJECT') OR p_decision IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Decision must be APPROVE or REJECT.');
    END IF;

    BEGIN
      SELECT * INTO l_t FROM tariffs WHERE tariff_id = p_tariff_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Tariff ' || p_tariff_id || ' does not exist.');
    END;

    IF l_t.status <> 'PENDING_APPROVAL' THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'Tariff ' || p_tariff_id || ' is ' || l_t.status || ', not PENDING_APPROVAL.');
    END IF;

    IF UPPER(p_decision) = 'APPROVE' THEN
      UPDATE tariffs                                  -- current tariff ends where the new one starts
      SET    valid_to = l_t.valid_from
      WHERE  DECODE(site_id, l_t.site_id, 1, 0) = 1
      AND    status = 'ACTIVE'
      AND    valid_from < l_t.valid_from
      AND   (valid_to IS NULL OR valid_to > l_t.valid_from);

      UPDATE tariffs SET status = 'ACTIVE', approved_by = p_admin_id WHERE tariff_id = p_tariff_id;
    ELSE
      UPDATE tariffs SET status = 'REJECTED', approved_by = p_admin_id WHERE tariff_id = p_tariff_id;
    END IF;

    INSERT INTO audit_log (changed_by, action, table_name, record_id, new_value)
    VALUES (p_admin_id, UPPER(p_decision), 'TARIFFS', p_tariff_id,
            CASE WHEN UPPER(p_decision) = 'APPROVE' THEN 'ACTIVE' ELSE 'REJECTED' END);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Tariff ' || p_tariff_id || ' is now '
                         || CASE WHEN UPPER(p_decision) = 'APPROVE' THEN 'ACTIVE' ELSE 'REJECTED' END || '.');
  END decide_tariff;

  -- -------------------------------------------------------------------
  PROCEDURE approve_refund (p_user_id    IN app_users.user_id%TYPE,
                            p_dispute_id IN billing_disputes.dispute_id%TYPE,
                            p_amount     IN NUMBER,
                            p_note       IN VARCHAR2 DEFAULT NULL) IS
    l_status billing_disputes.status%TYPE;
    l_fee    charging_sessions.fee_billed%TYPE;
  BEGIN
    -- R8 part 1: only a role with APPROVE_REFUND (Billing Officer) gets past this
    pkg_security.check_access(p_user_id, 'APPROVE_REFUND');

    BEGIN
      SELECT d.status, cs.fee_billed INTO l_status, l_fee
      FROM   billing_disputes d
      JOIN   charging_sessions cs ON cs.session_id = d.session_id
      WHERE  d.dispute_id = p_dispute_id
      FOR UPDATE OF d.status;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Dispute ' || p_dispute_id || ' does not exist.');
    END;

    IF l_status <> 'OPEN' THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'Dispute ' || p_dispute_id || ' is already ' || l_status || '.');
    END IF;

    -- R8 part 2: refund between 0 and the billed fee
    IF p_amount IS NULL OR p_amount <= 0 OR p_amount > l_fee THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_refund,
        'Refund ' || TO_CHAR(p_amount, 'FM9990.00') || ' is more than the billed fee '
        || TO_CHAR(l_fee, 'FM9990.00') || ' or not above 0 (rule R8).');
    END IF;

    UPDATE billing_disputes
    SET    status        = 'APPROVED',
           refund_amount = ROUND(p_amount, 2),
           resolved_by   = p_user_id,
           resolution    = NVL(p_note, 'Refund approved'),
           closed_at     = SYSTIMESTAMP
    WHERE  dispute_id = p_dispute_id;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Dispute ' || p_dispute_id || ' APPROVED. Refund '
                         || TO_CHAR(p_amount, 'FM9990.00') || ' USD.');
  END approve_refund;

  -- -------------------------------------------------------------------
  PROCEDURE resolve_dispute (p_user_id    IN app_users.user_id%TYPE,
                             p_dispute_id IN billing_disputes.dispute_id%TYPE,
                             p_decision   IN VARCHAR2,
                             p_resolution IN VARCHAR2) IS
    l_status billing_disputes.status%TYPE;
    l_new    billing_disputes.status%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'REVIEW_DISPUTE');

    IF UPPER(p_decision) NOT IN ('REJECT', 'CLOSE') OR p_decision IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Decision must be REJECT or CLOSE.');
    END IF;
    IF p_resolution IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Write a resolution note.');
    END IF;

    BEGIN
      SELECT status INTO l_status FROM billing_disputes WHERE dispute_id = p_dispute_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Dispute ' || p_dispute_id || ' does not exist.');
    END;

    IF l_status <> 'OPEN' THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'Dispute ' || p_dispute_id || ' is already ' || l_status || '.');
    END IF;

    l_new := CASE WHEN UPPER(p_decision) = 'REJECT' THEN 'REJECTED' ELSE 'CLOSED' END;

    UPDATE billing_disputes
    SET    status = l_new, resolved_by = p_user_id, resolution = SUBSTR(p_resolution, 1, 300),
           closed_at = SYSTIMESTAMP
    WHERE  dispute_id = p_dispute_id;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Dispute ' || p_dispute_id || ' ' || l_new || '.');
  END resolve_dispute;

END pkg_billing;
/
SHOW ERRORS PACKAGE BODY pkg_billing

-- =====================================================================
-- PKG_OPERATOR
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_operator AS

  -- Checks R3, R2, R1, R5 and saves the session; returns its id.
  -- p_charging_minutes NULL = the car charged the whole time (no idle).
  -- (Used by the web application.)
  FUNCTION create_session (p_user_id          IN app_users.user_id%TYPE,
                           p_charger_id       IN chargers.charger_id%TYPE,
                           p_start            IN TIMESTAMP,
                           p_end              IN TIMESTAMP,
                           p_kwh              IN NUMBER,
                           p_fee              IN NUMBER,
                           p_charging_minutes IN NUMBER DEFAULT NULL,
                           p_driver_id        IN app_users.user_id%TYPE DEFAULT NULL)
    RETURN charging_sessions.session_id%TYPE;

  -- Same, and prints the session id, status and billing check result.
  -- (Used from SQL*Plus / SQL Developer.)
  PROCEDURE record_session (p_user_id          IN app_users.user_id%TYPE,
                            p_charger_id       IN chargers.charger_id%TYPE,
                            p_start            IN TIMESTAMP,
                            p_end              IN TIMESTAMP,
                            p_kwh              IN NUMBER,
                            p_fee              IN NUMBER,
                            p_charging_minutes IN NUMBER DEFAULT NULL,
                            p_driver_id        IN app_users.user_id%TYPE DEFAULT NULL);

  -- ACTIVE / NEEDS_INSPECTION / OUT_OF_SERVICE. Back to ACTIVE resolves
  -- the charger's open alerts.
  PROCEDURE set_charger_status (p_user_id    IN app_users.user_id%TYPE,
                                p_charger_id IN chargers.charger_id%TYPE,
                                p_status     IN chargers.status%TYPE);
END pkg_operator;
/

CREATE OR REPLACE PACKAGE BODY pkg_operator AS

  -- -------------------------------------------------------------------
  FUNCTION create_session (p_user_id          IN app_users.user_id%TYPE,
                           p_charger_id       IN chargers.charger_id%TYPE,
                           p_start            IN TIMESTAMP,
                           p_end              IN TIMESTAMP,
                           p_kwh              IN NUMBER,
                           p_fee              IN NUMBER,
                           p_charging_minutes IN NUMBER DEFAULT NULL,
                           p_driver_id        IN app_users.user_id%TYPE DEFAULT NULL)
    RETURN charging_sessions.session_id%TYPE IS

    l_max_kw    chargers.max_kw%TYPE;
    l_status    chargers.status%TYPE;
    l_span      INTERVAL DAY(9) TO SECOND(6);
    l_total     NUMBER;
    l_charging  NUMBER;
    l_limit     NUMBER;
    l_conflict  charging_sessions.session_id%TYPE;
    l_role      roles.role_name%TYPE;
    l_id        charging_sessions.session_id%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'RECORD_SESSION');

    IF p_start IS NULL OR p_end IS NULL OR p_kwh IS NULL OR p_fee IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Start, end, energy and fee are required.');
    END IF;

    BEGIN
      SELECT max_kw, status INTO l_max_kw, l_status FROM chargers WHERE charger_id = p_charger_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Charger ' || p_charger_id || ' does not exist.');
    END;

    -- R3
    IF l_status = 'OUT_OF_SERVICE' THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_out_of_service,
        'Charger ' || p_charger_id || ' is OUT_OF_SERVICE (rule R3).');
    END IF;

    -- R2
    IF p_end <= p_start THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_times, 'Session ends before it starts (rule R2).');
    END IF;
    IF p_end > SYSTIMESTAMP + INTERVAL '5' MINUTE THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_times, 'A session cannot end in the future (rule R2).');
    END IF;

    l_span     := p_end - p_start;
    l_total    := ROUND(EXTRACT(DAY FROM l_span) * 1440 + EXTRACT(HOUR FROM l_span) * 60
                        + EXTRACT(MINUTE FROM l_span) + EXTRACT(SECOND FROM l_span) / 60, 2);
    l_charging := NVL(p_charging_minutes, l_total);

    IF l_charging < 0 OR l_charging > l_total THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_times,
        'Charging time ' || l_charging || ' min is longer than the plugged-in time '
        || l_total || ' min (rule R2).');
    END IF;

    -- R1
    l_limit := l_max_kw * (l_charging / 60) * pkg_rules.c_energy_margin + pkg_rules.c_energy_abs_tolerance;
    IF p_kwh < 0 OR p_kwh > l_limit THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_energy,
        'Energy ' || p_kwh || ' kWh is more than charger ' || p_charger_id || ' can deliver in '
        || ROUND(l_charging / 60, 1) || ' h (max ' || ROUND(l_limit, 1) || ' kWh, rule R1).');
    END IF;

    IF p_fee < 0 THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Fee cannot be negative.');
    END IF;

    -- R5
    SELECT MIN(session_id) INTO l_conflict
    FROM   charging_sessions
    WHERE  charger_id = p_charger_id
    AND    start_time < p_end
    AND    end_time   > p_start;

    IF l_conflict IS NOT NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_overlap,
        'Charger ' || p_charger_id || ' is already in use at that time by session '
        || l_conflict || ' (rule R5).');
    END IF;

    IF p_driver_id IS NOT NULL THEN
      BEGIN
        SELECT r.role_name INTO l_role
        FROM   app_users u JOIN roles r ON r.role_id = u.role_id
        WHERE  u.user_id = p_driver_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          RAISE_APPLICATION_ERROR(pkg_security.c_err_no_user, 'User ' || p_driver_id || ' does not exist.');
      END;
      IF l_role <> 'DRIVER' THEN
        RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'User ' || p_driver_id || ' is not a driver.');
      END IF;
    END IF;

    INSERT INTO charging_sessions
      (charger_id, user_id, tariff_id, start_time, end_time, total_minutes, charging_minutes,
       idle_minutes, energy_kwh, fee_billed, currency, status, source)
    VALUES
      (p_charger_id, p_driver_id, pkg_billing.tariff_for(p_charger_id, p_start), p_start, p_end,
       l_total, l_charging, l_total - l_charging, ROUND(p_kwh, 3), ROUND(p_fee, 2),
       'USD', 'VALID', 'APP')
    RETURNING session_id INTO l_id;

    COMMIT;
    RETURN l_id;
  END create_session;

  -- -------------------------------------------------------------------
  PROCEDURE record_session (p_user_id          IN app_users.user_id%TYPE,
                            p_charger_id       IN chargers.charger_id%TYPE,
                            p_start            IN TIMESTAMP,
                            p_end              IN TIMESTAMP,
                            p_kwh              IN NUMBER,
                            p_fee              IN NUMBER,
                            p_charging_minutes IN NUMBER DEFAULT NULL,
                            p_driver_id        IN app_users.user_id%TYPE DEFAULT NULL) IS
    l_id       charging_sessions.session_id%TYPE;
    l_status   charging_sessions.status%TYPE;
    l_result   billing_checks.result%TYPE;
    l_expected billing_checks.expected_fee%TYPE;
    l_diff     billing_checks.difference%TYPE;
    l_pct      billing_checks.difference_pct%TYPE;
    l_dispute  billing_disputes.dispute_id%TYPE;
  BEGIN
    l_id := create_session(p_user_id, p_charger_id, p_start, p_end, p_kwh, p_fee,
                           p_charging_minutes, p_driver_id);

    SELECT status INTO l_status FROM charging_sessions WHERE session_id = l_id;
    DBMS_OUTPUT.PUT_LINE('Session saved (id ' || l_id || '). Status: ' || l_status || '.');

    BEGIN
      SELECT result, expected_fee, difference, difference_pct
      INTO   l_result, l_expected, l_diff, l_pct
      FROM   billing_checks WHERE session_id = l_id;

      DBMS_OUTPUT.PUT_LINE('Billing check: ' || l_result
        || ' (expected ' || TO_CHAR(l_expected, 'FM9990.00') || ', billed '
        || TO_CHAR(p_fee, 'FM9990.00')
        || CASE WHEN l_diff <> 0 THEN ', difference ' || TO_CHAR(l_diff, 'FMS9990.00')
                                      || ' = ' || l_pct || '%' END || ').');

      SELECT MAX(dispute_id) INTO l_dispute FROM billing_disputes WHERE session_id = l_id;
      IF l_dispute IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Dispute ' || l_dispute || ' opened automatically.');
      END IF;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Billing check: no result recorded (TRG_BILLING_CHECK is not installed).');
    END;
  END record_session;

  -- -------------------------------------------------------------------
  PROCEDURE set_charger_status (p_user_id    IN app_users.user_id%TYPE,
                                p_charger_id IN chargers.charger_id%TYPE,
                                p_status     IN chargers.status%TYPE) IS
    l_old chargers.status%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'SET_CHARGER_STATUS');

    IF p_status IS NULL OR p_status NOT IN ('ACTIVE', 'NEEDS_INSPECTION', 'OUT_OF_SERVICE') THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'Status must be ACTIVE, NEEDS_INSPECTION or OUT_OF_SERVICE.');
    END IF;

    BEGIN
      SELECT status INTO l_old FROM chargers WHERE charger_id = p_charger_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Charger ' || p_charger_id || ' does not exist.');
    END;

    UPDATE chargers SET status = p_status WHERE charger_id = p_charger_id;

    IF p_status = 'ACTIVE' THEN
      UPDATE charger_alerts SET status = 'RESOLVED'
      WHERE  charger_id = p_charger_id AND status = 'OPEN';
    END IF;

    INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
    VALUES (p_user_id, 'UPDATE', 'CHARGERS', p_charger_id, l_old, p_status);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Charger ' || p_charger_id || ': ' || l_old || ' -> ' || p_status);
  END set_charger_status;

END pkg_operator;
/
SHOW ERRORS PACKAGE BODY pkg_operator

-- =====================================================================
-- PKG_DRIVER
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_driver AS
  -- A driver disputes one of their own sessions.
  PROCEDURE raise_dispute (p_user_id        IN app_users.user_id%TYPE,
                           p_session_id     IN charging_sessions.session_id%TYPE,
                           p_claimed_amount IN NUMBER,
                           p_reason         IN VARCHAR2);
END pkg_driver;
/

CREATE OR REPLACE PACKAGE BODY pkg_driver AS

  PROCEDURE raise_dispute (p_user_id        IN app_users.user_id%TYPE,
                           p_session_id     IN charging_sessions.session_id%TYPE,
                           p_claimed_amount IN NUMBER,
                           p_reason         IN VARCHAR2) IS
    l_owner charging_sessions.user_id%TYPE;
    l_fee   charging_sessions.fee_billed%TYPE;
    l_open  PLS_INTEGER;
    l_id    billing_disputes.dispute_id%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'RAISE_DISPUTE');

    BEGIN
      SELECT user_id, fee_billed INTO l_owner, l_fee
      FROM   charging_sessions WHERE session_id = p_session_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Session ' || p_session_id || ' does not exist.');
    END;

    IF l_owner IS NULL OR l_owner <> p_user_id THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'Session ' || p_session_id || ' is not one of your sessions.');
    END IF;

    IF p_claimed_amount IS NULL OR p_claimed_amount <= 0 OR p_claimed_amount > l_fee THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'You can claim between 0.01 and the billed fee ' || TO_CHAR(l_fee, 'FM9990.00') || '.');
    END IF;

    IF p_reason IS NULL THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value, 'Say why you are disputing the bill.');
    END IF;

    SELECT COUNT(*) INTO l_open
    FROM   billing_disputes WHERE session_id = p_session_id AND status = 'OPEN';
    IF l_open > 0 THEN
      RAISE_APPLICATION_ERROR(pkg_security.c_err_bad_value,
        'Session ' || p_session_id || ' already has an open dispute.');
    END IF;

    INSERT INTO billing_disputes
      (session_id, raised_by, opened_reason, claimed_amount, status, opened_at, claim_reason)
    VALUES
      (p_session_id, p_user_id, 'DRIVER_CLAIM', ROUND(p_claimed_amount, 2), 'OPEN', SYSTIMESTAMP,
       SUBSTR(p_reason, 1, 300))
    RETURNING dispute_id INTO l_id;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Dispute ' || l_id || ' opened for session ' || p_session_id
                         || ' (claim ' || TO_CHAR(p_claimed_amount, 'FM9990.00') || ' USD).');
  END raise_dispute;

END pkg_driver;
/
SHOW ERRORS PACKAGE BODY pkg_driver
