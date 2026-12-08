-- =====================================================================
-- SokoTrust | 21_audit_triggers.sql   (run as SOKOTRUST)
-- Generic AFTER ROW audit triggers: who (application user from the
-- context + database user), what, which table/record, old value, new value,
-- when, and the compliance decision where relevant. Skipped only during
-- the bulk import, which writes one summary row per entity instead.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE TRIGGER trg_aud_users
AFTER INSERT OR UPDATE OR DELETE ON users
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('username='||:OLD.username||'; status='||:OLD.account_status||'; failed_logins='||:OLD.failed_logins, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('username='||:NEW.username||'; status='||:NEW.account_status||'; failed_logins='||:NEW.failed_logins, 1, 4000); END IF;
    util_pkg.audit(v_action, 'USERS', TO_CHAR(NVL(:NEW.user_id,:OLD.user_id)), v_old, v_new, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_user_roles
AFTER INSERT OR UPDATE OR DELETE ON user_roles
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('user='||:OLD.user_id||'; role='||:OLD.role_id||'; by='||:OLD.assigned_by, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('user='||:NEW.user_id||'; role='||:NEW.role_id||'; by='||:NEW.assigned_by, 1, 4000); END IF;
    util_pkg.audit(v_action, 'USER_ROLES', NVL(:NEW.user_id,:OLD.user_id)||':'||NVL(:NEW.role_id,:OLD.role_id), v_old, v_new, 'Role assignment');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_sellers
AFTER INSERT OR UPDATE OR DELETE ON sellers
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('status='||:OLD.seller_status||'; score='||:OLD.current_trust_score||'; reason='||:OLD.status_reason, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('status='||:NEW.seller_status||'; score='||:NEW.current_trust_score||'; reason='||:NEW.status_reason, 1, 4000); END IF;
    util_pkg.audit(v_action, 'SELLERS', TO_CHAR(NVL(:NEW.seller_id,:OLD.seller_id)), v_old, v_new, CASE WHEN :NEW.seller_status <> :OLD.seller_status THEN :NEW.status_reason END);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_seller_licences
AFTER INSERT OR UPDATE OR DELETE ON seller_licences
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('seller='||:OLD.seller_id||'; licence='||:OLD.licence_number||'; status='||:OLD.licence_status||'; expiry='||TO_CHAR(:OLD.expiry_date,'YYYY-MM-DD')||'; officer='||:OLD.verified_by, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('seller='||:NEW.seller_id||'; licence='||:NEW.licence_number||'; status='||:NEW.licence_status||'; expiry='||TO_CHAR(:NEW.expiry_date,'YYYY-MM-DD')||'; officer='||:NEW.verified_by, 1, 4000); END IF;
    util_pkg.audit(v_action, 'SELLER_LICENCES', TO_CHAR(NVL(:NEW.licence_id,:OLD.licence_id)), v_old, v_new, CASE WHEN UPDATING AND :NEW.licence_status <> :OLD.licence_status THEN 'RDB decision: '||:NEW.licence_status||' '||:NEW.decision_note END);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_products
AFTER INSERT OR UPDATE OR DELETE ON products
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('seller='||:OLD.seller_id||'; price='||:OLD.unit_price_rwf||'; stock='||:OLD.stock_qty||'; visible='||:OLD.is_visible||'; hidden_reason='||:OLD.hidden_reason, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('seller='||:NEW.seller_id||'; price='||:NEW.unit_price_rwf||'; stock='||:NEW.stock_qty||'; visible='||:NEW.is_visible||'; hidden_reason='||:NEW.hidden_reason, 1, 4000); END IF;
    util_pkg.audit(v_action, 'PRODUCTS', TO_CHAR(NVL(:NEW.product_id,:OLD.product_id)), v_old, v_new, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_orders
AFTER INSERT OR UPDATE OR DELETE ON orders
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('status='||:OLD.order_status||'; total='||:OLD.order_total_rwf||'; late='||:OLD.is_late||'; late_days='||:OLD.late_days, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('status='||:NEW.order_status||'; total='||:NEW.order_total_rwf||'; late='||:NEW.is_late||'; late_days='||:NEW.late_days, 1, 4000); END IF;
    util_pkg.audit(v_action, 'ORDERS', TO_CHAR(NVL(:NEW.order_id,:OLD.order_id)), v_old, v_new, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_payments
AFTER INSERT OR UPDATE OR DELETE ON payments
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('order='||:OLD.order_id||'; method='||:OLD.payment_method||'; amount='||:OLD.amount_rwf||'; status='||:OLD.payment_status, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('order='||:NEW.order_id||'; method='||:NEW.payment_method||'; amount='||:NEW.amount_rwf||'; status='||:NEW.payment_status, 1, 4000); END IF;
    util_pkg.audit(v_action, 'PAYMENTS', TO_CHAR(NVL(:NEW.payment_id,:OLD.payment_id)), v_old, v_new, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_refunds
AFTER INSERT OR UPDATE OR DELETE ON refunds
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('order='||:OLD.order_id||'; amount='||:OLD.amount_rwf||'; status='||:OLD.refund_status||'; decided_by='||:OLD.decided_by, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('order='||:NEW.order_id||'; amount='||:NEW.amount_rwf||'; status='||:NEW.refund_status||'; decided_by='||:NEW.decided_by, 1, 4000); END IF;
    util_pkg.audit(v_action, 'REFUNDS', TO_CHAR(NVL(:NEW.refund_id,:OLD.refund_id)), v_old, v_new, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_complaints
AFTER INSERT OR UPDATE OR DELETE ON complaints
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('seller='||:OLD.seller_id||'; status='||:OLD.complaint_status||'; ack='||TO_CHAR(:OLD.acknowledged_at,'YYYY-MM-DD HH24:MI')||'; resp='||TO_CHAR(:OLD.responded_at,'YYYY-MM-DD HH24:MI')||'; ack_alert='||:OLD.ack_alert_raised||'; resp_violation='||:OLD.resp_violation_raised, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('seller='||:NEW.seller_id||'; status='||:NEW.complaint_status||'; ack='||TO_CHAR(:NEW.acknowledged_at,'YYYY-MM-DD HH24:MI')||'; resp='||TO_CHAR(:NEW.responded_at,'YYYY-MM-DD HH24:MI')||'; ack_alert='||:NEW.ack_alert_raised||'; resp_violation='||:NEW.resp_violation_raised, 1, 4000); END IF;
    util_pkg.audit(v_action, 'COMPLAINTS', TO_CHAR(NVL(:NEW.complaint_id,:OLD.complaint_id)), v_old, v_new, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_reviews
AFTER INSERT OR UPDATE OR DELETE ON reviews
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('order='||:OLD.order_id||'; seller='||:OLD.seller_id||'; score='||:OLD.review_score||'; suspicious='||:OLD.is_suspicious, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('order='||:NEW.order_id||'; seller='||:NEW.seller_id||'; score='||:NEW.review_score||'; suspicious='||:NEW.is_suspicious, 1, 4000); END IF;
    util_pkg.audit(v_action, 'REVIEWS', TO_CHAR(NVL(:NEW.review_id,:OLD.review_id)), v_old, v_new, NULL);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_violations
AFTER INSERT OR UPDATE OR DELETE ON violations
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('seller='||:OLD.seller_id||'; type='||:OLD.violation_type||'; status='||:OLD.violation_status, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('seller='||:NEW.seller_id||'; type='||:NEW.violation_type||'; status='||:NEW.violation_status, 1, 4000); END IF;
    util_pkg.audit(v_action, 'VIOLATIONS', TO_CHAR(NVL(:NEW.violation_id,:OLD.violation_id)), v_old, v_new, CASE WHEN INSERTING THEN :NEW.description ELSE 'Violation '||:NEW.violation_status END);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_compliance_alerts
AFTER INSERT OR UPDATE OR DELETE ON compliance_alerts
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('seller='||:OLD.seller_id||'; type='||:OLD.alert_type||'; status='||:OLD.alert_status, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('seller='||:NEW.seller_id||'; type='||:NEW.alert_type||'; status='||:NEW.alert_status, 1, 4000); END IF;
    util_pkg.audit(v_action, 'COMPLIANCE_ALERTS', TO_CHAR(NVL(:NEW.alert_id,:OLD.alert_id)), v_old, v_new, CASE WHEN UPDATING THEN :NEW.resolution_note END);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_aud_compliance_decisions
AFTER INSERT ON compliance_decisions
FOR EACH ROW
DECLARE
  v_action VARCHAR2(10);
  v_old    VARCHAR2(4000);
  v_new    VARCHAR2(4000);
BEGIN
  IF NOT ctx_pkg.is_import THEN
    IF INSERTING THEN v_action := 'INSERT'; ELSIF UPDATING THEN v_action := 'UPDATE'; ELSE v_action := 'DELETE'; END IF;
    IF NOT INSERTING THEN v_old := SUBSTR('seller='||:OLD.seller_id||'; decision='||:OLD.decision_type||'; by='||:OLD.decided_by, 1, 4000); END IF;
    IF NOT DELETING  THEN v_new := SUBSTR('seller='||:NEW.seller_id||'; decision='||:NEW.decision_type||'; by='||:NEW.decided_by, 1, 4000); END IF;
    util_pkg.audit(v_action, 'COMPLIANCE_DECISIONS', TO_CHAR(:NEW.decision_id), v_old, v_new, :NEW.decision_type||': '||:NEW.reason);
  END IF;
END;
/

PROMPT 21_audit_triggers.sql completed
