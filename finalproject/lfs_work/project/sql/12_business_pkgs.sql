/* =====================================================================
   File    : 12_business_pkgs.sql        Run as: LFS_OWNER
   Purpose : The actions users perform. Each one starts with
             sec_pkg.authorize(...) so the role check is ALWAYS done in
             PL/SQL, whether called from the website or SQL Developer.
     ADMIN_PKG  : create user, activate/deactivate user, change a
                  business rule (parameter), load a survey year
     REPORT_PKG : create, submit, approve/reject and list reports
   Business-rule errors (in addition to ORA-20001..20004 of SEC_PKG):
     ORA-20010  the last active administrator cannot be deactivated
     ORA-20011  invalid business-rule value
     ORA-20012  username or e-mail already used
     ORA-20020  report not found
     ORA-20021  report is not in the right status for this step
     ORA-20022  you cannot review your own report
   ===================================================================== */

CREATE OR REPLACE PACKAGE admin_pkg AS
  FUNCTION  create_user (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                         p_email IN VARCHAR2, p_password IN VARCHAR2, p_role IN VARCHAR2) RETURN NUMBER;
  PROCEDURE set_user_active (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN CHAR);
  -- returns how many respondents changed youth status (0 for other parameters)
  FUNCTION  set_parameter (p_admin IN VARCHAR2, p_code IN VARCHAR2, p_value IN NUMBER) RETURN NUMBER;
  FUNCTION  load_year (p_admin IN VARCHAR2, p_year IN NUMBER) RETURN NUMBER;
END admin_pkg;
/

CREATE OR REPLACE PACKAGE BODY admin_pkg AS

  FUNCTION create_user (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                        p_email IN VARCHAR2, p_password IN VARCHAR2, p_role IN VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    sec_pkg.authorize(p_admin, 'USER_MANAGE');
    INSERT INTO app_user (username, full_name, email, password_hash, role_code)
    VALUES (LOWER(p_username), p_full_name, p_email,
            STANDARD_HASH(LOWER(p_username) || ':' || p_password, 'SHA256'), UPPER(p_role))
    RETURNING user_id INTO v_id;
    COMMIT;
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20012, 'Username or e-mail is already used.');
  END create_user;

  PROCEDURE set_user_active (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN CHAR) IS
    v_role   app_user.role_code%TYPE;
    v_admins PLS_INTEGER;
  BEGIN
    sec_pkg.authorize(p_admin, 'USER_MANAGE');
    SELECT role_code INTO v_role FROM app_user WHERE username = LOWER(p_username);

    -- rule: the system must always keep at least one active administrator
    IF p_active = 'N' AND v_role = 'ADMIN' THEN
      SELECT COUNT(*) INTO v_admins FROM app_user WHERE role_code = 'ADMIN' AND is_active = 'Y';
      IF v_admins <= 1 THEN
        RAISE_APPLICATION_ERROR(-20010, 'Cannot deactivate the last active administrator.');
      END IF;
    END IF;

    UPDATE app_user
    SET    is_active = p_active,
           failed_logins = CASE WHEN p_active = 'Y' THEN 0 ELSE failed_logins END
    WHERE  username = LOWER(p_username);
    COMMIT;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'User "' || p_username || '" does not exist.');
  END set_user_active;

  FUNCTION set_parameter (p_admin IN VARCHAR2, p_code IN VARCHAR2, p_value IN NUMBER) RETURN NUMBER IS
    v_param   system_parameter%ROWTYPE;
    v_changed NUMBER := 0;
  BEGIN
    sec_pkg.authorize(p_admin, 'PARAM_UPDATE');
    util_pkg.reset_cache;            -- compare with the values saved now, not old cached ones
    BEGIN
      SELECT * INTO v_param FROM system_parameter WHERE param_code = UPPER(p_code);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20011, 'Unknown business rule ' || p_code || '.');
    END;

    IF p_value NOT BETWEEN v_param.min_allowed AND v_param.max_allowed THEN
      RAISE_APPLICATION_ERROR(-20011, p_code || ' must be between ' || v_param.min_allowed
                                      || ' and ' || v_param.max_allowed || '.');
    END IF;
    IF (v_param.param_code = 'YOUTH_MIN_AGE' AND p_value >= util_pkg.get_param('YOUTH_MAX_AGE'))
    OR (v_param.param_code = 'YOUTH_MAX_AGE' AND p_value <= util_pkg.get_param('YOUTH_MIN_AGE')) THEN
      RAISE_APPLICATION_ERROR(-20011, 'Youth minimum age must be lower than youth maximum age.');
    END IF;

    UPDATE system_parameter
    SET    num_value = p_value, updated_by = LOWER(p_admin), updated_at = SYSTIMESTAMP
    WHERE  param_code = v_param.param_code;

    util_pkg.reset_cache;            -- the new value is used from now on

    -- re-apply the youth definition to every respondent (the trigger recalculates)
    IF v_param.param_code IN ('YOUTH_MIN_AGE', 'YOUTH_MAX_AGE') THEN
      UPDATE respondent SET is_youth = is_youth
      WHERE  is_youth <> util_pkg.youth_flag(age);
      v_changed := SQL%ROWCOUNT;
    ELSIF v_param.param_code = 'CASH_OUTLIER_RWF' THEN
      UPDATE respondent SET cash_outlier = cash_outlier
      WHERE  cash_outlier <> util_pkg.cash_outlier_flag(monthly_cash_rwf);
      v_changed := SQL%ROWCOUNT;
    END IF;

    COMMIT;
    sec_pkg.log_event('PARAM_CHANGE', 'SYSTEM_PARAMETER', v_param.param_code,
                      v_param.num_value || ' -> ' || p_value || ' (' || v_changed || ' rows updated)');
    RETURN v_changed;
  END set_parameter;

  FUNCTION load_year (p_admin IN VARCHAR2, p_year IN NUMBER) RETURN NUMBER IS
    v_rows  PLS_INTEGER;
    v_batch NUMBER;
  BEGIN
    sec_pkg.authorize(p_admin, 'DATA_LOAD');
    stage_pkg.stage_year(p_year, v_rows);            -- CSV -> staging
    v_batch := clean_pkg.clean_year(p_year, LOWER(p_admin));  -- staging -> clean
    sec_pkg.log_event('DATA_LOAD', 'LOAD_BATCH', v_batch, 'Year ' || p_year || ': ' || v_rows || ' rows staged');
    RETURN v_batch;
  END load_year;

END admin_pkg;
/

SHOW ERRORS PACKAGE BODY admin_pkg

-- =====================================================================
CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION  create_report (p_user IN VARCHAR2, p_title IN VARCHAR2, p_summary IN VARCHAR2,
                           p_question IN NUMBER DEFAULT NULL, p_year IN NUMBER DEFAULT NULL) RETURN NUMBER;
  PROCEDURE submit_report (p_user IN VARCHAR2, p_report_id IN NUMBER);
  PROCEDURE review_report (p_user IN VARCHAR2, p_report_id IN NUMBER,
                           p_decision IN VARCHAR2, p_comment IN VARCHAR2 DEFAULT NULL);
  -- analysts/admins see every report; officers only APPROVED ones
  FUNCTION  list_reports  (p_user IN VARCHAR2) RETURN SYS_REFCURSOR;
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- the report row, or ORA-20020
  FUNCTION get_report (p_report_id IN NUMBER) RETURN report%ROWTYPE IS
    v_rep report%ROWTYPE;
  BEGIN
    SELECT * INTO v_rep FROM report WHERE report_id = p_report_id;
    RETURN v_rep;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20020, 'Report ' || p_report_id || ' does not exist.');
  END get_report;

  FUNCTION create_report (p_user IN VARCHAR2, p_title IN VARCHAR2, p_summary IN VARCHAR2,
                          p_question IN NUMBER DEFAULT NULL, p_year IN NUMBER DEFAULT NULL) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    sec_pkg.authorize(p_user, 'REPORT_CREATE');
    INSERT INTO report (title, summary, question_no, survey_year, created_by)
    VALUES (p_title, p_summary, p_question, p_year, sec_pkg.user_id_of(p_user))
    RETURNING report_id INTO v_id;
    COMMIT;
    RETURN v_id;
  END create_report;

  PROCEDURE submit_report (p_user IN VARCHAR2, p_report_id IN NUMBER) IS
    v_rep report%ROWTYPE := get_report(p_report_id);
  BEGIN
    sec_pkg.authorize(p_user, 'REPORT_CREATE');
    IF v_rep.status NOT IN ('DRAFT', 'REJECTED') THEN
      RAISE_APPLICATION_ERROR(-20021, 'Only a DRAFT or REJECTED report can be submitted (it is ' || v_rep.status || ').');
    END IF;
    UPDATE report SET status = 'SUBMITTED', submitted_at = SYSTIMESTAMP WHERE report_id = p_report_id;
    COMMIT;
  END submit_report;

  PROCEDURE review_report (p_user IN VARCHAR2, p_report_id IN NUMBER,
                           p_decision IN VARCHAR2, p_comment IN VARCHAR2 DEFAULT NULL) IS
    v_rep report%ROWTYPE := get_report(p_report_id);
  BEGIN
    sec_pkg.authorize(p_user, 'REPORT_REVIEW');
    IF v_rep.status <> 'SUBMITTED' THEN
      RAISE_APPLICATION_ERROR(-20021, 'Only a SUBMITTED report can be reviewed (it is ' || v_rep.status || ').');
    END IF;
    IF v_rep.created_by = sec_pkg.user_id_of(p_user) THEN
      RAISE_APPLICATION_ERROR(-20022, 'You cannot review your own report.');
    END IF;
    IF UPPER(p_decision) NOT IN ('APPROVED', 'REJECTED') THEN
      RAISE_APPLICATION_ERROR(-20021, 'Decision must be APPROVED or REJECTED.');
    END IF;
    UPDATE report
    SET    status = UPPER(p_decision), reviewed_by = sec_pkg.user_id_of(p_user),
           reviewed_at = SYSTIMESTAMP, review_comment = p_comment
    WHERE  report_id = p_report_id;
    COMMIT;
  END review_report;

  FUNCTION list_reports (p_user IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    IF sec_pkg.can(p_user, 'REPORT_VIEW_ALL') THEN
      sec_pkg.authorize(p_user, 'REPORT_VIEW_ALL');
      OPEN v_cur FOR
        SELECT r.report_id, r.title, r.status, u.username AS author, r.created_at, r.summary
        FROM   report r JOIN app_user u ON u.user_id = r.created_by
        ORDER  BY r.report_id DESC;
    ELSE
      sec_pkg.authorize(p_user, 'REPORT_VIEW_APPROVED');   -- error for inactive / unknown users
      OPEN v_cur FOR
        SELECT r.report_id, r.title, r.status, u.username AS author, r.created_at, r.summary
        FROM   report r JOIN app_user u ON u.user_id = r.created_by
        WHERE  r.status = 'APPROVED'
        ORDER  BY r.report_id DESC;
    END IF;
    RETURN v_cur;
  END list_reports;

END report_pkg;
/

SHOW ERRORS PACKAGE BODY report_pkg

-- ---------- the website account may ONLY run these packages ----------
GRANT EXECUTE ON sec_pkg    TO lfs_app;
GRANT EXECUTE ON admin_pkg  TO lfs_app;
GRANT EXECUTE ON report_pkg TO lfs_app;

-- ---------- verification ----------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('SEC_PKG', 'ADMIN_PKG', 'REPORT_PKG')
ORDER  BY object_name, object_type;
