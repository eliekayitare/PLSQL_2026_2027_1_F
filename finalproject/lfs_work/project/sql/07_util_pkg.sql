/* =====================================================================
   Rwanda Youth Employment & Labour Market Insights System
   Student : Rwigamba Irakoze Corban (20251SEN254)
   File    : 07_util_pkg.sql
   Run as  : LFS_OWNER
   Purpose : UTIL_PKG - small reusable functions used by cleaning, triggers
             and analysis:
               - read a business-rule parameter (cached for speed)
               - derive education completed from B02A/B02B (2017-2018)
               - youth flag and age group (from the parameters)
             TRG_RESPONDENT_DERIVE - trigger that fills the calculated
             columns of RESPONDENT automatically (first automatic action).
   ===================================================================== */

SET DEFINE OFF

CREATE OR REPLACE PACKAGE util_pkg AS

  c_err_no_param CONSTANT PLS_INTEGER := -20110;

  -- value of a numeric business-rule parameter (SYSTEM_PARAMETER)
  FUNCTION get_param (p_code IN system_parameter.param_code%TYPE) RETURN NUMBER;

  -- forget cached parameters (called after an Admin changes a rule)
  PROCEDURE reset_cache;

  -- 'Y' if the age is inside the youth range, else 'N'
  FUNCTION youth_flag (p_age IN NUMBER) RETURN CHAR;

  -- age band used in charts: 16-20, 21-25, 26-30, 31-40, 41-50, 51-64, 65+
  FUNCTION age_group (p_age IN NUMBER) RETURN VARCHAR2;

  -- 'Y' if monthly cash income is above the outlier limit
  FUNCTION cash_outlier_flag (p_cash IN NUMBER) RETURN CHAR;

  -- education completed (1-5) from level attended (B02A) and years done (B02B)
  FUNCTION derive_education (p_level IN NUMBER, p_years IN NUMBER) RETURN NUMBER;

END util_pkg;
/

CREATE OR REPLACE PACKAGE BODY util_pkg AS

  -- cache: parameter code -> value (filled on first use in a session)
  TYPE t_param_cache IS TABLE OF NUMBER INDEX BY VARCHAR2(40);
  g_cache t_param_cache;

  FUNCTION get_param (p_code IN system_parameter.param_code%TYPE) RETURN NUMBER IS
    v_value NUMBER;
  BEGIN
    IF g_cache.EXISTS(p_code) THEN
      RETURN g_cache(p_code);
    END IF;
    SELECT num_value INTO v_value
    FROM   system_parameter
    WHERE  param_code = p_code;
    g_cache(p_code) := v_value;
    RETURN v_value;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(c_err_no_param,
        'Business-rule parameter ' || p_code || ' is not defined in SYSTEM_PARAMETER.');
  END get_param;

  PROCEDURE reset_cache IS
  BEGIN
    g_cache.DELETE;
  END reset_cache;

  FUNCTION youth_flag (p_age IN NUMBER) RETURN CHAR IS
  BEGIN
    IF p_age BETWEEN get_param('YOUTH_MIN_AGE') AND get_param('YOUTH_MAX_AGE') THEN
      RETURN 'Y';
    END IF;
    RETURN 'N';
  END youth_flag;

  FUNCTION age_group (p_age IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_age IS NULL THEN NULL
             WHEN p_age <= 20 THEN '16-20'
             WHEN p_age <= 25 THEN '21-25'
             WHEN p_age <= 30 THEN '26-30'
             WHEN p_age <= 40 THEN '31-40'
             WHEN p_age <= 50 THEN '41-50'
             WHEN p_age <= 64 THEN '51-64'
             ELSE '65+'
           END;
  END age_group;

  FUNCTION cash_outlier_flag (p_cash IN NUMBER) RETURN CHAR IS
  BEGIN
    IF p_cash > get_param('CASH_OUTLIER_RWF') THEN
      RETURN 'Y';
    END IF;
    RETURN 'N';
  END cash_outlier_flag;

  /* NISR rule (checked against NISR's own "attained": 100 % in 2024-2025):
       B02A 1-2 (none / pre-primary)          -> 1 None
       B02A 3   primary         6+ years done -> 2 Primary,         else 1
       B02A 4   lower secondary 3+ years done -> 3 Lower secondary, else 2
       B02A 5   upper secondary 3+ years done -> 4 Upper secondary, else 3
       B02A 6   university      3+ years done -> 5 University,      else 4   */
  FUNCTION derive_education (p_level IN NUMBER, p_years IN NUMBER) RETURN NUMBER IS
    v_years NUMBER := NVL(p_years, -1);
  BEGIN
    RETURN CASE p_level
             WHEN 1 THEN 1
             WHEN 2 THEN 1
             WHEN 3 THEN CASE WHEN v_years >= 6 THEN 2 ELSE 1 END
             WHEN 4 THEN CASE WHEN v_years >= 3 THEN 3 ELSE 2 END
             WHEN 5 THEN CASE WHEN v_years >= 3 THEN 4 ELSE 3 END
             WHEN 6 THEN CASE WHEN v_years >= 3 THEN 5 ELSE 4 END
             ELSE NULL
           END;
  END derive_education;

END util_pkg;
/

SHOW ERRORS PACKAGE BODY util_pkg

/* ---------------------------------------------------------------------
   TRIGGER 1 (automatic action: fill calculated values)
   Every time a respondent is inserted, or its age / income changes,
   Oracle computes the youth flag, the age group and the income-outlier
   flag from the current business-rule parameters. Nobody can forget it,
   and nobody can set them by hand to a wrong value.
   --------------------------------------------------------------------- */
CREATE OR REPLACE TRIGGER trg_respondent_derive
  BEFORE INSERT OR UPDATE OF age, monthly_cash_rwf, is_youth, age_group, cash_outlier
  ON respondent
  FOR EACH ROW
BEGIN
  :NEW.is_youth     := util_pkg.youth_flag(:NEW.age);
  :NEW.age_group    := util_pkg.age_group(:NEW.age);
  :NEW.cash_outlier := util_pkg.cash_outlier_flag(:NEW.monthly_cash_rwf);
END;
/

-- ---------- verification ----------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('UTIL_PKG', 'TRG_RESPONDENT_DERIVE')
ORDER  BY object_type;

-- quick tests of the functions (expected: Y N 26-30 65+ Y N 2 1 5 4)
SELECT util_pkg.youth_flag(25)                AS youth_25,
       util_pkg.youth_flag(31)                AS youth_31,
       util_pkg.age_group(28)                 AS group_28,
       util_pkg.age_group(70)                 AS group_70,
       util_pkg.cash_outlier_flag(5000000)    AS outlier_5m,
       util_pkg.cash_outlier_flag(80000)      AS outlier_80k,
       util_pkg.derive_education(3, 6)        AS primary_done,
       util_pkg.derive_education(3, 4)        AS primary_not_done,
       util_pkg.derive_education(6, 4)        AS university_done,
       util_pkg.derive_education(6, 1)        AS university_started
FROM   dual;
