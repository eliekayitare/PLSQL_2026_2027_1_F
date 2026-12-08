-- =====================================================================
-- SokoTrust | 20_triggers.sql   (run as SOKOTRUST, after all packages)
-- Database-level enforcement. These triggers fire for EVERY change,
-- including plain SQL typed in SQL*Plus / SQL Developer, so the business
-- rules hold even when the web application and packages are bypassed.
--
-- Pattern used to avoid ORA-04091 (mutating table):
--   * row-level sections validate and only read OTHER tables;
--   * work that must read the same table (Trust Score, Rule 5, Rule 8)
--     is queued in a COMPOUND trigger and done in AFTER STATEMENT.
-- In IMPORT mode (set only by IMPORT_PKG) validation still runs, but the
-- heavy follow-up work is skipped and done once, set-based, at the end.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

-- =====================================================================
-- USERS
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_users_biu
BEFORE INSERT OR UPDATE ON users
FOR EACH ROW
BEGIN
  :NEW.username := LOWER(TRIM(:NEW.username));
  :NEW.email    := LOWER(TRIM(:NEW.email));
  IF NOT REGEXP_LIKE(:NEW.password_hash, '^[0-9A-F]{64}$') THEN
    RAISE_APPLICATION_ERROR(-20004, 'Passwords must be stored as a SHA-256 hash (use SECURITY_PKG)');
  END IF;
  IF INSERTING THEN
    :NEW.created_at := SYSDATE;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_users_bd
BEFORE DELETE ON users
FOR EACH ROW
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'User accounts are never deleted - deactivate the account instead');
END;
/

-- When an account is (de)activated, any linked seller is re-synchronised
CREATE OR REPLACE TRIGGER trg_users_status_cmp
FOR UPDATE OF account_status ON users
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_users t_ids;
  AFTER EACH ROW IS
  BEGIN
    IF :NEW.account_status <> :OLD.account_status THEN
      g_users(g_users.COUNT + 1) := :NEW.user_id;
    END IF;
  END AFTER EACH ROW;
  AFTER STATEMENT IS
  BEGIN
    FOR i IN 1 .. g_users.COUNT LOOP
      FOR s IN (SELECT seller_id FROM sellers WHERE user_id = g_users(i)) LOOP
        seller_pkg.sync_seller(s.seller_id);
      END LOOP;
    END LOOP;
    g_users.DELETE;
  END AFTER STATEMENT;
END trg_users_status_cmp;
/

-- =====================================================================
-- SELLERS  (Rule 1 and Rule 8 protection)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_sellers_bi
BEFORE INSERT ON sellers
FOR EACH ROW
BEGIN
  IF :NEW.seller_status <> 'PENDING' THEN
    RAISE_APPLICATION_ERROR(-20010, 'Rule 1: a new seller always starts as PENDING until RDB verifies the licence');
  END IF;
  IF :NEW.current_trust_score <> 100 THEN
    RAISE_APPLICATION_ERROR(-20090, 'A new seller starts with a Trust Score of 100');
  END IF;
  :NEW.created_at        := SYSDATE;
  :NEW.status_changed_at := SYSDATE;
  IF NOT ctx_pkg.is_import THEN
    :NEW.is_test_data := 'N';
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_sellers_bu
BEFORE UPDATE ON sellers
FOR EACH ROW
DECLARE
  v_cnt   NUMBER;
  v_score NUMBER;
BEGIN
  IF :NEW.rdb_reg_number <> :OLD.rdb_reg_number
     OR NVL(:NEW.source_seller_id, '~') <> NVL(:OLD.source_seller_id, '~')
     OR NVL(:NEW.user_id, -1) <> NVL(:OLD.user_id, -1)
     OR :NEW.is_test_data <> :OLD.is_test_data THEN
    RAISE_APPLICATION_ERROR(-20004, 'RDB number, owner and source identifiers of a seller cannot be changed');
  END IF;

  -- Trust Score can only be the value last written by TRUST_PKG
  IF :NEW.current_trust_score <> :OLD.current_trust_score THEN
    BEGIN
      SELECT score_value INTO v_score
        FROM (SELECT score_value FROM trust_scores WHERE seller_id = :NEW.seller_id ORDER BY score_id DESC)
       WHERE ROWNUM = 1;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_score := NULL;
    END;
    IF v_score IS NULL OR v_score <> :NEW.current_trust_score THEN
      util_pkg.audit_denied('UPDATE', 'SELLERS', :NEW.seller_id, 'Manual Trust Score change blocked');
      RAISE_APPLICATION_ERROR(-20090, 'The Trust Score can only be changed by TRUST_PKG recalculation');
    END IF;
  END IF;

  IF :NEW.seller_status <> :OLD.seller_status THEN
    :NEW.status_changed_at := SYSDATE;
    IF :NEW.seller_status = 'SUSPENDED' THEN
      SELECT COUNT(*) INTO v_cnt FROM compliance_decisions
       WHERE seller_id = :NEW.seller_id AND decision_type IN ('SUSPEND','AUTO_SUSPEND')
         AND decided_at >= :OLD.status_changed_at;
      IF v_cnt = 0 THEN
        RAISE_APPLICATION_ERROR(-20080, 'Rule 8: a suspension must be backed by a recorded compliance decision');
      END IF;
    ELSIF :OLD.seller_status = 'SUSPENDED' THEN
      SELECT COUNT(*) INTO v_cnt FROM compliance_decisions
       WHERE seller_id = :NEW.seller_id AND decision_type = 'REACTIVATE'
         AND decided_at >= :OLD.status_changed_at;
      IF v_cnt = 0 THEN
        util_pkg.audit_denied('UPDATE', 'SELLERS', :NEW.seller_id, 'Suspension lifted without decision');
        RAISE_APPLICATION_ERROR(-20080, 'Rule 8: only a compliance officer REACTIVATE decision can lift a suspension');
      END IF;
    END IF;
    IF :NEW.seller_status = 'ACTIVE'
       AND seller_pkg.licence_ok(:NEW.seller_id, :NEW.rdb_reg_number) = 'N' THEN
      util_pkg.audit_denied('UPDATE', 'SELLERS', :NEW.seller_id, 'Activation without valid licence');
      RAISE_APPLICATION_ERROR(-20010, 'Rule 1: a seller cannot be ACTIVE without a verified, unexpired licence');
    END IF;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_sellers_bd
BEFORE DELETE ON sellers
FOR EACH ROW
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Sellers are never deleted: their compliance history must stay available');
END;
/

-- Hide / restore products and keep evidence when the seller status changes
CREATE OR REPLACE TRIGGER trg_sellers_status_cmp
FOR UPDATE OF seller_status ON sellers
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids t_ids;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.seller_status <> :OLD.seller_status THEN
      g_ids(g_ids.COUNT + 1) := :NEW.seller_id;
      IF :NEW.seller_status = 'SUSPENDED' THEN
        util_pkg.evidence(:NEW.seller_id, 'SUSPENSION', 'SELLERS', :NEW.seller_id,
                          'Seller suspended (was ' || :OLD.seller_status || '): ' || :NEW.status_reason,
                          :NEW.seller_status, :NEW.current_trust_score);
      ELSIF :OLD.seller_status = 'SUSPENDED' THEN
        util_pkg.evidence(:NEW.seller_id, 'REACTIVATION', 'SELLERS', :NEW.seller_id,
                          'Suspension lifted, new status ' || :NEW.seller_status || ': ' || :NEW.status_reason,
                          :NEW.seller_status, :NEW.current_trust_score);
      END IF;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_status sellers.seller_status%TYPE;
  BEGIN
    FOR i IN 1 .. g_ids.COUNT LOOP
      IF seller_pkg.can_sell(g_ids(i)) = 'Y' THEN
        UPDATE products SET is_visible = 'Y', hidden_reason = NULL
         WHERE seller_id = g_ids(i) AND hidden_reason IS NOT NULL;
      ELSE
        SELECT seller_status INTO v_status FROM sellers WHERE seller_id = g_ids(i);
        UPDATE products
           SET is_visible = 'N',
               hidden_reason = CASE WHEN v_status = 'SUSPENDED' THEN 'SUSPENSION' ELSE 'LICENCE' END
         WHERE seller_id = g_ids(i) AND is_visible = 'Y';
      END IF;
    END LOOP;
    g_ids.DELETE;
  END AFTER STATEMENT;
END trg_sellers_status_cmp;
/

-- =====================================================================
-- SELLER_LICENCES  (Rule 1)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_licences_biu
BEFORE INSERT OR UPDATE ON seller_licences
FOR EACH ROW
DECLARE
  v_rdb     sellers.rdb_reg_number%TYPE;
  v_officer NUMBER;
  v_ok      BOOLEAN;
BEGIN
  IF INSERTING THEN
    SELECT rdb_reg_number INTO v_rdb FROM sellers WHERE seller_id = :NEW.seller_id;
    IF :NEW.rdb_reg_number <> v_rdb THEN
      RAISE_APPLICATION_ERROR(-20011, 'Rule 1: licence RDB number ' || :NEW.rdb_reg_number
                                       || ' does not match the seller registration ' || v_rdb);
    END IF;
    IF NOT ctx_pkg.is_import THEN
      IF :NEW.licence_status <> 'SUBMITTED' THEN
        RAISE_APPLICATION_ERROR(-20011, 'Rule 1: a new licence must be SUBMITTED; only an RDB officer can verify it');
      END IF;
      :NEW.submitted_at  := SYSDATE;
      :NEW.is_simulated  := 'N';
      :NEW.verified_by   := NULL;
      :NEW.decision_at   := NULL;
    END IF;
  ELSE
  -- UPDATING ----------------------------------------------------------
  IF :NEW.seller_id <> :OLD.seller_id OR :NEW.licence_number <> :OLD.licence_number
     OR :NEW.rdb_reg_number <> :OLD.rdb_reg_number OR :NEW.is_simulated <> :OLD.is_simulated
     OR :NEW.issue_date <> :OLD.issue_date THEN
    RAISE_APPLICATION_ERROR(-20011, 'Licence identity fields cannot be changed');
  END IF;
  IF :NEW.expiry_date <> :OLD.expiry_date AND :OLD.licence_status <> 'SUBMITTED'
     AND NOT ctx_pkg.is_maintenance THEN   -- maintenance mode: test suite only (simulates time passing)
    RAISE_APPLICATION_ERROR(-20011, 'The expiry date cannot be changed after an RDB decision; submit a new licence');
  END IF;

  IF :NEW.licence_status <> :OLD.licence_status THEN
    IF NOT ((:OLD.licence_status = 'SUBMITTED' AND :NEW.licence_status IN ('VERIFIED','REJECTED'))
         OR (:OLD.licence_status = 'VERIFIED'  AND :NEW.licence_status IN ('SUSPENDED','EXPIRED'))
         OR (:OLD.licence_status = 'SUSPENDED' AND :NEW.licence_status IN ('VERIFIED','REJECTED','EXPIRED'))) THEN
      RAISE_APPLICATION_ERROR(-20011, 'Invalid licence status change ' || :OLD.licence_status || ' -> ' || :NEW.licence_status);
    END IF;

    IF :NEW.licence_status = 'EXPIRED' THEN
      IF :NEW.expiry_date >= TRUNC(SYSDATE) THEN
        RAISE_APPLICATION_ERROR(-20011, 'Licence cannot be marked EXPIRED before its expiry date');
      END IF;
    ELSE
      -- VERIFIED / REJECTED / SUSPENDED need an ACTIVE RDB officer acting now
      v_officer := ctx_pkg.app_user;
      IF v_officer IS NULL AND :NEW.verified_by IS NOT NULL
         AND (:OLD.verified_by IS NULL OR :NEW.verified_by <> :OLD.verified_by) THEN
        v_officer := :NEW.verified_by;
      END IF;
      v_ok := v_officer IS NOT NULL
              AND security_pkg.has_role(v_officer, 'RDB_OFFICER')
              AND security_pkg.is_active(v_officer);
      IF NOT v_ok THEN
        util_pkg.audit_denied('LICENCE_' || :NEW.licence_status, 'SELLER_LICENCES', :NEW.licence_id,
                              'No active RDB officer for this decision');
        RAISE_APPLICATION_ERROR(-20011, 'Rule 1: only an active RDB officer can set a licence to '
                                         || :NEW.licence_status);
      END IF;
      :NEW.verified_by := v_officer;
      IF :NEW.licence_status = 'VERIFIED' AND :NEW.expiry_date < TRUNC(SYSDATE) THEN
        RAISE_APPLICATION_ERROR(-20011, 'Rule 1: an expired licence cannot be verified');
      END IF;
    END IF;
    :NEW.decision_at := SYSDATE;
  END IF;
  END IF;  -- INSERTING / UPDATING
END;
/

CREATE OR REPLACE TRIGGER trg_licences_bd
BEFORE DELETE ON seller_licences
FOR EACH ROW
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Licence records are evidence and cannot be deleted');
END;
/

CREATE OR REPLACE TRIGGER trg_licences_cmp
FOR INSERT OR UPDATE ON seller_licences
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_sellers t_ids;

  AFTER EACH ROW IS
    v_type compliance_decisions.decision_type%TYPE;
  BEGIN
    IF INSERTING OR :NEW.licence_status <> :OLD.licence_status THEN
      g_sellers(g_sellers.COUNT + 1) := :NEW.seller_id;
    END IF;
    IF UPDATING AND :NEW.licence_status <> :OLD.licence_status THEN
      v_type := 'LICENCE_' || :NEW.licence_status;
      INSERT INTO compliance_decisions (seller_id, decision_type, decided_by, reason)
      VALUES (:NEW.seller_id, v_type,
              CASE WHEN :NEW.licence_status = 'EXPIRED' THEN NULL ELSE :NEW.verified_by END,
              'Licence ' || :NEW.licence_number || ' ' || :OLD.licence_status || ' -> ' || :NEW.licence_status
              || NVL2(:NEW.decision_note, ': ' || :NEW.decision_note, ''));
      util_pkg.evidence(:NEW.seller_id, 'LICENCE_DECISION', 'SELLER_LICENCES', :NEW.licence_id,
                        'Licence ' || :NEW.licence_number || ' (RDB ' || :NEW.rdb_reg_number || ', expires '
                        || TO_CHAR(:NEW.expiry_date, 'YYYY-MM-DD') || ') ' || :OLD.licence_status || ' -> '
                        || :NEW.licence_status || NVL2(:NEW.decision_note, ': ' || :NEW.decision_note, ''));
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    FOR i IN 1 .. g_sellers.COUNT LOOP
      seller_pkg.sync_seller(g_sellers(i));
    END LOOP;
    g_sellers.DELETE;
  END AFTER STATEMENT;
END trg_licences_cmp;
/

-- =====================================================================
-- PRODUCTS  (Rule 1: hidden unless the seller can sell)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_products_biu
BEFORE INSERT OR UPDATE ON products
FOR EACH ROW
BEGIN
  IF UPDATING AND :NEW.seller_id <> :OLD.seller_id THEN
    RAISE_APPLICATION_ERROR(-20004, 'A product cannot be moved to another seller');
  END IF;
  IF :NEW.is_visible = 'Y' THEN
    :NEW.hidden_reason := NULL;
    IF (INSERTING OR :OLD.is_visible = 'N') AND seller_pkg.can_sell(:NEW.seller_id) = 'N' THEN
      RAISE_APPLICATION_ERROR(-20010, 'Rule 1: products of seller ' || :NEW.seller_id
                                       || ' must stay hidden until a valid licence is verified');
    END IF;
  END IF;
END;
/

-- =====================================================================
-- ORDERS  (Rule 6 status sequence, Rule 7 late detection)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_orders_bi
BEFORE INSERT ON orders
FOR EACH ROW
BEGIN
  IF ctx_pkg.is_import THEN
    :NEW.is_imported := 'Y';
  ELSE
    IF :NEW.is_imported = 'Y' THEN
      RAISE_APPLICATION_ERROR(-20060, 'Only the import routine can insert historical orders');
    END IF;
    IF :NEW.order_status <> 'CREATED' THEN
      util_pkg.audit_denied('INSERT', 'ORDERS', NULL, 'New order with status ' || :NEW.order_status);
      RAISE_APPLICATION_ERROR(-20060, 'Rule 6: a new order must start in status CREATED');
    END IF;
    :NEW.purchase_ts     := SYSDATE;
    :NEW.approved_ts     := NULL;
    :NEW.shipped_ts      := NULL;
    :NEW.delivered_ts    := NULL;
    :NEW.cancelled_ts    := NULL;
    :NEW.order_total_rwf := 0;
    :NEW.is_late         := 'N';
    :NEW.late_days       := 0;
    IF :NEW.estimated_delivery_date IS NULL OR :NEW.estimated_delivery_date < TRUNC(SYSDATE) THEN
      :NEW.estimated_delivery_date := TRUNC(SYSDATE) + util_pkg.cfg('DEFAULT_DELIVERY_DAYS');
    END IF;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_orders_bu
BEFORE UPDATE ON orders
FOR EACH ROW
DECLARE
  v_paid NUMBER;
  v_cnt  NUMBER;
BEGIN
  IF :NEW.customer_id <> :OLD.customer_id
     OR NVL(:NEW.source_order_id, '~') <> NVL(:OLD.source_order_id, '~')
     OR :NEW.is_imported <> :OLD.is_imported THEN
    RAISE_APPLICATION_ERROR(-20060, 'Order owner and origin cannot be changed');
  END IF;
  IF NOT ctx_pkg.is_maintenance THEN
    IF :NEW.purchase_ts <> :OLD.purchase_ts OR :NEW.estimated_delivery_date <> :OLD.estimated_delivery_date THEN
      RAISE_APPLICATION_ERROR(-20060, 'Purchase date and promised delivery date cannot be changed');
    END IF;
    IF :NEW.order_status = :OLD.order_status AND (
         NVL(:NEW.approved_ts,  DATE '1900-01-01') <> NVL(:OLD.approved_ts,  DATE '1900-01-01')
      OR NVL(:NEW.shipped_ts,   DATE '1900-01-01') <> NVL(:OLD.shipped_ts,   DATE '1900-01-01')
      OR NVL(:NEW.delivered_ts, DATE '1900-01-01') <> NVL(:OLD.delivered_ts, DATE '1900-01-01')
      OR :NEW.is_late <> :OLD.is_late OR :NEW.late_days <> :OLD.late_days) THEN
      RAISE_APPLICATION_ERROR(-20060, 'Order timestamps and lateness are set automatically by status changes');
    END IF;
  END IF;

  IF :NEW.order_total_rwf <> :OLD.order_total_rwf THEN
    IF :OLD.order_status <> 'CREATED' THEN
      RAISE_APPLICATION_ERROR(-20061, 'Rule 6: the order total cannot change after the order leaves CREATED');
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM payments WHERE order_id = :NEW.order_id AND payment_status = 'COMPLETED';
    IF v_cnt > 0 THEN
      RAISE_APPLICATION_ERROR(-20061, 'Rule 6: the order total cannot change after payment');
    END IF;
  END IF;

  IF :NEW.order_status <> :OLD.order_status THEN
    IF NOT ((:OLD.order_status = 'CREATED'  AND :NEW.order_status IN ('APPROVED','CANCELLED'))
         OR (:OLD.order_status = 'APPROVED' AND :NEW.order_status IN ('SHIPPED','CANCELLED'))
         OR (:OLD.order_status = 'SHIPPED'  AND :NEW.order_status = 'DELIVERED')) THEN
      util_pkg.audit_denied('STATUS_CHANGE', 'ORDERS', :NEW.order_id,
                            :OLD.order_status || ' -> ' || :NEW.order_status);
      RAISE_APPLICATION_ERROR(-20060, 'Rule 6: invalid status change ' || :OLD.order_status || ' -> '
                                       || :NEW.order_status || '. Required: CREATED -> APPROVED -> SHIPPED -> DELIVERED');
    END IF;

    SELECT NVL(SUM(amount_rwf), 0) INTO v_paid
      FROM payments WHERE order_id = :NEW.order_id AND payment_status = 'COMPLETED';

    CASE :NEW.order_status
      WHEN 'APPROVED' THEN
        IF :NEW.order_total_rwf <= 0 THEN
          RAISE_APPLICATION_ERROR(-20061, 'Rule 6: an order without items cannot be approved');
        END IF;
        IF v_paid <> :NEW.order_total_rwf THEN
          util_pkg.audit_denied('APPROVE', 'ORDERS', :NEW.order_id, 'Paid ' || v_paid || ' total ' || :NEW.order_total_rwf);
          RAISE_APPLICATION_ERROR(-20061, 'Rule 6: payment (' || v_paid || ' RWF) must equal the order total ('
                                           || :NEW.order_total_rwf || ' RWF) before approval');
        END IF;
        SELECT COUNT(*) INTO v_cnt
          FROM (SELECT DISTINCT seller_id FROM order_items WHERE order_id = :NEW.order_id) s
         WHERE seller_pkg.can_sell(s.seller_id) = 'N';
        IF v_cnt > 0 THEN
          RAISE_APPLICATION_ERROR(-20010, 'Rule 1: a seller on this order no longer has a valid licence or is suspended');
        END IF;
        :NEW.approved_ts := SYSDATE;
      WHEN 'SHIPPED' THEN
        :NEW.shipped_ts := SYSDATE;
      WHEN 'DELIVERED' THEN
        :NEW.delivered_ts := SYSDATE;
        IF TRUNC(:NEW.delivered_ts) > TRUNC(:NEW.estimated_delivery_date) THEN
          :NEW.is_late   := 'Y';
          :NEW.late_days := TRUNC(:NEW.delivered_ts) - TRUNC(:NEW.estimated_delivery_date);
        ELSE
          :NEW.is_late   := 'N';
          :NEW.late_days := 0;
        END IF;
      WHEN 'CANCELLED' THEN
        IF v_paid > 0 THEN
          RAISE_APPLICATION_ERROR(-20061, 'A paid order cannot be cancelled');
        END IF;
        :NEW.cancelled_ts := SYSDATE;
      ELSE
        NULL;
    END CASE;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_orders_bd
BEFORE DELETE ON orders
FOR EACH ROW
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Orders cannot be deleted; cancel them instead');
END;
/

-- After delivery: late-delivery alert (Rule 7) and Trust Score update
CREATE OR REPLACE TRIGGER trg_orders_delivery_cmp
FOR UPDATE OF order_status ON orders
COMPOUND TRIGGER
  TYPE t_ord IS RECORD (order_id NUMBER, is_late CHAR(1), late_days NUMBER);
  TYPE t_ords IS TABLE OF t_ord INDEX BY PLS_INTEGER;
  g_orders t_ords;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.order_status = 'DELIVERED' AND :OLD.order_status <> 'DELIVERED' THEN
      g_orders(g_orders.COUNT + 1).order_id := :NEW.order_id;
      g_orders(g_orders.COUNT).is_late      := :NEW.is_late;
      g_orders(g_orders.COUNT).late_days    := :NEW.late_days;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_alert NUMBER;
  BEGIN
    IF NOT ctx_pkg.is_import THEN
      FOR i IN 1 .. g_orders.COUNT LOOP
        FOR s IN (SELECT DISTINCT seller_id FROM order_items WHERE order_id = g_orders(i).order_id) LOOP
          IF g_orders(i).is_late = 'Y' THEN
            v_alert := compliance_pkg.raise_alert(s.seller_id, 'LATE_DELIVERY', 'ORDERS', g_orders(i).order_id,
                         'Order ' || g_orders(i).order_id || ' delivered ' || g_orders(i).late_days
                         || ' day(s) late - consumer may request a refund (Rule 7)', 'LOW');
            trust_pkg.recalculate(s.seller_id, 'LATE_DELIVERY');
          ELSE
            trust_pkg.recalculate(s.seller_id, 'ORDER_DELIVERED');
          END IF;
        END LOOP;
      END LOOP;
    END IF;
    g_orders.DELETE;
  END AFTER STATEMENT;
END trg_orders_delivery_cmp;
/

-- =====================================================================
-- ORDER_ITEMS  (Rule 1: block every sale by a seller that cannot sell)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_order_items_bi
BEFORE INSERT ON order_items
FOR EACH ROW
DECLARE
  v_status   orders.order_status%TYPE;
  v_imported orders.is_imported%TYPE;
  v_pseller  NUMBER;
  v_price    NUMBER;
  v_visible  CHAR(1);
BEGIN
  SELECT order_status, is_imported INTO v_status, v_imported FROM orders WHERE order_id = :NEW.order_id;
  SELECT seller_id, unit_price_rwf, is_visible INTO v_pseller, v_price, v_visible
    FROM products WHERE product_id = :NEW.product_id;
  IF v_pseller <> :NEW.seller_id THEN
    RAISE_APPLICATION_ERROR(-20004, 'Order item seller must be the seller who owns the product');
  END IF;

  IF ctx_pkg.is_import THEN
    IF v_imported <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20060, 'Import may only add items to imported orders');
    END IF;
  ELSE
    IF v_imported = 'Y' THEN
      RAISE_APPLICATION_ERROR(-20060, 'Historical (imported) orders cannot be changed');
    END IF;
    IF v_status <> 'CREATED' THEN
      RAISE_APPLICATION_ERROR(-20060, 'Rule 6: items can only be added while the order is CREATED');
    END IF;
    IF seller_pkg.can_sell(:NEW.seller_id) = 'N' THEN
      util_pkg.audit_denied('SALE', 'ORDER_ITEMS', :NEW.order_id,
                            'Blocked sale: seller ' || :NEW.seller_id || ' cannot sell (Rule 1)');
      RAISE_APPLICATION_ERROR(-20010, 'Rule 1: sale blocked - seller ' || :NEW.seller_id
                                       || ' has no valid verified licence or is suspended');
    END IF;
    IF v_visible = 'N' THEN
      RAISE_APPLICATION_ERROR(-20010, 'Rule 1: product ' || :NEW.product_id || ' is hidden and cannot be sold');
    END IF;
    :NEW.unit_price_rwf := v_price;   -- the price always comes from the catalogue
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_order_items_ai
AFTER INSERT ON order_items
FOR EACH ROW
BEGIN
  IF NOT ctx_pkg.is_import THEN
    UPDATE orders
       SET order_total_rwf = order_total_rwf + :NEW.quantity * :NEW.unit_price_rwf + :NEW.freight_rwf
     WHERE order_id = :NEW.order_id;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_order_items_bud
BEFORE UPDATE OR DELETE ON order_items
FOR EACH ROW
DECLARE
  v_status   orders.order_status%TYPE;
  v_imported orders.is_imported%TYPE;
BEGIN
  IF UPDATING THEN
    RAISE_APPLICATION_ERROR(-20060, 'Order items cannot be edited; remove the item and add it again');
  END IF;
  SELECT order_status, is_imported INTO v_status, v_imported FROM orders WHERE order_id = :OLD.order_id;
  IF v_imported = 'Y' OR v_status <> 'CREATED' THEN
    RAISE_APPLICATION_ERROR(-20060, 'Rule 6: items can only be removed while the order is CREATED');
  END IF;
  UPDATE orders
     SET order_total_rwf = order_total_rwf - (:OLD.quantity * :OLD.unit_price_rwf + :OLD.freight_rwf)
   WHERE order_id = :OLD.order_id;
END;
/

-- =====================================================================
-- PAYMENTS  (Rule 6: payment must equal the order total)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_payments_cmp
FOR INSERT OR UPDATE OR DELETE ON payments
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_orders t_ids;

  BEFORE EACH ROW IS
    v_status   orders.order_status%TYPE;
    v_imported orders.is_imported%TYPE;
    v_cnt      NUMBER;
  BEGIN
    IF DELETING THEN
      RAISE_APPLICATION_ERROR(-20090, 'Payments are financial records and cannot be deleted');
    END IF;
    IF INSERTING THEN
      SELECT order_status, is_imported INTO v_status, v_imported FROM orders WHERE order_id = :NEW.order_id;
      IF ctx_pkg.is_import THEN
        IF v_imported <> 'Y' THEN
          RAISE_APPLICATION_ERROR(-20061, 'Import may only add payments to imported orders');
        END IF;
      ELSE
        IF v_imported = 'Y' THEN
          RAISE_APPLICATION_ERROR(-20061, 'Historical (imported) orders cannot receive new payments');
        END IF;
        IF v_status <> 'CREATED' THEN
          RAISE_APPLICATION_ERROR(-20061, 'Rule 6: payments are accepted only while the order is CREATED');
        END IF;
        :NEW.paid_at        := SYSDATE;
        :NEW.payment_status := 'COMPLETED';
      END IF;
      g_orders(g_orders.COUNT + 1) := :NEW.order_id;
    ELSE  -- UPDATING
      IF :NEW.order_id <> :OLD.order_id OR :NEW.amount_rwf <> :OLD.amount_rwf
         OR :NEW.payment_method <> :OLD.payment_method OR :NEW.paid_at <> :OLD.paid_at THEN
        RAISE_APPLICATION_ERROR(-20061, 'Payment details cannot be changed');
      END IF;
      IF :NEW.payment_status <> :OLD.payment_status THEN
        IF NOT (:OLD.payment_status = 'COMPLETED' AND :NEW.payment_status = 'REFUNDED') THEN
          RAISE_APPLICATION_ERROR(-20061, 'Invalid payment status change');
        END IF;
        SELECT COUNT(*) INTO v_cnt FROM refunds WHERE order_id = :NEW.order_id AND refund_status = 'PAID';
        IF v_cnt = 0 THEN
          RAISE_APPLICATION_ERROR(-20070, 'Rule 7: a payment can only be marked REFUNDED after a refund is PAID');
        END IF;
      END IF;
    END IF;
  END BEFORE EACH ROW;

  AFTER STATEMENT IS
    v_paid  NUMBER;
    v_total NUMBER;
  BEGIN
    FOR i IN 1 .. g_orders.COUNT LOOP
      SELECT order_total_rwf INTO v_total FROM orders WHERE order_id = g_orders(i);
      SELECT NVL(SUM(amount_rwf), 0) INTO v_paid
        FROM payments WHERE order_id = g_orders(i) AND payment_status = 'COMPLETED';
      IF (ctx_pkg.is_import AND v_paid > v_total)
         OR (NOT ctx_pkg.is_import AND v_paid <> v_total) THEN
        g_orders.DELETE;
        RAISE_APPLICATION_ERROR(-20061, 'Rule 6: payments (' || v_paid || ' RWF) must equal the order total ('
                                         || v_total || ' RWF)');
      END IF;
    END LOOP;
    g_orders.DELETE;
  END AFTER STATEMENT;
END trg_payments_cmp;
/

-- =====================================================================
-- REFUNDS  (Rule 7)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_refunds_biu
BEFORE INSERT OR UPDATE OR DELETE ON refunds
FOR EACH ROW
DECLARE
  o orders%ROWTYPE;
BEGIN
  IF DELETING THEN
    RAISE_APPLICATION_ERROR(-20090, 'Refund records cannot be deleted');
  END IF;
  IF INSERTING THEN
    SELECT * INTO o FROM orders WHERE order_id = :NEW.order_id;
    IF o.customer_id <> :NEW.customer_id THEN
      RAISE_APPLICATION_ERROR(-20070, 'Rule 7: only the customer of the order can request a refund');
    END IF;
    IF o.order_status <> 'DELIVERED' OR o.is_late <> 'Y' THEN
      util_pkg.audit_denied('REQUEST_REFUND', 'REFUNDS', :NEW.order_id, 'Order not late-delivered');
      RAISE_APPLICATION_ERROR(-20070, 'Rule 7: refunds are only available for orders delivered late');
    END IF;
    IF SYSDATE > o.delivered_ts + util_pkg.cfg('REFUND_WINDOW_DAYS') THEN
      RAISE_APPLICATION_ERROR(-20070, 'Rule 7: the refund window has passed');
    END IF;
    :NEW.amount_rwf    := o.order_total_rwf;
    :NEW.refund_status := 'REQUESTED';
    :NEW.requested_at  := SYSDATE;
    :NEW.decided_by    := NULL;
    :NEW.decided_at    := NULL;
  ELSE
    IF :NEW.order_id <> :OLD.order_id OR :NEW.customer_id <> :OLD.customer_id
       OR :NEW.amount_rwf <> :OLD.amount_rwf OR :NEW.requested_at <> :OLD.requested_at THEN
      RAISE_APPLICATION_ERROR(-20070, 'Refund details cannot be changed');
    END IF;
    IF :NEW.refund_status <> :OLD.refund_status THEN
      IF NOT ((:OLD.refund_status = 'REQUESTED' AND :NEW.refund_status IN ('APPROVED','REJECTED'))
           OR (:OLD.refund_status = 'APPROVED'  AND :NEW.refund_status = 'PAID')) THEN
        RAISE_APPLICATION_ERROR(-20070, 'Invalid refund status change ' || :OLD.refund_status || ' -> ' || :NEW.refund_status);
      END IF;
      :NEW.decided_by := NVL(ctx_pkg.app_user, :NEW.decided_by);
      IF :NEW.decided_by IS NULL THEN
        RAISE_APPLICATION_ERROR(-20070, 'A refund decision must name the deciding user');
      END IF;
      :NEW.decided_at := SYSDATE;
    END IF;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_refunds_cmp
FOR UPDATE OF refund_status ON refunds
COMPOUND TRIGGER
  TYPE t_ref IS RECORD (refund_id NUMBER, order_id NUMBER, status VARCHAR2(10), decided_by NUMBER);
  TYPE t_refs IS TABLE OF t_ref INDEX BY PLS_INTEGER;
  g_refs t_refs;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.refund_status <> :OLD.refund_status THEN
      g_refs(g_refs.COUNT + 1).refund_id := :NEW.refund_id;
      g_refs(g_refs.COUNT).order_id      := :NEW.order_id;
      g_refs(g_refs.COUNT).status        := :NEW.refund_status;
      g_refs(g_refs.COUNT).decided_by    := :NEW.decided_by;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_viol NUMBER;
  BEGIN
    FOR i IN 1 .. g_refs.COUNT LOOP
      IF g_refs(i).status = 'PAID' THEN
        UPDATE payments SET payment_status = 'REFUNDED'
         WHERE order_id = g_refs(i).order_id AND payment_status = 'COMPLETED';
      ELSIF g_refs(i).status = 'REJECTED'
            AND NOT security_pkg.has_role(g_refs(i).decided_by, 'COMPLIANCE_OFFICER') THEN
        -- A seller refusing an eligible late-delivery refund breaks Rule 7
        FOR s IN (SELECT DISTINCT seller_id FROM order_items WHERE order_id = g_refs(i).order_id) LOOP
          v_viol := compliance_pkg.record_violation(s.seller_id, 'REFUND_NOT_HONOURED', 'REFUNDS', g_refs(i).refund_id,
                      'Seller rejected an eligible late-delivery refund for order ' || g_refs(i).order_id);
        END LOOP;
      END IF;
    END LOOP;
    g_refs.DELETE;
  END AFTER STATEMENT;
END trg_refunds_cmp;
/

-- =====================================================================
-- COMPLAINTS  (Rules 2 and 3)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_complaints_cmp
FOR INSERT OR UPDATE ON complaints
COMPOUND TRIGGER
  TYPE t_evt IS RECORD (complaint_id NUMBER, seller_id NUMBER, kind VARCHAR2(10), deadline DATE, note VARCHAR2(200));
  TYPE t_evts IS TABLE OF t_evt INDEX BY PLS_INTEGER;
  g_evts t_evts;

  PROCEDURE queue(p_id NUMBER, p_seller NUMBER, p_kind VARCHAR2, p_deadline DATE, p_note VARCHAR2) IS
    i PLS_INTEGER := g_evts.COUNT + 1;
  BEGIN
    g_evts(i).complaint_id := p_id;
    g_evts(i).seller_id    := p_seller;
    g_evts(i).kind         := p_kind;
    g_evts(i).deadline     := p_deadline;
    g_evts(i).note         := p_note;
  END queue;

  BEFORE EACH ROW IS
    v_owner NUMBER;
    v_cnt   NUMBER;
  BEGIN
    IF INSERTING THEN
      SELECT customer_id INTO v_owner FROM orders WHERE order_id = :NEW.order_id;
      IF v_owner <> :NEW.customer_id THEN
        RAISE_APPLICATION_ERROR(-20020, 'A complaint can only be filed by the customer of the order');
      END IF;
      SELECT COUNT(*) INTO v_cnt FROM order_items WHERE order_id = :NEW.order_id AND seller_id = :NEW.seller_id;
      IF v_cnt = 0 THEN
        RAISE_APPLICATION_ERROR(-20020, 'Seller ' || :NEW.seller_id || ' did not sell anything on order ' || :NEW.order_id);
      END IF;
      IF ctx_pkg.is_import THEN
        :NEW.complaint_source := 'IMPORTED_REVIEW';
      ELSE
        :NEW.filed_at              := SYSDATE;
        :NEW.complaint_source      := 'CONSUMER';
        :NEW.complaint_status      := 'OPEN';
        :NEW.acknowledged_at       := NULL;
        :NEW.responded_at          := NULL;
        :NEW.response_text         := NULL;
        :NEW.ack_alert_raised      := 'N';
        :NEW.resp_violation_raised := 'N';
        :NEW.handling_simulated    := 'N';
      END IF;
      -- Legal deadlines are always computed here, never supplied by the caller
      :NEW.ack_deadline      := :NEW.filed_at + util_pkg.cfg('ACK_DEADLINE_HOURS') / 24;
      :NEW.response_deadline := :NEW.filed_at + util_pkg.cfg('RESPONSE_DEADLINE_DAYS');
      -- Imported records already carry their (simulated) handling times
      IF :NEW.acknowledged_at > :NEW.ack_deadline THEN :NEW.ack_alert_raised := 'Y'; END IF;
      IF :NEW.responded_at > :NEW.response_deadline THEN :NEW.resp_violation_raised := 'Y'; END IF;
      IF NOT ctx_pkg.is_import THEN
        queue(:NEW.complaint_id, :NEW.seller_id, 'FILED', NULL, NULL);
      END IF;
    ELSE
    -- UPDATING ---------------------------------------------------------
    IF :NEW.order_id <> :OLD.order_id OR :NEW.customer_id <> :OLD.customer_id
       OR :NEW.seller_id <> :OLD.seller_id OR :NEW.complaint_text <> :OLD.complaint_text
       OR :NEW.complaint_source <> :OLD.complaint_source OR :NEW.handling_simulated <> :OLD.handling_simulated
       OR NVL(:NEW.source_review_id, '~') <> NVL(:OLD.source_review_id, '~') THEN
      RAISE_APPLICATION_ERROR(-20020, 'Complaint details cannot be changed');
    END IF;
    IF :NEW.filed_at <> :OLD.filed_at OR :NEW.ack_deadline <> :OLD.ack_deadline
       OR :NEW.response_deadline <> :OLD.response_deadline THEN
      IF ctx_pkg.is_maintenance THEN   -- used only by the test suite to simulate elapsed time
        :NEW.ack_deadline      := :NEW.filed_at + util_pkg.cfg('ACK_DEADLINE_HOURS') / 24;
        :NEW.response_deadline := :NEW.filed_at + util_pkg.cfg('RESPONSE_DEADLINE_DAYS');
      ELSE
        util_pkg.audit_denied('UPDATE', 'COMPLAINTS', :NEW.complaint_id, 'Attempt to change legal deadlines');
        RAISE_APPLICATION_ERROR(-20020, 'Rules 2/3: filing date and legal deadlines cannot be changed');
      END IF;
    END IF;

    IF :NEW.complaint_status <> :OLD.complaint_status THEN
      IF NOT ((:OLD.complaint_status = 'OPEN'         AND :NEW.complaint_status = 'ACKNOWLEDGED')
           OR (:OLD.complaint_status = 'ACKNOWLEDGED' AND :NEW.complaint_status = 'RESPONDED')
           OR (:OLD.complaint_status = 'RESPONDED'    AND :NEW.complaint_status = 'CLOSED')) THEN
        RAISE_APPLICATION_ERROR(-20020, 'Invalid complaint status change ' || :OLD.complaint_status || ' -> '
                                         || :NEW.complaint_status);
      END IF;
      IF :NEW.complaint_status = 'ACKNOWLEDGED' THEN
        :NEW.acknowledged_at := SYSDATE;
        queue(:NEW.complaint_id, :NEW.seller_id, 'ACK', :NEW.ack_deadline,
              CASE WHEN SYSDATE > :NEW.ack_deadline THEN 'LATE' ELSE 'ON TIME' END);
      ELSIF :NEW.complaint_status = 'RESPONDED' THEN
        IF TRIM(:NEW.response_text) IS NULL THEN
          RAISE_APPLICATION_ERROR(-20020, 'Rule 3: a formal response needs a response text');
        END IF;
        :NEW.responded_at := SYSDATE;
        queue(:NEW.complaint_id, :NEW.seller_id, 'RESP', :NEW.response_deadline,
              CASE WHEN SYSDATE > :NEW.response_deadline THEN 'LATE' ELSE 'ON TIME' END);
      END IF;
    ELSIF NVL(:NEW.acknowledged_at, DATE '1900-01-01') <> NVL(:OLD.acknowledged_at, DATE '1900-01-01')
       OR NVL(:NEW.responded_at,    DATE '1900-01-01') <> NVL(:OLD.responded_at,    DATE '1900-01-01')
       OR NVL(:NEW.response_text, '~') <> NVL(:OLD.response_text, '~') THEN
      RAISE_APPLICATION_ERROR(-20020, 'Acknowledgement and response times are set by status changes only');
    END IF;

    -- Flags can only move N -> Y, and only when the deadline really passed
    IF (:OLD.ack_alert_raised = 'Y' AND :NEW.ack_alert_raised = 'N')
       OR (:OLD.resp_violation_raised = 'Y' AND :NEW.resp_violation_raised = 'N') THEN
      RAISE_APPLICATION_ERROR(-20090, 'Deadline alerts and violations cannot be undone');
    END IF;
    IF :NEW.acknowledged_at > :NEW.ack_deadline THEN :NEW.ack_alert_raised := 'Y'; END IF;
    IF :NEW.responded_at > :NEW.response_deadline THEN :NEW.resp_violation_raised := 'Y'; END IF;

    IF :NEW.ack_alert_raised = 'Y' AND :OLD.ack_alert_raised = 'N' THEN
      IF SYSDATE <= :NEW.ack_deadline THEN
        RAISE_APPLICATION_ERROR(-20020, 'Rule 2: the 72-hour acknowledgement deadline has not passed yet');
      END IF;
      queue(:NEW.complaint_id, :NEW.seller_id, 'ACK_MISS', :NEW.ack_deadline, NULL);
    END IF;
    IF :NEW.resp_violation_raised = 'Y' AND :OLD.resp_violation_raised = 'N' THEN
      IF SYSDATE <= :NEW.response_deadline THEN
        RAISE_APPLICATION_ERROR(-20020, 'Rule 3: the 15-day response deadline has not passed yet');
      END IF;
      queue(:NEW.complaint_id, :NEW.seller_id, 'RESP_MISS', :NEW.response_deadline, NULL);
    END IF;
    END IF;  -- INSERTING / UPDATING
  END BEFORE EACH ROW;

  AFTER STATEMENT IS
    v_id NUMBER;
    TYPE t_seen IS TABLE OF BOOLEAN INDEX BY PLS_INTEGER;
    v_seen t_seen;
  BEGIN
    IF NOT ctx_pkg.is_import THEN
      FOR i IN 1 .. g_evts.COUNT LOOP
        CASE g_evts(i).kind
          WHEN 'ACK_MISS' THEN
            v_id := compliance_pkg.raise_alert(g_evts(i).seller_id, 'ACK_DEADLINE_MISSED', 'COMPLAINTS',
                      g_evts(i).complaint_id, 'Rule 2: complaint ' || g_evts(i).complaint_id
                      || ' not acknowledged within 72 hours (deadline ' || TO_CHAR(g_evts(i).deadline, 'YYYY-MM-DD HH24:MI') || ')',
                      'MEDIUM');
          WHEN 'RESP_MISS' THEN
            v_id := compliance_pkg.record_violation(g_evts(i).seller_id, 'RESPONSE_DEADLINE_MISSED', 'COMPLAINTS',
                      g_evts(i).complaint_id, 'Rule 3: no formal response to complaint ' || g_evts(i).complaint_id
                      || ' within 15 days (deadline ' || TO_CHAR(g_evts(i).deadline, 'YYYY-MM-DD HH24:MI') || ')',
                      g_evts(i).deadline);
          WHEN 'ACK' THEN
            util_pkg.evidence(g_evts(i).seller_id, 'COMPLAINT_ACK', 'COMPLAINTS', g_evts(i).complaint_id,
                              'Complaint acknowledged ' || g_evts(i).note || ' (deadline '
                              || TO_CHAR(g_evts(i).deadline, 'YYYY-MM-DD HH24:MI') || ')');
          WHEN 'RESP' THEN
            util_pkg.evidence(g_evts(i).seller_id, 'COMPLAINT_RESPONSE', 'COMPLAINTS', g_evts(i).complaint_id,
                              'Formal response given ' || g_evts(i).note || ' (deadline '
                              || TO_CHAR(g_evts(i).deadline, 'YYYY-MM-DD HH24:MI') || ')');
          ELSE
            NULL;
        END CASE;
      END LOOP;
      -- One Trust Score recalculation per affected seller
      FOR i IN 1 .. g_evts.COUNT LOOP
        IF NOT v_seen.EXISTS(g_evts(i).seller_id) THEN
          v_seen(g_evts(i).seller_id) := TRUE;
          trust_pkg.recalculate(g_evts(i).seller_id, 'COMPLAINT_' || g_evts(i).kind);
        END IF;
      END LOOP;
    END IF;
    g_evts.DELETE;
  END AFTER STATEMENT;
END trg_complaints_cmp;
/

CREATE OR REPLACE TRIGGER trg_complaints_bd
BEFORE DELETE ON complaints
FOR EACH ROW
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Complaints are legal records and cannot be deleted');
END;
/

-- =====================================================================
-- REVIEWS  (Rule 4 eligibility, Rule 5 suspicious pattern)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_reviews_ins_cmp
FOR INSERT ON reviews
COMPOUND TRIGGER
  TYPE t_key IS RECORD (seller_id NUMBER, review_day DATE);
  TYPE t_keys IS TABLE OF t_key INDEX BY PLS_INTEGER;
  g_keys t_keys;

  BEFORE EACH ROW IS
    v_cust      NUMBER;
    v_status    orders.order_status%TYPE;
    v_delivered DATE;
    v_cnt       NUMBER;
  BEGIN
    SELECT customer_id, order_status, delivered_ts INTO v_cust, v_status, v_delivered
      FROM orders WHERE order_id = :NEW.order_id;
    IF v_status <> 'DELIVERED' THEN
      IF NOT ctx_pkg.is_import THEN
        util_pkg.audit_denied('INSERT', 'REVIEWS', :NEW.order_id, 'Order status ' || v_status);
      END IF;
      RAISE_APPLICATION_ERROR(-20040, 'Rule 4: a review is allowed only after the order is DELIVERED (status ' || v_status || ')');
    END IF;
    IF v_cust <> :NEW.customer_id THEN
      IF NOT ctx_pkg.is_import THEN
        util_pkg.audit_denied('INSERT', 'REVIEWS', :NEW.order_id, 'Customer ' || :NEW.customer_id || ' not order owner');
      END IF;
      RAISE_APPLICATION_ERROR(-20040, 'Rule 4: only the customer who received the order can review it');
    END IF;
    IF NOT ctx_pkg.is_import THEN
      :NEW.review_date   := SYSDATE;
      :NEW.is_suspicious := 'N';
    END IF;
    IF :NEW.review_date < v_delivered THEN
      RAISE_APPLICATION_ERROR(-20040, 'Rule 4: review dated before the delivery date');
    END IF;
    IF :NEW.seller_id IS NULL THEN
      SELECT seller_id INTO :NEW.seller_id
        FROM (SELECT seller_id FROM order_items WHERE order_id = :NEW.order_id ORDER BY item_seq)
       WHERE ROWNUM = 1;
    ELSE
      SELECT COUNT(*) INTO v_cnt FROM order_items WHERE order_id = :NEW.order_id AND seller_id = :NEW.seller_id;
      IF v_cnt = 0 THEN
        RAISE_APPLICATION_ERROR(-20040, 'Rule 4: the reviewed seller did not sell on this order');
      END IF;
    END IF;
    -- Rule 4 "once per order" and "score 1..5" are enforced by
    -- UQ_REVIEWS_ORDER and CK_REVIEWS_SCORE on the table itself.
    IF :NEW.review_score = 5 THEN
      g_keys(g_keys.COUNT + 1).seller_id := :NEW.seller_id;
      g_keys(g_keys.COUNT).review_day    := TRUNC(:NEW.review_date);
    END IF;
  END BEFORE EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    IF NOT ctx_pkg.is_import THEN
      FOR i IN 1 .. g_keys.COUNT LOOP
        compliance_pkg.check_suspicious_reviews(g_keys(i).seller_id, g_keys(i).review_day);
      END LOOP;
    END IF;
    g_keys.DELETE;
  END AFTER STATEMENT;
END trg_reviews_ins_cmp;
/

CREATE OR REPLACE TRIGGER trg_reviews_bud
BEFORE UPDATE OR DELETE ON reviews
FOR EACH ROW
BEGIN
  IF DELETING THEN
    RAISE_APPLICATION_ERROR(-20090, 'Reviews cannot be deleted (evidence for Rule 5)');
  END IF;
  IF :NEW.order_id <> :OLD.order_id OR :NEW.customer_id <> :OLD.customer_id OR :NEW.seller_id <> :OLD.seller_id
     OR :NEW.review_score <> :OLD.review_score OR :NEW.review_date <> :OLD.review_date
     OR NVL(:NEW.review_comment, '~') <> NVL(:OLD.review_comment, '~')
     OR NVL(:NEW.review_title, '~') <> NVL(:OLD.review_title, '~') THEN
    RAISE_APPLICATION_ERROR(-20040, 'Rule 4: a submitted review cannot be edited');
  END IF;
  IF :OLD.is_suspicious = 'Y' AND :NEW.is_suspicious = 'N' THEN
    RAISE_APPLICATION_ERROR(-20090, 'Rule 5: a suspicious-review flag cannot be removed');
  END IF;
END;
/

-- =====================================================================
-- VIOLATIONS  (feed Trust Score and Rule 8)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_violations_cmp
FOR INSERT OR UPDATE OR DELETE ON violations
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_sellers t_ids;

  BEFORE EACH ROW IS
    v_actor NUMBER;
  BEGIN
    IF DELETING THEN
      RAISE_APPLICATION_ERROR(-20090, 'Violations are evidence and cannot be deleted; dismiss them instead');
    END IF;
    IF INSERTING THEN
      :NEW.recorded_at := SYSDATE;
      :NEW.recorded_by := NVL(:NEW.recorded_by, ctx_pkg.app_user);
      IF :NEW.violation_date > SYSDATE + 1/1440 THEN
        RAISE_APPLICATION_ERROR(-20004, 'A violation cannot be dated in the future');
      END IF;
      IF NOT ctx_pkg.is_import THEN
        :NEW.violation_status := 'OPEN';
      END IF;
    ELSE
      IF :NEW.seller_id <> :OLD.seller_id OR :NEW.violation_type <> :OLD.violation_type
         OR :NEW.violation_date <> :OLD.violation_date OR :NEW.description <> :OLD.description
         OR NVL(:NEW.related_id, -1) <> NVL(:OLD.related_id, -1) THEN
        RAISE_APPLICATION_ERROR(-20090, 'Violation details are evidence and cannot be changed');
      END IF;
      IF :NEW.violation_status <> :OLD.violation_status THEN
        IF NOT ((:OLD.violation_status = 'OPEN' AND :NEW.violation_status IN ('CONFIRMED','DISMISSED'))
             OR (:OLD.violation_status = 'CONFIRMED' AND :NEW.violation_status = 'DISMISSED')) THEN
          RAISE_APPLICATION_ERROR(-20004, 'Invalid violation status change ' || :OLD.violation_status
                                           || ' -> ' || :NEW.violation_status);
        END IF;
        v_actor := ctx_pkg.app_user;
        IF v_actor IS NULL OR NOT security_pkg.has_role(v_actor, 'COMPLIANCE_OFFICER')
           OR NOT security_pkg.is_active(v_actor) THEN
          util_pkg.audit_denied('UPDATE', 'VIOLATIONS', :NEW.violation_id, 'Status change without compliance officer');
          RAISE_APPLICATION_ERROR(-20002, 'Only an active compliance officer can confirm or dismiss a violation');
        END IF;
      END IF;
    END IF;
  END BEFORE EACH ROW;

  AFTER EACH ROW IS
  BEGIN
    IF INSERTING THEN
      util_pkg.evidence(:NEW.seller_id, 'VIOLATION', 'VIOLATIONS', :NEW.violation_id,
                        :NEW.violation_type || ' on ' || TO_CHAR(:NEW.violation_date, 'YYYY-MM-DD HH24:MI') || ': '
                        || :NEW.description);
      g_sellers(g_sellers.COUNT + 1) := :NEW.seller_id;
    ELSIF :NEW.violation_status <> :OLD.violation_status THEN
      util_pkg.evidence(:NEW.seller_id, 'COMPLIANCE_DECISION', 'VIOLATIONS', :NEW.violation_id,
                        'Violation ' || :NEW.violation_id || ' (' || :NEW.violation_type || ') '
                        || :OLD.violation_status || ' -> ' || :NEW.violation_status);
      g_sellers(g_sellers.COUNT + 1) := :NEW.seller_id;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    IF NOT ctx_pkg.is_import THEN
      FOR i IN 1 .. g_sellers.COUNT LOOP
        trust_pkg.recalculate(g_sellers(i), 'VIOLATION_CHANGE');
      END LOOP;
    END IF;
    g_sellers.DELETE;
  END AFTER STATEMENT;
END trg_violations_cmp;
/

-- =====================================================================
-- COMPLIANCE_ALERTS
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_alerts_biu
BEFORE INSERT OR UPDATE OR DELETE ON compliance_alerts
FOR EACH ROW
DECLARE
  v_actor NUMBER;
BEGIN
  IF DELETING THEN
    RAISE_APPLICATION_ERROR(-20090, 'Compliance alerts cannot be deleted; resolve them instead');
  END IF;
  IF INSERTING THEN
    IF NOT ctx_pkg.is_import THEN
      :NEW.alert_status := 'OPEN';
      :NEW.resolved_by  := NULL;
      :NEW.resolved_at  := NULL;
    END IF;
  ELSE
    IF :NEW.seller_id <> :OLD.seller_id OR :NEW.alert_type <> :OLD.alert_type
       OR :NEW.message <> :OLD.message OR :NEW.raised_at <> :OLD.raised_at THEN
      RAISE_APPLICATION_ERROR(-20090, 'Alert details cannot be changed');
    END IF;
    IF :NEW.alert_status <> :OLD.alert_status THEN
      IF NOT ((:OLD.alert_status = 'OPEN' AND :NEW.alert_status IN ('INVESTIGATING','RESOLVED'))
           OR (:OLD.alert_status = 'INVESTIGATING' AND :NEW.alert_status = 'RESOLVED')) THEN
        RAISE_APPLICATION_ERROR(-20004, 'Invalid alert status change');
      END IF;
      v_actor := ctx_pkg.app_user;
      IF v_actor IS NULL OR NOT security_pkg.has_role(v_actor, 'COMPLIANCE_OFFICER') THEN
        RAISE_APPLICATION_ERROR(-20002, 'Only a compliance officer can work on alerts');
      END IF;
      IF :NEW.alert_status = 'RESOLVED' THEN
        :NEW.resolved_by := v_actor;
        :NEW.resolved_at := SYSDATE;
      END IF;
    END IF;
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_alerts_ai
AFTER INSERT ON compliance_alerts
FOR EACH ROW
BEGIN
  IF NOT ctx_pkg.is_import THEN
    util_pkg.evidence(:NEW.seller_id, 'ALERT', 'COMPLIANCE_ALERTS', :NEW.alert_id,
                      :NEW.alert_type || ' (' || :NEW.severity || '): ' || :NEW.message);
  END IF;
END;
/

-- =====================================================================
-- Immutable history (STATEMENT-level BEFORE triggers)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_audit_logs_bs
BEFORE UPDATE OR DELETE ON audit_logs
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Audit logs are append-only');
END;
/

CREATE OR REPLACE TRIGGER trg_evidence_bs
BEFORE UPDATE OR DELETE ON evidence_records
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Evidence records are append-only and remain available to RICA inspectors');
END;
/

CREATE OR REPLACE TRIGGER trg_decisions_bs
BEFORE UPDATE OR DELETE ON compliance_decisions
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Compliance decisions are append-only');
END;
/

CREATE OR REPLACE TRIGGER trg_trust_scores_bs
BEFORE UPDATE OR DELETE ON trust_scores
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Trust Score history is append-only');
END;
/

CREATE OR REPLACE TRIGGER trg_susp_flags_bd
BEFORE DELETE ON suspicious_review_flags
BEGIN
  RAISE_APPLICATION_ERROR(-20090, 'Suspicious review flags are evidence and cannot be deleted');
END;
/

-- =====================================================================
-- SYSTEM_CONFIG  (row-level stamp + statement-level audit)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_config_bu
BEFORE UPDATE ON system_config
FOR EACH ROW
BEGIN
  IF :NEW.config_key <> :OLD.config_key THEN
    RAISE_APPLICATION_ERROR(-20004, 'Configuration keys cannot be renamed');
  END IF;
  :NEW.updated_at := SYSDATE;
  :NEW.updated_by := NVL(ctx_pkg.app_user, :NEW.updated_by);
  util_pkg.audit('CONFIG_UPDATE', 'SYSTEM_CONFIG', :NEW.config_key,
                 TO_CHAR(:OLD.config_value), TO_CHAR(:NEW.config_value),
                 'Business-rule parameter changed');
END;
/

CREATE OR REPLACE TRIGGER trg_config_as
AFTER UPDATE ON system_config
BEGIN
  util_pkg.audit('CONFIG_STATEMENT', 'SYSTEM_CONFIG', NULL, NULL,
                 'Configuration statement completed; new values apply to the next transaction');
END;
/

PROMPT 20_triggers.sql completed
