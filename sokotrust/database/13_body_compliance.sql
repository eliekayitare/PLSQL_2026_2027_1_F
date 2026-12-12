-- =====================================================================
-- SokoTrust | 13_body_compliance.sql   (run as SOKOTRUST)
-- Bodies: COMPLAINT_PKG (Rules 2,3), REVIEW_PKG (Rule 4), TRUST_PKG,
--         SUSPENSION_RULES_PKG (Rule 8), COMPLIANCE_PKG (Rules 5, 8)
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE PACKAGE BODY complaint_pkg AS

  FUNCTION own_complaint_seller(p_actor_id IN NUMBER, p_complaint_id IN NUMBER) RETURN NUMBER IS
    v_seller NUMBER;
    v_cs     NUMBER;
  BEGIN
    v_seller := seller_pkg.seller_of_user(p_actor_id);
    BEGIN
      SELECT seller_id INTO v_cs FROM complaints WHERE complaint_id = p_complaint_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'Complaint ' || p_complaint_id || ' not found');
    END;
    IF v_cs <> v_seller THEN
      util_pkg.audit_denied('COMPLAINT_CHANGE', 'COMPLAINTS', p_complaint_id, 'Seller ' || v_seller || ' is not the complaint seller');
      RAISE_APPLICATION_ERROR(-20003, 'Complaint ' || p_complaint_id || ' is not addressed to your shop');
    END IF;
    RETURN v_seller;
  END own_complaint_seller;

  FUNCTION file_complaint(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_seller_id IN NUMBER,
                          p_text IN VARCHAR2) RETURN NUMBER IS
    v_customer NUMBER;
    v_owner    NUMBER;
    v_seller   NUMBER := p_seller_id;
    v_id       NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER', 'FILE_COMPLAINT');
    SELECT customer_id INTO v_customer FROM customers WHERE user_id = p_actor_id;
    BEGIN
      SELECT customer_id INTO v_owner FROM orders WHERE order_id = p_order_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' not found');
    END;
    IF v_owner <> v_customer THEN
      RAISE_APPLICATION_ERROR(-20003, 'You can only complain about your own orders');
    END IF;
    IF TRIM(p_text) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20004, 'Complaint text is required');
    END IF;
    IF v_seller IS NULL THEN
      SELECT seller_id INTO v_seller
        FROM (SELECT seller_id FROM order_items WHERE order_id = p_order_id ORDER BY item_seq)
       WHERE ROWNUM = 1;
    END IF;
    INSERT INTO complaints (order_id, customer_id, seller_id, complaint_text, ack_deadline, response_deadline)
    VALUES (p_order_id, v_customer, v_seller, TRIM(p_text), SYSDATE + 1, SYSDATE + 2)  -- real deadlines set by trigger
    RETURNING complaint_id INTO v_id;
    RETURN v_id;
  END file_complaint;

  PROCEDURE acknowledge(p_actor_id IN NUMBER, p_complaint_id IN NUMBER) IS
    v_seller NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'ACK_COMPLAINT');
    v_seller := own_complaint_seller(p_actor_id, p_complaint_id);
    UPDATE complaints
       SET complaint_status = 'ACKNOWLEDGED', acknowledged_at = SYSDATE
     WHERE complaint_id = p_complaint_id AND complaint_status = 'OPEN';
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20020, 'Complaint ' || p_complaint_id || ' is not OPEN');
    END IF;
  END acknowledge;

  PROCEDURE respond(p_actor_id IN NUMBER, p_complaint_id IN NUMBER, p_response IN VARCHAR2) IS
    v_seller NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'RESPOND_COMPLAINT');
    v_seller := own_complaint_seller(p_actor_id, p_complaint_id);
    IF TRIM(p_response) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20020, 'A formal response text is required');
    END IF;
    UPDATE complaints
       SET complaint_status = 'RESPONDED', responded_at = SYSDATE, response_text = TRIM(p_response)
     WHERE complaint_id = p_complaint_id AND complaint_status = 'ACKNOWLEDGED';
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20020, 'Complaint ' || p_complaint_id || ' must be ACKNOWLEDGED before a formal response');
    END IF;
  END respond;

  PROCEDURE close_complaint(p_actor_id IN NUMBER, p_complaint_id IN NUMBER) IS
    v_cust NUMBER;
    v_own  NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER,COMPLIANCE_OFFICER', 'CLOSE_COMPLAINT');
    IF NOT security_pkg.has_role(p_actor_id, 'COMPLIANCE_OFFICER') THEN
      SELECT customer_id INTO v_cust FROM customers WHERE user_id = p_actor_id;
      SELECT COUNT(*) INTO v_own FROM complaints WHERE complaint_id = p_complaint_id AND customer_id = v_cust;
      IF v_own = 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Complaint ' || p_complaint_id || ' is not yours');
      END IF;
    END IF;
    UPDATE complaints SET complaint_status = 'CLOSED'
     WHERE complaint_id = p_complaint_id AND complaint_status = 'RESPONDED';
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20020, 'Only RESPONDED complaints can be closed');
    END IF;
  END close_complaint;

  -- Rule 2: the trigger on COMPLAINTS turns the flag change into an alert
  PROCEDURE check_ack_deadlines IS
  BEGIN
    UPDATE complaints SET ack_alert_raised = 'Y'
     WHERE complaint_status = 'OPEN' AND ack_alert_raised = 'N' AND ack_deadline < SYSDATE;
    COMMIT;
  END check_ack_deadlines;

  -- Rule 3: the trigger on COMPLAINTS turns the flag change into a violation
  PROCEDURE check_response_deadlines IS
  BEGIN
    UPDATE complaints SET resp_violation_raised = 'Y'
     WHERE complaint_status IN ('OPEN','ACKNOWLEDGED') AND resp_violation_raised = 'N'
       AND response_deadline < SYSDATE;
    COMMIT;
  END check_response_deadlines;
END complaint_pkg;
/

CREATE OR REPLACE PACKAGE BODY review_pkg AS

  FUNCTION eligibility(p_customer_id IN NUMBER, p_order_id IN NUMBER) RETURN VARCHAR2 IS
    v_owner  NUMBER;
    v_status orders.order_status%TYPE;
    v_cnt    NUMBER;
  BEGIN
    SELECT customer_id, order_status INTO v_owner, v_status FROM orders WHERE order_id = p_order_id;
    IF v_owner <> p_customer_id THEN RETURN 'Only the customer of this order can review it'; END IF;
    IF v_status <> 'DELIVERED' THEN RETURN 'Order is ' || v_status || ', reviews are allowed only after delivery'; END IF;
    SELECT COUNT(*) INTO v_cnt FROM reviews WHERE order_id = p_order_id;
    IF v_cnt > 0 THEN RETURN 'This order has already been reviewed'; END IF;
    RETURN 'ELIGIBLE';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Order not found';
  END eligibility;

  FUNCTION submit_review(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_score IN NUMBER,
                         p_title IN VARCHAR2, p_comment IN VARCHAR2) RETURN NUMBER IS
    v_customer NUMBER;
    v_elig     VARCHAR2(200);
    v_id       NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER', 'SUBMIT_REVIEW');
    SELECT customer_id INTO v_customer FROM customers WHERE user_id = p_actor_id;
    IF p_score IS NULL OR p_score NOT BETWEEN 1 AND 5 OR p_score <> TRUNC(p_score) THEN
      RAISE_APPLICATION_ERROR(-20040, 'Rule 4: review score must be a whole number from 1 to 5');
    END IF;
    v_elig := eligibility(v_customer, p_order_id);
    IF v_elig <> 'ELIGIBLE' THEN
      util_pkg.audit_denied('SUBMIT_REVIEW', 'REVIEWS', p_order_id, v_elig);
      RAISE_APPLICATION_ERROR(-20040, 'Rule 4: ' || v_elig);
    END IF;
    INSERT INTO reviews (order_id, customer_id, seller_id, review_score, review_title, review_comment)
    VALUES (p_order_id, v_customer,
            (SELECT seller_id FROM order_items WHERE order_id = p_order_id AND item_seq =
               (SELECT MIN(item_seq) FROM order_items WHERE order_id = p_order_id)),
            p_score, p_title, p_comment)
    RETURNING review_id INTO v_id;
    RETURN v_id;
  END submit_review;
END review_pkg;
/

CREATE OR REPLACE PACKAGE BODY trust_pkg AS
  g_rate       NUMBER;
  g_rate_until DATE;

  -- Platform-wide late rate, cached for 5 minutes (used as smoothing prior)
  FUNCTION global_late_rate RETURN NUMBER IS
    v_del  NUMBER;
    v_late NUMBER;
  BEGIN
    IF g_rate IS NULL OR g_rate_until IS NULL OR SYSDATE > g_rate_until THEN
      SELECT COUNT(*), COUNT(CASE WHEN is_late = 'Y' THEN 1 END) INTO v_del, v_late
        FROM orders WHERE order_status = 'DELIVERED';
      g_rate       := CASE WHEN v_del > 0 THEN v_late / v_del ELSE 0 END;
      g_rate_until := SYSDATE + 5 / 1440;
    END IF;
    RETURN g_rate;
  END global_late_rate;

  PROCEDURE recalculate(p_seller_id IN NUMBER, p_event IN VARCHAR2) IS
    v_k        NUMBER := util_pkg.cfg('TS_SMOOTH_K');
    v_del      NUMBER; v_late NUMBER; v_rate NUMBER; v_late_pen NUMBER;
    v_c        NUMBER; v_ack_miss NUMBER; v_resp_miss NUMBER; v_comp_pen NUMBER;
    v_susp     NUMBER; v_rev_pen NUMBER;
    v_viol     NUMBER; v_viol_pen NUMBER;
    v_score    NUMBER; v_old NUMBER;
    v_score_id NUMBER;
    v_thr      NUMBER := util_pkg.cfg('SUSPENSION_SCORE_THRESHOLD');
    v_alert    NUMBER;
    v_susp_now VARCHAR2(1);
  BEGIN
    -- (1) Late deliveries (Rule 7), smoothed towards the platform average
    SELECT COUNT(DISTINCT o.order_id),
           COUNT(DISTINCT CASE WHEN o.is_late = 'Y' THEN o.order_id END)
      INTO v_del, v_late
      FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
     WHERE oi.seller_id = p_seller_id AND o.order_status = 'DELIVERED';
    v_rate := CASE WHEN v_del + v_k > 0 THEN (v_late + v_k * global_late_rate) / (v_del + v_k) ELSE 0 END;
    v_late_pen := ROUND(util_pkg.cfg('TS_W_LATE') * v_rate, 2);

    -- (2) Complaint handling (Rules 2 and 3)
    SELECT COUNT(*),
           NVL(SUM(CASE WHEN acknowledged_at > ack_deadline
                          OR (acknowledged_at IS NULL AND SYSDATE > ack_deadline) THEN 1 ELSE 0 END), 0),
           NVL(SUM(CASE WHEN responded_at > response_deadline
                          OR (responded_at IS NULL AND SYSDATE > response_deadline) THEN 1 ELSE 0 END), 0)
      INTO v_c, v_ack_miss, v_resp_miss
      FROM complaints WHERE seller_id = p_seller_id;
    v_comp_pen := CASE WHEN v_c + v_k > 0
                       THEN ROUND((util_pkg.cfg('TS_W_ACK') * v_ack_miss + util_pkg.cfg('TS_W_RESP') * v_resp_miss)
                                  / (v_c + v_k), 2)
                       ELSE 0 END;

    -- (3) Suspicious reviews (Rule 5)
    SELECT COUNT(*) INTO v_susp FROM suspicious_review_flags WHERE seller_id = p_seller_id;
    v_rev_pen := LEAST(util_pkg.cfg('TS_CAP_SUSP'), v_susp * util_pkg.cfg('TS_PEN_SUSP_DAY'));

    -- (4) Violations that are not dismissed
    SELECT COUNT(*) INTO v_viol FROM violations
     WHERE seller_id = p_seller_id AND violation_status IN ('OPEN','CONFIRMED');
    v_viol_pen := LEAST(util_pkg.cfg('TS_CAP_VIOL'), v_viol * util_pkg.cfg('TS_PEN_VIOL'));

    v_score := GREATEST(0, ROUND(100 - v_late_pen - v_comp_pen - v_rev_pen - v_viol_pen, 2));

    SELECT current_trust_score INTO v_old FROM sellers WHERE seller_id = p_seller_id;

    INSERT INTO trust_scores (seller_id, score_value, delivered_orders, late_orders, late_rate_smoothed, late_penalty,
                              complaints_total, ack_missed, resp_missed, complaint_penalty,
                              suspicious_days, review_penalty, active_violations, violation_penalty, trigger_event)
    VALUES (p_seller_id, v_score, v_del, v_late, ROUND(v_rate, 4), v_late_pen,
            v_c, v_ack_miss, v_resp_miss, v_comp_pen, v_susp, v_rev_pen, v_viol, v_viol_pen,
            SUBSTR(NVL(p_event, 'RECALCULATION'), 1, 60))
    RETURNING score_id INTO v_score_id;

    UPDATE sellers SET current_trust_score = v_score WHERE seller_id = p_seller_id;

    IF v_score < v_thr AND v_old >= v_thr THEN
      v_alert := compliance_pkg.raise_alert(p_seller_id, 'LOW_TRUST_SCORE', 'TRUST_SCORES', v_score_id,
                   'Trust Score fell from ' || v_old || ' to ' || v_score || ' (threshold ' || v_thr || ')', 'HIGH');
    END IF;

    -- (5) Rule 8 check after every recalculation
    v_susp_now := compliance_pkg.evaluate_suspension(p_seller_id);
  END recalculate;

  PROCEDURE recalculate_all(p_event IN VARCHAR2) IS
  BEGIN
    g_rate := NULL;
    FOR s IN (SELECT seller_id FROM sellers ORDER BY seller_id) LOOP
      recalculate(s.seller_id, p_event);
    END LOOP;
  END recalculate_all;

  FUNCTION current_score(p_seller_id IN NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT current_trust_score INTO v FROM sellers WHERE seller_id = p_seller_id;
    RETURN v;
  END current_score;

  FUNCTION explain_score(p_seller_id IN NUMBER) RETURN VARCHAR2 IS
    t trust_scores%ROWTYPE;
  BEGIN
    SELECT * INTO t FROM (SELECT * FROM trust_scores WHERE seller_id = p_seller_id ORDER BY score_id DESC)
     WHERE ROWNUM = 1;
    RETURN 'Score ' || t.score_value || ' = 100'
        || ' - late deliveries ' || t.late_penalty || ' (' || t.late_orders || ' of ' || t.delivered_orders
        || ' delivered orders late, smoothed rate ' || t.late_rate_smoothed || ')'
        || ' - complaint handling ' || t.complaint_penalty || ' (' || t.ack_missed || ' late acknowledgements, '
        || t.resp_missed || ' late responses, ' || t.complaints_total || ' complaints)'
        || ' - suspicious reviews ' || t.review_penalty || ' (' || t.suspicious_days || ' flagged day(s))'
        || ' - violations ' || t.violation_penalty || ' (' || t.active_violations || ' open/confirmed)'
        || '. Calculated ' || TO_CHAR(t.calculated_at, 'YYYY-MM-DD HH24:MI') || ' after ' || t.trigger_event || '.';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'No Trust Score has been calculated for seller ' || p_seller_id;
  END explain_score;
END trust_pkg;
/

-- ---------------------------------------------------------------------
-- Rule 8 v1: >= N violations within W days (counted since the last
-- reactivation) OR Trust Score below T. N, W, T come from SYSTEM_CONFIG.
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

CREATE OR REPLACE PACKAGE BODY compliance_pkg AS

  FUNCTION raise_alert(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                       p_related_id IN NUMBER, p_message IN VARCHAR2,
                       p_severity IN VARCHAR2 DEFAULT 'MEDIUM', p_when IN DATE DEFAULT NULL) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    INSERT INTO compliance_alerts (seller_id, alert_type, related_table, related_id, message, severity, raised_at)
    VALUES (p_seller_id, p_type, p_table, p_related_id, SUBSTR(p_message, 1, 500), p_severity, NVL(p_when, SYSDATE))
    RETURNING alert_id INTO v_id;
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN   -- idempotent: the alert already exists
      SELECT MAX(alert_id) INTO v_id FROM compliance_alerts
       WHERE seller_id = p_seller_id AND alert_type = p_type
         AND related_table = p_table AND related_id = p_related_id;
      RETURN v_id;
  END raise_alert;

  FUNCTION record_violation(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                            p_related_id IN NUMBER, p_description IN VARCHAR2,
                            p_when IN DATE DEFAULT NULL) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    INSERT INTO violations (seller_id, violation_type, related_table, related_id, violation_date, description)
    VALUES (p_seller_id, p_type, p_table, p_related_id, NVL(p_when, SYSDATE), SUBSTR(p_description, 1, 500))
    RETURNING violation_id INTO v_id;
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      SELECT MAX(violation_id) INTO v_id FROM violations
       WHERE seller_id = p_seller_id AND violation_type = p_type
         AND related_table = p_table AND related_id = p_related_id;
      RETURN v_id;
  END record_violation;

  PROCEDURE add_decision(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_actor_id IN NUMBER,
                         p_reason IN VARCHAR2, p_alert_id IN NUMBER DEFAULT NULL,
                         p_violation_id IN NUMBER DEFAULT NULL) IS
  BEGIN
    INSERT INTO compliance_decisions (seller_id, decision_type, alert_id, violation_id, decided_by, reason)
    VALUES (p_seller_id, p_type, p_alert_id, p_violation_id, p_actor_id, SUBSTR(p_reason, 1, 500));
  END add_decision;

  FUNCTION officer_record_violation(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_type IN VARCHAR2,
                                    p_description IN VARCHAR2, p_alert_id IN NUMBER DEFAULT NULL) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'COMPLIANCE_OFFICER', 'RECORD_VIOLATION');
    v_id := record_violation(p_seller_id, UPPER(p_type),
                             CASE WHEN p_alert_id IS NOT NULL THEN 'COMPLIANCE_ALERTS' END,
                             p_alert_id, p_description);
    UPDATE violations SET violation_status = 'CONFIRMED' WHERE violation_id = v_id AND violation_status = 'OPEN';
    add_decision(p_seller_id, 'CONFIRM_VIOLATION', p_actor_id, p_description, p_alert_id, v_id);
    RETURN v_id;
  END officer_record_violation;

  PROCEDURE set_violation_status(p_actor_id IN NUMBER, p_violation_id IN NUMBER,
                                 p_status IN VARCHAR2, p_reason IN VARCHAR2, p_decision IN VARCHAR2) IS
    v_seller NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'COMPLIANCE_OFFICER', p_decision);
    IF TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20004, 'A reason is required for every compliance decision');
    END IF;
    UPDATE violations SET violation_status = p_status
     WHERE violation_id = p_violation_id
    RETURNING seller_id INTO v_seller;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Violation ' || p_violation_id || ' not found');
    END IF;
    add_decision(v_seller, p_decision, p_actor_id, p_reason, NULL, p_violation_id);
  END set_violation_status;

  PROCEDURE confirm_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    set_violation_status(p_actor_id, p_violation_id, 'CONFIRMED', p_reason, 'CONFIRM_VIOLATION');
  END confirm_violation;

  PROCEDURE dismiss_violation(p_actor_id IN NUMBER, p_violation_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    set_violation_status(p_actor_id, p_violation_id, 'DISMISSED', p_reason, 'DISMISS_VIOLATION');
  END dismiss_violation;

  PROCEDURE update_alert(p_actor_id IN NUMBER, p_alert_id IN NUMBER, p_status IN VARCHAR2, p_note IN VARCHAR2) IS
    v_seller NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'COMPLIANCE_OFFICER', 'UPDATE_ALERT');
    UPDATE compliance_alerts
       SET alert_status    = UPPER(p_status),
           resolved_by     = CASE WHEN UPPER(p_status) = 'RESOLVED' THEN p_actor_id END,
           resolved_at     = CASE WHEN UPPER(p_status) = 'RESOLVED' THEN SYSDATE END,
           resolution_note = p_note
     WHERE alert_id = p_alert_id
    RETURNING seller_id INTO v_seller;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Alert ' || p_alert_id || ' not found');
    END IF;
    IF UPPER(p_status) = 'RESOLVED' THEN
      add_decision(v_seller, 'RESOLVE_ALERT', p_actor_id, NVL(p_note, 'Resolved'), p_alert_id);
    END IF;
  END update_alert;

  PROCEDURE do_suspend(p_seller_id IN NUMBER, p_decision IN VARCHAR2, p_actor_id IN NUMBER, p_reason IN VARCHAR2) IS
    v_dec NUMBER;
    v_alert NUMBER;
  BEGIN
    INSERT INTO compliance_decisions (seller_id, decision_type, decided_by, reason)
    VALUES (p_seller_id, p_decision, p_actor_id, SUBSTR(p_reason, 1, 500))
    RETURNING decision_id INTO v_dec;
    UPDATE sellers
       SET seller_status = 'SUSPENDED', status_reason = SUBSTR(p_reason, 1, 400), status_changed_at = SYSDATE
     WHERE seller_id = p_seller_id;
    IF p_decision = 'AUTO_SUSPEND' THEN
      v_alert := raise_alert(p_seller_id, 'AUTO_SUSPENSION', 'COMPLIANCE_DECISIONS', v_dec, p_reason, 'CRITICAL');
    END IF;
  END do_suspend;

  PROCEDURE suspend_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2) IS
    v_status sellers.seller_status%TYPE;
  BEGIN
    security_pkg.require(p_actor_id, 'COMPLIANCE_OFFICER', 'SUSPEND_SELLER');
    IF TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20004, 'A suspension reason is required');
    END IF;
    SELECT seller_status INTO v_status FROM sellers WHERE seller_id = p_seller_id;
    IF v_status = 'SUSPENDED' THEN
      RAISE_APPLICATION_ERROR(-20080, 'Seller ' || p_seller_id || ' is already suspended');
    END IF;
    do_suspend(p_seller_id, 'SUSPEND', p_actor_id, p_reason);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'Seller ' || p_seller_id || ' not found');
  END suspend_seller;

  PROCEDURE reactivate_seller(p_actor_id IN NUMBER, p_seller_id IN NUMBER, p_reason IN VARCHAR2) IS
    v_status sellers.seller_status%TYPE;
    v_score  NUMBER;
    v_thr    NUMBER := util_pkg.cfg('SUSPENSION_SCORE_THRESHOLD');
    -- Local user-defined exceptions: the checks below name the problem,
    -- and the handler at the end turns each one into its Rule 8 message.
    e_not_suspended  EXCEPTION;
    e_score_too_low  EXCEPTION;
  BEGIN
    security_pkg.require(p_actor_id, 'COMPLIANCE_OFFICER', 'REACTIVATE_SELLER');
    IF TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20004, 'A reactivation reason is required');
    END IF;
    SELECT seller_status, current_trust_score INTO v_status, v_score FROM sellers WHERE seller_id = p_seller_id;
    IF v_status <> 'SUSPENDED' THEN
      RAISE e_not_suspended;
    END IF;
    IF v_score < v_thr THEN
      RAISE e_score_too_low;
    END IF;
    add_decision(p_seller_id, 'REACTIVATE', p_actor_id, p_reason);
    UPDATE sellers
       SET seller_status = CASE WHEN seller_pkg.licence_ok(seller_id, rdb_reg_number) = 'Y' THEN 'ACTIVE' ELSE 'PENDING' END,
           status_reason = 'Reactivated: ' || SUBSTR(p_reason, 1, 380),
           status_changed_at = SYSDATE
     WHERE seller_id = p_seller_id;
    seller_pkg.sync_seller(p_seller_id);   -- refines PENDING/BLOCKED and account status
  EXCEPTION
    WHEN e_not_suspended THEN
      RAISE_APPLICATION_ERROR(-20080, 'Seller ' || p_seller_id || ' is not suspended');
    WHEN e_score_too_low THEN
      RAISE_APPLICATION_ERROR(-20080, 'Rule 8: Trust Score ' || v_score || ' is below ' || v_thr
                                       || '. Resolve or dismiss violations before reactivation.');
    WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'Seller ' || p_seller_id || ' not found');
  END reactivate_seller;

  FUNCTION evaluate_suspension(p_seller_id IN NUMBER) RETURN VARCHAR2 IS
    v_status sellers.seller_status%TYPE;
    v_reason VARCHAR2(400);
  BEGIN
    SELECT seller_status INTO v_status FROM sellers WHERE seller_id = p_seller_id;
    IF v_status = 'SUSPENDED' THEN
      RETURN 'N';
    END IF;
    v_reason := suspension_rules_pkg.should_suspend(p_seller_id);
    IF v_reason IS NULL THEN
      RETURN 'N';
    END IF;
    do_suspend(p_seller_id, 'AUTO_SUSPEND', NULL, v_reason);
    RETURN 'Y';
  END evaluate_suspension;

  -- Nightly job (SOKO_SUSPENSION_CHECK_JOB). One seller that a business
  -- rule refuses must not stop the check for all the others: its partial
  -- work is rolled back to the savepoint, the refusal is written to the
  -- audit log (outcome DENIED), and the loop continues. Any other error
  -- is unexpected and still stops the job.
  PROCEDURE evaluate_all_suspensions IS
    v         VARCHAR2(1);
    v_done    PLS_INTEGER := 0;
    v_skipped PLS_INTEGER := 0;
  BEGIN
    FOR s IN (SELECT seller_id FROM sellers WHERE seller_status <> 'SUSPENDED') LOOP
      SAVEPOINT before_seller;
      BEGIN
        v := evaluate_suspension(s.seller_id);
        IF v = 'Y' THEN
          v_done := v_done + 1;
        END IF;
      EXCEPTION
        WHEN err_pkg.e_not_found OR err_pkg.e_rule8_suspension OR err_pkg.e_immutable_history
             OR NO_DATA_FOUND THEN
          ROLLBACK TO before_seller;
          v_skipped := v_skipped + 1;
          util_pkg.audit_denied('AUTO_SUSPEND', 'SELLERS', s.seller_id, SQLERRM);
      END;
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Suspension check: ' || v_done || ' suspended, ' || v_skipped || ' skipped');
  END evaluate_all_suspensions;

  -- Rule 5: more than N five-star reviews for one seller on one day
  PROCEDURE check_suspicious_reviews(p_seller_id IN NUMBER, p_day IN DATE) IS
    v_thr   NUMBER := util_pkg.cfg('SUSPICIOUS_5STAR_THRESHOLD');
    v_day   DATE   := TRUNC(p_day);
    v_cnt   NUMBER;
    v_flag  NUMBER;
    v_new   BOOLEAN := FALSE;
    v_alert NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM reviews
     WHERE seller_id = p_seller_id AND review_score = 5
       AND review_date >= v_day AND review_date < v_day + 1;
    IF v_cnt <= v_thr THEN
      RETURN;
    END IF;
    BEGIN
      SELECT flag_id INTO v_flag FROM suspicious_review_flags WHERE seller_id = p_seller_id AND review_day = v_day;
      UPDATE suspicious_review_flags SET five_star_count = v_cnt, threshold_used = v_thr WHERE flag_id = v_flag;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        INSERT INTO suspicious_review_flags (seller_id, review_day, five_star_count, threshold_used)
        VALUES (p_seller_id, v_day, v_cnt, v_thr)
        RETURNING flag_id INTO v_flag;
        v_new := TRUE;
    END;
    UPDATE reviews SET is_suspicious = 'Y'
     WHERE seller_id = p_seller_id AND review_score = 5 AND is_suspicious = 'N'
       AND review_date >= v_day AND review_date < v_day + 1;
    IF v_new THEN
      v_alert := raise_alert(p_seller_id, 'SUSPICIOUS_REVIEWS', 'SUSPICIOUS_REVIEW_FLAGS', v_flag,
                   v_cnt || ' five-star reviews on ' || TO_CHAR(v_day, 'YYYY-MM-DD') || ' (limit ' || v_thr || ')', 'HIGH');
      util_pkg.evidence(p_seller_id, 'SUSPICIOUS_REVIEWS', 'SUSPICIOUS_REVIEW_FLAGS', v_flag,
                        v_cnt || ' five-star reviews on ' || TO_CHAR(v_day, 'YYYY-MM-DD') || ' exceeded the limit of ' || v_thr);
      IF NOT ctx_pkg.is_import THEN
        trust_pkg.recalculate(p_seller_id, 'SUSPICIOUS_REVIEWS_FLAGGED');
      END IF;
    END IF;
  END check_suspicious_reviews;

  PROCEDURE detect_all_suspicious_reviews IS
    v_thr NUMBER := util_pkg.cfg('SUSPICIOUS_5STAR_THRESHOLD');
  BEGIN
    FOR r IN (SELECT seller_id, TRUNC(review_date) d
                FROM reviews WHERE review_score = 5
               GROUP BY seller_id, TRUNC(review_date)
              HAVING COUNT(*) > v_thr) LOOP
      check_suspicious_reviews(r.seller_id, r.d);
    END LOOP;
  END detect_all_suspicious_reviews;
END compliance_pkg;
/

PROMPT 13_body_compliance.sql completed
