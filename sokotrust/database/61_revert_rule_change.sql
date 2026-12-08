-- =====================================================================
-- SokoTrust | 61_revert_rule_change.sql   (run as SOKOTRUST)
-- Restores Rule 5 threshold 10 and Rule 8 v1 after the live demo.
-- =====================================================================
SET SERVEROUTPUT ON
DECLARE
  v_admin NUMBER;
BEGIN
  SELECT user_id INTO v_admin FROM users WHERE username = 'admin';
  security_pkg.set_config(v_admin, 'SUSPICIOUS_5STAR_THRESHOLD', 10);
  COMMIT;
END;
/

CREATE OR REPLACE PACKAGE BODY suspension_rules_pkg AS
  FUNCTION should_suspend(p_seller_id IN NUMBER) RETURN VARCHAR2 IS
    v_n     NUMBER := util_pkg.cfg('SUSPENSION_VIOLATION_COUNT');
    v_w     NUMBER := util_pkg.cfg('SUSPENSION_WINDOW_DAYS');
    v_t     NUMBER := util_pkg.cfg('SUSPENSION_SCORE_THRESHOLD');
    v_score NUMBER;
    v_since DATE;
    v_max   NUMBER;
  BEGIN
    SELECT current_trust_score INTO v_score FROM sellers WHERE seller_id = p_seller_id;
    SELECT MAX(decided_at) INTO v_since FROM compliance_decisions
     WHERE seller_id = p_seller_id AND decision_type = 'REACTIVATE';

    -- Largest number of violations inside any window of W days
    SELECT NVL(MAX(cnt), 0) INTO v_max
      FROM (SELECT (SELECT COUNT(*) FROM violations v2
                     WHERE v2.seller_id = v1.seller_id
                       AND v2.violation_status <> 'DISMISSED'
                       AND v2.recorded_at > NVL(v_since, DATE '1900-01-01')
                       AND v2.violation_date BETWEEN v1.violation_date - v_w AND v1.violation_date) cnt
              FROM violations v1
             WHERE v1.seller_id = p_seller_id
               AND v1.violation_status <> 'DISMISSED'
               AND v1.recorded_at > NVL(v_since, DATE '1900-01-01'));

    IF v_max >= v_n THEN
      RETURN 'Rule 8: ' || v_max || ' violations within ' || v_w || ' days (limit ' || v_n || ')';
    END IF;
    IF v_score < v_t THEN
      RETURN 'Rule 8: Trust Score ' || v_score || ' is below ' || v_t;
    END IF;
    RETURN NULL;
  END should_suspend;

  FUNCTION rule_version RETURN VARCHAR2 IS
  BEGIN
    RETURN 'v1: suspend when >= ' || util_pkg.cfg('SUSPENSION_VIOLATION_COUNT') || ' violations in '
        || util_pkg.cfg('SUSPENSION_WINDOW_DAYS') || ' days OR Trust Score < '
        || util_pkg.cfg('SUSPENSION_SCORE_THRESHOLD');
  END rule_version;
END suspension_rules_pkg;
/
ALTER PACKAGE suspension_rules_pkg COMPILE BODY;
SELECT suspension_rules_pkg.rule_version FROM dual;
DROP PROCEDURE demo_make_seller;
