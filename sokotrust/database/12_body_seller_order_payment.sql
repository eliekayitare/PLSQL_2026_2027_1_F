-- =====================================================================
-- SokoTrust | 12_body_seller_order_payment.sql   (run as SOKOTRUST)
-- Bodies: SELLER_PKG (Rule 1), ORDER_PKG (Rule 6), PAYMENT_PKG (Rules 6, 7)
-- Packages never COMMIT: the caller (web app / test script) commits, so a
-- failed business operation is rolled back as one unit.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE PACKAGE BODY seller_pkg AS

  FUNCTION licence_ok(p_seller_id IN NUMBER, p_rdb_reg_number IN VARCHAR2) RETURN VARCHAR2 IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v
      FROM seller_licences
     WHERE seller_id      = p_seller_id
       AND licence_status = 'VERIFIED'
       AND expiry_date   >= TRUNC(SYSDATE)
       AND rdb_reg_number = p_rdb_reg_number;
    RETURN CASE WHEN v > 0 THEN 'Y' ELSE 'N' END;
  END licence_ok;

  FUNCTION has_valid_licence(p_seller_id IN NUMBER) RETURN VARCHAR2 IS
    v_rdb sellers.rdb_reg_number%TYPE;
  BEGIN
    SELECT rdb_reg_number INTO v_rdb FROM sellers WHERE seller_id = p_seller_id;
    RETURN licence_ok(p_seller_id, v_rdb);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'N';
  END has_valid_licence;

  FUNCTION can_sell(p_seller_id IN NUMBER) RETURN VARCHAR2 IS
    v_status sellers.seller_status%TYPE;
    v_rdb    sellers.rdb_reg_number%TYPE;
    v_user   sellers.user_id%TYPE;
  BEGIN
    SELECT seller_status, rdb_reg_number, user_id INTO v_status, v_rdb, v_user
      FROM sellers WHERE seller_id = p_seller_id;
    IF v_status <> 'ACTIVE' THEN RETURN 'N'; END IF;
    IF v_user IS NOT NULL AND NOT security_pkg.is_active(v_user) THEN RETURN 'N'; END IF;
    RETURN licence_ok(p_seller_id, v_rdb);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'N';
  END can_sell;

  FUNCTION seller_of_user(p_user_id IN NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT seller_id INTO v FROM sellers WHERE user_id = p_user_id;
    RETURN v;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20003, 'No seller profile is linked to user ' || p_user_id);
  END seller_of_user;

  FUNCTION register_seller(p_actor_id IN NUMBER, p_business_name IN VARCHAR2,
                           p_rdb_reg_number IN VARCHAR2, p_district_id IN NUMBER) RETURN NUMBER IS
    v_id  NUMBER;
    v_cnt NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'REGISTER_SELLER');
    SELECT COUNT(*) INTO v_cnt FROM sellers WHERE user_id = p_actor_id;
    IF v_cnt > 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'This user already has a seller profile');
    END IF;
    IF NOT REGEXP_LIKE(p_rdb_reg_number, '^[0-9]{9}$') THEN
      RAISE_APPLICATION_ERROR(-20011, 'RDB registration number must be exactly 9 digits');
    END IF;
    INSERT INTO sellers (user_id, business_name, rdb_reg_number, district_id)
    VALUES (p_actor_id, TRIM(p_business_name), p_rdb_reg_number, p_district_id)
    RETURNING seller_id INTO v_id;
    trust_pkg.recalculate(v_id, 'REGISTERED');
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20011, 'RDB registration number ' || p_rdb_reg_number || ' is already registered');
  END register_seller;

  FUNCTION submit_licence(p_actor_id IN NUMBER, p_licence_number IN VARCHAR2,
                          p_issue_date IN DATE, p_expiry_date IN DATE) RETURN NUMBER IS
    v_seller NUMBER;
    v_rdb    sellers.rdb_reg_number%TYPE;
    v_id     NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'SUBMIT_LICENCE');
    v_seller := seller_of_user(p_actor_id);
    SELECT rdb_reg_number INTO v_rdb FROM sellers WHERE seller_id = v_seller;
    IF p_expiry_date <= TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(-20011, 'Cannot submit a licence that has already expired');
    END IF;
    INSERT INTO seller_licences (seller_id, licence_number, rdb_reg_number, issue_date, expiry_date)
    VALUES (v_seller, UPPER(TRIM(p_licence_number)), v_rdb, p_issue_date, p_expiry_date)
    RETURNING licence_id INTO v_id;
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20011, 'Licence number already used, or an open licence application already exists');
  END submit_licence;

  PROCEDURE decide(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_new_status IN VARCHAR2,
                   p_note IN VARCHAR2, p_action IN VARCHAR2) IS
  BEGIN
    security_pkg.require(p_actor_id, 'RDB_OFFICER', p_action);
    UPDATE seller_licences
       SET licence_status = p_new_status,
           verified_by    = p_actor_id,
           decision_at    = SYSDATE,
           decision_note  = p_note
     WHERE licence_id = p_licence_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Licence ' || p_licence_id || ' not found');
    END IF;
  END decide;

  PROCEDURE verify_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    decide(p_actor_id, p_licence_id, 'VERIFIED', NVL(p_note, 'Verified against RDB registration'), 'VERIFY_LICENCE');
  END verify_licence;

  PROCEDURE reject_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2) IS
  BEGIN
    IF p_note IS NULL THEN
      RAISE_APPLICATION_ERROR(-20011, 'A rejection reason is required');
    END IF;
    decide(p_actor_id, p_licence_id, 'REJECTED', p_note, 'REJECT_LICENCE');
  END reject_licence;

  PROCEDURE suspend_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2) IS
  BEGIN
    IF p_note IS NULL THEN
      RAISE_APPLICATION_ERROR(-20011, 'A suspension reason is required');
    END IF;
    decide(p_actor_id, p_licence_id, 'SUSPENDED', p_note, 'SUSPEND_LICENCE');
  END suspend_licence;

  PROCEDURE reinstate_licence(p_actor_id IN NUMBER, p_licence_id IN NUMBER, p_note IN VARCHAR2) IS
  BEGIN
    decide(p_actor_id, p_licence_id, 'VERIFIED', NVL(p_note, 'Licence reinstated by RDB'), 'REINSTATE_LICENCE');
  END reinstate_licence;

  PROCEDURE expire_licences IS
    v_alert NUMBER;
    v_warn  NUMBER := util_pkg.cfg('LICENCE_WARNING_DAYS');
  BEGIN
    -- The trigger on SELLER_LICENCES re-syncs each affected seller and hides products
    UPDATE seller_licences
       SET licence_status = 'EXPIRED',
           decision_at    = SYSDATE,
           decision_note  = 'Expired automatically by daily licence check'
     WHERE licence_status = 'VERIFIED'
       AND expiry_date < TRUNC(SYSDATE);
    FOR l IN (SELECT licence_id, seller_id, expiry_date
                FROM seller_licences
               WHERE licence_status = 'VERIFIED'
                 AND expiry_date BETWEEN TRUNC(SYSDATE) AND TRUNC(SYSDATE) + v_warn) LOOP
      v_alert := compliance_pkg.raise_alert(l.seller_id, 'LICENCE_EXPIRING', 'SELLER_LICENCES', l.licence_id,
                   'Licence expires on ' || TO_CHAR(l.expiry_date, 'YYYY-MM-DD'), 'LOW');
    END LOOP;
    COMMIT;
  END expire_licences;

  PROCEDURE sync_seller(p_seller_id IN NUMBER) IS
    v_status  sellers.seller_status%TYPE;
    v_rdb     sellers.rdb_reg_number%TYPE;
    v_user    sellers.user_id%TYPE;
    v_latest  seller_licences.licence_status%TYPE;
    v_lic_id  seller_licences.licence_id%TYPE;
    v_new     sellers.seller_status%TYPE;
    v_reason  VARCHAR2(400);
    v_alert   NUMBER;
  BEGIN
    SELECT seller_status, rdb_reg_number, user_id INTO v_status, v_rdb, v_user
      FROM sellers WHERE seller_id = p_seller_id;

    IF v_status = 'SUSPENDED' THEN
      RETURN;   -- only a compliance officer can lift a suspension
    END IF;

    IF licence_ok(p_seller_id, v_rdb) = 'Y' THEN
      IF v_user IS NOT NULL AND NOT security_pkg.is_active(v_user) THEN
        v_new := 'BLOCKED'; v_reason := 'Seller user account is inactive';
      ELSE
        v_new := 'ACTIVE';  v_reason := 'Valid RDB licence verified';
      END IF;
    ELSE
      BEGIN
        SELECT licence_id, licence_status INTO v_lic_id, v_latest
          FROM (SELECT licence_id, licence_status FROM seller_licences
                 WHERE seller_id = p_seller_id ORDER BY licence_id DESC)
         WHERE ROWNUM = 1;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN v_latest := NULL;
      END;
      IF v_latest IS NULL OR v_latest = 'SUBMITTED' THEN
        v_new := 'PENDING'; v_reason := 'Awaiting RDB licence verification';
      ELSE
        v_new := 'BLOCKED'; v_reason := 'Licence ' || v_latest || ' - selling blocked (Rule 1)';
        IF v_latest = 'EXPIRED' THEN
          v_alert := compliance_pkg.raise_alert(p_seller_id, 'LICENCE_EXPIRED', 'SELLER_LICENCES', v_lic_id,
                       'Licence expired - products hidden, sales blocked', 'HIGH');
        END IF;
      END IF;
    END IF;

    IF v_new <> v_status THEN
      UPDATE sellers
         SET seller_status = v_new, status_reason = v_reason, status_changed_at = SYSDATE
       WHERE seller_id = p_seller_id;
    END IF;
  END sync_seller;
END seller_pkg;
/

CREATE OR REPLACE PACKAGE BODY order_pkg AS

  FUNCTION customer_of_user(p_user_id IN NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT customer_id INTO v FROM customers WHERE user_id = p_user_id;
    RETURN v;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20003, 'No customer profile is linked to user ' || p_user_id);
  END customer_of_user;

  PROCEDURE assert_own_product(p_seller_id IN NUMBER, p_product_id IN NUMBER) IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM products WHERE product_id = p_product_id AND seller_id = p_seller_id;
    IF v = 0 THEN
      util_pkg.audit_denied('PRODUCT_CHANGE', 'PRODUCTS', p_product_id, 'Seller ' || p_seller_id || ' does not own product');
      RAISE_APPLICATION_ERROR(-20003, 'Product ' || p_product_id || ' does not belong to your shop');
    END IF;
  END assert_own_product;

  -- Seller may act on an order only when it contains that seller's items
  PROCEDURE assert_seller_order(p_seller_id IN NUMBER, p_order_id IN NUMBER) IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM order_items WHERE order_id = p_order_id AND seller_id = p_seller_id;
    IF v = 0 THEN
      util_pkg.audit_denied('ORDER_CHANGE', 'ORDERS', p_order_id, 'Seller ' || p_seller_id || ' not on order');
      RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' does not contain your products');
    END IF;
  END assert_seller_order;

  PROCEDURE assert_customer_order(p_customer_id IN NUMBER, p_order_id IN NUMBER) IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM orders WHERE order_id = p_order_id AND customer_id = p_customer_id;
    IF v = 0 THEN
      util_pkg.audit_denied('ORDER_CHANGE', 'ORDERS', p_order_id, 'Customer ' || p_customer_id || ' not owner');
      RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' is not yours');
    END IF;
  END assert_customer_order;

  PROCEDURE set_status(p_order_id IN NUMBER, p_status IN VARCHAR2) IS
  BEGIN
    UPDATE orders SET order_status = p_status WHERE order_id = p_order_id;  -- trigger validates
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' not found');
    END IF;
  END set_status;

  FUNCTION add_product(p_actor_id IN NUMBER, p_name IN VARCHAR2, p_category IN VARCHAR2,
                       p_price_rwf IN NUMBER, p_stock IN NUMBER) RETURN NUMBER IS
    v_seller NUMBER;
    v_id     NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'ADD_PRODUCT');
    v_seller := seller_pkg.seller_of_user(p_actor_id);
    IF seller_pkg.can_sell(v_seller) = 'N' THEN
      util_pkg.audit_denied('ADD_PRODUCT', 'PRODUCTS', NULL, 'Seller ' || v_seller || ' cannot sell (Rule 1)');
      RAISE_APPLICATION_ERROR(-20010, 'Rule 1: your licence must be verified and valid before you can list products');
    END IF;
    INSERT INTO products (seller_id, product_name, category_name, unit_price_rwf, stock_qty, is_visible)
    VALUES (v_seller, TRIM(p_name), TRIM(p_category), p_price_rwf, p_stock, 'Y')
    RETURNING product_id INTO v_id;
    RETURN v_id;
  END add_product;

  PROCEDURE update_product(p_actor_id IN NUMBER, p_product_id IN NUMBER, p_price_rwf IN NUMBER,
                           p_stock IN NUMBER, p_visible IN VARCHAR2) IS
    v_seller NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'UPDATE_PRODUCT');
    v_seller := seller_pkg.seller_of_user(p_actor_id);
    assert_own_product(v_seller, p_product_id);
    IF seller_pkg.can_sell(v_seller) = 'N' THEN
      RAISE_APPLICATION_ERROR(-20010, 'Rule 1: products cannot be managed while your licence is not valid');
    END IF;
    UPDATE products
       SET unit_price_rwf = NVL(p_price_rwf, unit_price_rwf),
           stock_qty      = NVL(p_stock, stock_qty),
           is_visible     = NVL(UPPER(p_visible), is_visible),
           hidden_reason  = NULL
     WHERE product_id = p_product_id;
  END update_product;

  FUNCTION create_order(p_actor_id IN NUMBER) RETURN NUMBER IS
    v_id   NUMBER;
    v_cust NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER', 'CREATE_ORDER');
    v_cust := customer_of_user(p_actor_id);      -- private function: call it outside the SQL statement
    INSERT INTO orders (customer_id, estimated_delivery_date)
    VALUES (v_cust, TRUNC(SYSDATE) + util_pkg.cfg('DEFAULT_DELIVERY_DAYS'))
    RETURNING order_id INTO v_id;
    RETURN v_id;
  END create_order;

  PROCEDURE add_item(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_product_id IN NUMBER, p_quantity IN NUMBER) IS
    v_customer NUMBER;
    v_seller   NUMBER;
    v_stock    NUMBER;
    v_seq      NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER', 'ADD_ORDER_ITEM');
    v_customer := customer_of_user(p_actor_id);
    assert_customer_order(v_customer, p_order_id);
    IF NVL(p_quantity, 0) <= 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'Quantity must be at least 1');
    END IF;
    BEGIN
      SELECT seller_id, stock_qty INTO v_seller, v_stock FROM products WHERE product_id = p_product_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'Product ' || p_product_id || ' not found');
    END;
    IF v_stock < p_quantity THEN
      RAISE_APPLICATION_ERROR(-20004, 'Only ' || v_stock || ' unit(s) in stock');
    END IF;
    SELECT NVL(MAX(item_seq), 0) + 1 INTO v_seq FROM order_items WHERE order_id = p_order_id;
    -- Trigger TRG_ORDER_ITEMS_BI enforces Rule 1 and sets the price
    INSERT INTO order_items (order_id, item_seq, product_id, seller_id, quantity, unit_price_rwf, freight_rwf)
    VALUES (p_order_id, v_seq, p_product_id, v_seller, p_quantity, 1, 0);
    UPDATE products SET stock_qty = stock_qty - p_quantity WHERE product_id = p_product_id;
  END add_item;

  FUNCTION place_order(p_actor_id IN NUMBER, p_product_id IN NUMBER, p_quantity IN NUMBER) RETURN NUMBER IS
    v_order NUMBER;
  BEGIN
    v_order := create_order(p_actor_id);
    add_item(p_actor_id, v_order, p_product_id, p_quantity);
    RETURN v_order;
  END place_order;

  PROCEDURE approve_order(p_actor_id IN NUMBER, p_order_id IN NUMBER) IS
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'APPROVE_ORDER');
    assert_seller_order(seller_pkg.seller_of_user(p_actor_id), p_order_id);
    set_status(p_order_id, 'APPROVED');
  END approve_order;

  PROCEDURE ship_order(p_actor_id IN NUMBER, p_order_id IN NUMBER) IS
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER', 'SHIP_ORDER');
    assert_seller_order(seller_pkg.seller_of_user(p_actor_id), p_order_id);
    set_status(p_order_id, 'SHIPPED');
  END ship_order;

  PROCEDURE deliver_order(p_actor_id IN NUMBER, p_order_id IN NUMBER) IS
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER,SELLER', 'DELIVER_ORDER');
    IF security_pkg.has_role(p_actor_id, 'CONSUMER')
       AND NOT security_pkg.has_role(p_actor_id, 'SELLER') THEN
      assert_customer_order(customer_of_user(p_actor_id), p_order_id);
    ELSE
      assert_seller_order(seller_pkg.seller_of_user(p_actor_id), p_order_id);
    END IF;
    set_status(p_order_id, 'DELIVERED');
  END deliver_order;

  PROCEDURE cancel_order(p_actor_id IN NUMBER, p_order_id IN NUMBER) IS
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER,SELLER', 'CANCEL_ORDER');
    IF security_pkg.has_role(p_actor_id, 'CONSUMER')
       AND NOT security_pkg.has_role(p_actor_id, 'SELLER') THEN
      assert_customer_order(customer_of_user(p_actor_id), p_order_id);
    ELSE
      assert_seller_order(seller_pkg.seller_of_user(p_actor_id), p_order_id);
    END IF;
    set_status(p_order_id, 'CANCELLED');
    -- give stock back
    FOR i IN (SELECT product_id, quantity FROM order_items WHERE order_id = p_order_id) LOOP
      UPDATE products SET stock_qty = stock_qty + i.quantity WHERE product_id = i.product_id;
    END LOOP;
  END cancel_order;
END order_pkg;
/

CREATE OR REPLACE PACKAGE BODY payment_pkg AS

  FUNCTION make_payment(p_actor_id IN NUMBER, p_order_id IN NUMBER, p_method IN VARCHAR2,
                        p_amount_rwf IN NUMBER, p_reference IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    v_customer NUMBER;
    v_owner    NUMBER;
    v_total    NUMBER;
    v_status   orders.order_status%TYPE;
    v_paid     NUMBER;
    v_seq      NUMBER;
    v_id       NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER', 'MAKE_PAYMENT');
    SELECT customer_id INTO v_customer FROM customers WHERE user_id = p_actor_id;
    BEGIN
      SELECT customer_id, order_total_rwf, order_status INTO v_owner, v_total, v_status
        FROM orders WHERE order_id = p_order_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' not found');
    END;
    IF v_owner <> v_customer THEN
      util_pkg.audit_denied('MAKE_PAYMENT', 'ORDERS', p_order_id, 'Not the order owner');
      RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' is not yours');
    END IF;
    IF v_status <> 'CREATED' THEN
      RAISE_APPLICATION_ERROR(-20061, 'Rule 6: payment is only accepted for orders in status CREATED (current: ' || v_status || ')');
    END IF;
    IF UPPER(p_method) NOT IN ('MTN_MOMO','AIRTEL_MONEY') THEN
      RAISE_APPLICATION_ERROR(-20004, 'Payment method must be MTN_MOMO or AIRTEL_MONEY');
    END IF;
    SELECT NVL(SUM(amount_rwf), 0), NVL(MAX(payment_seq), 0) + 1 INTO v_paid, v_seq
      FROM payments WHERE order_id = p_order_id AND payment_status = 'COMPLETED';
    IF p_amount_rwf IS NULL OR p_amount_rwf <> v_total - v_paid THEN
      util_pkg.audit_denied('MAKE_PAYMENT', 'PAYMENTS', p_order_id,
                            'Amount ' || p_amount_rwf || ' <> order total ' || v_total);
      RAISE_APPLICATION_ERROR(-20061, 'Rule 6: payment of ' || p_amount_rwf || ' RWF does not equal the order total of '
                                       || (v_total - v_paid) || ' RWF');
    END IF;
    INSERT INTO payments (order_id, payment_seq, payment_method, amount_rwf, momo_reference)
    VALUES (p_order_id, v_seq, UPPER(p_method), p_amount_rwf, p_reference)
    RETURNING payment_id INTO v_id;
    RETURN v_id;
  END make_payment;

  FUNCTION refund_eligibility(p_order_id IN NUMBER) RETURN VARCHAR2 IS
    o   orders%ROWTYPE;
    v   NUMBER;
  BEGIN
    SELECT * INTO o FROM orders WHERE order_id = p_order_id;
    IF o.order_status <> 'DELIVERED' THEN RETURN 'Order has not been delivered'; END IF;
    IF o.is_late <> 'Y' THEN RETURN 'Order was delivered on time - no late-delivery refund'; END IF;
    IF SYSDATE > o.delivered_ts + util_pkg.cfg('REFUND_WINDOW_DAYS') THEN
      RETURN 'Refund window of ' || util_pkg.cfg('REFUND_WINDOW_DAYS') || ' days has passed';
    END IF;
    SELECT COUNT(*) INTO v FROM refunds WHERE order_id = p_order_id;
    IF v > 0 THEN RETURN 'A refund has already been requested for this order'; END IF;
    RETURN 'ELIGIBLE';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Order not found';
  END refund_eligibility;

  FUNCTION request_refund(p_actor_id IN NUMBER, p_order_id IN NUMBER) RETURN NUMBER IS
    v_customer NUMBER;
    v_owner    NUMBER;
    v_total    NUMBER;
    v_elig     VARCHAR2(200);
    v_id       NUMBER;
    e_not_eligible EXCEPTION;   -- local user-defined exception (Rule 7)
  BEGIN
    security_pkg.require(p_actor_id, 'CONSUMER', 'REQUEST_REFUND');
    SELECT customer_id INTO v_customer FROM customers WHERE user_id = p_actor_id;
    BEGIN
      SELECT customer_id, order_total_rwf INTO v_owner, v_total FROM orders WHERE order_id = p_order_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' not found');
    END;
    IF v_owner <> v_customer THEN
      RAISE_APPLICATION_ERROR(-20003, 'Order ' || p_order_id || ' is not yours');
    END IF;
    v_elig := refund_eligibility(p_order_id);
    IF v_elig <> 'ELIGIBLE' THEN
      RAISE e_not_eligible;
    END IF;
    INSERT INTO refunds (order_id, customer_id, amount_rwf)
    VALUES (p_order_id, v_customer, v_total)
    RETURNING refund_id INTO v_id;
    RETURN v_id;
  EXCEPTION
    WHEN e_not_eligible THEN
      -- keep a record of the refused request (autonomous, survives the error)
      util_pkg.audit_denied('REQUEST_REFUND', 'REFUNDS', p_order_id, v_elig);
      RAISE_APPLICATION_ERROR(-20070, 'Rule 7: refund not allowed - ' || v_elig);
  END request_refund;

  PROCEDURE assert_can_decide(p_actor_id IN NUMBER, p_refund_id IN NUMBER) IS
    v NUMBER;
  BEGIN
    security_pkg.require(p_actor_id, 'SELLER,COMPLIANCE_OFFICER', 'DECIDE_REFUND');
    IF NOT security_pkg.has_role(p_actor_id, 'COMPLIANCE_OFFICER') THEN
      SELECT COUNT(*) INTO v
        FROM refunds r JOIN order_items oi ON oi.order_id = r.order_id
       WHERE r.refund_id = p_refund_id
         AND oi.seller_id = seller_pkg.seller_of_user(p_actor_id);
      IF v = 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Refund ' || p_refund_id || ' does not concern your orders');
      END IF;
    END IF;
  END assert_can_decide;

  PROCEDURE decide_refund(p_actor_id IN NUMBER, p_refund_id IN NUMBER, p_decision IN VARCHAR2) IS
  BEGIN
    assert_can_decide(p_actor_id, p_refund_id);
    UPDATE refunds
       SET refund_status = UPPER(p_decision), decided_by = p_actor_id, decided_at = SYSDATE
     WHERE refund_id = p_refund_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Refund ' || p_refund_id || ' not found');
    END IF;
  END decide_refund;

  PROCEDURE pay_refund(p_actor_id IN NUMBER, p_refund_id IN NUMBER) IS
  BEGIN
    assert_can_decide(p_actor_id, p_refund_id);
    UPDATE refunds SET refund_status = 'PAID', decided_by = p_actor_id, decided_at = SYSDATE
     WHERE refund_id = p_refund_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Refund ' || p_refund_id || ' not found');
    END IF;
  END pay_refund;
END payment_pkg;
/

PROMPT 12_body_seller_order_payment.sql completed
