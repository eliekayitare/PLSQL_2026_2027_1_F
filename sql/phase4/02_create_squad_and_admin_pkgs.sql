-- =====================================================================
-- Tactical Intelligence System
-- Phase 4 / Task 4.2 : Business procedures (the app's write API)
--
--   TIS_SQUAD_PKG   record_injury, close_injury, record_fitness,
--                   submit_scout_report, refresh_player_status
--   TIS_ADMIN_PKG   set_business_rule (live rule modification)
--
-- Every public procedure starts with tis_security_pkg.authorize(<action>)
-- (Rule 1: ORA-20001, Rule 2: ORA-20002) and then validates its input
-- with clear ORA-20003 messages BEFORE touching a table, so users see a
-- business explanation instead of a raw constraint error.
-- A COACH may only manage players of the club in APP_USERS.team_id.
--
-- TACTICAL_APP gets EXECUTE on these packages only (no table access):
-- the packages are the only way the app can change data.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase4/02_create_squad_and_admin_pkgs.sql
--     SQL> @sql/tests/test_squad_admin_pkgs.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A16
COLUMN object_type FORMAT A13
COLUMN table_name  FORMAT A18
COLUMN grantee     FORMAT A14
COLUMN privilege   FORMAT A10

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase4/phase4_step02_squad_admin_pkgs.txt

-- =====================================================================
-- TIS_SQUAD_PKG
-- =====================================================================
CREATE OR REPLACE PACKAGE tis_squad_pkg AUTHID DEFINER AS

  -- COACH (own club): opens an injury, player becomes INJURED. Returns injury_id.
  FUNCTION record_injury(p_player_id       IN NUMBER,
                         p_injury_type     IN VARCHAR2,
                         p_start_date      IN DATE,
                         p_expected_return IN DATE     DEFAULT NULL,
                         p_notes           IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;

  -- COACH (own club): closes an open injury; the player's status is recomputed.
  PROCEDURE close_injury(p_injury_id IN NUMBER, p_end_date IN DATE);

  -- COACH (own club): fitness score 0-100 (whole number), one per player per day.
  FUNCTION record_fitness(p_player_id       IN NUMBER,
                          p_assessment_date IN DATE,
                          p_fitness_score   IN NUMBER,
                          p_notes           IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;

  -- SCOUT: grade 1-10 (whole number) for a player in a match they played.
  FUNCTION submit_scout_report(p_player_id IN NUMBER,
                               p_match_id  IN NUMBER,
                               p_grade     IN NUMBER,
                               p_comments  IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;

  -- Status from the facts: INJURED (open injury), else SUSPENDED (active
  -- suspension), else AVAILABLE. Also used by the Phase 6 triggers.
  PROCEDURE refresh_player_status(p_player_id IN NUMBER);

END tis_squad_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_squad_pkg AS

  -- ORA-20003 unless the player exists; for a COACH, ORA-20002 unless the
  -- player belongs to the coach's club. Returns the player's club.
  PROCEDURE check_player_scope(p_user_id IN NUMBER, p_player_id IN NUMBER) IS
    v_player_team players.current_team_id%TYPE;
    v_role        app_users.role_code%TYPE;
    v_user_team   app_users.team_id%TYPE;
  BEGIN
    BEGIN
      SELECT current_team_id INTO v_player_team FROM players WHERE player_id = p_player_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        tis_security_pkg.raise_error(20003, 'player ' || NVL(TO_CHAR(p_player_id), 'NULL') || ' does not exist');
    END;
    SELECT role_code, team_id INTO v_role, v_user_team FROM app_users WHERE user_id = p_user_id;
    IF v_role = 'COACH' AND (v_player_team IS NULL OR v_player_team <> v_user_team) THEN
      tis_security_pkg.raise_error(20002, 'player ' || p_player_id || ' is not in the squad of your club');
    END IF;
  END check_player_scope;

  PROCEDURE refresh_player_status(p_player_id IN NUMBER) IS
    v_new players.status%TYPE;
  BEGIN
    SELECT CASE
             WHEN EXISTS (SELECT 1 FROM injuries
                          WHERE player_id = p_player_id AND end_date IS NULL)  THEN 'INJURED'
             WHEN EXISTS (SELECT 1 FROM suspensions
                          WHERE player_id = p_player_id AND status = 'ACTIVE') THEN 'SUSPENDED'
             ELSE 'AVAILABLE'
           END
    INTO   v_new FROM dual;
    UPDATE players
    SET    status = v_new,
           status_changed_at = CASE WHEN status <> v_new THEN SYSTIMESTAMP ELSE status_changed_at END
    WHERE  player_id = p_player_id;
  END refresh_player_status;

  FUNCTION record_injury(p_player_id       IN NUMBER,
                         p_injury_type     IN VARCHAR2,
                         p_start_date      IN DATE,
                         p_expected_return IN DATE     DEFAULT NULL,
                         p_notes           IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    v_user_id NUMBER := tis_security_pkg.authorize('RECORD_INJURY');
    v_id      injuries.injury_id%TYPE;
    v_open    NUMBER;
  BEGIN
    check_player_scope(v_user_id, p_player_id);
    IF TRIM(p_injury_type) IS NULL THEN
      tis_security_pkg.raise_error(20003, 'the injury type is required');
    END IF;
    IF p_start_date IS NULL OR p_start_date > TRUNC(SYSDATE) THEN
      tis_security_pkg.raise_error(20003, 'the start date is required and cannot be in the future');
    END IF;
    IF p_expected_return < p_start_date THEN
      tis_security_pkg.raise_error(20003, 'the expected return cannot be before the start date');
    END IF;
    SELECT COUNT(*) INTO v_open FROM injuries WHERE player_id = p_player_id AND end_date IS NULL;
    IF v_open > 0 THEN
      tis_security_pkg.raise_error(20003, 'player ' || p_player_id || ' already has an open injury; close it first');
    END IF;

    INSERT INTO injuries (player_id, injury_type, start_date, expected_return, notes, recorded_by)
    VALUES (p_player_id, SUBSTR(TRIM(p_injury_type), 1, 60), TRUNC(p_start_date), TRUNC(p_expected_return),
            SUBSTR(p_notes, 1, 500), v_user_id)
    RETURNING injury_id INTO v_id;

    refresh_player_status(p_player_id);
    RETURN v_id;
  END record_injury;

  PROCEDURE close_injury(p_injury_id IN NUMBER, p_end_date IN DATE) IS
    v_user_id NUMBER := tis_security_pkg.authorize('RECORD_INJURY');
    v_player  injuries.player_id%TYPE;
    v_start   injuries.start_date%TYPE;
    v_end     injuries.end_date%TYPE;
  BEGIN
    BEGIN
      SELECT player_id, start_date, end_date INTO v_player, v_start, v_end
      FROM   injuries WHERE injury_id = p_injury_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        tis_security_pkg.raise_error(20003, 'injury ' || NVL(TO_CHAR(p_injury_id), 'NULL') || ' does not exist');
    END;
    check_player_scope(v_user_id, v_player);
    IF v_end IS NOT NULL THEN
      tis_security_pkg.raise_error(20003, 'injury ' || p_injury_id || ' is already closed');
    END IF;
    IF p_end_date IS NULL OR p_end_date < v_start OR p_end_date > TRUNC(SYSDATE) THEN
      tis_security_pkg.raise_error(20003, 'the end date must be between the start date ('
        || TO_CHAR(v_start, 'YYYY-MM-DD') || ') and today');
    END IF;

    UPDATE injuries SET end_date = TRUNC(p_end_date) WHERE injury_id = p_injury_id;
    refresh_player_status(v_player);
  END close_injury;

  FUNCTION record_fitness(p_player_id       IN NUMBER,
                          p_assessment_date IN DATE,
                          p_fitness_score   IN NUMBER,
                          p_notes           IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    v_user_id NUMBER := tis_security_pkg.authorize('RECORD_FITNESS');
    v_id      fitness_assessments.assessment_id%TYPE;
    v_dup     NUMBER;
  BEGIN
    check_player_scope(v_user_id, p_player_id);
    IF p_fitness_score IS NULL OR p_fitness_score NOT BETWEEN 0 AND 100
       OR p_fitness_score <> TRUNC(p_fitness_score) THEN
      tis_security_pkg.raise_error(20003, 'the fitness score must be a whole number from 0 to 100 (got '
        || NVL(TO_CHAR(p_fitness_score), 'NULL') || ')');
    END IF;
    IF p_assessment_date IS NULL OR p_assessment_date > TRUNC(SYSDATE) THEN
      tis_security_pkg.raise_error(20003, 'the assessment date is required and cannot be in the future');
    END IF;
    SELECT COUNT(*) INTO v_dup FROM fitness_assessments
    WHERE  player_id = p_player_id AND assessment_date = TRUNC(p_assessment_date);
    IF v_dup > 0 THEN
      tis_security_pkg.raise_error(20003, 'player ' || p_player_id || ' already has a fitness assessment on '
        || TO_CHAR(p_assessment_date, 'YYYY-MM-DD'));
    END IF;

    INSERT INTO fitness_assessments (player_id, assessment_date, fitness_score, notes, recorded_by)
    VALUES (p_player_id, TRUNC(p_assessment_date), p_fitness_score, SUBSTR(p_notes, 1, 500), v_user_id)
    RETURNING assessment_id INTO v_id;
    RETURN v_id;
  END record_fitness;

  FUNCTION submit_scout_report(p_player_id IN NUMBER,
                               p_match_id  IN NUMBER,
                               p_grade     IN NUMBER,
                               p_comments  IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    v_user_id NUMBER := tis_security_pkg.authorize('SUBMIT_SCOUT_REPORT');
    v_id      scout_reports.report_id%TYPE;
    v_n       NUMBER;
  BEGIN
    check_player_scope(v_user_id, p_player_id);
    IF p_grade IS NULL OR p_grade NOT BETWEEN 1 AND 10 OR p_grade <> TRUNC(p_grade) THEN
      tis_security_pkg.raise_error(20003, 'the grade must be a whole number from 1 to 10 (got '
        || NVL(TO_CHAR(p_grade), 'NULL') || ')');
    END IF;
    IF p_match_id IS NOT NULL THEN
      SELECT COUNT(*) INTO v_n FROM player_appearances
      WHERE  match_id = p_match_id AND player_id = p_player_id;
      IF v_n = 0 THEN
        tis_security_pkg.raise_error(20003, 'player ' || p_player_id || ' did not play in match ' || p_match_id);
      END IF;
    END IF;
    SELECT COUNT(*) INTO v_n FROM scout_reports
    WHERE  scout_id = v_user_id AND player_id = p_player_id
    AND    (match_id = p_match_id OR (match_id IS NULL AND p_match_id IS NULL));
    IF v_n > 0 THEN
      tis_security_pkg.raise_error(20003, 'you already graded player ' || p_player_id
        || CASE WHEN p_match_id IS NOT NULL THEN ' for match ' || p_match_id END);
    END IF;

    INSERT INTO scout_reports (player_id, match_id, scout_id, grade, comments)
    VALUES (p_player_id, p_match_id, v_user_id, p_grade, SUBSTR(p_comments, 1, 1000))
    RETURNING report_id INTO v_id;
    RETURN v_id;
  END submit_scout_report;

END tis_squad_pkg;
/

SHOW ERRORS PACKAGE tis_squad_pkg
SHOW ERRORS PACKAGE BODY tis_squad_pkg

-- =====================================================================
-- TIS_ADMIN_PKG
-- =====================================================================
CREATE OR REPLACE PACKAGE tis_admin_pkg AUTHID DEFINER AS

  -- ADMIN: change a business-rule threshold while the system runs
  -- (requirement 13). The new value must be a whole number inside the
  -- rule's [min_value, max_value]; triggers and procedures read it at
  -- their next call. Returns the previous value.
  FUNCTION set_business_rule(p_rule_code IN VARCHAR2, p_new_value IN NUMBER) RETURN NUMBER;

END tis_admin_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_admin_pkg AS

  FUNCTION set_business_rule(p_rule_code IN VARCHAR2, p_new_value IN NUMBER) RETURN NUMBER IS
    v_user_id NUMBER := tis_security_pkg.authorize('EDIT_BUSINESS_RULES');
    v_old     business_rules.rule_value%TYPE;
    v_min     business_rules.min_value%TYPE;
    v_max     business_rules.max_value%TYPE;
    v_unit    business_rules.unit%TYPE;
  BEGIN
    BEGIN
      SELECT rule_value, min_value, max_value, unit INTO v_old, v_min, v_max, v_unit
      FROM   business_rules WHERE rule_code = UPPER(TRIM(p_rule_code)) FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        tis_security_pkg.raise_error(20003, 'business rule "' || p_rule_code || '" does not exist');
    END;
    IF p_new_value IS NULL OR p_new_value <> TRUNC(p_new_value)
       OR p_new_value NOT BETWEEN v_min AND v_max THEN
      tis_security_pkg.raise_error(20003, UPPER(TRIM(p_rule_code)) || ' must be a whole number from '
        || v_min || ' to ' || v_max || ' ' || v_unit || ' (got ' || NVL(TO_CHAR(p_new_value), 'NULL') || ')');
    END IF;

    UPDATE business_rules
    SET    rule_value = p_new_value, updated_by = v_user_id, updated_at = SYSTIMESTAMP
    WHERE  rule_code = UPPER(TRIM(p_rule_code));
    RETURN v_old;
  END set_business_rule;

END tis_admin_pkg;
/

SHOW ERRORS PACKAGE tis_admin_pkg
SHOW ERRORS PACKAGE BODY tis_admin_pkg

-- =====================================================================
-- The app may EXECUTE these packages - and still has no table access
-- =====================================================================
GRANT EXECUTE ON tis_squad_pkg TO tis_app_role;
GRANT EXECUTE ON tis_admin_pkg TO tis_app_role;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('TIS_SQUAD_PKG', 'TIS_ADMIN_PKG', 'TIS_SECURITY_PKG')
ORDER  BY object_name, object_type;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  grantee = 'TIS_APP_ROLE' ORDER BY table_name, privilege;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_squad_admin_pkgs.sql ===
