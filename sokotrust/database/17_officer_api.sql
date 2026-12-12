-- =====================================================================
-- SokoTrust | 17_officer_api.sql   (run as SOKOTRUST)
-- OFFICER_PKG: the only compliance entry point granted to the web app.
-- COMPLIANCE_PKG also contains internal procedures used by triggers
-- (raise_alert, record_violation) that must never be callable directly by
-- the application account, so it is NOT granted to SOKO_APP.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE PACKAGE officer_pkg AS
  FUNCTION  record_violation(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_type IN VARCHAR2,
                             p_description IN VARCHAR2, p_alert_id IN NUMBER DEFAULT NULL) RETURN NUMBER;
  PROCEDURE confirm_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE dismiss_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE update_alert(p_actor_id IN NUMBER, p_alert_id IN NUMBER, p_status IN VARCHAR2, p_note IN VARCHAR2);
  PROCEDURE suspend_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE reactivate_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2);
  FUNCTION  explain_score(p_actor_id IN NUMBER, p_seller_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION  run_forecast(p_actor_id IN NUMBER) RETURN NUMBER;
  PROCEDURE acknowledge_forecast_warning(p_actor_id IN NUMBER, p_warning_id IN NUMBER, p_note IN VARCHAR2);
  FUNCTION  suspension_rule RETURN VARCHAR2;
END officer_pkg;
/

CREATE OR REPLACE PACKAGE BODY officer_pkg AS
  FUNCTION record_violation(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_type IN VARCHAR2,
                            p_description IN VARCHAR2, p_alert_id IN NUMBER DEFAULT NULL) RETURN NUMBER IS
  BEGIN
    RETURN compliance_pkg.officer_record_violation(p_actor_id, p_seller_id, p_type, p_description, p_alert_id);
  END record_violation;

  PROCEDURE confirm_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    compliance_pkg.confirm_violation(p_actor_id, p_violation_id, p_reason);
  END confirm_violation;

  PROCEDURE dismiss_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    compliance_pkg.dismiss_violation(p_actor_id, p_violation_id, p_reason);
  END dismiss_violation;

  PROCEDURE update_alert(p_actor_id IN NUMBER, p_alert_id IN NUMBER, p_status IN VARCHAR2, p_note IN VARCHAR2) IS
  BEGIN
    compliance_pkg.update_alert(p_actor_id, p_alert_id, p_status, p_note);
  END update_alert;

  PROCEDURE suspend_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    compliance_pkg.suspend_seller(p_actor_id, p_seller_id, p_reason);
  END suspend_seller;

  PROCEDURE reactivate_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    compliance_pkg.reactivate_seller(p_actor_id, p_seller_id, p_reason);
  END reactivate_seller;

  FUNCTION explain_score(p_actor_id IN NUMBER, p_seller_id IN NUMBER) RETURN VARCHAR2 IS
    v_own NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER,COMPLIANCE_OFFICER,RICA_INSPECTOR,RDB_OFFICER,ADMIN', 'EXPLAIN_SCORE');
    IF NOT (security_pkg.has_role(p_actor_id, 'COMPLIANCE_OFFICER') OR security_pkg.has_role(p_actor_id, 'RICA_INSPECTOR')
            OR security_pkg.has_role(p_actor_id, 'RDB_OFFICER') OR security_pkg.has_role(p_actor_id, 'ADMIN')) THEN
      SELECT COUNT(*) INTO v_own FROM sellers WHERE seller_id = p_seller_id AND user_id = p_actor_id;
      IF v_own = 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Sellers can only view their own Trust Score');
      END IF;
    END IF;
    RETURN trust_pkg.explain_score(p_seller_id);
  END explain_score;

  FUNCTION run_forecast(p_actor_id IN NUMBER) RETURN NUMBER IS
  BEGIN
    security_pkg.require(p_actor_id, 'COMPLIANCE_OFFICER,ADMIN', 'RUN_FORECAST');
    RETURN prediction_pkg.run_forecast;
  END run_forecast;

  PROCEDURE acknowledge_forecast_warning(p_actor_id IN NUMBER, p_warning_id IN NUMBER, p_note IN VARCHAR2) IS
  BEGIN
    prediction_pkg.acknowledge_warning(p_actor_id, p_warning_id, p_note);
  END acknowledge_forecast_warning;

  FUNCTION suspension_rule RETURN VARCHAR2 IS
  BEGIN
    RETURN suspension_rules_pkg.rule_version;
  END suspension_rule;
END officer_pkg;
/

PROMPT 17_officer_api.sql completed
