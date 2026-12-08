-- =====================================================================
-- SokoTrust | 60_live_rule_change.sql   (run as SOKOTRUST, step by step)
-- Section 14 demonstration: changing business rules while the system runs.
--
--  PART A  configuration change (no code change)
--          Rule 5 threshold: "more than 10" -> "more than 5" five-star
--          reviews per seller per day.
--  PART B  code change + recompilation
--          Rule 8 v2: ANY violation of severity CRITICAL (e.g. selling
--          without a licence) suspends the seller immediately, in addition
--          to the v1 conditions (3 violations / 90 days, score < 40).
-- Run each block separately in SQL Developer and show the output.
-- Undo everything with 61_revert_rule_change.sql.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ---------- helper: create a verified seller with one product -----------
CREATE OR REPLACE PROCEDURE demo_make_seller(p_tag IN VARCHAR2, p_user OUT NUMBER, p_seller OUT NUMBER,
                                             p_product OUT NUMBER) IS
  v_rdb  NUMBER; v_lic NUMBER; v_n NUMBER;
BEGIN
  SELECT user_id INTO v_rdb FROM users WHERE username = 'rdb_officer';
  SELECT COUNT(*) + 1 INTO v_n FROM sellers WHERE rdb_reg_number LIKE '3%';
  p_user   := security_pkg.register_user('demo_' || p_tag || v_n, 'Demo#2026', 'Demo ' || p_tag,
                                         'demo_' || p_tag || v_n || '@demo.rw', NULL, 'SELLER');
  p_seller := seller_pkg.register_seller(p_user, 'Live Demo ' || p_tag || ' ' || v_n, '3' || LPAD(v_n, 8, '0'), 1);
  v_lic    := seller_pkg.submit_licence(p_user, 'LIVE-' || p_tag || '-' || v_n, TRUNC(SYSDATE) - 5, TRUNC(SYSDATE) + 365);
  seller_pkg.verify_licence(v_rdb, v_lic, 'Live demo');
  p_product := order_pkg.add_product(p_user, 'Demo product ' || p_tag, 'demo', 1000, 1000);
  COMMIT;
END;
/

-- =====================================================================
-- PART A - Rule 5 threshold from 10 to 5 (configuration only)
-- =====================================================================
PROMPT A1. Current Rule 5 threshold
SELECT config_key, config_value, description FROM system_config WHERE config_key = 'SUSPICIOUS_5STAR_THRESHOLD';

PROMPT A2. BEFORE: a seller receives 6 five-star reviews today
DECLARE
  u NUMBER; s NUMBER; p NUMBER; o NUMBER; r NUMBER; c NUMBER; f NUMBER;
BEGIN
  demo_make_seller('RULE5', u, s, p);
  SELECT user_id INTO c FROM users WHERE username = 'consumer1';
  FOR i IN 1 .. 6 LOOP
    o := order_pkg.place_order(c, p, 1);
    r := payment_pkg.make_payment(c, o, 'MTN_MOMO', 1000);
    order_pkg.approve_order(u, o); order_pkg.ship_order(u, o); order_pkg.deliver_order(c, o);
    r := review_pkg.submit_review(c, o, 5, 'Great', 'Review ' || i);
  END LOOP;
  COMMIT;
  SELECT COUNT(*) INTO f FROM suspicious_review_flags WHERE seller_id = s;
  DBMS_OUTPUT.PUT_LINE('Seller ' || s || ': 6 five-star reviews today, flags under threshold 10 = ' || f);
END;
/
PROMPT A3. Administrator changes the threshold (validated range + audited)
DECLARE
  v_admin NUMBER;
BEGIN
  SELECT user_id INTO v_admin FROM users WHERE username = 'admin';
  security_pkg.set_config(v_admin, 'SUSPICIOUS_5STAR_THRESHOLD', 5);
  COMMIT;
END;
/
SELECT action, record_id, old_value, new_value, action_ts FROM audit_logs
 WHERE table_name = 'SYSTEM_CONFIG' ORDER BY audit_id DESC FETCH FIRST 2 ROWS ONLY;

PROMPT A4. AFTER: re-evaluate the same seller/day under the new threshold
DECLARE
  s NUMBER;
BEGIN
  SELECT MAX(seller_id) INTO s FROM sellers WHERE business_name LIKE 'Live Demo RULE5%';
  compliance_pkg.check_suspicious_reviews(s, TRUNC(SYSDATE));
  COMMIT;
END;
/
SELECT f.seller_id, f.review_day, f.five_star_count, f.threshold_used, a.alert_type, a.message
  FROM suspicious_review_flags f
  JOIN compliance_alerts a ON a.related_table = 'SUSPICIOUS_REVIEW_FLAGS' AND a.related_id = f.flag_id
 WHERE f.seller_id = (SELECT MAX(seller_id) FROM sellers WHERE business_name LIKE 'Live Demo RULE5%');

-- =====================================================================
-- PART B - Rule 8 v2 (code change + recompile)
-- =====================================================================
PROMPT B1. Current rule version
SELECT suspension_rules_pkg.rule_version FROM dual;

PROMPT B2. BEFORE: seller A gets ONE critical violation (UNLICENSED_SELLING) -> not suspended under v1
DECLARE
  u NUMBER; s NUMBER; p NUMBER; v NUMBER; co NUMBER;
BEGIN
  demo_make_seller('RULE8A', u, s, p);
  SELECT user_id INTO co FROM users WHERE username = 'compliance';
  v := officer_pkg.record_violation(co, s, 'UNLICENSED_SELLING', 'Sold through a second unlicensed shop (demo)');
  COMMIT;
END;
/
SELECT seller_id, business_name, seller_status, current_trust_score, status_reason
  FROM sellers WHERE business_name LIKE 'Live Demo RULE8A%';

PROMPT B3. Deploy Rule 8 v2: only this small package body changes
CREATE OR REPLACE PACKAGE BODY suspension_rules_pkg AS
  FUNCTION should_suspend(p_seller_id IN NUMBER) RETURN VARCHAR2 IS
    v_n     NUMBER := util_pkg.cfg('SUSPENSION_VIOLATION_COUNT');
    v_w     NUMBER := util_pkg.cfg('SUSPENSION_WINDOW_DAYS');
    v_t     NUMBER := util_pkg.cfg('SUSPENSION_SCORE_THRESHOLD');
    v_score NUMBER;
    v_since DATE;
    v_max   NUMBER;
    v_crit  NUMBER;
  BEGIN
    SELECT current_trust_score INTO v_score FROM sellers WHERE seller_id = p_seller_id;
    SELECT MAX(decided_at) INTO v_since FROM compliance_decisions
     WHERE seller_id = p_seller_id AND decision_type = 'REACTIVATE';

    -- NEW in v2: one CRITICAL violation is enough
    SELECT COUNT(*) INTO v_crit
      FROM violations v JOIN violation_types t ON t.violation_type = v.violation_type
     WHERE v.seller_id = p_seller_id AND t.severity = 'CRITICAL'
       AND v.violation_status <> 'DISMISSED'
       AND v.recorded_at > NVL(v_since, DATE '1900-01-01');
    IF v_crit > 0 THEN
      RETURN 'Rule 8 v2: ' || v_crit || ' CRITICAL violation(s) - immediate suspension';
    END IF;

    -- unchanged v1 conditions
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
    RETURN 'v2: suspend on any CRITICAL violation, OR >= ' || util_pkg.cfg('SUSPENSION_VIOLATION_COUNT')
        || ' violations in ' || util_pkg.cfg('SUSPENSION_WINDOW_DAYS') || ' days OR Trust Score < '
        || util_pkg.cfg('SUSPENSION_SCORE_THRESHOLD');
  END rule_version;
END suspension_rules_pkg;
/
ALTER PACKAGE suspension_rules_pkg COMPILE BODY;
SELECT object_name, object_type, status, last_ddl_time FROM user_objects WHERE object_name = 'SUSPENSION_RULES_PKG';
-- Dependent packages stay VALID because only the BODY changed (the spec is untouched)
SELECT object_name, object_type, status FROM user_objects WHERE object_name IN ('COMPLIANCE_PKG','TRUST_PKG','OFFICER_PKG');

PROMPT B4. New rule version
SELECT suspension_rules_pkg.rule_version FROM dual;

PROMPT B5. AFTER: seller B gets the same single critical violation -> suspended immediately
DECLARE
  u NUMBER; s NUMBER; p NUMBER; v NUMBER; co NUMBER;
BEGIN
  demo_make_seller('RULE8B', u, s, p);
  SELECT user_id INTO co FROM users WHERE username = 'compliance';
  v := officer_pkg.record_violation(co, s, 'UNLICENSED_SELLING', 'Sold through a second unlicensed shop (demo)');
  COMMIT;
END;
/
PROMPT B6. Side by side (A = before the change, B = after)
SELECT business_name, seller_status, current_trust_score, status_reason
  FROM sellers WHERE business_name LIKE 'Live Demo RULE8%' ORDER BY seller_id;

PROMPT B7. The nightly job applies v2 to existing sellers too (seller A)
EXEC compliance_pkg.evaluate_all_suspensions;
SELECT business_name, seller_status, status_reason FROM sellers WHERE business_name LIKE 'Live Demo RULE8%' ORDER BY seller_id;

PROMPT B8. Direct SQL is still protected under v2 (expect ORA-20080)
UPDATE sellers SET seller_status = 'ACTIVE' WHERE business_name LIKE 'Live Demo RULE8B%';
ROLLBACK;
