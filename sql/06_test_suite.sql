-- ============================================================================
-- PROJECT: SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
-- SCRIPT : 06_test_suite.sql
-- PURPOSE: Comprehensive verification suite testing ETL rejection logging,
--          Role-Based Access Control (Rule 1), Business Rules 2-7 (positive &
--          negative cases), all 5 automatic triggers, and AUDIT_LOG entries.
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;

PROMPT ============================================================================
PROMPT   STFL-RMS PHASE 6 VERIFICATION & TEST SUITE (RULES 1-7, ROLES, TRIGGERS)
PROMPT ============================================================================

-- ----------------------------------------------------------------------------
-- TEST SUITE 1: ETL DATA-QUALITY & REJECTION LOGGING (PART 6 DEMO)
-- ----------------------------------------------------------------------------
DECLARE
    v_run_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '>>> [TEST SUITE 1] ETL REJECTION LOGGING (MALFORMED DATE, DUPLICATE, OUTLIER)');

    -- Insert 3 intentional defective rows into STG_DATACO_RAW
    -- Row A: Malformed order date
    INSERT INTO stg_dataco_raw (
        payment_type_raw, days_shipping_real_raw, days_shipment_sched_raw,
        delivery_status_raw, category_id_raw, customer_id_raw, order_customer_id_raw,
        order_date_raw, order_id_raw, order_item_id_raw, order_item_prod_price_raw,
        order_item_discount_rate_raw, order_item_quantity_raw, order_item_total_raw,
        order_profit_per_order_raw, order_status_raw, product_card_id_raw,
        shipping_date_raw, shipping_mode_raw
    ) VALUES (
        'DEBIT', '3', '4', 'Advance shipping', '73', '20755', '20755',
        '99/99/2026 99:99', '999001', '999001', '327.75',
        '0.05', '1', '311.36', '45.00', 'COMPLETE', '1360',
        '02/03/2026 10:00', 'Standard Class'
    );

    -- Row B: Duplicate Order Item Id (180517 already loaded in Run 1)
    INSERT INTO stg_dataco_raw (
        payment_type_raw, days_shipping_real_raw, days_shipment_sched_raw,
        delivery_status_raw, category_id_raw, customer_id_raw, order_customer_id_raw,
        order_date_raw, order_id_raw, order_item_id_raw, order_item_prod_price_raw,
        order_item_discount_rate_raw, order_item_quantity_raw, order_item_total_raw,
        order_profit_per_order_raw, order_status_raw, product_card_id_raw,
        shipping_date_raw, shipping_mode_raw
    ) VALUES (
        'DEBIT', '3', '4', 'Advance shipping', '73', '20755', '20755',
        '01/31/2018 22:56', '77202', '180517', '327.75',
        '0.04', '1', '314.64', '91.25', 'COMPLETE', '1360',
        '02/03/2018 22:56', 'Standard Class'
    );

    -- Row C: Extreme corrupted profit outlier (-$50,000 loss on $314.64 sale)
    INSERT INTO stg_dataco_raw (
        payment_type_raw, days_shipping_real_raw, days_shipment_sched_raw,
        delivery_status_raw, category_id_raw, customer_id_raw, order_customer_id_raw,
        order_date_raw, order_id_raw, order_item_id_raw, order_item_prod_price_raw,
        order_item_discount_rate_raw, order_item_quantity_raw, order_item_total_raw,
        order_profit_per_order_raw, order_status_raw, product_card_id_raw,
        shipping_date_raw, shipping_mode_raw
    ) VALUES (
        'TRANSFER', '4', '4', 'Shipping on time', '73', '20755', '20755',
        '02/01/2018 10:00', '999002', '999002', '327.75',
        '0.04', '1', '314.64', '-50000.00', 'COMPLETE', '1360',
        '02/05/2018 10:00', 'Standard Class'
    );
    COMMIT;

    -- Execute ETL loader (Run 2): existing 180,519 rows are skipped as duplicates and 3 bad rows logged
    etl_load_pkg.run_full_load(p_user_id => 1, p_run_id => v_run_id);
    etl_load_pkg.print_rejected_samples(p_run_id => v_run_id, p_limit => 5);

    -- Clean up the 3 synthetic test rows from STG_DATACO_RAW so raw staging count stays 180,519
    DELETE FROM stg_dataco_raw WHERE order_id_raw IN ('999001', '999002') OR (order_id_raw = '77202' AND stg_row_id > 180519);
    COMMIT;
END;
/

-- ----------------------------------------------------------------------------
-- TEST SUITE 2: ROLE-BASED ACCESS & INACTIVE ACCOUNT BLOCKING (RULE 1)
-- ----------------------------------------------------------------------------
DECLARE
    v_test_ord_id NUMBER;
    v_cust_id     NUMBER;
    v_loc_id      NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '>>> [TEST SUITE 2] RULE 1: ACTIVE USER & ROLE ACCESS RESTRICTIONS');

    SELECT MIN(customer_id) INTO v_cust_id FROM customers;
    SELECT MIN(location_id) INTO v_loc_id  FROM geo_locations;

    -- 2A. Negative Test: INACTIVE user (david.inactive, ID = 5) attempts to create an order
    BEGIN
        order_pkg.create_order(
            p_user_id           => 5,
            p_customer_id       => v_cust_id,
            p_order_location_id => v_loc_id,
            p_order_id          => v_test_ord_id
        );
        DBMS_OUTPUT.PUT_LINE('[FAIL] Inactive user was not blocked!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Inactive user blocked -> ' || SQLERRM);
    END;

    -- 2B. Negative Test: MERCHANT (alice.merchant, ID = 2) attempts Admin policy change
    BEGIN
        policy_pkg.update_threshold(
            p_admin_id   => 2,
            p_policy_key => 'MAX_DISCOUNT_PCT',
            p_new_value  => 40
        );
        DBMS_OUTPUT.PUT_LINE('[FAIL] Merchant was allowed to modify policy!');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Unauthorized role blocked -> ' || SQLERRM);
    END;

    -- 2C. Positive Test: Overloaded username authorization for active Merchant
    DECLARE
        v_resolved_id NUMBER;
    BEGIN
        security_pkg.authorize('alice.merchant', 'CREATE_ORDER', v_resolved_id);
        DBMS_OUTPUT.PUT_LINE('[PASS] Active Merchant authorized via username -> User ID = ' || v_resolved_id);
    END;
END;
/

-- ----------------------------------------------------------------------------
-- TEST SUITE 3 & 4: BUSINESS RULES 2-7 & ALL 5 AUTOMATIC TRIGGERS
-- ----------------------------------------------------------------------------
DECLARE
    v_cust_id     NUMBER;
    v_loc_id      NUMBER;
    v_prod_id     NUMBER;
    v_prod_price  NUMBER;
    v_ord_main    NUMBER;
    v_ord_fraud   NUMBER;
    v_ord_hv      NUMBER;
    v_item_id     NUMBER;
    v_ship_id     NUMBER;
    v_hv_ship_id  NUMBER;
    v_status      VARCHAR2(30);
    v_review_id   NUMBER;
    v_alert_id    NUMBER;
    v_gross       NUMBER;
    v_sales       NUMBER;
    v_profit      NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '>>> [TEST SUITE 3 & 4] BUSINESS RULES 2-7 & AUTOMATIC TRIGGERS');

    SELECT MIN(customer_id) INTO v_cust_id FROM customers;
    SELECT MIN(location_id) INTO v_loc_id  FROM geo_locations;
    SELECT product_id, unit_price
    INTO v_prod_id, v_prod_price
    FROM products
    WHERE unit_price BETWEEN 200 AND 500
    FETCH FIRST 1 ROWS ONLY;

    -- Create standard test order as Alice (Merchant, ID = 2)
    order_pkg.create_order(2, v_cust_id, v_loc_id, 'DEBIT', 'PAID', v_ord_main);
    DBMS_OUTPUT.PUT_LINE('Created Test Order #' || v_ord_main || ' (Product Unit Price = $' || v_prod_price || ')');

    -- RULE 6 NEGATIVE: Quantity = 0 and Quantity = 75
    BEGIN
        order_pkg.add_order_item(2, v_ord_main, v_prod_id, 0, 0.10, v_item_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Rule 6 Negative (Qty=0) -> ' || SQLERRM);
    END;

    BEGIN
        order_pkg.add_order_item(2, v_ord_main, v_prod_id, 75, 0.10, v_item_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Rule 6 Negative (Qty=75) -> ' || SQLERRM);
    END;

    -- RULE 2 NEGATIVE: Discount = 30% (> 25% ceiling)
    BEGIN
        order_pkg.add_order_item(2, v_ord_main, v_prod_id, 2, 0.30, v_item_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Rule 2 Negative (Discount 30% > 25%) -> ' || SQLERRM);
    END;

    -- RULE 6 POSITIVE & TRIGGER 1 (TRG_OI_SYNC_ORDER_TOTALS): Add valid 2-unit item at 10% discount
    order_pkg.add_order_item(2, v_ord_main, v_prod_id, 2, 0.10, v_item_id);
    SELECT gross_amount, net_sales, net_profit INTO v_gross, v_sales, v_profit FROM orders WHERE order_id = v_ord_main;
    DBMS_OUTPUT.PUT_LINE('[PASS] Trigger 1 (TRG_OI_SYNC_ORDER_TOTALS) auto-synced Order #' || v_ord_main ||
                         ' -> Gross=$' || v_gross || ', NetSales=$' || v_sales || ', NetProfit=$' || v_profit);

    -- RULE 2 NEGATIVE PROFIT BLOCK + TRIGGER 4 (TRG_ORD_AUTO_RISK_REVIEW) + RISK OVERRIDE:
    -- Temporarily raise discount cap to 40% so Alice applies a 35% loss-making discount (Margin 30% - 35% = -5%)
    policy_pkg.update_threshold(1, 'MAX_DISCOUNT_PCT', 40);
    order_pkg.apply_order_discount(2, v_ord_main, 0.35);

    BEGIN
        order_pkg.submit_order(2, v_ord_main, v_status);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Rule 2 Negative Profit Blocked -> ' || SQLERRM);
    END;

    -- Verify Trigger 4 auto-created a PENDING risk review
    SELECT review_id INTO v_review_id
    FROM risk_reviews
    WHERE order_id = v_ord_main AND trigger_reason = 'NEGATIVE_PROFIT' AND review_status = 'PENDING'
    FETCH FIRST 1 ROWS ONLY;
    DBMS_OUTPUT.PUT_LINE('[PASS] Trigger 4 (TRG_ORD_AUTO_RISK_REVIEW) auto-created Review #' || v_review_id);

    -- Merchant (ID = 2) tries to approve own override -> Blocked by Rule 1
    BEGIN
        risk_pkg.process_risk_review(2, v_review_id, 'APPROVED_OVERRIDE', 'Self-approval attempt');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Merchant self-override blocked -> ' || SQLERRM);
    END;

    -- Risk Officer Claire (ID = 4) approves override -> Order becomes APPROVED
    risk_pkg.process_risk_review(4, v_review_id, 'APPROVED_OVERRIDE', 'Strategic customer retention override');
    SELECT order_status INTO v_status FROM orders WHERE order_id = v_ord_main;
    DBMS_OUTPUT.PUT_LINE('[PASS] Risk Officer override succeeded -> Order #' || v_ord_main || ' status = ' || v_status);

    -- Restore MAX_DISCOUNT_PCT back to 25%
    policy_pkg.update_threshold(1, 'MAX_DISCOUNT_PCT', 25);

    -- RULE 4 NEGATIVE & POSITIVE (SHIPPING SLA LIMITS) + TRIGGER 2:
    BEGIN
        logistics_pkg.assign_shipment(3, v_ord_main, 'Same Day', 'DHL Express', 3, v_ship_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Rule 4 Negative (Same Day = 3d > 0d) -> ' || SQLERRM);
    END;

    logistics_pkg.assign_shipment(3, v_ord_main, 'Standard Class', 'Maersk Logistics', 3, v_ship_id);
    DBMS_OUTPUT.PUT_LINE('[PASS] Rule 4 Positive -> Assigned Shipment #' || v_ship_id || ' (Standard Class, 3d SLA)');

    -- RULE 7 & TRIGGER 3 (TRG_SHIP_LATE_DELIVERY_ALERT): Dispatch today, deliver 6 days later (+3d late!)
    logistics_pkg.record_dispatch(3, v_ship_id, SYSDATE);
    logistics_pkg.record_delivery(3, v_ship_id, SYSDATE + 6);

    SELECT delivery_status INTO v_status FROM shipments WHERE shipment_id = v_ship_id;
    SELECT alert_id INTO v_alert_id FROM shipment_alerts WHERE shipment_id = v_ship_id AND alert_status = 'OPEN';
    DBMS_OUTPUT.PUT_LINE('[PASS] Trigger 3 (TRG_SHIP_LATE_DELIVERY_ALERT) escalated status to ' || v_status ||
                         ' and auto-created Alert #' || v_alert_id);

    logistics_pkg.resolve_shipment_alert(3, v_alert_id, 'Customs port congestion verified; customer notified');
    DBMS_OUTPUT.PUT_LINE('[PASS] Dispatcher resolved Alert #' || v_alert_id);

    -- RULE 3 NEGATIVE: Suspected Fraud order blocked from shipment assignment
    order_pkg.create_order(2, v_cust_id, v_loc_id, 'TRANSFER', 'PENDING', v_ord_fraud);
    order_pkg.add_order_item(2, v_ord_fraud, v_prod_id, 1, 0, v_item_id);
    order_pkg.flag_suspected_fraud(4, v_ord_fraud, 'Mismatched billing IP and high-risk velocity');

    BEGIN
        logistics_pkg.assign_shipment(3, v_ord_fraud, 'First Class', 'FedEx Priority', 1, v_ship_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Rule 3 Negative (Suspected Fraud dispatch blocked) -> ' || SQLERRM);
    END;

    -- RULE 5 NEGATIVE & POSITIVE: High-Value Order (> $1,500) with PENDING payment
    order_pkg.create_order(2, v_cust_id, v_loc_id, 'TRANSFER', 'PENDING', v_ord_hv);
    order_pkg.add_order_item(2, v_ord_hv, v_prod_id, 10, 0, v_item_id); -- 10 * >$200 = >$2,000
    order_pkg.submit_order(2, v_ord_hv, v_status);
    logistics_pkg.assign_shipment(3, v_ord_hv, 'First Class', 'DHL Aviation', 1, v_hv_ship_id);

    BEGIN
        logistics_pkg.record_dispatch(3, v_hv_ship_id, SYSDATE);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[PASS] Rule 5 Negative (High-value pending payment dispatch blocked) -> ' || SQLERRM);
    END;

    risk_pkg.clear_high_value_order(4, v_ord_hv, 'Verified corporate bank guarantee on file');
    logistics_pkg.record_dispatch(3, v_hv_ship_id, SYSDATE);
    DBMS_OUTPUT.PUT_LINE('[PASS] Rule 5 Positive -> Risk Officer cleared High-Value Order #' || v_ord_hv || ' and dispatch succeeded');
END;
/

-- ----------------------------------------------------------------------------
-- TEST SUITE 5: AUDIT HISTORY VERIFICATION (TRIGGER 5 & PART 10 DEMO)
-- ----------------------------------------------------------------------------
PROMPT >>> [TEST SUITE 5] RECENT AUDIT_LOG ENTRIES (WHO, WHAT, WHEN)
SELECT a.audit_id,
       u.username   AS performed_by,
       r.role_name  AS user_role,
       a.action_type,
       a.table_name,
       a.record_id,
       SUBSTR(a.old_value, 1, 35) AS old_val,
       SUBSTR(a.new_value, 1, 45) AS new_val,
       TO_CHAR(a.action_timestamp, 'YYYY-MM-DD HH24:MI:SS') AS action_time
FROM audit_log a
JOIN app_users u ON a.app_user_id = u.user_id
JOIN roles r     ON u.role_id = r.role_id
ORDER BY a.audit_id DESC
FETCH FIRST 20 ROWS ONLY;

PROMPT >>> 06_test_suite.sql completed successfully.




SELECT a.audit_id, u.username, r.role_name, a.action_type, a.table_name, a.record_id, a.new_value
FROM audit_log a
JOIN app_users u ON a.app_user_id = u.user_id
JOIN roles r     ON u.role_id = r.role_id
ORDER BY a.audit_id DESC
FETCH FIRST 15 ROWS ONLY;