-- ============================================================================
-- PROJECT: SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
-- SCRIPT : 05_triggers.sql
-- PURPOSE: Implements 5 automatic row-level DML triggers (4 operational
--          automations + 1 audit-trail trigger) enforcing Business Rules 2-7.
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;

-- Ensure sequence for SHIPMENT_ALERTS exists before compiling triggers
BEGIN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_ship_alerts START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE <> -955 THEN -- Ignore ORA-00955 (name is already used)
            RAISE;
        END IF;
END;
/

-- ============================================================================
-- TRIGGER 1: TRG_OI_SYNC_ORDER_TOTALS
-- Timing : AFTER INSERT OR UPDATE OR DELETE ON order_items (Row-Level)
-- Purpose: Automatically maintains derived order totals (gross_amount,
--          net_sales, net_profit, discount_rate) and payment amount_paid using
--          :NEW and :OLD deltas without querying ORDER_ITEMS (avoids ORA-04091).
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_oi_sync_order_totals
    AFTER INSERT OR UPDATE OR DELETE ON order_items
    FOR EACH ROW
DECLARE
    v_order_id     orders.order_id%TYPE;
    v_gross_delta  NUMBER := 0;
    v_sales_delta  NUMBER := 0;
    v_profit_delta NUMBER := 0;
BEGIN
    IF etl_load_pkg.g_is_bulk_loading THEN
        RETURN;
    END IF;

    IF INSERTING THEN
        v_order_id     := :NEW.order_id;
        v_gross_delta  := ROUND(:NEW.quantity * :NEW.unit_price, 2);
        v_sales_delta  := :NEW.line_sales;
        v_profit_delta := :NEW.line_profit;
    ELSIF UPDATING THEN
        v_order_id     := :NEW.order_id;
        v_gross_delta  := ROUND((:NEW.quantity * :NEW.unit_price) - (:OLD.quantity * :OLD.unit_price), 2);
        v_sales_delta  := :NEW.line_sales - :OLD.line_sales;
        v_profit_delta := :NEW.line_profit - :OLD.line_profit;
    ELSIF DELETING THEN
        v_order_id     := :OLD.order_id;
        v_gross_delta  := -ROUND(:OLD.quantity * :OLD.unit_price, 2);
        v_sales_delta  := -:OLD.line_sales;
        v_profit_delta := -:OLD.line_profit;
    END IF;

    UPDATE orders
    SET gross_amount  = GREATEST(gross_amount + v_gross_delta, 0),
        net_sales     = GREATEST(net_sales + v_sales_delta, 0),
        net_profit    = ROUND(net_profit + v_profit_delta, 2),
        discount_rate = CASE
                          WHEN (gross_amount + v_gross_delta) > 0
                          THEN ROUND(GREATEST(1 - ((net_sales + v_sales_delta) / (gross_amount + v_gross_delta)), 0), 4)
                          ELSE 0
                        END
    WHERE order_id = v_order_id;

    UPDATE payments
    SET amount_paid = (SELECT net_sales FROM orders WHERE order_id = v_order_id)
    WHERE order_id = v_order_id;
END trg_oi_sync_order_totals;
/

-- ============================================================================
-- TRIGGER 2: TRG_SHIP_BLOCK_INVALID_OPS
-- Timing : BEFORE INSERT OR UPDATE ON shipments (Row-Level)
-- Purpose: Enforces Rules 3, 4, and 5 at the database table level so even
--          direct DML cannot assign/dispatch fraudulent or cancelled orders,
--          violate shipping-mode SLA ceilings, or ship unpaid orders > $1,500.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_ship_block_invalid_ops
    BEFORE INSERT OR UPDATE ON shipments
    FOR EACH ROW
DECLARE
    v_ord_status    orders.order_status%TYPE;
    v_is_fraud      orders.is_suspected_fraud%TYPE;
    v_net_sales     orders.net_sales%TYPE;
    v_max_sla       shipping_modes.max_sla_days%TYPE;
    v_mode_name     shipping_modes.mode_name%TYPE;
    v_pay_status    payments.payment_status%TYPE;
    v_hv_limit      NUMBER;
    v_clearance_cnt NUMBER := 0;
BEGIN
    IF etl_load_pkg.g_is_bulk_loading THEN
        RETURN;
    END IF;

    -- Fetch parent order status, fraud flag, and total value
    SELECT order_status, is_suspected_fraud, net_sales
    INTO v_ord_status, v_is_fraud, v_net_sales
    FROM orders
    WHERE order_id = :NEW.order_id;

    -- Rule 3: Block carrier assignment or dispatch for fraudulent/cancelled orders
    IF v_is_fraud = 'Y' OR v_ord_status IN ('SUSPECTED_FRAUD', 'CANCELLED') THEN
        RAISE_APPLICATION_ERROR(
            -20040,
            'Trigger Rule 3 Block: Order ' || :NEW.order_id || ' is marked ' || v_ord_status ||
            ' (Fraud=' || v_is_fraud || ') and cannot be assigned or dispatched.'
        );
    END IF;

    -- Rule 4: Validate scheduled transit days against shipping mode SLA ceiling
    SELECT max_sla_days, mode_name
    INTO v_max_sla, v_mode_name
    FROM shipping_modes
    WHERE shipping_mode_id = :NEW.shipping_mode_id;

    IF :NEW.scheduled_transit_days IS NULL
       OR :NEW.scheduled_transit_days < 0
       OR :NEW.scheduled_transit_days > v_max_sla THEN
        RAISE_APPLICATION_ERROR(
            -20043,
            'Trigger Rule 4 Block: Scheduled transit (' || NVL(TO_CHAR(:NEW.scheduled_transit_days), 'NULL') ||
            'd) exceeds ' || v_mode_name || ' SLA limit of ' || v_max_sla || ' day(s).'
        );
    END IF;

    -- Rule 5: Block physical dispatch of orders > HIGH_VALUE_LIMIT ($1,500) with PENDING payment
    IF (:NEW.dispatch_date IS NOT NULL OR :NEW.delivery_status = 'IN_TRANSIT') THEN
        v_hv_limit := policy_pkg.get_threshold('HIGH_VALUE_LIMIT');

        IF v_net_sales > v_hv_limit THEN
            SELECT payment_status
            INTO v_pay_status
            FROM payments
            WHERE order_id = :NEW.order_id;

            IF v_pay_status = 'PENDING' THEN
                SELECT COUNT(*)
                INTO v_clearance_cnt
                FROM risk_reviews
                WHERE order_id = :NEW.order_id
                  AND trigger_reason = 'HIGH_VALUE_PENDING_PAY'
                  AND review_status = 'APPROVED_OVERRIDE';

                IF v_clearance_cnt = 0 THEN
                    RAISE_APPLICATION_ERROR(
                        -20044,
                        'Trigger Rule 5 Block: High-value Order ' || :NEW.order_id || ' ($' || v_net_sales ||
                        ') cannot dispatch while payment is PENDING without Risk Officer clearance.'
                    );
                END IF;
            END IF;
        END IF;
    END IF;
END trg_ship_block_invalid_ops;
/

-- ============================================================================
-- TRIGGER 3: TRG_SHIP_LATE_DELIVERY_ALERT
-- Timing : BEFORE UPDATE OF actual_transit_days, delivery_date, delivery_status
--          ON shipments (Row-Level)
-- Purpose: Enforces Rule 7 automatically when actual transit days exceed
--          scheduled SLA days: escalates status to DELAYED_RISK, inserts an
--          OPEN alert into SHIPMENT_ALERTS, and logs the event in AUDIT_LOG.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_ship_late_delivery_alert
    BEFORE UPDATE OF actual_transit_days, delivery_date, delivery_status ON shipments
    FOR EACH ROW
DECLARE
    v_delay_days NUMBER;
    v_alert_id   shipment_alerts.alert_id%TYPE;
BEGIN
    IF etl_load_pkg.g_is_bulk_loading THEN
        RETURN;
    END IF;

    IF :NEW.actual_transit_days IS NOT NULL
       AND :NEW.actual_transit_days > :NEW.scheduled_transit_days THEN

        -- Escalate shipment delivery status to DELAYED_RISK
        :NEW.delivery_status := 'DELAYED_RISK';

        -- Create alert once when breach is newly recorded
        IF NVL(:OLD.delivery_status, 'NONE') <> 'DELAYED_RISK'
           OR NVL(:OLD.actual_transit_days, -1) <> :NEW.actual_transit_days THEN

            v_delay_days := :NEW.actual_transit_days - :NEW.scheduled_transit_days;
            v_alert_id   := seq_ship_alerts.NEXTVAL;

            INSERT INTO shipment_alerts (
                alert_id, shipment_id, order_id, scheduled_days,
                actual_days, delay_days, alert_status, created_at
            ) VALUES (
                v_alert_id, :NEW.shipment_id, :NEW.order_id, :NEW.scheduled_transit_days,
                :NEW.actual_transit_days, v_delay_days, 'OPEN', SYSTIMESTAMP
            );

            security_pkg.log_audit(
                p_user_id     => security_pkg.get_current_user_id,
                p_action_type => 'AUTO_LATE_DELIVERY_ALERT',
                p_table_name  => 'SHIPMENT_ALERTS',
                p_record_id   => TO_CHAR(v_alert_id),
                p_old_value   => 'Scheduled=' || :NEW.scheduled_transit_days || 'd',
                p_new_value   => 'DELAYED_RISK: Actual=' || :NEW.actual_transit_days || 'd (+' || v_delay_days || 'd delay)'
            );
        END IF;
    END IF;
END trg_ship_late_delivery_alert;
/

-- ============================================================================
-- TRIGGER 4: TRG_ORD_AUTO_RISK_REVIEW
-- Timing : AFTER UPDATE OF net_profit, net_sales, is_suspected_fraud ON orders
-- Purpose: Automatically generates a PENDING compliance case in RISK_REVIEWS
--          when an order's net profit drops below $0.00 (Rule 2) or its net
--          sales exceed $1,500.00 while payment is PENDING (Rule 5).
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_ord_auto_risk_review
    AFTER UPDATE OF net_profit, net_sales, is_suspected_fraud ON orders
    FOR EACH ROW
DECLARE
    v_min_profit   NUMBER;
    v_hv_limit     NUMBER;
    v_pay_status   payments.payment_status%TYPE;
    v_existing_cnt NUMBER := 0;
BEGIN
    IF etl_load_pkg.g_is_bulk_loading THEN
        RETURN;
    END IF;

    v_min_profit := policy_pkg.get_threshold('MIN_PROFIT_AMOUNT');
    v_hv_limit   := policy_pkg.get_threshold('HIGH_VALUE_LIMIT');

    -- Condition A (Rule 2): Negative profit triggers automatic risk review
    IF :NEW.net_profit < v_min_profit AND :NEW.net_sales > 0 THEN
        SELECT COUNT(*)
        INTO v_existing_cnt
        FROM risk_reviews
        WHERE order_id = :NEW.order_id
          AND trigger_reason = 'NEGATIVE_PROFIT'
          AND review_status IN ('PENDING', 'APPROVED_OVERRIDE');

        IF v_existing_cnt = 0 THEN
            INSERT INTO risk_reviews (
                review_id, order_id, trigger_reason, review_status, decision_notes, created_at
            ) VALUES (
                seq_risk_rev.NEXTVAL, :NEW.order_id, 'NEGATIVE_PROFIT', 'PENDING',
                'Trigger auto-flag: Order net profit ($' || :NEW.net_profit || ') fell below $' || v_min_profit || '.',
                SYSTIMESTAMP
            );

            security_pkg.log_audit(
                p_user_id     => security_pkg.get_current_user_id,
                p_action_type => 'AUTO_RISK_REVIEW_CREATED',
                p_table_name  => 'RISK_REVIEWS',
                p_record_id   => TO_CHAR(:NEW.order_id),
                p_old_value   => 'Profit=$' || :OLD.net_profit,
                p_new_value   => 'NEGATIVE_PROFIT ($' || :NEW.net_profit || ')'
            );
        END IF;
    END IF;

    -- Condition B (Rule 5): High-value order (> $1,500) with PENDING payment
    IF :NEW.net_sales > v_hv_limit THEN
        BEGIN
            SELECT payment_status
            INTO v_pay_status
            FROM payments
            WHERE order_id = :NEW.order_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_pay_status := 'PAID';
        END;

        IF v_pay_status = 'PENDING' THEN
            SELECT COUNT(*)
            INTO v_existing_cnt
            FROM risk_reviews
            WHERE order_id = :NEW.order_id
              AND trigger_reason = 'HIGH_VALUE_PENDING_PAY'
              AND review_status IN ('PENDING', 'APPROVED_OVERRIDE');

            IF v_existing_cnt = 0 THEN
                INSERT INTO risk_reviews (
                    review_id, order_id, trigger_reason, review_status, decision_notes, created_at
                ) VALUES (
                    seq_risk_rev.NEXTVAL, :NEW.order_id, 'HIGH_VALUE_PENDING_PAY', 'PENDING',
                    'Trigger auto-flag: High-value order ($' || :NEW.net_sales || ' > $' || v_hv_limit || ') awaiting payment/clearance.',
                    SYSTIMESTAMP
                );

                security_pkg.log_audit(
                    p_user_id     => security_pkg.get_current_user_id,
                    p_action_type => 'AUTO_HIGH_VALUE_REVIEW',
                    p_table_name  => 'RISK_REVIEWS',
                    p_record_id   => TO_CHAR(:NEW.order_id),
                    p_old_value   => 'Sales=$' || :OLD.net_sales,
                    p_new_value   => 'HIGH_VALUE_PENDING_PAY ($' || :NEW.net_sales || ')'
                );
            END IF;
        END IF;
    END IF;
END trg_ord_auto_risk_review;
/

-- ============================================================================
-- TRIGGER 5: TRG_ORD_STATUS_AUDIT
-- Timing : AFTER UPDATE OF order_status, is_suspected_fraud ON orders
-- Purpose: Immutable governance audit trigger recording every order status or
--          fraud-flag change along with the active application user ID.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_ord_status_audit
    AFTER UPDATE OF order_status, is_suspected_fraud ON orders
    FOR EACH ROW
BEGIN
    IF etl_load_pkg.g_is_bulk_loading THEN
        RETURN;
    END IF;

    IF NVL(:OLD.order_status, 'NONE') <> NVL(:NEW.order_status, 'NONE')
       OR NVL(:OLD.is_suspected_fraud, 'N') <> NVL(:NEW.is_suspected_fraud, 'N') THEN

        security_pkg.log_audit(
            p_user_id     => security_pkg.get_current_user_id,
            p_action_type => 'ORDER_STATUS_AUDIT',
            p_table_name  => 'ORDERS',
            p_record_id   => TO_CHAR(:NEW.order_id),
            p_old_value   => 'Status=' || :OLD.order_status || ', Fraud=' || :OLD.is_suspected_fraud,
            p_new_value   => 'Status=' || :NEW.order_status || ', Fraud=' || :NEW.is_suspected_fraud
        );
    END IF;
END trg_ord_status_audit;
/

PROMPT >>> 05_triggers.sql compiled successfully.
