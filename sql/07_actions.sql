-- =====================================================================
-- 07_actions.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR (after 04_security.sql)
--
-- Package CM_ACTIONS_PKG: one procedure or function for each thing a
-- user can do. The website (and SQL Developer) call only these.
-- Every one of them starts with CM_SECURITY_PKG.CHECK_USER, so inactive
-- users and wrong roles are always stopped with a clear message.
--
--   Ministry analyst : approve a data load, set an alert limit,
--                      acknowledge / close alerts
--   Health officer   : view approved data and alerts for OWN country,
--                      acknowledge / close own country's alerts
--   Admin            : create users, activate / deactivate users,
--                      change roles, read the history (audit log)
--
-- Business rules enforced here (errors ORA-20201 .. ORA-20213):
--   * a batch can only be approved once it has finished loading
--   * an approved batch cannot be approved again
--   * health officers only see APPROVED data
--   * the MIR alert limit must be between 1% and 100%
--   * a closed alert cannot be changed; closing needs a comment
--   * a health officer must belong to a country
--   * usernames are unique; an admin cannot deactivate themself
-- =====================================================================

CREATE OR REPLACE PACKAGE cm_actions_pkg AS

  -- ---------------------------------------------------------------
  -- Custom exceptions
  -- ---------------------------------------------------------------
  e_batch_not_found     EXCEPTION; PRAGMA EXCEPTION_INIT(e_batch_not_found,     -20201);
  e_batch_not_ready     EXCEPTION; PRAGMA EXCEPTION_INIT(e_batch_not_ready,     -20202);
  e_batch_approved      EXCEPTION; PRAGMA EXCEPTION_INIT(e_batch_approved,      -20203);
  e_unknown_cancer      EXCEPTION; PRAGMA EXCEPTION_INIT(e_unknown_cancer,      -20204);
  e_bad_limit           EXCEPTION; PRAGMA EXCEPTION_INIT(e_bad_limit,           -20205);
  e_alert_not_found     EXCEPTION; PRAGMA EXCEPTION_INIT(e_alert_not_found,     -20206);
  e_alert_closed        EXCEPTION; PRAGMA EXCEPTION_INIT(e_alert_closed,        -20207);
  e_comment_required    EXCEPTION; PRAGMA EXCEPTION_INIT(e_comment_required,    -20208);
  e_unknown_role        EXCEPTION; PRAGMA EXCEPTION_INIT(e_unknown_role,        -20209);
  e_officer_no_country  EXCEPTION; PRAGMA EXCEPTION_INIT(e_officer_no_country,  -20210);
  e_username_taken      EXCEPTION; PRAGMA EXCEPTION_INIT(e_username_taken,      -20211);
  e_self_deactivate     EXCEPTION; PRAGMA EXCEPTION_INIT(e_self_deactivate,     -20212);
  e_unknown_country     EXCEPTION; PRAGMA EXCEPTION_INIT(e_unknown_country,     -20213);

  -- ---------------------------------------------------------------
  -- Ministry analyst
  -- ---------------------------------------------------------------
  PROCEDURE approve_batch   (p_username IN VARCHAR2, p_batch_id IN NUMBER);
  PROCEDURE set_alert_limit (p_username IN VARCHAR2, p_cancer_code IN VARCHAR2,
                             p_limit_pct IN NUMBER);

  -- ---------------------------------------------------------------
  -- Analyst or health officer (officer: own country only)
  -- ---------------------------------------------------------------
  PROCEDURE acknowledge_alert (p_username IN VARCHAR2, p_alert_id IN NUMBER,
                               p_comment  IN VARCHAR2 DEFAULT NULL);
  PROCEDURE close_alert       (p_username IN VARCHAR2, p_alert_id IN NUMBER,
                               p_comment  IN VARCHAR2);

  -- Yearly figures for one country and cancer (officers: approved data only)
  FUNCTION get_country_trend (p_username IN VARCHAR2, p_country_code IN VARCHAR2,
                              p_cancer_code IN VARCHAR2) RETURN SYS_REFCURSOR;

  -- Alerts (officers: own country only). p_status NULL = all statuses
  FUNCTION get_alerts (p_username IN VARCHAR2, p_status IN VARCHAR2 DEFAULT NULL)
    RETURN SYS_REFCURSOR;

  -- ---------------------------------------------------------------
  -- Admin
  -- ---------------------------------------------------------------
  PROCEDURE create_user     (p_admin IN VARCHAR2, p_username IN VARCHAR2,
                             p_full_name IN VARCHAR2, p_role_code IN VARCHAR2,
                             p_country_code IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_user_active (p_admin IN VARCHAR2, p_username IN VARCHAR2,
                             p_active IN VARCHAR2);
  PROCEDURE change_role     (p_admin IN VARCHAR2, p_username IN VARCHAR2,
                             p_role_code IN VARCHAR2, p_country_code IN VARCHAR2 DEFAULT NULL);

  -- Load history (analyst or admin) and change history (admin)
  FUNCTION get_load_batches (p_username IN VARCHAR2) RETURN SYS_REFCURSOR;
  FUNCTION get_audit_log    (p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 100)
    RETURN SYS_REFCURSOR;

END cm_actions_pkg;
/

CREATE OR REPLACE PACKAGE BODY cm_actions_pkg AS

  -- ===================================================================
  -- Private helpers
  -- ===================================================================

  -- Read an alert, or stop with a clear message
  FUNCTION get_alert (p_alert_id IN NUMBER) RETURN alerts%ROWTYPE IS
    v_alert alerts%ROWTYPE;
  BEGIN
    SELECT * INTO v_alert FROM alerts WHERE alert_id = p_alert_id;
    RETURN v_alert;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20206, 'Alert ' || p_alert_id || ' does not exist.');
  END get_alert;

  -- Check a role code and, for officers, the country
  PROCEDURE check_role_and_country (p_role_code IN VARCHAR2, p_country_code IN VARCHAR2) IS
    v_count PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO v_count FROM roles WHERE role_code = UPPER(p_role_code);
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20209,
        'Unknown role "' || p_role_code || '". Use ANALYST, OFFICER or ADMIN.');
    END IF;
    IF UPPER(p_role_code) = cm_security_pkg.c_officer AND p_country_code IS NULL THEN
      RAISE_APPLICATION_ERROR(-20210, 'A health officer must be assigned to a country.');
    END IF;
    IF p_country_code IS NOT NULL THEN
      SELECT COUNT(*) INTO v_count FROM countries WHERE country_code = UPPER(p_country_code);
      IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20213,
          'Unknown country code "' || p_country_code || '". Use a 3-letter code such as RWA.');
      END IF;
    END IF;
  END check_role_and_country;

  -- ===================================================================
  -- Ministry analyst
  -- ===================================================================
  PROCEDURE approve_batch (p_username IN VARCHAR2, p_batch_id IN NUMBER) IS
    v_user  app_users%ROWTYPE;
    v_batch load_batches%ROWTYPE;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);

    BEGIN
      SELECT * INTO v_batch FROM load_batches WHERE batch_id = p_batch_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20201, 'Batch ' || p_batch_id || ' does not exist.');
    END;

    IF v_batch.status = 'APPROVED' THEN
      RAISE_APPLICATION_ERROR(-20203, 'Batch ' || p_batch_id || ' is already approved.');
    ELSIF v_batch.status <> 'LOADED' THEN
      RAISE_APPLICATION_ERROR(-20202, 'Batch ' || p_batch_id || ' cannot be approved: its status is '
        || v_batch.status || '. Only a fully LOADED batch can be approved.');
    END IF;

    UPDATE load_batches
    SET    status = 'APPROVED', approved_by = v_user.user_id, approved_at = SYSTIMESTAMP
    WHERE  batch_id = p_batch_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Batch ' || p_batch_id || ' (' || v_batch.source_code
                         || ') approved by ' || v_user.username || '.');
  END approve_batch;

  PROCEDURE set_alert_limit (p_username IN VARCHAR2, p_cancer_code IN VARCHAR2,
                             p_limit_pct IN NUMBER) IS
    v_user  app_users%ROWTYPE;
    v_count PLS_INTEGER;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);

    SELECT COUNT(*) INTO v_count FROM cancer_types WHERE cancer_code = UPPER(p_cancer_code);
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20204,
        'Unknown cancer type "' || p_cancer_code || '". Use BREAST or CERVIX.');
    END IF;
    IF p_limit_pct IS NULL OR p_limit_pct < 1 OR p_limit_pct > 100 THEN
      RAISE_APPLICATION_ERROR(-20205,
        'The alert limit must be between 1% and 100% (you entered ' || NVL(TO_CHAR(p_limit_pct), 'nothing') || ').');
    END IF;

    MERGE INTO alert_limits t
    USING (SELECT UPPER(p_cancer_code) AS cancer_code FROM dual) s
    ON (t.cancer_code = s.cancer_code)
    WHEN MATCHED THEN UPDATE SET t.mir_limit_pct = p_limit_pct, t.set_by = v_user.user_id, t.set_at = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (cancer_code, mir_limit_pct, set_by)
                          VALUES (s.cancer_code, p_limit_pct, v_user.user_id);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert limit for ' || UPPER(p_cancer_code) || ' set to '
                         || p_limit_pct || '% by ' || v_user.username || '.');
  END set_alert_limit;

  -- ===================================================================
  -- Alerts (analyst or officer)
  -- ===================================================================
  PROCEDURE acknowledge_alert (p_username IN VARCHAR2, p_alert_id IN NUMBER,
                               p_comment  IN VARCHAR2 DEFAULT NULL) IS
    v_user  app_users%ROWTYPE;
    v_alert alerts%ROWTYPE;
  BEGIN
    v_user  := cm_security_pkg.check_user(p_username,
                 cm_security_pkg.c_analyst || ',' || cm_security_pkg.c_officer);
    v_alert := get_alert(p_alert_id);
    cm_security_pkg.check_country(v_user, v_alert.country_code);

    IF v_alert.status <> 'OPEN' THEN
      RAISE_APPLICATION_ERROR(-20207, 'Alert ' || p_alert_id || ' is ' || v_alert.status
        || '. Only an OPEN alert can be acknowledged.');
    END IF;

    UPDATE alerts
    SET    status = 'ACKNOWLEDGED', handled_by = v_user.user_id, handled_at = SYSTIMESTAMP,
           comment_text = NVL(p_comment, comment_text)
    WHERE  alert_id = p_alert_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' acknowledged by ' || v_user.username || '.');
  END acknowledge_alert;

  PROCEDURE close_alert (p_username IN VARCHAR2, p_alert_id IN NUMBER,
                         p_comment  IN VARCHAR2) IS
    v_user  app_users%ROWTYPE;
    v_alert alerts%ROWTYPE;
  BEGIN
    v_user  := cm_security_pkg.check_user(p_username,
                 cm_security_pkg.c_analyst || ',' || cm_security_pkg.c_officer);
    v_alert := get_alert(p_alert_id);
    cm_security_pkg.check_country(v_user, v_alert.country_code);

    IF v_alert.status = 'CLOSED' THEN
      RAISE_APPLICATION_ERROR(-20207, 'Alert ' || p_alert_id || ' is already CLOSED and cannot be changed.');
    END IF;
    IF TRIM(p_comment) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20208, 'A comment is required to close an alert (what was done about it?).');
    END IF;

    UPDATE alerts
    SET    status = 'CLOSED', handled_by = v_user.user_id, handled_at = SYSTIMESTAMP,
           comment_text = p_comment
    WHERE  alert_id = p_alert_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' closed by ' || v_user.username || '.');
  END close_alert;

  -- ===================================================================
  -- Reading data
  -- ===================================================================
  FUNCTION get_country_trend (p_username IN VARCHAR2, p_country_code IN VARCHAR2,
                              p_cancer_code IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_user app_users%ROWTYPE;
    v_cur  SYS_REFCURSOR;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_any_role);
    cm_security_pkg.check_country(v_user, p_country_code);

    OPEN v_cur FOR
      SELECT s.stat_year, s.deaths_num, s.incidence_num, s.deaths_asr, s.incidence_asr, s.mir_pct
      FROM   cancer_stats s
      JOIN   load_batches b ON b.batch_id = s.batch_id
      WHERE  s.country_code = UPPER(p_country_code)
      AND    s.cancer_code  = UPPER(p_cancer_code)
      -- business rule: health officers only see approved data
      AND   (v_user.role_code <> cm_security_pkg.c_officer OR b.status = 'APPROVED')
      ORDER  BY s.stat_year;
    RETURN v_cur;
  END get_country_trend;

  FUNCTION get_alerts (p_username IN VARCHAR2, p_status IN VARCHAR2 DEFAULT NULL)
    RETURN SYS_REFCURSOR IS
    v_user app_users%ROWTYPE;
    v_cur  SYS_REFCURSOR;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_any_role);

    OPEN v_cur FOR
      SELECT a.alert_id, c.country_name, a.cancer_code, a.stat_year, a.mir_pct,
             a.mir_limit_pct, a.status, a.created_at, u.username AS handled_by,
             a.handled_at, a.comment_text
      FROM   alerts a
      JOIN   countries c      ON c.country_code = a.country_code
      LEFT   JOIN app_users u ON u.user_id = a.handled_by
      WHERE (p_status IS NULL OR a.status = UPPER(p_status))
      -- officers: own country only
      AND   (v_user.role_code <> cm_security_pkg.c_officer OR a.country_code = v_user.country_code)
      ORDER  BY a.created_at DESC, a.alert_id DESC;
    RETURN v_cur;
  END get_alerts;

  -- ===================================================================
  -- Admin
  -- ===================================================================
  PROCEDURE create_user (p_admin IN VARCHAR2, p_username IN VARCHAR2,
                         p_full_name IN VARCHAR2, p_role_code IN VARCHAR2,
                         p_country_code IN VARCHAR2 DEFAULT NULL) IS
    v_admin app_users%ROWTYPE;
  BEGIN
    v_admin := cm_security_pkg.check_user(p_admin, cm_security_pkg.c_admin);
    check_role_and_country(p_role_code, p_country_code);

    INSERT INTO app_users (username, full_name, role_code, country_code, is_active)
    VALUES (LOWER(TRIM(p_username)), p_full_name, UPPER(p_role_code), UPPER(p_country_code), 'Y');
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || LOWER(TRIM(p_username)) || ' created by ' || v_admin.username || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20211, 'The username "' || LOWER(TRIM(p_username)) || '" is already taken.');
  END create_user;

  PROCEDURE set_user_active (p_admin IN VARCHAR2, p_username IN VARCHAR2,
                             p_active IN VARCHAR2) IS
    v_admin  app_users%ROWTYPE;
    v_target app_users%ROWTYPE;
  BEGIN
    v_admin := cm_security_pkg.check_user(p_admin, cm_security_pkg.c_admin);

    BEGIN
      SELECT * INTO v_target FROM app_users WHERE username = LOWER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20101, 'Unknown user "' || p_username || '".');
    END;

    IF UPPER(p_active) NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR(-20209, 'Active must be Y or N.');
    END IF;
    IF UPPER(p_active) = 'N' AND v_target.user_id = v_admin.user_id THEN
      RAISE_APPLICATION_ERROR(-20212, 'You cannot deactivate your own account.');
    END IF;

    UPDATE app_users SET is_active = UPPER(p_active) WHERE user_id = v_target.user_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || v_target.username || ' is now '
      || CASE UPPER(p_active) WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END || '.');
  END set_user_active;

  PROCEDURE change_role (p_admin IN VARCHAR2, p_username IN VARCHAR2,
                         p_role_code IN VARCHAR2, p_country_code IN VARCHAR2 DEFAULT NULL) IS
    v_admin app_users%ROWTYPE;
  BEGIN
    v_admin := cm_security_pkg.check_user(p_admin, cm_security_pkg.c_admin);
    check_role_and_country(p_role_code, p_country_code);

    UPDATE app_users
    SET    role_code = UPPER(p_role_code), country_code = UPPER(p_country_code)
    WHERE  username = LOWER(TRIM(p_username));
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20101, 'Unknown user "' || p_username || '".');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || LOWER(TRIM(p_username)) || ' is now ' || UPPER(p_role_code) || '.');
  END change_role;

  FUNCTION get_load_batches (p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_user app_users%ROWTYPE;
    v_cur  SYS_REFCURSOR;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username,
                cm_security_pkg.c_analyst || ',' || cm_security_pkg.c_admin);
    OPEN v_cur FOR
      SELECT b.batch_id, b.source_code, b.file_name, lu.username AS loaded_by, b.started_at,
             b.rows_read, b.rows_loaded, b.rows_rejected, b.status,
             au.username AS approved_by, b.approved_at
      FROM   load_batches b
      JOIN   app_users lu      ON lu.user_id = b.loaded_by
      LEFT   JOIN app_users au ON au.user_id = b.approved_by
      ORDER  BY b.batch_id DESC;
    RETURN v_cur;
  END get_load_batches;

  FUNCTION get_audit_log (p_username IN VARCHAR2, p_rows IN NUMBER DEFAULT 100)
    RETURN SYS_REFCURSOR IS
    v_user app_users%ROWTYPE;
    v_cur  SYS_REFCURSOR;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_admin);
    OPEN v_cur FOR
      SELECT audit_id, changed_at, changed_by, table_name, record_key, action,
             column_name, old_value, new_value
      FROM   audit_log
      ORDER  BY audit_id DESC
      FETCH FIRST NVL(p_rows, 100) ROWS ONLY;
    RETURN v_cur;
  END get_audit_log;

END cm_actions_pkg;
/

-- ---------------------------------------------------------------------
-- Test: allowed actions and blocked ones
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  v_cur   SYS_REFCURSOR;
  v_year  NUMBER; v_d NUMBER; v_i NUMBER; v_dasr NUMBER; v_iasr NUMBER; v_mir NUMBER;
  v_rows  PLS_INTEGER;

  PROCEDURE expect_block (p_label IN VARCHAR2, p_sql IN VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    DBMS_OUTPUT.PUT_LINE('NOT BLOCKED (unexpected!) ' || p_label);
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE BETWEEN -20999 AND -20000 THEN
        DBMS_OUTPUT.PUT_LINE('BLOCKED ' || p_label || CHR(10) || '        ' || SQLERRM);
      ELSE
        RAISE;
      END IF;
  END expect_block;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- Analyst approves the latest loads ---');
  FOR b IN (SELECT batch_id FROM load_batches
            WHERE  status = 'LOADED'
            AND    batch_id IN (SELECT MAX(batch_id) FROM load_batches GROUP BY source_code)) LOOP
    cm_actions_pkg.approve_batch('analyst', b.batch_id);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Officer reads own country (approved data only) ---');
  v_cur := cm_actions_pkg.get_country_trend('officer_rwa', 'RWA', 'CERVIX');
  v_rows := 0;
  LOOP
    FETCH v_cur INTO v_year, v_d, v_i, v_dasr, v_iasr, v_mir;
    EXIT WHEN v_cur%NOTFOUND;
    v_rows := v_rows + 1;
  END LOOP;
  CLOSE v_cur;
  DBMS_OUTPUT.PUT_LINE('officer_rwa sees ' || v_rows || ' years of cervical cancer data for Rwanda.');

  DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Things that must be refused ---');
  expect_block('officer approves a batch',
    q'[BEGIN cm_actions_pkg.approve_batch('officer_rwa', 4); END;]');
  SELECT MAX(batch_id) INTO v_rows FROM load_batches WHERE status = 'APPROVED';
  expect_block('approve batch ' || v_rows || ' a second time',
    'BEGIN cm_actions_pkg.approve_batch(''analyst'', ' || v_rows || '); END;');
  expect_block('alert limit of 150%',
    q'[BEGIN cm_actions_pkg.set_alert_limit('analyst', 'BREAST', 150); END;]');
  expect_block('officer reads Kenya',
    q'[DECLARE c SYS_REFCURSOR; BEGIN c := cm_actions_pkg.get_country_trend('officer_rwa', 'KEN', 'BREAST'); END;]');
  expect_block('inactive user reads data',
    q'[DECLARE c SYS_REFCURSOR; BEGIN c := cm_actions_pkg.get_alerts('officer_old'); END;]');
  expect_block('analyst creates a user',
    q'[BEGIN cm_actions_pkg.create_user('analyst', 'x', 'X', 'OFFICER', 'RWA'); END;]');
  expect_block('officer created without a country',
    q'[BEGIN cm_actions_pkg.create_user('admin', 'officer_x', 'X', 'OFFICER'); END;]');
  expect_block('username already taken',
    q'[BEGIN cm_actions_pkg.create_user('admin', 'analyst', 'Copy', 'ANALYST'); END;]');
  expect_block('admin deactivates own account',
    q'[BEGIN cm_actions_pkg.set_user_active('admin', 'admin', 'N'); END;]');
END;
/
