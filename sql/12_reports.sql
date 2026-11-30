-- =====================================================================
-- 12_reports.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR (after 10_predictions.sql)
--
-- Package CM_REPORT_PKG: the ONLY way the website reads data for its
-- charts and tables. The access rules stay in PL/SQL, not in Python:
--   * every call checks the user (exists, active, role)
--   * a health officer only ever gets rows for their own country, and
--     asking for another country raises ORA-20104
--   * the load report is for analysts and admins only
--   * the AI assistant is for analysts and admins only (it can see every
--     country, which a health officer may not)
--   * the user list is for admins only
-- =====================================================================

CREATE OR REPLACE PACKAGE cm_report_pkg AS

  e_unknown_report EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_unknown_report, -20501);

  -- Who is logging in: username, full name, role, country (checks the user)
  FUNCTION get_user_info (p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  -- One of the analysis reports (see the list in the body), optionally
  -- filtered by cancer ('BREAST' / 'CERVIX') and country (3-letter code).
  FUNCTION get_report (p_username     IN VARCHAR2,
                       p_report       IN VARCHAR2,
                       p_cancer_code  IN VARCHAR2 DEFAULT NULL,
                       p_country_code IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR;

  -- Raises an error if the user may not use the AI assistant
  PROCEDURE check_ai_access (p_username IN VARCHAR2);

  -- The list of countries the user may choose from
  FUNCTION get_countries (p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

  -- All users (admin only)
  FUNCTION get_users (p_username IN VARCHAR2) RETURN SYS_REFCURSOR;

END cm_report_pkg;
/

CREATE OR REPLACE PACKAGE BODY cm_report_pkg AS

  -- Report name -> view. Only names in this list can ever be queried.
  FUNCTION view_for (p_report IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE UPPER(p_report)
      WHEN 'RANKING'        THEN 'V_WOMEN_LOST_RANKING'
      WHEN 'TREND'          THEN 'V_CANCER_YEARLY'
      WHEN 'TREND_CHANGE'   THEN 'V_TREND_CHANGE'
      WHEN 'MIR'            THEN 'V_MIR_RANKING'
      WHEN 'TOP_CASES'      THEN 'V_TOP_CASES_2024'
      WHEN 'SPENDING'       THEN 'V_SPENDING_VS_MIR'
      WHEN 'LOW_SPEND'      THEN 'V_LOW_SPEND_HIGH_MIR'
      WHEN 'PREDICTIONS'    THEN 'V_PREDICTIONS'
      WHEN 'WARNINGS'       THEN 'V_PREDICTION_WARNINGS'
      WHEN 'VS_GLOBOCAN'    THEN 'V_PREDICTION_VS_GLOBOCAN'
      WHEN 'SPEND_FORECAST' THEN 'V_SPENDING_FORECAST'
      WHEN 'ACCURACY'       THEN 'V_PREDICTION_ACCURACY'
      WHEN 'LOAD_SUMMARY'   THEN 'V_LOAD_SUMMARY'
    END;
  END view_for;

  FUNCTION has_column (p_view IN VARCHAR2, p_column IN VARCHAR2) RETURN BOOLEAN IS
    v_n PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tab_columns
    WHERE  table_name = p_view AND column_name = p_column;
    RETURN v_n > 0;
  END has_column;

  FUNCTION get_user_info (p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_user app_users%ROWTYPE;
    v_cur  SYS_REFCURSOR;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_any_role);
    OPEN v_cur FOR
      SELECT u.username, u.full_name, u.role_code, r.role_name, u.country_code, c.country_name
      FROM   app_users u
      JOIN   roles r          ON r.role_code = u.role_code
      LEFT   JOIN countries c ON c.country_code = u.country_code
      WHERE  u.user_id = v_user.user_id;
    RETURN v_cur;
  END get_user_info;

  FUNCTION get_report (p_username     IN VARCHAR2,
                       p_report       IN VARCHAR2,
                       p_cancer_code  IN VARCHAR2 DEFAULT NULL,
                       p_country_code IN VARCHAR2 DEFAULT NULL) RETURN SYS_REFCURSOR IS
    v_user    app_users%ROWTYPE;
    v_view    VARCHAR2(30) := view_for(p_report);
    v_sql     VARCHAR2(1000);
    v_country VARCHAR2(3) := UPPER(p_country_code);
    v_cancer  VARCHAR2(10) := UPPER(p_cancer_code);
    v_cur     SYS_REFCURSOR;
  BEGIN
    IF v_view IS NULL THEN
      RAISE_APPLICATION_ERROR(-20501, 'Unknown report "' || p_report || '".');
    END IF;

    -- The load report is not for health officers
    IF v_view = 'V_LOAD_SUMMARY' THEN
      v_user := cm_security_pkg.check_user(p_username,
                  cm_security_pkg.c_analyst || ',' || cm_security_pkg.c_admin);
    ELSE
      v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_any_role);
    END IF;

    -- Health officers: own country only
    IF v_user.role_code = cm_security_pkg.c_officer THEN
      IF v_country IS NOT NULL THEN
        cm_security_pkg.check_country(v_user, v_country);   -- raises for another country
      END IF;
      v_country := v_user.country_code;
    END IF;

    -- Build the query. Values are passed as bind variables (:c, :k), never
    -- pasted into the text; the view name comes only from the fixed list.
    v_sql := 'SELECT * FROM ' || v_view || ' WHERE 1 = 1';
    IF has_column(v_view, 'COUNTRY_CODE') THEN
      v_sql := v_sql || ' AND (:c IS NULL OR country_code = :c)';
    ELSE
      v_sql := v_sql || ' AND (:c IS NULL OR :c IS NULL)';     -- keeps the binds the same
    END IF;
    IF has_column(v_view, 'CANCER_CODE') THEN
      v_sql := v_sql || ' AND (:k IS NULL OR cancer_code = :k)';
    ELSE
      v_sql := v_sql || ' AND (:k IS NULL OR :k IS NULL)';
    END IF;

    OPEN v_cur FOR v_sql USING v_country, v_country, v_cancer, v_cancer;
    RETURN v_cur;
  END get_report;

  PROCEDURE check_ai_access (p_username IN VARCHAR2) IS
    v_user app_users%ROWTYPE;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username,
                cm_security_pkg.c_analyst || ',' || cm_security_pkg.c_admin);
  END check_ai_access;

  FUNCTION get_countries (p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_user app_users%ROWTYPE;
    v_cur  SYS_REFCURSOR;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_any_role);
    OPEN v_cur FOR
      SELECT country_code, country_name
      FROM   countries
      WHERE  v_user.role_code <> cm_security_pkg.c_officer
         OR  country_code = v_user.country_code
      ORDER  BY country_name;
    RETURN v_cur;
  END get_countries;

  FUNCTION get_users (p_username IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_user app_users%ROWTYPE;
    v_cur  SYS_REFCURSOR;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_admin);
    OPEN v_cur FOR
      SELECT u.username, u.full_name, r.role_name, c.country_name, u.is_active, u.created_at
      FROM   app_users u
      JOIN   roles r          ON r.role_code = u.role_code
      LEFT   JOIN countries c ON c.country_code = u.country_code
      ORDER  BY u.role_code, u.username;
    RETURN v_cur;
  END get_users;

END cm_report_pkg;
/

-- ---------------------------------------------------------------------
-- Test
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  v_cur  SYS_REFCURSOR;
  v_n    PLS_INTEGER;
  v_rows PLS_INTEGER;

  -- count the rows of a report without knowing its columns
  FUNCTION count_rows (p_user VARCHAR2, p_report VARCHAR2, p_country VARCHAR2 DEFAULT NULL)
    RETURN PLS_INTEGER IS
    c   SYS_REFCURSOR;
    cid INTEGER;
    n   PLS_INTEGER := 0;
  BEGIN
    c   := cm_report_pkg.get_report(p_user, p_report, NULL, p_country);
    cid := DBMS_SQL.TO_CURSOR_NUMBER(c);
    WHILE DBMS_SQL.FETCH_ROWS(cid) > 0 LOOP n := n + 1; END LOOP;
    DBMS_SQL.CLOSE_CURSOR(cid);
    RETURN n;
  END count_rows;
BEGIN
  DBMS_OUTPUT.PUT_LINE('analyst     RANKING rows: ' || count_rows('analyst', 'RANKING'));
  DBMS_OUTPUT.PUT_LINE('officer_rwa RANKING rows: ' || count_rows('officer_rwa', 'RANKING')
                       || '   (own country only)');
  DBMS_OUTPUT.PUT_LINE('officer_rwa TREND rows:   ' || count_rows('officer_rwa', 'TREND')
                       || '   (2 cancers x 34 years)');
  BEGIN
    v_n := count_rows('officer_rwa', 'TREND', 'KEN');
    DBMS_OUTPUT.PUT_LINE('NOT BLOCKED (unexpected!)');
  EXCEPTION WHEN cm_security_pkg.e_other_country THEN
    DBMS_OUTPUT.PUT_LINE('BLOCKED officer_rwa asks for Kenya: ' || SQLERRM);
  END;
  BEGIN
    cm_report_pkg.check_ai_access('officer_rwa');
    DBMS_OUTPUT.PUT_LINE('NOT BLOCKED (unexpected!)');
  EXCEPTION WHEN cm_security_pkg.e_not_allowed THEN
    DBMS_OUTPUT.PUT_LINE('BLOCKED officer_rwa uses the AI: ' || SQLERRM);
  END;
END;
/
