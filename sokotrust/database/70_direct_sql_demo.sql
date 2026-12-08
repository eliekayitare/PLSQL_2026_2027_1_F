-- =====================================================================
-- SokoTrust | 70_direct_sql_demo.sql   (run as SOKOTRUST, the most powerful account)
-- Demo step 23: plain SQL that bypasses the web app AND the packages.
-- Every statement below SHOULD FAIL with the error shown in the comment.
-- Run with F5 (script) in SQL Developer; errors do not stop the script.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR CONTINUE
EXEC ctx_pkg.clear_app_user;

-- Rule 1: make a PENDING seller sell                       -> ORA-20010
UPDATE sellers SET seller_status = 'ACTIVE'
 WHERE seller_id = (SELECT seller_id FROM sellers WHERE user_id = (SELECT user_id FROM users WHERE username = 'nyamirambo_mart'));

-- Rule 1: verify a licence without an RDB officer          -> ORA-20011
UPDATE seller_licences SET licence_status = 'VERIFIED' WHERE licence_number = 'DEMO-LIC-0002';

-- Rule 1: show a product of an unverified seller           -> ORA-20010
INSERT INTO products (seller_id, product_name, category_name, unit_price_rwf, stock_qty, is_visible)
SELECT seller_id, 'Hidden goods', 'x', 1000, 1, 'Y' FROM sellers
 WHERE user_id = (SELECT user_id FROM users WHERE username = 'nyamirambo_mart');

-- Rule 2/3: move a legal deadline                          -> ORA-20020
UPDATE complaints SET response_deadline = response_deadline + 30 WHERE ROWNUM = 1;

-- Rule 4: review an order that was never delivered         -> ORA-20040
INSERT INTO reviews (order_id, customer_id, review_score)
SELECT order_id, customer_id, 5 FROM orders WHERE order_status <> 'DELIVERED' AND ROWNUM = 1;

-- Rule 4: score outside 1..5 on a delivered, unreviewed order -> ORA-02290
INSERT INTO reviews (order_id, customer_id, review_score)
SELECT o.order_id, o.customer_id, 9 FROM orders o
 WHERE o.order_status = 'DELIVERED' AND NOT EXISTS (SELECT 1 FROM reviews r WHERE r.order_id = o.order_id) AND ROWNUM = 1;

-- Rule 6: create an order that is already delivered        -> ORA-20060
INSERT INTO orders (customer_id, order_status, estimated_delivery_date)
SELECT customer_id, 'DELIVERED', SYSDATE FROM customers WHERE ROWNUM = 1;

-- Rule 6: jump CREATED -> DELIVERED                        -> ORA-20060
UPDATE orders SET order_status = 'DELIVERED' WHERE order_status = 'CREATED' AND ROWNUM = 1;

-- Rule 7: refund an order that was delivered on time       -> ORA-20070
INSERT INTO refunds (order_id, customer_id, amount_rwf)
SELECT order_id, customer_id, order_total_rwf FROM orders
 WHERE order_status = 'DELIVERED' AND is_late = 'N' AND ROWNUM = 1;

-- Rule 8: suspend / unsuspend without a recorded decision  -> ORA-20080
UPDATE sellers SET seller_status = 'SUSPENDED' WHERE seller_status = 'ACTIVE' AND ROWNUM = 1;
UPDATE sellers SET seller_status = 'ACTIVE'    WHERE seller_status = 'SUSPENDED' AND ROWNUM = 1;

-- Trust Score cannot be typed in                           -> ORA-20090
UPDATE sellers SET current_trust_score = 100 WHERE current_trust_score < 100 AND ROWNUM = 1;

-- Evidence and audit cannot be erased                      -> ORA-20090
DELETE FROM evidence_records;
DELETE FROM audit_logs;
DELETE FROM violations;

-- The refused attempts were themselves logged (autonomous transaction)
ROLLBACK;
SELECT action_ts, action, table_name, record_id, new_value, outcome
  FROM audit_logs WHERE outcome = 'DENIED' ORDER BY audit_id DESC FETCH FIRST 10 ROWS ONLY;
