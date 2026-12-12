-- =====================================================================
-- SokoTrust | tests/10_run_all_tests.sql   (run as SOKOTRUST)
--   sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/FREEPDB1 @tests/10_run_all_tests.sql
-- Each test prints PASS/FAIL from what actually happened and is stored in
-- TEST_RESULTS (see tests/20_test_report.sql). Tests create their own
-- users and sellers with a run-specific suffix, so the suite can be re-run.
-- "DIRECT SQL" tests bypass the web app AND the packages on purpose.
-- =====================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET FEEDBACK OFF
SPOOL tests/test_run.log

BEGIN
  test_pkg.start_run;
  FOR u IN (SELECT user_id, username FROM users
             WHERE username IN ('admin','rdb_officer','compliance','rica_inspector','consumer1','consumer2',
                                'kigali_crafts','nyamirambo_mart')) LOOP
    test_pkg.setv(u.username, u.user_id);
  END LOOP;
END;
/

-- ===================================================== SETUP (scenario)
BEGIN
  test_pkg.expect_ok('SET01', 'Setup', 'Register a fresh test seller account + profile + licence application',
    'Seller registered as PENDING with a SUBMITTED licence', q'[
    DECLARE u NUMBER; s NUMBER; l NUMBER;
    BEGIN
      u := security_pkg.register_user('tseller_' || test_pkg.sfx, 'Test#2026a', 'Test Seller ' || test_pkg.sfx,
                                      'tseller' || test_pkg.sfx || '@test.rw', NULL, 'SELLER');
      s := seller_pkg.register_seller(u, 'Test Shop ' || test_pkg.sfx, '2' || LPAD(test_pkg.g_run, 5, '0') || '001', 1);
      l := seller_pkg.submit_licence(u, 'TEST-LIC-' || test_pkg.sfx || '-1', TRUNC(SYSDATE) - 10, ADD_MONTHS(TRUNC(SYSDATE), 12));
      test_pkg.setv('TS_USER', u); test_pkg.setv('TS_SELLER', s); test_pkg.setv('TS_LIC', l);
      COMMIT;
    END;]',
    q'[SELECT seller_status || '/' || seller_pkg.can_sell(seller_id) FROM sellers WHERE seller_id = test_pkg.getv('TS_SELLER')]');
END;
/

-- ============================================== 1. TABLES & CONSTRAINTS
BEGIN
  test_pkg.expect_error('TC01', 'Constraints', 'DIRECT SQL: duplicate primary key in ROLES',
    'ORA-00001 unique constraint (PK_ROLES)', q'[INSERT INTO roles VALUES (1, 'CONSUMER', 'x', NULL);]', -1);
  test_pkg.expect_error('TC02', 'Constraints', 'DIRECT SQL: product for a seller that does not exist',
    'ORA-02291 parent key not found (FK_PRODUCTS_SELLER)',
    q'[INSERT INTO products (seller_id, product_name, category_name, unit_price_rwf) VALUES (-1, 'x', 'x', 10);]', -2291);
  test_pkg.expect_error('TC03', 'Constraints', 'DIRECT SQL: district without a name (NOT NULL)',
    'ORA-01400 cannot insert NULL', q'[INSERT INTO districts (district_id, district_name, province) VALUES (99, NULL, 'Northern');]', -1400);
  test_pkg.expect_error('TC04', 'Constraints', 'DIRECT SQL: unknown province (CHECK)',
    'ORA-02290 check constraint CK_DISTRICTS_PROVINCE', q'[INSERT INTO districts VALUES (99, 'Atlantis', 'Coastal');]', -2290);
  test_pkg.expect_error('TC05', 'Constraints', 'Duplicate username through SECURITY_PKG',
    'ORA-20004 Username or e-mail already exists',
    q'[DECLARE u NUMBER; BEGIN u := security_pkg.register_user('consumer1', 'Test#2026a', 'x', 'dup@x.rw', NULL, 'CONSUMER'); END;]', -20004);
  test_pkg.expect_error('TC06', 'Constraints', 'DIRECT SQL: second open licence for the same seller (UQ_LICENCES_ONE_OPEN)',
    'ORA-00001 unique index violated', q'[
    INSERT INTO seller_licences (seller_id, licence_number, rdb_reg_number, issue_date, expiry_date)
    SELECT seller_id, 'DUP-' || test_pkg.sfx, rdb_reg_number, SYSDATE - 1, SYSDATE + 300
      FROM sellers WHERE seller_id = test_pkg.getv('TS_SELLER');]', -1);
  test_pkg.expect_error('TC07', 'Constraints', 'DIRECT SQL: invalid RDB number format (9 digits required)',
    'ORA-02290 CK_SELLERS_RDB_FMT',
    q'[INSERT INTO sellers (business_name, rdb_reg_number, district_id) VALUES ('Bad', 'ABC', 1);]', -2290);
END;
/

-- ========================================== 2. USERS, ROLES, ACCOUNTS
BEGIN
  test_pkg.expect_ok('SEC01', 'Roles & accounts', 'Login with correct password',
    'Returns the user id and writes a LOGIN audit row',
    q'[DECLARE u NUMBER; BEGIN u := security_pkg.login('consumer1', 'Demo#2026'); test_pkg.setv('LOGIN', u); END;]',
    q'[SELECT 'user_id=' || test_pkg.getv('LOGIN') FROM dual]');
  test_pkg.expect_error('SEC02', 'Roles & accounts', 'Login with wrong password',
    'ORA-20001 Invalid username or password',
    q'[DECLARE u NUMBER; BEGIN u := security_pkg.login('consumer1', 'wrong'); END;]', -20001);
  test_pkg.expect_error('SEC03', 'Roles & accounts', 'Consumer tries to verify a licence (RDB-only action)',
    'ORA-20002 Permission denied',
    q'[seller_pkg.verify_licence(test_pkg.getv('consumer1'), test_pkg.getv('TS_LIC'));]', -20002);
  test_pkg.expect_error('SEC04', 'Roles & accounts', 'RICA inspector (read-only) tries to suspend a seller',
    'ORA-20002 Permission denied',
    q'[officer_pkg.suspend_seller(test_pkg.getv('rica_inspector'), test_pkg.getv('TS_SELLER'), 'x');]', -20002);
  test_pkg.expect_error('SEC05', 'Roles & accounts', 'RDB officer tries to place an order',
    'ORA-20002 Permission denied',
    q'[DECLARE o NUMBER; BEGIN o := order_pkg.create_order(test_pkg.getv('rdb_officer')); END;]', -20002);
  test_pkg.expect_error('SEC06', 'Roles & accounts', 'Self-registration as ADMIN is refused',
    'ORA-20002 Only CONSUMER or SELLER',
    q'[DECLARE u NUMBER; BEGIN u := security_pkg.register_user('hacker' || test_pkg.sfx, 'Test#2026a', 'x', 'h' || test_pkg.sfx || '@x.rw', NULL, 'ADMIN'); END;]', -20002);
  test_pkg.expect_ok('SEC07', 'Roles & accounts', 'Administrator deactivates consumer2',
    'Account status becomes INACTIVE',
    q'[security_pkg.set_account_status(test_pkg.getv('admin'), test_pkg.getv('consumer2'), 'INACTIVE'); COMMIT;]',
    q'[SELECT account_status FROM users WHERE user_id = test_pkg.getv('consumer2')]');
  test_pkg.expect_error('SEC08', 'Roles & accounts', 'Inactive consumer2 tries to create an order',
    'ORA-20001 Account is INACTIVE',
    q'[DECLARE o NUMBER; BEGIN o := order_pkg.create_order(test_pkg.getv('consumer2')); END;]', -20001);
  test_pkg.expect_error('SEC09', 'Roles & accounts', 'Inactive consumer2 tries to log in',
    'ORA-20001 Account is INACTIVE',
    q'[DECLARE u NUMBER; BEGIN u := security_pkg.login('consumer2', 'Demo#2026'); END;]', -20001);
  test_pkg.expect_ok('SEC10', 'Roles & accounts', 'Administrator reactivates consumer2',
    'Account status ACTIVE again',
    q'[security_pkg.set_account_status(test_pkg.getv('admin'), test_pkg.getv('consumer2'), 'ACTIVE'); COMMIT;]',
    q'[SELECT account_status FROM users WHERE user_id = test_pkg.getv('consumer2')]');
  test_pkg.expect_value('SEC11', 'Roles & accounts', 'Passwords are stored only as salted SHA-256 hashes',
    q'[SELECT CASE WHEN COUNT(*) = 0 THEN 'OK' ELSE 'PLAIN TEXT FOUND' END FROM users
        WHERE password_hash = 'Demo#2026' OR LENGTH(password_hash) <> 64]', 'OK');
  test_pkg.expect_error('SEC12', 'Roles & accounts', 'DIRECT SQL: store a plain-text password',
    'ORA-20004 Passwords must be stored as a SHA-256 hash',
    q'[UPDATE users SET password_hash = 'secret' WHERE username = 'consumer1';]', -20004);
  test_pkg.expect_error('SEC13', 'Roles & accounts', 'DIRECT SQL: delete a user account',
    'ORA-20090 never deleted', q'[DELETE FROM users WHERE username = 'consumer2';]', -20090);
END;
/

-- ============================================ 3. RULE 1 - LICENCES
BEGIN
  test_pkg.expect_value('R101', 'Rule 1 Licence', 'New seller with a submitted licence cannot sell',
    q'[SELECT seller_status || '/' || seller_pkg.can_sell(seller_id) FROM sellers WHERE seller_id = test_pkg.getv('TS_SELLER')]',
    'PENDING/N');
  test_pkg.expect_error('R102', 'Rule 1 Licence', 'Unverified seller tries to list a product (package)',
    'ORA-20010 Rule 1', q'[DECLARE p NUMBER; BEGIN p := order_pkg.add_product(test_pkg.getv('TS_USER'), 'X', 'x', 1000, 5); END;]', -20010);
  test_pkg.expect_error('R103', 'Rule 1 Licence', 'DIRECT SQL: set an unverified seller to ACTIVE',
    'ORA-20010 cannot be ACTIVE without a verified licence',
    q'[UPDATE sellers SET seller_status = 'ACTIVE' WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20010);
  test_pkg.expect_error('R104', 'Rule 1 Licence', 'DIRECT SQL: mark the licence VERIFIED without an RDB officer',
    'ORA-20011 only an active RDB officer can verify',
    q'[UPDATE seller_licences SET licence_status = 'VERIFIED' WHERE licence_id = test_pkg.getv('TS_LIC');]', -20011);
  test_pkg.expect_error('R105', 'Rule 1 Licence', 'DIRECT SQL: insert a licence that is already VERIFIED',
    'ORA-20011 a new licence must be SUBMITTED', q'[
    INSERT INTO seller_licences (seller_id, licence_number, rdb_reg_number, issue_date, expiry_date, licence_status, decision_at)
    SELECT seller_id, 'FAKE-' || test_pkg.sfx, rdb_reg_number, SYSDATE - 1, SYSDATE + 300, 'VERIFIED', SYSDATE
      FROM sellers WHERE user_id = test_pkg.getv('nyamirambo_mart');]', -20011);
  test_pkg.expect_error('R106', 'Rule 1 Licence', 'DIRECT SQL: products of an unverified seller cannot be visible',
    'ORA-20010 must stay hidden', q'[
    INSERT INTO products (seller_id, product_name, category_name, unit_price_rwf, stock_qty, is_visible)
    VALUES (test_pkg.getv('TS_SELLER'), 'Sneaky', 'x', 1000, 5, 'Y');]', -20010);
  test_pkg.expect_ok('R107', 'Rule 1 Licence', 'RDB officer verifies the licence',
    'Seller becomes ACTIVE and can sell',
    q'[seller_pkg.verify_licence(test_pkg.getv('rdb_officer'), test_pkg.getv('TS_LIC'), 'Checked'); COMMIT;]',
    q'[SELECT seller_status || '/' || seller_pkg.can_sell(seller_id) FROM sellers WHERE seller_id = test_pkg.getv('TS_SELLER')]');
  test_pkg.expect_ok('R108', 'Rule 1 Licence', 'Verified seller lists two products',
    'Products created and visible', q'[
    DECLARE p NUMBER; BEGIN
      p := order_pkg.add_product(test_pkg.getv('TS_USER'), 'Test basket', 'handicrafts', 10000, 500); test_pkg.setv('TS_PROD', p);
      p := order_pkg.add_product(test_pkg.getv('TS_USER'), 'Test mat', 'handicrafts', 5000, 500);    test_pkg.setv('TS_PROD2', p);
      COMMIT; END;]',
    q'[SELECT COUNT(*) || ' visible' FROM v_public_products WHERE seller_id = test_pkg.getv('TS_SELLER')]');
  test_pkg.expect_ok('R109', 'Rule 1 Licence', 'Consumer creates an order (left in CREATED for R111)',
    'Order created', q'[DECLARE o NUMBER; BEGIN o := order_pkg.create_order(test_pkg.getv('consumer1')); test_pkg.setv('R1_ORDER', o); COMMIT; END;]');
  test_pkg.expect_ok('R110', 'Rule 1 Licence', 'RDB officer suspends the licence',
    'Seller BLOCKED and every product hidden',
    q'[seller_pkg.suspend_licence(test_pkg.getv('rdb_officer'), test_pkg.getv('TS_LIC'), 'Test suspension'); COMMIT;]',
    q'[SELECT s.seller_status || ', visible products=' || (SELECT COUNT(*) FROM products p WHERE p.seller_id = s.seller_id AND p.is_visible = 'Y')
         FROM sellers s WHERE s.seller_id = test_pkg.getv('TS_SELLER')]');
  test_pkg.expect_error('R111', 'Rule 1 Licence', 'DIRECT SQL: insert an order item for the blocked seller',
    'ORA-20010 sale blocked', q'[
    INSERT INTO order_items (order_id, item_seq, product_id, seller_id, quantity, unit_price_rwf)
    VALUES (test_pkg.getv('R1_ORDER'), 1, test_pkg.getv('TS_PROD'), test_pkg.getv('TS_SELLER'), 1, 10000);]', -20010);
  test_pkg.expect_error('R112', 'Rule 1 Licence', 'Consumer orders the blocked seller''s product (package)',
    'ORA-20010 sale blocked',
    q'[DECLARE o NUMBER; BEGIN o := order_pkg.place_order(test_pkg.getv('consumer1'), test_pkg.getv('TS_PROD'), 1); END;]', -20010);
  test_pkg.expect_ok('R113', 'Rule 1 Licence', 'RDB officer reinstates the licence',
    'Seller ACTIVE again and hidden products restored',
    q'[seller_pkg.reinstate_licence(test_pkg.getv('rdb_officer'), test_pkg.getv('TS_LIC'), 'Issue fixed'); COMMIT;]',
    q'[SELECT s.seller_status || ', visible products=' || (SELECT COUNT(*) FROM products p WHERE p.seller_id = s.seller_id AND p.is_visible = 'Y')
         FROM sellers s WHERE s.seller_id = test_pkg.getv('TS_SELLER')]');
  test_pkg.expect_error('R114', 'Rule 1 Licence', 'DIRECT SQL: licence RDB number differs from the seller registration',
    'ORA-20011 does not match', q'[
    INSERT INTO seller_licences (seller_id, licence_number, rdb_reg_number, issue_date, expiry_date)
    VALUES (test_pkg.getv('TS_SELLER'), 'MISMATCH-' || test_pkg.sfx, '123456789', SYSDATE - 1, SYSDATE + 300);]', -20011);
END;
/

-- Licence expiry (scheduled job logic) on a second test seller
BEGIN
  test_pkg.expect_ok('R115', 'Rule 1 Licence', 'Second seller verified, lists a product, then its licence expiry passes',
    'Daily expiry check marks licence EXPIRED, seller BLOCKED, products hidden, LICENCE_EXPIRED alert', q'[
    DECLARE u NUMBER; s NUMBER; l NUMBER; p NUMBER; BEGIN
      u := security_pkg.register_user('tseller2_' || test_pkg.sfx, 'Test#2026a', 'Expiry Seller', 'ts2' || test_pkg.sfx || '@test.rw', NULL, 'SELLER');
      s := seller_pkg.register_seller(u, 'Expiry Shop ' || test_pkg.sfx, '2' || LPAD(test_pkg.g_run, 5, '0') || '002', 2);
      l := seller_pkg.submit_licence(u, 'TEST-LIC-' || test_pkg.sfx || '-2', TRUNC(SYSDATE) - 400, TRUNC(SYSDATE) + 30);
      seller_pkg.verify_licence(test_pkg.getv('rdb_officer'), l);
      p := order_pkg.add_product(u, 'Expiring product', 'x', 3000, 10);
      test_pkg.setv('EXP_SELLER', s);
      test_support_pkg.expire_licence_now(l);
      seller_pkg.expire_licences;    -- what SOKO_LICENCE_EXPIRY_JOB runs every night
    END;]',
    q'[SELECT (SELECT licence_status FROM seller_licences WHERE seller_id = s.seller_id) || ', ' || s.seller_status
           || ', visible=' || (SELECT COUNT(*) FROM products p WHERE p.seller_id = s.seller_id AND p.is_visible = 'Y')
           || ', alerts=' || (SELECT COUNT(*) FROM compliance_alerts a WHERE a.seller_id = s.seller_id AND a.alert_type = 'LICENCE_EXPIRED')
         FROM sellers s WHERE s.seller_id = test_pkg.getv('EXP_SELLER')]');
  test_pkg.expect_value('R116', 'Rule 1 Licence', 'Expired seller result check',
    q'[SELECT (SELECT licence_status FROM seller_licences WHERE seller_id = s.seller_id) || '/' || s.seller_status || '/'
           || (SELECT COUNT(*) FROM products p WHERE p.seller_id = s.seller_id AND p.is_visible = 'Y')
         FROM sellers s WHERE s.seller_id = test_pkg.getv('EXP_SELLER')]', 'EXPIRED/BLOCKED/0');
END;
/

-- ====================================== 4. RULE 6 - ORDERS & PAYMENTS
BEGIN
  test_pkg.expect_error('R601', 'Rule 6 Order/payment', 'DIRECT SQL: insert a new order directly as DELIVERED',
    'ORA-20060 must start in status CREATED', q'[
    INSERT INTO orders (customer_id, order_status, estimated_delivery_date)
    VALUES ((SELECT customer_id FROM customers WHERE user_id = test_pkg.getv('consumer1')), 'DELIVERED', SYSDATE + 5);]', -20060);
  test_pkg.expect_ok('R602', 'Rule 6 Order/payment', 'Consumer places an order for 2 baskets',
    'Order CREATED, total = 2 x 10000 RWF taken from the catalogue', q'[
    DECLARE o NUMBER; BEGIN o := order_pkg.place_order(test_pkg.getv('consumer1'), test_pkg.getv('TS_PROD'), 2);
      test_pkg.setv('O6', o); COMMIT; END;]',
    q'[SELECT order_status || ' total=' || order_total_rwf FROM orders WHERE order_id = test_pkg.getv('O6')]');
  test_pkg.expect_error('R603', 'Rule 6 Order/payment', 'Seller approves before any payment',
    'ORA-20061 payment must equal the order total before approval',
    q'[order_pkg.approve_order(test_pkg.getv('TS_USER'), test_pkg.getv('O6'));]', -20061);
  test_pkg.expect_error('R604', 'Rule 6 Order/payment', 'Consumer pays less than the total (package)',
    'ORA-20061 does not equal the order total',
    q'[DECLARE p NUMBER; BEGIN p := payment_pkg.make_payment(test_pkg.getv('consumer1'), test_pkg.getv('O6'), 'MTN_MOMO', 5000); END;]', -20061);
  test_pkg.expect_error('R605', 'Rule 6 Order/payment', 'DIRECT SQL: insert a partial payment row',
    'ORA-20061 payments must equal the order total', q'[
    INSERT INTO payments (order_id, payment_seq, payment_method, amount_rwf) VALUES (test_pkg.getv('O6'), 1, 'AIRTEL_MONEY', 1000);]', -20061);
  test_pkg.expect_error('R606', 'Rule 6 Order/payment', 'DIRECT SQL: unsupported payment method',
    'ORA-02290 CK_PAYMENTS_METHOD', q'[
    INSERT INTO payments (order_id, payment_seq, payment_method, amount_rwf) VALUES (test_pkg.getv('O6'), 1, 'CASH', 20000);]', -2290);
  test_pkg.expect_ok('R607', 'Rule 6 Order/payment', 'Consumer pays exactly the total with MTN MoMo',
    'Payment accepted', q'[DECLARE p NUMBER; BEGIN p := payment_pkg.make_payment(test_pkg.getv('consumer1'), test_pkg.getv('O6'), 'MTN_MOMO', 20000, 'MOMO-TEST'); COMMIT; END;]',
    q'[SELECT 'paid=' || SUM(amount_rwf) FROM payments WHERE order_id = test_pkg.getv('O6')]');
  test_pkg.expect_error('R608', 'Rule 6 Order/payment', 'DIRECT SQL: change the order total after payment',
    'ORA-20061 cannot change after payment',
    q'[UPDATE orders SET order_total_rwf = 1 WHERE order_id = test_pkg.getv('O6');]', -20061);
  test_pkg.expect_error('R609', 'Rule 6 Order/payment', 'DIRECT SQL: skip CREATED -> SHIPPED',
    'ORA-20060 invalid status change', q'[UPDATE orders SET order_status = 'SHIPPED' WHERE order_id = test_pkg.getv('O6');]', -20060);
  test_pkg.expect_ok('R610', 'Rule 6 Order/payment', 'Seller approves the paid order',
    'Status APPROVED with approval timestamp', q'[order_pkg.approve_order(test_pkg.getv('TS_USER'), test_pkg.getv('O6')); COMMIT;]',
    q'[SELECT order_status || ' at ' || TO_CHAR(approved_ts, 'YYYY-MM-DD HH24:MI') FROM orders WHERE order_id = test_pkg.getv('O6')]');
  test_pkg.expect_error('R611', 'Rule 6 Order/payment', 'DIRECT SQL: skip APPROVED -> DELIVERED',
    'ORA-20060 invalid status change', q'[UPDATE orders SET order_status = 'DELIVERED' WHERE order_id = test_pkg.getv('O6');]', -20060);
  test_pkg.expect_ok('R612', 'Rule 6 Order/payment', 'Ship then deliver',
    'Status DELIVERED, on time', q'[order_pkg.ship_order(test_pkg.getv('TS_USER'), test_pkg.getv('O6'));
       order_pkg.deliver_order(test_pkg.getv('consumer1'), test_pkg.getv('O6')); COMMIT;]',
    q'[SELECT order_status || ' late=' || is_late FROM orders WHERE order_id = test_pkg.getv('O6')]');
  test_pkg.expect_error('R613', 'Rule 6 Order/payment', 'DIRECT SQL: move a DELIVERED order back to CREATED',
    'ORA-20060 invalid status change', q'[UPDATE orders SET order_status = 'CREATED' WHERE order_id = test_pkg.getv('O6');]', -20060);
  test_pkg.expect_error('R614', 'Rule 6 Order/payment', 'DIRECT SQL: delete an order',
    'ORA-20090 cannot be deleted', q'[DELETE FROM orders WHERE order_id = test_pkg.getv('O6');]', -20090);
  test_pkg.expect_error('R615', 'Rule 6 Order/payment', 'DIRECT SQL: delete a payment',
    'ORA-20090 financial records', q'[DELETE FROM payments WHERE order_id = test_pkg.getv('O6');]', -20090);
END;
/

-- ============================================== 5. RULE 4 - REVIEWS
BEGIN
  test_pkg.expect_ok('R401', 'Rule 4 Review', 'Create an order that stays APPROVED (not delivered)',
    'Order APPROVED', q'[
    DECLARE o NUMBER; p NUMBER; BEGIN
      o := order_pkg.place_order(test_pkg.getv('consumer1'), test_pkg.getv('TS_PROD2'), 1);
      p := payment_pkg.make_payment(test_pkg.getv('consumer1'), o, 'AIRTEL_MONEY', 5000);
      order_pkg.approve_order(test_pkg.getv('TS_USER'), o); test_pkg.setv('O_UNDELIVERED', o); COMMIT; END;]');
  test_pkg.expect_error('R402', 'Rule 4 Review', 'Review a non-delivered order (package)',
    'ORA-20040 allowed only after delivery',
    q'[DECLARE r NUMBER; BEGIN r := review_pkg.submit_review(test_pkg.getv('consumer1'), test_pkg.getv('O_UNDELIVERED'), 5, 'x', 'x'); END;]', -20040);
  test_pkg.expect_error('R403', 'Rule 4 Review', 'DIRECT SQL: review a non-delivered order',
    'ORA-20040 allowed only after the order is DELIVERED', q'[
    INSERT INTO reviews (order_id, customer_id, review_score)
    SELECT order_id, customer_id, 5 FROM orders WHERE order_id = test_pkg.getv('O_UNDELIVERED');]', -20040);
  test_pkg.expect_error('R404', 'Rule 4 Review', 'DIRECT SQL: another customer reviews the delivered order',
    'ORA-20040 only the customer who received the order', q'[
    INSERT INTO reviews (order_id, customer_id, review_score)
    VALUES (test_pkg.getv('O6'), (SELECT customer_id FROM customers WHERE user_id = test_pkg.getv('consumer2')), 5);]', -20040);
  test_pkg.expect_error('R405', 'Rule 4 Review', 'Score 6 through the package',
    'ORA-20040 score must be 1 to 5',
    q'[DECLARE r NUMBER; BEGIN r := review_pkg.submit_review(test_pkg.getv('consumer1'), test_pkg.getv('O6'), 6, 'x', 'x'); END;]', -20040);
  test_pkg.expect_error('R406', 'Rule 4 Review', 'DIRECT SQL: score 0',
    'ORA-02290 CK_REVIEWS_SCORE', q'[
    INSERT INTO reviews (order_id, customer_id, review_score)
    SELECT order_id, customer_id, 0 FROM orders WHERE order_id = test_pkg.getv('O6');]', -2290);
  test_pkg.expect_ok('R407', 'Rule 4 Review', 'Valid review by the customer after delivery',
    'Review stored', q'[DECLARE r NUMBER; BEGIN r := review_pkg.submit_review(test_pkg.getv('consumer1'), test_pkg.getv('O6'), 4, 'Good', 'Nice basket'); test_pkg.setv('REV1', r); COMMIT; END;]',
    q'[SELECT 'score=' || review_score || ' seller=' || seller_id FROM reviews WHERE review_id = test_pkg.getv('REV1')]');
  test_pkg.expect_error('R408', 'Rule 4 Review', 'DIRECT SQL: second review for the same order',
    'ORA-00001 UQ_REVIEWS_ORDER', q'[
    INSERT INTO reviews (order_id, customer_id, review_score)
    SELECT order_id, customer_id, 5 FROM orders WHERE order_id = test_pkg.getv('O6');]', -1);
  test_pkg.expect_error('R409', 'Rule 4 Review', 'DIRECT SQL: edit a submitted review',
    'ORA-20040 cannot be edited', q'[UPDATE reviews SET review_score = 5 WHERE review_id = test_pkg.getv('REV1');]', -20040);
END;
/

-- ========================================= 6. RULE 5 - SUSPICIOUS REVIEWS
BEGIN
  test_pkg.expect_ok('R501', 'Rule 5 Suspicious', 'Ten delivered orders reviewed 5 stars on the same day',
    'Exactly at the limit (10): no flag', q'[
    DECLARE o NUMBER; r NUMBER; BEGIN
      test_pkg.setv('SCORE_BEFORE_R5', trust_pkg.current_score(test_pkg.getv('TS_SELLER')));
      FOR i IN 1 .. 10 LOOP
        o := test_support_pkg.delivered_order(test_pkg.getv('consumer1'), test_pkg.getv('TS_USER'), test_pkg.getv('TS_PROD2'));
        r := review_pkg.submit_review(test_pkg.getv('consumer1'), o, 5, 'Great', 'Five stars ' || i);
      END LOOP; COMMIT; END;]',
    q'[SELECT 'flags=' || COUNT(*) FROM suspicious_review_flags WHERE seller_id = test_pkg.getv('TS_SELLER')]');
  test_pkg.expect_value('R502', 'Rule 5 Suspicious', 'No flag after 10 five-star reviews',
    q'[SELECT COUNT(*) FROM suspicious_review_flags WHERE seller_id = test_pkg.getv('TS_SELLER')]', '0');
  test_pkg.expect_ok('R503', 'Rule 5 Suspicious', '11th five-star review on the same day',
    'Flag + SUSPICIOUS_REVIEWS alert + reviews marked suspicious', q'[
    DECLARE o NUMBER; r NUMBER; BEGIN
      o := test_support_pkg.delivered_order(test_pkg.getv('consumer1'), test_pkg.getv('TS_USER'), test_pkg.getv('TS_PROD2'));
      r := review_pkg.submit_review(test_pkg.getv('consumer1'), o, 5, 'Great', 'Five stars 11'); COMMIT; END;]',
    q'[SELECT 'flags=' || (SELECT COUNT(*) FROM suspicious_review_flags WHERE seller_id = test_pkg.getv('TS_SELLER'))
           || ' alerts=' || (SELECT COUNT(*) FROM compliance_alerts WHERE seller_id = test_pkg.getv('TS_SELLER') AND alert_type = 'SUSPICIOUS_REVIEWS')
           || ' suspicious reviews=' || (SELECT COUNT(*) FROM reviews WHERE seller_id = test_pkg.getv('TS_SELLER') AND is_suspicious = 'Y') FROM dual]');
  test_pkg.expect_value('R504', 'Rule 5 Suspicious', 'Flag count, alert count, suspicious reviews',
    q'[SELECT (SELECT COUNT(*) FROM suspicious_review_flags WHERE seller_id = test_pkg.getv('TS_SELLER')) || '/'
           || (SELECT COUNT(*) FROM compliance_alerts WHERE seller_id = test_pkg.getv('TS_SELLER') AND alert_type = 'SUSPICIOUS_REVIEWS') || '/'
           || (SELECT COUNT(*) FROM reviews WHERE seller_id = test_pkg.getv('TS_SELLER') AND is_suspicious = 'Y') FROM dual]', '1/1/11');
  test_pkg.expect_value('R505', 'Rule 5 Suspicious', 'Trust Score went down after the flag',
    q'[SELECT CASE WHEN trust_pkg.current_score(test_pkg.getv('TS_SELLER')) < test_pkg.getv('SCORE_BEFORE_R5') THEN 'LOWER' ELSE 'NOT LOWER' END FROM dual]', 'LOWER');
  test_pkg.expect_error('R506', 'Rule 5 Suspicious', 'DIRECT SQL: remove the suspicious flag from a review',
    'ORA-20090 cannot be removed', q'[
    UPDATE reviews SET is_suspicious = 'N' WHERE seller_id = test_pkg.getv('TS_SELLER') AND is_suspicious = 'Y';]', -20090);
END;
/

-- ======================================== 7. RULES 2 & 3 - COMPLAINTS
BEGIN
  test_pkg.expect_ok('R201', 'Rule 2 Acknowledge', 'Consumer files a complaint',
    'Deadlines set to +72 hours and +15 days by the trigger', q'[
    DECLARE c NUMBER; BEGIN c := complaint_pkg.file_complaint(test_pkg.getv('consumer1'), test_pkg.getv('O6'), NULL, 'Basket arrived damaged');
      test_pkg.setv('C1', c); COMMIT; END;]',
    q'[SELECT ROUND((ack_deadline - filed_at) * 24) || 'h / ' || ROUND(response_deadline - filed_at) || 'd' FROM complaints WHERE complaint_id = test_pkg.getv('C1')]');
  test_pkg.expect_value('R202', 'Rule 2 Acknowledge', 'Deadline arithmetic',
    q'[SELECT ROUND((ack_deadline - filed_at) * 24) || '/' || ROUND(response_deadline - filed_at) FROM complaints WHERE complaint_id = test_pkg.getv('C1')]', '72/15');
  test_pkg.expect_error('R203', 'Rule 2 Acknowledge', 'DIRECT SQL: extend the acknowledgement deadline',
    'ORA-20020 legal deadlines cannot be changed',
    q'[UPDATE complaints SET ack_deadline = ack_deadline + 10 WHERE complaint_id = test_pkg.getv('C1');]', -20020);
  test_pkg.expect_error('R204', 'Rule 2 Acknowledge', 'Another seller tries to acknowledge it',
    'ORA-20003 not addressed to your shop',
    q'[complaint_pkg.acknowledge(test_pkg.getv('kigali_crafts'), test_pkg.getv('C1'));]', -20003);
  test_pkg.expect_error('R205', 'Rule 2 Acknowledge', 'DIRECT SQL: raise the ACK alert flag before the deadline',
    'ORA-20020 deadline has not passed yet',
    q'[UPDATE complaints SET ack_alert_raised = 'Y' WHERE complaint_id = test_pkg.getv('C1');]', -20020);
  test_pkg.expect_ok('R206', 'Rule 2 Acknowledge', '4 days pass without acknowledgement; ACK job runs',
    'ACK_DEADLINE_MISSED alert raised automatically', q'[
    test_support_pkg.backdate_complaint(test_pkg.getv('C1'), 4);
    complaint_pkg.check_ack_deadlines;]',
    q'[SELECT 'alerts=' || COUNT(*) FROM compliance_alerts WHERE related_table = 'COMPLAINTS' AND related_id = test_pkg.getv('C1') AND alert_type = 'ACK_DEADLINE_MISSED']');
  test_pkg.expect_value('R207', 'Rule 2 Acknowledge', 'Alert exists for the overdue complaint',
    q'[SELECT COUNT(*) FROM compliance_alerts WHERE related_table = 'COMPLAINTS' AND related_id = test_pkg.getv('C1') AND alert_type = 'ACK_DEADLINE_MISSED']', '1');
  test_pkg.expect_ok('R208', 'Rule 2 Acknowledge', 'A second complaint is acknowledged within 72 hours',
    'No alert, COMPLAINT_ACK evidence stored', q'[
    DECLARE c NUMBER; BEGIN c := complaint_pkg.file_complaint(test_pkg.getv('consumer1'), test_pkg.getv('O6'), NULL, 'Wrong colour');
      test_pkg.setv('C2', c); complaint_pkg.acknowledge(test_pkg.getv('TS_USER'), c); COMMIT; END;]',
    q'[SELECT 'alerts=' || (SELECT COUNT(*) FROM compliance_alerts WHERE related_table = 'COMPLAINTS' AND related_id = test_pkg.getv('C2'))
          || ' evidence=' || (SELECT COUNT(*) FROM evidence_records WHERE related_table = 'COMPLAINTS' AND related_id = test_pkg.getv('C2')) FROM dual]');
  test_pkg.expect_error('R301', 'Rule 3 Response', 'Formal response before acknowledgement',
    'ORA-20020 must be ACKNOWLEDGED before a formal response',
    q'[complaint_pkg.respond(test_pkg.getv('TS_USER'), test_pkg.getv('C1'), 'We will replace it');]', -20020);
  test_pkg.expect_error('R302', 'Rule 3 Response', 'Formal response without text',
    'ORA-20020 response text is required', q'[complaint_pkg.respond(test_pkg.getv('TS_USER'), test_pkg.getv('C2'), NULL);]', -20020);
  test_pkg.expect_ok('R303', 'Rule 3 Response', 'Second complaint answered on time',
    'Status RESPONDED, no violation', q'[complaint_pkg.respond(test_pkg.getv('TS_USER'), test_pkg.getv('C2'), 'Replacement sent'); COMMIT;]',
    q'[SELECT complaint_status || ' violations=' || (SELECT COUNT(*) FROM violations v WHERE v.related_table = 'COMPLAINTS' AND v.related_id = c.complaint_id)
         FROM complaints c WHERE complaint_id = test_pkg.getv('C2')]');
  test_pkg.expect_ok('R304', 'Rule 3 Response', '16 days pass without a response; response job runs',
    'RESPONSE_DEADLINE_MISSED violation recorded, Trust Score recalculated', q'[
    test_pkg.setv('SCORE_BEFORE_R3', trust_pkg.current_score(test_pkg.getv('TS_SELLER')));
    test_support_pkg.backdate_complaint(test_pkg.getv('C1'), 12);   -- now 16 days old in total
    complaint_pkg.check_response_deadlines;]',
    q'[SELECT 'violations=' || COUNT(*) FROM violations WHERE related_table = 'COMPLAINTS' AND related_id = test_pkg.getv('C1')]');
  test_pkg.expect_value('R305', 'Rule 3 Response', 'Violation exists and score decreased',
    q'[SELECT (SELECT COUNT(*) FROM violations WHERE related_table = 'COMPLAINTS' AND related_id = test_pkg.getv('C1') AND violation_type = 'RESPONSE_DEADLINE_MISSED')
          || '/' || CASE WHEN trust_pkg.current_score(test_pkg.getv('TS_SELLER')) < test_pkg.getv('SCORE_BEFORE_R3') THEN 'LOWER' ELSE 'NOT LOWER' END FROM dual]', '1/LOWER');
  test_pkg.expect_error('R306', 'Rule 3 Response', 'DIRECT SQL: undo the violation flag',
    'ORA-20090 cannot be undone', q'[UPDATE complaints SET resp_violation_raised = 'N' WHERE complaint_id = test_pkg.getv('C1');]', -20090);
  test_pkg.expect_error('R307', 'Rule 3 Response', 'DIRECT SQL: delete the complaint',
    'ORA-20090 legal records', q'[DELETE FROM complaints WHERE complaint_id = test_pkg.getv('C1');]', -20090);
END;
/

-- ====================================== 8. RULE 7 - LATE DELIVERY & REFUND
BEGIN
  test_pkg.expect_error('R701', 'Rule 7 Late/refund', 'Refund requested for an on-time order',
    'ORA-20070 refund not allowed',
    q'[DECLARE r NUMBER; BEGIN r := payment_pkg.request_refund(test_pkg.getv('consumer1'), test_pkg.getv('O6')); END;]', -20070);
  test_pkg.expect_ok('R702', 'Rule 7 Late/refund', 'Order promised 3 days ago is delivered today',
    'is_late = Y, late_days = 3, LATE_DELIVERY alert, Trust Score recalculated', q'[
    DECLARE o NUMBER; p NUMBER; BEGIN
      test_pkg.setv('SCORE_BEFORE_R7', trust_pkg.current_score(test_pkg.getv('TS_SELLER')));
      o := order_pkg.place_order(test_pkg.getv('consumer1'), test_pkg.getv('TS_PROD'), 1);
      p := payment_pkg.make_payment(test_pkg.getv('consumer1'), o, 'MTN_MOMO', 10000);
      order_pkg.approve_order(test_pkg.getv('TS_USER'), o);
      order_pkg.ship_order(test_pkg.getv('TS_USER'), o);
      test_support_pkg.make_order_overdue(o, 3);
      order_pkg.deliver_order(test_pkg.getv('consumer1'), o);
      test_pkg.setv('O_LATE', o); COMMIT; END;]',
    q'[SELECT 'late=' || is_late || ' days=' || late_days || ' alerts=' ||
              (SELECT COUNT(*) FROM compliance_alerts WHERE alert_type = 'LATE_DELIVERY' AND related_id = o.order_id)
         FROM orders o WHERE order_id = test_pkg.getv('O_LATE')]');
  test_pkg.expect_value('R703', 'Rule 7 Late/refund', 'Late flag, days and alert',
    q'[SELECT is_late || '/' || late_days || '/' || (SELECT COUNT(*) FROM compliance_alerts WHERE alert_type = 'LATE_DELIVERY' AND related_id = o.order_id)
         FROM orders o WHERE order_id = test_pkg.getv('O_LATE')]', 'Y/3/1');
  test_pkg.expect_value('R704', 'Rule 7 Late/refund', 'Late delivery counts against the Trust Score',
    q'[SELECT CASE WHEN trust_pkg.current_score(test_pkg.getv('TS_SELLER')) < test_pkg.getv('SCORE_BEFORE_R7') THEN 'LOWER' ELSE 'NOT LOWER' END FROM dual]', 'LOWER');
  test_pkg.expect_error('R705', 'Rule 7 Late/refund', 'DIRECT SQL: refund row for an on-time order',
    'ORA-20070 only for orders delivered late', q'[
    INSERT INTO refunds (order_id, customer_id, amount_rwf)
    SELECT order_id, customer_id, order_total_rwf FROM orders WHERE order_id = test_pkg.getv('O6');]', -20070);
  test_pkg.expect_error('R706', 'Rule 7 Late/refund', 'Another consumer asks for the refund',
    'ORA-20003 not yours',
    q'[DECLARE r NUMBER; BEGIN r := payment_pkg.request_refund(test_pkg.getv('consumer2'), test_pkg.getv('O_LATE')); END;]', -20003);
  test_pkg.expect_ok('R707', 'Rule 7 Late/refund', 'Eligible consumer requests a refund',
    'Refund REQUESTED for the full order total',
    q'[DECLARE r NUMBER; BEGIN r := payment_pkg.request_refund(test_pkg.getv('consumer1'), test_pkg.getv('O_LATE')); test_pkg.setv('RF1', r); COMMIT; END;]',
    q'[SELECT refund_status || ' ' || amount_rwf FROM refunds WHERE refund_id = test_pkg.getv('RF1')]');
  test_pkg.expect_error('R708', 'Rule 7 Late/refund', 'DIRECT SQL: mark a payment REFUNDED before the refund is paid',
    'ORA-20070 only after a refund is PAID',
    q'[UPDATE payments SET payment_status = 'REFUNDED' WHERE order_id = test_pkg.getv('O_LATE');]', -20070);
  test_pkg.expect_ok('R709', 'Rule 7 Late/refund', 'Seller approves and pays the refund',
    'Refund PAID and the payment marked REFUNDED', q'[
    payment_pkg.decide_refund(test_pkg.getv('TS_USER'), test_pkg.getv('RF1'), 'APPROVED');
    payment_pkg.pay_refund(test_pkg.getv('TS_USER'), test_pkg.getv('RF1')); COMMIT;]',
    q'[SELECT (SELECT refund_status FROM refunds WHERE refund_id = test_pkg.getv('RF1')) || ' / payment ' ||
              (SELECT MAX(payment_status) FROM payments WHERE order_id = test_pkg.getv('O_LATE')) FROM dual]');
END;
/

-- ======================================= 9. TRUST SCORE + RULE 8
BEGIN
  test_pkg.expect_error('R801', 'Rule 8 Suspension', 'DIRECT SQL: suspend a seller without a compliance decision',
    'ORA-20080 must be backed by a recorded compliance decision',
    q'[UPDATE sellers SET seller_status = 'SUSPENDED' WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20080);
  test_pkg.expect_error('R802', 'Trust Score', 'DIRECT SQL: overwrite the Trust Score with 100',
    'ORA-20090 only TRUST_PKG', q'[UPDATE sellers SET current_trust_score = 100 WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20090);
  test_pkg.expect_error('R803', 'Trust Score', 'DIRECT SQL: edit Trust Score history',
    'ORA-20090 append-only', q'[UPDATE trust_scores SET score_value = 100 WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20090);
  test_pkg.expect_ok('R804', 'Trust Score', 'Explain the current score',
    'Text with each component', q'[test_pkg.setv('DUMMY', 0);]',
    q'[SELECT SUBSTR(trust_pkg.explain_score(test_pkg.getv('TS_SELLER')), 1, 300) FROM dual]');
  test_pkg.expect_ok('R805', 'Rule 8 Suspension', 'Compliance officer confirms the response violation + records 2 more (3 within 90 days)',
    'Seller automatically SUSPENDED (AUTO_SUSPEND), products hidden', q'[
    DECLARE v NUMBER; BEGIN
      SELECT violation_id INTO v FROM violations WHERE related_table = 'COMPLAINTS' AND related_id = test_pkg.getv('C1');
      officer_pkg.confirm_violation(test_pkg.getv('compliance'), v, 'Confirmed after review');
      v := officer_pkg.record_violation(test_pkg.getv('compliance'), test_pkg.getv('TS_SELLER'), 'MISLEADING_INFORMATION', 'Wrong size advertised');
      v := officer_pkg.record_violation(test_pkg.getv('compliance'), test_pkg.getv('TS_SELLER'), 'FAKE_REVIEWS', 'Confirmed review manipulation');
      test_pkg.setv('V_FAKE', v); COMMIT; END;]',
    q'[SELECT s.seller_status || ', decisions=' || (SELECT COUNT(*) FROM compliance_decisions d WHERE d.seller_id = s.seller_id AND d.decision_type = 'AUTO_SUSPEND')
          || ', visible=' || (SELECT COUNT(*) FROM products p WHERE p.seller_id = s.seller_id AND p.is_visible = 'Y')
         FROM sellers s WHERE s.seller_id = test_pkg.getv('TS_SELLER')]');
  test_pkg.expect_value('R806', 'Rule 8 Suspension', 'Status / auto decision / visible products',
    q'[SELECT s.seller_status || '/' || (SELECT COUNT(*) FROM compliance_decisions d WHERE d.seller_id = s.seller_id AND d.decision_type = 'AUTO_SUSPEND')
          || '/' || (SELECT COUNT(*) FROM products p WHERE p.seller_id = s.seller_id AND p.is_visible = 'Y')
         FROM sellers s WHERE s.seller_id = test_pkg.getv('TS_SELLER')]', 'SUSPENDED/1/0');
  test_pkg.expect_error('R807', 'Rule 8 Suspension', 'DIRECT SQL: lift the suspension without a decision',
    'ORA-20080 only a compliance officer REACTIVATE decision',
    q'[UPDATE sellers SET seller_status = 'ACTIVE' WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20080);
  test_pkg.expect_ok('R808', 'Trust Score', 'Compliance action: dismiss the FAKE_REVIEWS violation',
    'Score increases (violation penalty removed)', q'[
    test_pkg.setv('SCORE_BEFORE_DISMISS', trust_pkg.current_score(test_pkg.getv('TS_SELLER')));
    officer_pkg.dismiss_violation(test_pkg.getv('compliance'), test_pkg.getv('V_FAKE'), 'Reviews verified as genuine'); COMMIT;]',
    q'[SELECT test_pkg.getv('SCORE_BEFORE_DISMISS') || ' -> ' || trust_pkg.current_score(test_pkg.getv('TS_SELLER')) FROM dual]');
  test_pkg.expect_value('R809', 'Trust Score', 'Score is higher after the dismissal',
    q'[SELECT CASE WHEN trust_pkg.current_score(test_pkg.getv('TS_SELLER')) > test_pkg.getv('SCORE_BEFORE_DISMISS') THEN 'HIGHER' ELSE 'NOT HIGHER' END FROM dual]', 'HIGHER');
  test_pkg.expect_ok('R810', 'Rule 8 Suspension', 'Compliance officer reactivates the seller',
    'Seller ACTIVE, products visible again', q'[officer_pkg.reactivate_seller(test_pkg.getv('compliance'), test_pkg.getv('TS_SELLER'), 'Corrective plan accepted'); COMMIT;]',
    q'[SELECT s.seller_status || ', visible=' || (SELECT COUNT(*) FROM products p WHERE p.seller_id = s.seller_id AND p.is_visible = 'Y')
         FROM sellers s WHERE s.seller_id = test_pkg.getv('TS_SELLER')]');
  test_pkg.expect_value('R811', 'Audit & evidence', 'Evidence from before the reactivation is still available',
    q'[SELECT CASE WHEN COUNT(DISTINCT evidence_type) >= 4 THEN 'HISTORY KEPT' ELSE 'MISSING' END FROM evidence_records
        WHERE seller_id = test_pkg.getv('TS_SELLER') AND evidence_type IN ('VIOLATION','SUSPENSION','REACTIVATION','LICENCE_DECISION','SUSPICIOUS_REVIEWS')]', 'HISTORY KEPT');
END;
/

-- Score-based suspension: weights made heavy for this test, then restored
BEGIN
  test_pkg.expect_ok('R812', 'Rule 8 Suspension', 'Trust Score below 40 (heavier violation weight) suspends a seller',
    'Seller SUSPENDED with reason "Trust Score ... below 40"', q'[
    DECLARE u NUMBER; s NUMBER; l NUMBER; v NUMBER; BEGIN
      security_pkg.set_config(test_pkg.getv('admin'), 'TS_PEN_VIOL', 35);
      security_pkg.set_config(test_pkg.getv('admin'), 'TS_CAP_VIOL', 100);
      u := security_pkg.register_user('tseller3_' || test_pkg.sfx, 'Test#2026a', 'Score Seller', 'ts3' || test_pkg.sfx || '@test.rw', NULL, 'SELLER');
      s := seller_pkg.register_seller(u, 'Score Shop ' || test_pkg.sfx, '2' || LPAD(test_pkg.g_run, 5, '0') || '003', 3);
      l := seller_pkg.submit_licence(u, 'TEST-LIC-' || test_pkg.sfx || '-3', TRUNC(SYSDATE) - 1, TRUNC(SYSDATE) + 365);
      seller_pkg.verify_licence(test_pkg.getv('rdb_officer'), l);
      test_pkg.setv('SCORE_SELLER', s);
      v := officer_pkg.record_violation(test_pkg.getv('compliance'), s, 'MISLEADING_INFORMATION', 'Test 1');
      v := officer_pkg.record_violation(test_pkg.getv('compliance'), s, 'OTHER', 'Test 2');
      security_pkg.set_config(test_pkg.getv('admin'), 'TS_PEN_VIOL', 8);
      security_pkg.set_config(test_pkg.getv('admin'), 'TS_CAP_VIOL', 40);
      COMMIT;
    EXCEPTION WHEN OTHERS THEN
      security_pkg.set_config(test_pkg.getv('admin'), 'TS_PEN_VIOL', 8);
      security_pkg.set_config(test_pkg.getv('admin'), 'TS_CAP_VIOL', 40);
      COMMIT; RAISE;
    END;]',
    q'[SELECT seller_status || ' score=' || current_trust_score || ' : ' || status_reason FROM sellers WHERE seller_id = test_pkg.getv('SCORE_SELLER')]');
  test_pkg.expect_value('R813', 'Rule 8 Suspension', 'Suspended because of the score (not the count)',
    q'[SELECT seller_status || '/' || CASE WHEN status_reason LIKE '%Trust Score%' THEN 'SCORE' ELSE status_reason END
         FROM sellers WHERE seller_id = test_pkg.getv('SCORE_SELLER')]', 'SUSPENDED/SCORE');
  test_pkg.expect_error('R814', 'Rule 8 Suspension', 'Reactivation refused while the score is below 40',
    'ORA-20080 Trust Score below 40',
    q'[officer_pkg.reactivate_seller(test_pkg.getv('compliance'), test_pkg.getv('SCORE_SELLER'), 'try');]', -20080);
  test_pkg.expect_value('R815', 'Trust Score', 'Weights restored after the test',
    q'[SELECT (SELECT config_value FROM system_config WHERE config_key = 'TS_PEN_VIOL') || '/' ||
              (SELECT config_value FROM system_config WHERE config_key = 'TS_CAP_VIOL') FROM dual]', '8/40');
END;
/

-- ====================================== 10. TRIGGERS, AUDIT, EVIDENCE
BEGIN
  test_pkg.expect_error('TR01', 'Triggers', 'DIRECT SQL: delete evidence (statement-level trigger)',
    'ORA-20090 append-only', q'[DELETE FROM evidence_records WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20090);
  test_pkg.expect_error('TR02', 'Triggers', 'DIRECT SQL: delete audit logs',
    'ORA-20090 append-only', q'[DELETE FROM audit_logs;]', -20090);
  test_pkg.expect_error('TR03', 'Triggers', 'DIRECT SQL: delete a seller',
    'ORA-20090 never deleted', q'[DELETE FROM sellers WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20090);
  test_pkg.expect_error('TR04', 'Triggers', 'DIRECT SQL: delete a violation',
    'ORA-20090 dismiss them instead', q'[DELETE FROM violations WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20090);
  test_pkg.expect_error('TR05', 'Triggers', 'DIRECT SQL: dismiss a violation without a compliance officer',
    'ORA-20002 only an active compliance officer', q'[
    UPDATE violations SET violation_status = 'DISMISSED' WHERE seller_id = test_pkg.getv('TS_SELLER') AND violation_status = 'CONFIRMED';]', -20002);
  test_pkg.expect_error('TR06', 'Triggers', 'DIRECT SQL: delete a compliance decision',
    'ORA-20090 append-only', q'[DELETE FROM compliance_decisions WHERE seller_id = test_pkg.getv('TS_SELLER');]', -20090);
  test_pkg.expect_value('AU01', 'Audit & evidence', 'Licence verification audited with the RDB officer as actor',
    q'[SELECT CASE WHEN COUNT(*) > 0 THEN 'FOUND' ELSE 'MISSING' END FROM audit_logs
        WHERE table_name = 'SELLER_LICENCES' AND record_id = TO_CHAR(test_pkg.getv('TS_LIC'))
          AND app_user_id = test_pkg.getv('rdb_officer') AND new_value LIKE '%VERIFIED%']', 'FOUND');
  test_pkg.expect_value('AU02', 'Audit & evidence', 'Blocked attempts are logged as DENIED (kept despite rollback)',
    q'[SELECT CASE WHEN COUNT(*) > 0 THEN 'FOUND' ELSE 'MISSING' END FROM audit_logs
        WHERE outcome = 'DENIED' AND action_ts > SYSTIMESTAMP - INTERVAL '1' HOUR]', 'FOUND');
  test_pkg.expect_value('AU03', 'Audit & evidence', 'Configuration change audited with old and new value',
    q'[SELECT CASE WHEN COUNT(*) > 0 THEN 'FOUND' ELSE 'MISSING' END FROM audit_logs
        WHERE table_name = 'SYSTEM_CONFIG' AND record_id = 'TS_PEN_VIOL' AND old_value = '8' AND new_value = '35']', 'FOUND');
  test_pkg.expect_value('AU04', 'Audit & evidence', 'RICA evidence view shows the suspension of the test seller',
    q'[SELECT CASE WHEN COUNT(*) > 0 THEN 'VISIBLE' ELSE 'MISSING' END FROM v_rica_evidence
        WHERE seller_id = test_pkg.getv('TS_SELLER') AND evidence_type = 'SUSPENSION']', 'VISIBLE');
END;
/

-- ====================================== 11. IMPORT, ANALYTICS, PREDICTION
BEGIN
  test_pkg.expect_value('IM01', 'Data import', 'Every import entity has a finished run',
    q'[SELECT CASE WHEN COUNT(*) >= 10 AND SUM(CASE WHEN import_status = 'RUNNING' THEN 1 ELSE 0 END) = 0
                   THEN 'COMPLETE' ELSE 'INCOMPLETE (' || COUNT(*) || ' runs)' END FROM import_runs]', 'COMPLETE');
  test_pkg.expect_value('IM02', 'Data import', 'Processed = imported + rejected for every row-level entity',
    q'[SELECT CASE WHEN COUNT(*) = 0 THEN 'BALANCED' ELSE COUNT(*) || ' unbalanced' END FROM import_runs
        WHERE entity_name NOT IN ('POST_PROCESSING') AND rows_processed <> rows_imported + rows_rejected]', 'BALANCED');
  test_pkg.expect_value('IM03', 'Data import', 'Rejected rows are logged with a reason',
    q'[SELECT CASE WHEN (SELECT SUM(rows_rejected) FROM import_runs WHERE entity_name NOT IN ('PRODUCTS','POST_PROCESSING'))
                        = (SELECT COUNT(*) FROM import_rejects j JOIN import_runs r ON r.import_id = j.import_id
                            WHERE r.entity_name NOT IN ('PRODUCTS','POST_PROCESSING'))
                   THEN 'ALL LOGGED' ELSE 'MISMATCH' END FROM dual]', 'ALL LOGGED');
  test_pkg.expect_value('IM04', 'Data import', 'Imported orders: payments equal the order total (Rule 6)',
    q'[SELECT COUNT(*) FROM orders o WHERE o.is_imported = 'Y'
        AND o.order_total_rwf <> (SELECT NVL(SUM(amount_rwf), 0) FROM payments p WHERE p.order_id = o.order_id)]', '0');
  test_pkg.expect_value('IM05', 'Data import', 'All imported licences are flagged as simulated',
    q'[SELECT COUNT(*) FROM seller_licences l JOIN sellers s ON s.seller_id = l.seller_id
        WHERE s.source_seller_id IS NOT NULL AND l.is_simulated <> 'Y']', '0');
  test_pkg.expect_value('IM06', 'Data import', 'Imported delivered orders: late flag matches the dates',
    q'[SELECT COUNT(*) FROM orders WHERE is_imported = 'Y' AND order_status = 'DELIVERED'
        AND is_late <> CASE WHEN TRUNC(delivered_ts) > TRUNC(estimated_delivery_date) THEN 'Y' ELSE 'N' END]', '0');
  test_pkg.expect_value('AN01', 'Analytics', 'All six question views return rows',
    q'[SELECT CASE WHEN (SELECT COUNT(*) FROM v_q1_seller_violations) > 0 AND (SELECT COUNT(*) FROM v_q2_complaint_timeliness) > 0
                    AND (SELECT COUNT(*) FROM v_q3_suspicious_reviews) > 0 AND (SELECT COUNT(*) FROM v_q4_late_by_district) > 0
                    AND (SELECT COUNT(*) FROM v_q5_late_vs_complaints) > 0 AND (SELECT COUNT(*) FROM v_q6_monthly_complaints) > 0
                   THEN 'ALL ANSWERED' ELSE 'SOME EMPTY' END FROM dual]', 'ALL ANSWERED');
  test_pkg.expect_value('AN02', 'Analytics', 'Q4 view agrees with a direct count',
    q'[SELECT CASE WHEN (SELECT SUM(late_orders) FROM v_q4_late_by_district)
                      = (SELECT COUNT(*) FROM orders WHERE order_status = 'DELIVERED' AND is_late = 'Y')
                   THEN 'CONSISTENT' ELSE 'DIFFERENT' END FROM dual]', 'CONSISTENT');
  test_pkg.expect_ok('PR01', 'Prediction', 'Run the forecast (moving average + linear regression)',
    'Run stored with back-test rows for both methods and 2 forecasts', q'[DECLARE r NUMBER; BEGIN r := prediction_pkg.run_forecast; test_pkg.setv('PRED_RUN', r); COMMIT; END;]',
    q'[SELECT LISTAGG(method || '=' || predicted_value || ' (MAE ' || mae || ')' || CASE WHEN is_best = 'Y' THEN ' BEST' END, '; ')
              WITHIN GROUP (ORDER BY method) FROM predictions WHERE run_id = test_pkg.getv('PRED_RUN') AND prediction_kind = 'FORECAST']');
  test_pkg.expect_value('PR02', 'Prediction', 'Exactly one method is marked best',
    q'[SELECT COUNT(*) FROM predictions WHERE run_id = test_pkg.getv('PRED_RUN') AND is_best = 'Y']', '1');
  test_pkg.expect_value('PR03', 'Prediction', 'Stored MAE equals the mean of the stored back-test errors',
    q'[SELECT CASE WHEN COUNT(*) = 0 THEN 'MATCH' ELSE 'MISMATCH' END FROM predictions f
        WHERE f.run_id = test_pkg.getv('PRED_RUN') AND f.prediction_kind = 'FORECAST'
          AND ABS(f.mae - (SELECT AVG(b.abs_error) FROM predictions b WHERE b.run_id = f.run_id
                             AND b.method = f.method AND b.prediction_kind = 'BACKTEST')) > 0.01]', 'MATCH');
  test_pkg.expect_value('PR04', 'Prediction', 'Best method has the lowest MAE',
    q'[SELECT CASE WHEN MAX(CASE WHEN is_best = 'Y' THEN mae END) = MIN(mae) THEN 'LOWEST' ELSE 'NOT LOWEST' END
         FROM predictions WHERE run_id = test_pkg.getv('PRED_RUN') AND prediction_kind = 'FORECAST']', 'LOWEST');
  -- Forecast warning: a warning exists exactly when the best forecast is more than
  -- PRED_WARN_PCT_ABOVE % above the median complete month (or the month was already acknowledged)
  test_pkg.expect_value('PR05', 'Prediction', 'Forecast warning raised only when the forecast is unusually high',
    q'[WITH f AS (SELECT p.predicted_value pv, p.target_month tm, r.first_month fm, r.last_month lm
                    FROM predictions p JOIN prediction_runs r ON r.run_id = p.run_id
                   WHERE p.run_id = test_pkg.getv('PRED_RUN') AND p.prediction_kind = 'FORECAST' AND p.is_best = 'Y'),
            b AS (SELECT MEDIAN(c.complaints) med FROM v_q6_monthly_complaints c, f WHERE c.month_start BETWEEN f.fm AND f.lm),
            w AS (SELECT COUNT(*) n FROM forecast_warnings WHERE run_id = test_pkg.getv('PRED_RUN')),
            a AS (SELECT COUNT(*) n FROM forecast_warnings x, f WHERE x.target_month = f.tm AND x.warning_status = 'ACKNOWLEDGED')
       SELECT CASE WHEN (f.pv - b.med) / b.med * 100 > (SELECT config_value FROM system_config WHERE config_key = 'PRED_WARN_PCT_ABOVE')
                   THEN CASE WHEN w.n = 1 OR a.n > 0 THEN 'RULE APPLIED' ELSE 'WARNING MISSING' END
                   ELSE CASE WHEN w.n = 0 THEN 'RULE APPLIED' ELSE 'FALSE WARNING' END END
         FROM f, b, w, a]', 'RULE APPLIED');
  test_pkg.expect_error('PR06', 'Prediction', 'A consumer tries to acknowledge a forecast warning',
    'ORA-20002 role not allowed',
    q'[DECLARE w NUMBER;
       BEGIN
         SELECT NVL(MAX(warning_id), 0) INTO w FROM forecast_warnings;
         officer_pkg.acknowledge_forecast_warning(test_pkg.getv('consumer1'), w, 'Not my job');
       END;]', -20002);
  -- Acknowledged, a second acknowledgement is refused (caught by its NAME), then rolled
  -- back so the warning stays OPEN for the Compliance Officer's dashboard
  test_pkg.expect_ok('PR07', 'Prediction', 'Compliance Officer acknowledges the open forecast warning',
    'ACKNOWLEDGED, a second acknowledgement refused as err_pkg.e_invalid_input; test change rolled back', q'[
    DECLARE w NUMBER; s VARCHAR2(80);
    BEGIN
      SELECT MAX(warning_id) INTO w FROM forecast_warnings WHERE warning_status = 'OPEN';
      IF w IS NULL THEN RAISE_APPLICATION_ERROR(-20003, 'No open forecast warning to acknowledge'); END IF;
      SAVEPOINT pr07;
      officer_pkg.acknowledge_forecast_warning(test_pkg.getv('compliance'), w, 'Test: extra complaint staff planned');
      SELECT warning_status INTO s FROM forecast_warnings WHERE warning_id = w;
      BEGIN
        officer_pkg.acknowledge_forecast_warning(test_pkg.getv('compliance'), w, 'Again');
        s := s || ' / second accepted';
      EXCEPTION
        WHEN err_pkg.e_invalid_input THEN s := s || ' / second refused';
      END;
      ROLLBACK TO pr07;
      IF s <> 'ACKNOWLEDGED / second refused' THEN RAISE_APPLICATION_ERROR(-20004, s); END IF;
    END;]',
    q'[SELECT 'warning ' || warning_id || ' is ' || warning_status || ': ' || message FROM forecast_warnings
        WHERE warning_id = (SELECT MAX(warning_id) FROM forecast_warnings)]');

  -- Custom exceptions (ERR_PKG): business errors can be handled by name
  test_pkg.expect_ok('EX01', 'Custom exceptions', 'err_pkg.e_rule8_suspension catches "reactivate an active seller"',
    'Rule 8 error caught by its name, not by its number', q'[
    DECLARE v_s NUMBER; v_caught BOOLEAN := FALSE;
    BEGIN
      SELECT MIN(seller_id) INTO v_s FROM sellers WHERE seller_status = 'ACTIVE';
      BEGIN
        officer_pkg.reactivate_seller(test_pkg.getv('compliance'), v_s, 'Exception test');
      EXCEPTION
        WHEN err_pkg.e_rule8_suspension THEN v_caught := TRUE;
      END;
      IF NOT v_caught THEN RAISE_APPLICATION_ERROR(-20004, 'err_pkg.e_rule8_suspension was not raised'); END IF;
    END;]');
  test_pkg.expect_ok('EX02', 'Custom exceptions', 'err_pkg.e_role_not_allowed catches a consumer running the forecast',
    'Role error caught by its name', q'[
    DECLARE v NUMBER; v_caught BOOLEAN := FALSE;
    BEGIN
      BEGIN
        v := officer_pkg.run_forecast(test_pkg.getv('consumer1'));
      EXCEPTION
        WHEN err_pkg.e_role_not_allowed THEN v_caught := TRUE;
      END;
      IF NOT v_caught THEN RAISE_APPLICATION_ERROR(-20004, 'err_pkg.e_role_not_allowed was not raised'); END IF;
    END;]');
  test_pkg.expect_value('EX03', 'Custom exceptions', 'Refused refund (R701) is in the audit log as DENIED',
    q'[SELECT CASE WHEN COUNT(*) > 0 THEN 'LOGGED' ELSE 'NOT LOGGED' END FROM audit_logs
        WHERE action = 'REQUEST_REFUND' AND outcome = 'DENIED' AND record_id = TO_CHAR(test_pkg.getv('O6'))]', 'LOGGED');
END;
/

EXEC test_pkg.summary;
SPOOL OFF
PROMPT Next: @tests/20_test_report.sql (table of results) and @tests/30_ai_readonly_test.sql as SOKO_AI
