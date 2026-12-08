-- ============================================================================
-- PROJECT: SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
-- SCRIPT : 04_packages.sql
-- PURPOSE: Implements all 6 domain PL/SQL packages (security_pkg, policy_pkg,
--          order_pkg, logistics_pkg, risk_pkg, analytics_pkg) enforcing
--          Business Rules 1-7 and role-based access control.
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;

-- ============================================================================
-- 1. SECURITY_PKG: Authentication, Role Authorization & Audit Trail (Rule 1)
-- ============================================================================
CREATE OR REPLACE PACKAGE security_pkg IS
    -- Session state variable holding the authenticated application user ID
    g_current_user_id NUMBER := NULL;

    -- Returns the active application user ID for audit triggers (defaults to Admin 1)
    FUNCTION get_current_user_id RETURN NUMBER;

    -- Sets the active application user ID for direct DML trigger tests
    PROCEDURE set_session_user (p_user_id IN NUMBER);

    -- Overloaded authorization check #1: validates by numeric USER_ID
    PROCEDURE authorize (
        p_user_id         IN NUMBER,
        p_permission_code IN VARCHAR2
    );

    -- Overloaded authorization check #2: validates by USERNAME and outputs USER_ID
    PROCEDURE authorize (
        p_username        IN  VARCHAR2,
        p_permission_code IN  VARCHAR2,
        p_user_id         OUT NUMBER
    );

    -- Admin procedure to register a new system user
    PROCEDURE create_user (
        p_admin_id    IN  NUMBER,
        p_username    IN  VARCHAR2,
        p_full_name   IN  VARCHAR2,
        p_email       IN  VARCHAR2,
        p_role_name   IN  VARCHAR2,
        p_new_user_id OUT NUMBER
    );

    -- Admin procedure to activate or deactivate a user account
    PROCEDURE set_user_status (
        p_admin_id       IN NUMBER,
        p_target_user_id IN NUMBER,
        p_new_status     IN VARCHAR2
    );

    -- Writes an immutable governance entry to AUDIT_LOG
    PROCEDURE log_audit (
        p_user_id     IN NUMBER,
        p_action_type IN VARCHAR2,
        p_table_name  IN VARCHAR2,
        p_record_id   IN VARCHAR2,
        p_old_value   IN VARCHAR2 DEFAULT NULL,
        p_new_value   IN VARCHAR2 DEFAULT NULL
    );
END security_pkg;
/

CREATE OR REPLACE PACKAGE BODY security_pkg IS

    e_fk_violation EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_fk_violation, -2291);

    FUNCTION get_current_user_id RETURN NUMBER IS
    BEGIN
        RETURN NVL(g_current_user_id, 1);
    END get_current_user_id;

    PROCEDURE set_session_user (p_user_id IN NUMBER) IS
    BEGIN
        g_current_user_id := p_user_id;
    END set_session_user;

    -- Rule 1 Enforcement: Verifies user exists, is ACTIVE, and holds permission
    PROCEDURE authorize (
        p_user_id         IN NUMBER,
        p_permission_code IN VARCHAR2
    ) IS
        v_status    app_users.account_status%TYPE;
        v_role_id   app_users.role_id%TYPE;
        v_role_name roles.role_name%TYPE;
        v_perm_cnt  NUMBER := 0;
    BEGIN
        IF p_user_id IS NULL THEN
            RAISE_APPLICATION_ERROR(-20001, 'Rule 1 Violation: Application user ID cannot be NULL.');
        END IF;

        BEGIN
            SELECT u.account_status, u.role_id, r.role_name
            INTO v_status, v_role_id, v_role_name
            FROM app_users u
            JOIN roles r ON u.role_id = r.role_id
            WHERE u.user_id = p_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20001, 'Rule 1 Violation: User ID ' || p_user_id || ' does not exist.');
        END;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20001, 'Rule 1 Violation: User ID ' || p_user_id || ' account is INACTIVE.');
        END IF;

        SELECT COUNT(*)
        INTO v_perm_cnt
        FROM role_permissions
        WHERE role_id = v_role_id
          AND permission_code = UPPER(TRIM(p_permission_code));

        IF v_perm_cnt = 0 THEN
            RAISE_APPLICATION_ERROR(
                -20002,
                'Rule 1 Violation: Role ' || v_role_name || ' is not authorized for action [' || p_permission_code || '].'
            );
        END IF;

        -- Bind authenticated user to session state so triggers record the true actor
        g_current_user_id := p_user_id;
    END authorize;

    -- Overloaded authorize accepting USERNAME
    PROCEDURE authorize (
        p_username        IN  VARCHAR2,
        p_permission_code IN  VARCHAR2,
        p_user_id         OUT NUMBER
    ) IS
    BEGIN
        SELECT user_id
        INTO p_user_id
        FROM app_users
        WHERE LOWER(username) = LOWER(TRIM(p_username));

        authorize(p_user_id => p_user_id, p_permission_code => p_permission_code);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Rule 1 Violation: Username "' || p_username || '" does not exist.');
    END authorize;

    PROCEDURE create_user (
        p_admin_id    IN  NUMBER,
        p_username    IN  VARCHAR2,
        p_full_name   IN  VARCHAR2,
        p_email       IN  VARCHAR2,
        p_role_name   IN  VARCHAR2,
        p_new_user_id OUT NUMBER
    ) IS
        v_role_id roles.role_id%TYPE;
    BEGIN
        authorize(p_admin_id, 'MANAGE_USERS');

        BEGIN
            SELECT role_id INTO v_role_id
            FROM roles
            WHERE role_name = UPPER(TRIM(p_role_name));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20003, 'Invalid role name: ' || p_role_name);
        END;

        p_new_user_id := seq_app_users.NEXTVAL;

        INSERT INTO app_users (user_id, username, full_name, email, role_id, account_status)
        VALUES (p_new_user_id, LOWER(TRIM(p_username)), TRIM(p_full_name), LOWER(TRIM(p_email)), v_role_id, 'ACTIVE');

        log_audit(
            p_user_id     => p_admin_id,
            p_action_type => 'USER_CREATED',
            p_table_name  => 'APP_USERS',
            p_record_id   => TO_CHAR(p_new_user_id),
            p_old_value   => NULL,
            p_new_value   => 'Username=' || LOWER(TRIM(p_username)) || ', Role=' || UPPER(TRIM(p_role_name))
        );

        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20004, 'Username or email already exists in APP_USERS.');
    END create_user;

    PROCEDURE set_user_status (
        p_admin_id       IN NUMBER,
        p_target_user_id IN NUMBER,
        p_new_status     IN VARCHAR2
    ) IS
        v_old_status app_users.account_status%TYPE;
        v_clean_stat VARCHAR2(15) := UPPER(TRIM(p_new_status));
    BEGIN
        authorize(p_admin_id, 'MANAGE_USERS');

        IF v_clean_stat NOT IN ('ACTIVE', 'INACTIVE') THEN
            RAISE_APPLICATION_ERROR(-20005, 'Status must be ACTIVE or INACTIVE.');
        END IF;

        SELECT account_status INTO v_old_status
        FROM app_users
        WHERE user_id = p_target_user_id;

        UPDATE app_users
        SET account_status = v_clean_stat
        WHERE user_id = p_target_user_id;

        log_audit(
            p_user_id     => p_admin_id,
            p_action_type => 'USER_STATUS_CHANGED',
            p_table_name  => 'APP_USERS',
            p_record_id   => TO_CHAR(p_target_user_id),
            p_old_value   => v_old_status,
            p_new_value   => v_clean_stat
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Target user ID ' || p_target_user_id || ' not found.');
    END set_user_status;

    PROCEDURE log_audit (
        p_user_id     IN NUMBER,
        p_action_type IN VARCHAR2,
        p_table_name  IN VARCHAR2,
        p_record_id   IN VARCHAR2,
        p_old_value   IN VARCHAR2 DEFAULT NULL,
        p_new_value   IN VARCHAR2 DEFAULT NULL
    ) IS
    BEGIN
        INSERT INTO audit_log (
            audit_id, app_user_id, action_type, table_name,
            record_id, old_value, new_value, action_timestamp
        ) VALUES (
            seq_audit_log.NEXTVAL, NVL(p_user_id, get_current_user_id),
            p_action_type, p_table_name, p_record_id,
            SUBSTR(p_old_value, 1, 500), SUBSTR(p_new_value, 1, 500), SYSTIMESTAMP
        );
    END log_audit;

-- Package initialization section (Course Notes Ch. 5)
BEGIN
    g_current_user_id := NULL;
END security_pkg;
/

-- ============================================================================
-- 2. POLICY_PKG: Dynamic Business Rule Threshold Management
-- ============================================================================
CREATE OR REPLACE PACKAGE policy_pkg IS
    -- Retrieves a numeric policy threshold (callable in SQL and PL/SQL)
    FUNCTION get_threshold (p_policy_key IN VARCHAR2) RETURN NUMBER;

    -- Allows ADMIN to modify a policy threshold live with full audit logging
    PROCEDURE update_threshold (
        p_admin_id   IN NUMBER,
        p_policy_key IN VARCHAR2,
        p_new_value  IN NUMBER
    );

    -- Displays all configured business thresholds
    PROCEDURE print_all_policies;
END policy_pkg;
/

CREATE OR REPLACE PACKAGE BODY policy_pkg IS

    FUNCTION get_threshold (p_policy_key IN VARCHAR2) RETURN NUMBER IS
        v_val policy_config.policy_value%TYPE;
    BEGIN
        SELECT policy_value
        INTO v_val
        FROM policy_config
        WHERE policy_key = UPPER(TRIM(p_policy_key));

        RETURN v_val;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20010, 'Policy key "' || p_policy_key || '" not found in POLICY_CONFIG.');
    END get_threshold;

    PROCEDURE update_threshold (
        p_admin_id   IN NUMBER,
        p_policy_key IN VARCHAR2,
        p_new_value  IN NUMBER
    ) IS
        v_key     policy_config.policy_key%TYPE := UPPER(TRIM(p_policy_key));
        v_old_val policy_config.policy_value%TYPE;
    BEGIN
        security_pkg.authorize(p_admin_id, 'UPDATE_POLICY');

        IF p_new_value IS NULL OR p_new_value < 0 THEN
            RAISE_APPLICATION_ERROR(-20011, 'Policy threshold value must be a non-negative number.');
        END IF;

        SELECT policy_value INTO v_old_val
        FROM policy_config
        WHERE policy_key = v_key;

        UPDATE policy_config
        SET policy_value = p_new_value,
            updated_by   = p_admin_id,
            updated_at   = SYSTIMESTAMP
        WHERE policy_key = v_key;

        security_pkg.log_audit(
            p_user_id     => p_admin_id,
            p_action_type => 'POLICY_THRESHOLD_UPDATED',
            p_table_name  => 'POLICY_CONFIG',
            p_record_id   => v_key,
            p_old_value   => TO_CHAR(v_old_val),
            p_new_value   => TO_CHAR(p_new_value)
        );

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Policy [' || v_key || '] updated from ' || v_old_val || ' to ' || p_new_value);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20010, 'Policy key "' || v_key || '" does not exist.');
    END update_threshold;

    PROCEDURE print_all_policies IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--- CURRENT STFL-RMS POLICY THRESHOLDS ---');
        FOR r IN (SELECT policy_key, policy_value, unit, description FROM policy_config ORDER BY policy_key) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.policy_key, 22) || ' = ' || RPAD(r.policy_value || ' ' || r.unit, 16) || ' | ' || r.description);
        END LOOP;
    END print_all_policies;

END policy_pkg;
/

-- ============================================================================
-- 3. ORDER_PKG: Order Creation, Discounts & Profitability Control (Rules 2, 5, 6)
-- ============================================================================
CREATE OR REPLACE PACKAGE order_pkg IS
    -- Baseline gross margin ratio (30%) before promotional discounting
    c_base_margin_ratio CONSTANT NUMBER := 0.30;

    -- Calculates net line sales after discount
    FUNCTION calc_line_sales (
        p_qty           IN NUMBER,
        p_unit_price    IN NUMBER,
        p_discount_rate IN NUMBER
    ) RETURN NUMBER;

    -- Calculates current net profit of an order
    FUNCTION calc_order_profit (p_order_id IN NUMBER) RETURN NUMBER;

    -- Creates a new customer order header + initial payment record
    PROCEDURE create_order (
        p_user_id           IN  NUMBER,
        p_customer_id       IN  NUMBER,
        p_order_location_id IN  NUMBER,
        p_payment_type      IN  VARCHAR2 DEFAULT 'DEBIT',
        p_payment_status    IN  VARCHAR2 DEFAULT 'PENDING',
        p_order_id          OUT NUMBER
    );

    -- Adds a product line item enforcing Rule 6 (qty 1..50, price > 0) & Rule 2 (discount <= cap)
    PROCEDURE add_order_item (
        p_user_id       IN  NUMBER,
        p_order_id      IN  NUMBER,
        p_product_id    IN  NUMBER,
        p_quantity      IN  NUMBER,
        p_discount_rate IN  NUMBER DEFAULT 0,
        p_order_item_id OUT NUMBER
    );

    -- Applies or updates promotional discount across an order enforcing Rule 2
    PROCEDURE apply_order_discount (
        p_user_id           IN NUMBER,
        p_order_id          IN NUMBER,
        p_new_discount_rate IN NUMBER
    );

    -- Evaluates order profitability (Rule 2): approves profitable orders or blocks loss orders
    PROCEDURE submit_order (
        p_user_id      IN  NUMBER,
        p_order_id     IN  NUMBER,
        p_final_status OUT VARCHAR2
    );

    -- Confirms payment settlement for an order (used with Rule 5 high-value flow)
    PROCEDURE confirm_payment (
        p_user_id  IN NUMBER,
        p_order_id IN NUMBER
    );

    -- Cancels an unshipped order (links to Rule 3 dispatch lock)
    PROCEDURE cancel_order (
        p_user_id  IN NUMBER,
        p_order_id IN NUMBER,
        p_reason   IN VARCHAR2
    );

    -- Marks an order as suspected fraud (triggers Rule 3 dispatch block)
    PROCEDURE flag_suspected_fraud (
        p_user_id  IN NUMBER,
        p_order_id IN NUMBER,
        p_reason   IN VARCHAR2
    );

    -- Prints formatted order and line-item breakdown
    PROCEDURE print_order_summary (p_order_id IN NUMBER);
END order_pkg;
/

CREATE OR REPLACE PACKAGE BODY order_pkg IS

    FUNCTION calc_line_sales (
        p_qty           IN NUMBER,
        p_unit_price    IN NUMBER,
        p_discount_rate IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        RETURN ROUND((p_qty * p_unit_price) * (1 - NVL(p_discount_rate, 0)), 2);
    END calc_line_sales;

    FUNCTION calc_order_profit (p_order_id IN NUMBER) RETURN NUMBER IS
        v_profit orders.net_profit%TYPE;
    BEGIN
        SELECT NVL(SUM(line_profit), 0)
        INTO v_profit
        FROM order_items
        WHERE order_id = p_order_id;

        RETURN ROUND(v_profit, 2);
    END calc_order_profit;

    PROCEDURE create_order (
        p_user_id           IN  NUMBER,
        p_customer_id       IN  NUMBER,
        p_order_location_id IN  NUMBER,
        p_payment_type      IN  VARCHAR2 DEFAULT 'DEBIT',
        p_payment_status    IN  VARCHAR2 DEFAULT 'PENDING',
        p_order_id          OUT NUMBER
    ) IS
        v_cust_cnt NUMBER;
        v_loc_cnt  NUMBER;
        v_pay_type VARCHAR2(30) := UPPER(TRIM(p_payment_type));
        v_pay_stat VARCHAR2(20) := UPPER(TRIM(p_payment_status));
    BEGIN
        security_pkg.authorize(p_user_id, 'CREATE_ORDER');

        SELECT COUNT(*) INTO v_cust_cnt FROM customers WHERE customer_id = p_customer_id;
        IF v_cust_cnt = 0 THEN
            RAISE_APPLICATION_ERROR(-20020, 'Customer ID ' || p_customer_id || ' does not exist.');
        END IF;

        SELECT COUNT(*) INTO v_loc_cnt FROM geo_locations WHERE location_id = p_order_location_id;
        IF v_loc_cnt = 0 THEN
            RAISE_APPLICATION_ERROR(-20021, 'Order location ID ' || p_order_location_id || ' does not exist.');
        END IF;

        IF v_pay_type NOT IN ('DEBIT', 'TRANSFER', 'CASH', 'PAYMENT') THEN
            RAISE_APPLICATION_ERROR(-20022, 'Invalid payment type: ' || v_pay_type);
        END IF;

        IF v_pay_stat NOT IN ('PENDING', 'PAID', 'FAILED', 'REFUNDED') THEN
            RAISE_APPLICATION_ERROR(-20023, 'Invalid payment status: ' || v_pay_stat);
        END IF;

        p_order_id := seq_orders.NEXTVAL;

        INSERT INTO orders (
            order_id, customer_id, order_location_id, created_by,
            order_date, order_status, is_suspected_fraud,
            gross_amount, discount_rate, net_sales, net_profit
        ) VALUES (
            p_order_id, p_customer_id, p_order_location_id, p_user_id,
            SYSDATE, 'PENDING', 'N', 0, 0, 0, 0
        );

        INSERT INTO payments (
            payment_id, order_id, payment_type, payment_status, amount_paid, payment_date
        ) VALUES (
            seq_payments.NEXTVAL, p_order_id, v_pay_type, v_pay_stat, 0,
            CASE WHEN v_pay_stat = 'PAID' THEN SYSDATE ELSE NULL END
        );

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'ORDER_CREATED',
            p_table_name  => 'ORDERS',
            p_record_id   => TO_CHAR(p_order_id),
            p_old_value   => NULL,
            p_new_value   => 'Customer=' || p_customer_id || ', PayStatus=' || v_pay_stat
        );

        COMMIT;
    END create_order;

    PROCEDURE add_order_item (
        p_user_id       IN  NUMBER,
        p_order_id      IN  NUMBER,
        p_product_id    IN  NUMBER,
        p_quantity      IN  NUMBER,
        p_discount_rate IN  NUMBER DEFAULT 0,
        p_order_item_id OUT NUMBER
    ) IS
        v_min_qty    NUMBER := policy_pkg.get_threshold('MIN_LINE_QTY');
        v_max_qty    NUMBER := policy_pkg.get_threshold('MAX_LINE_QTY');
        v_max_disc   NUMBER := policy_pkg.get_threshold('MAX_DISCOUNT_PCT') / 100;
        v_unit_price products.unit_price%TYPE;
        v_prod_stat  products.product_status%TYPE;
        v_ord_stat   orders.order_status%TYPE;
        v_gross      NUMBER;
        v_sales      NUMBER;
        v_profit     NUMBER;
    BEGIN
        security_pkg.authorize(p_user_id, 'CREATE_ORDER');

        -- Rule 6: Validate line item quantity bounds (1..50)
        IF p_quantity IS NULL OR p_quantity < v_min_qty OR p_quantity > v_max_qty THEN
            RAISE_APPLICATION_ERROR(
                -20024,
                'Rule 6 Violation: Order item quantity (' || NVL(TO_CHAR(p_quantity), 'NULL') ||
                ') must be between ' || v_min_qty || ' and ' || v_max_qty || ' units.'
            );
        END IF;

        -- Rule 2: Validate promotional discount cap (default <= 25%)
        IF p_discount_rate IS NULL OR p_discount_rate < 0 OR p_discount_rate > v_max_disc THEN
            RAISE_APPLICATION_ERROR(
                -20025,
                'Rule 2 Violation: Discount rate (' || ROUND(NVL(p_discount_rate, 0) * 100, 2) ||
                '%) exceeds maximum allowed policy threshold of ' || ROUND(v_max_disc * 100, 2) || '%.'
            );
        END IF;

        -- Verify order exists and is modifiable
        BEGIN
            SELECT order_status INTO v_ord_stat FROM orders WHERE order_id = p_order_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' does not exist.');
        END;

        IF v_ord_stat IN ('CANCELLED', 'COMPLETED', 'SUSPECTED_FRAUD') THEN
            RAISE_APPLICATION_ERROR(-20027, 'Cannot add items to order in status ' || v_ord_stat || '.');
        END IF;

        -- Fetch product unit price and enforce Rule 6 (unit_price > 0)
        BEGIN
            SELECT unit_price, product_status
            INTO v_unit_price, v_prod_stat
            FROM products
            WHERE product_id = p_product_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20028, 'Product ID ' || p_product_id || ' does not exist.');
        END;

        IF v_unit_price <= 0 OR v_prod_stat <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20029, 'Rule 6 Violation: Product price must be > $0.00 and product must be ACTIVE.');
        END IF;

        v_gross  := ROUND(p_quantity * v_unit_price, 2);
        v_sales  := calc_line_sales(p_quantity, v_unit_price, p_discount_rate);
        -- Profit = Net Sales minus estimated baseline cost (70% of gross)
        v_profit := ROUND(v_sales - (v_gross * (1 - c_base_margin_ratio)), 2);

        p_order_item_id := seq_order_items.NEXTVAL;

        -- Note: Trigger trg_oi_sync_order_totals (in 05_triggers.sql) keeps ORDERS & PAYMENTS synced
        INSERT INTO order_items (
            order_item_id, order_id, product_id, quantity,
            unit_price, item_discount_rate, line_sales, line_profit
        ) VALUES (
            p_order_item_id, p_order_id, p_product_id, p_quantity,
            v_unit_price, p_discount_rate, v_sales, v_profit
        );

        COMMIT;
    END add_order_item;

    PROCEDURE apply_order_discount (
        p_user_id           IN NUMBER,
        p_order_id          IN NUMBER,
        p_new_discount_rate IN NUMBER
    ) IS
        v_max_disc NUMBER := policy_pkg.get_threshold('MAX_DISCOUNT_PCT') / 100;
        v_old_disc orders.discount_rate%TYPE;
    BEGIN
        security_pkg.authorize(p_user_id, 'APPLY_DISCOUNT');

        -- Rule 2: Enforce maximum discount ceiling
        IF p_new_discount_rate IS NULL OR p_new_discount_rate < 0 OR p_new_discount_rate > v_max_disc THEN
            RAISE_APPLICATION_ERROR(
                -20025,
                'Rule 2 Violation: Promotional discount (' || ROUND(NVL(p_new_discount_rate, 0) * 100, 2) ||
                '%) cannot exceed ' || ROUND(v_max_disc * 100, 2) || '%.'
            );
        END IF;

        SELECT discount_rate INTO v_old_disc FROM orders WHERE order_id = p_order_id;

        UPDATE order_items
        SET item_discount_rate = p_new_discount_rate,
            line_sales         = ROUND((quantity * unit_price) * (1 - p_new_discount_rate), 2),
            line_profit        = ROUND(((quantity * unit_price) * (1 - p_new_discount_rate)) -
                                       ((quantity * unit_price) * (1 - c_base_margin_ratio)), 2)
        WHERE order_id = p_order_id;

        IF SQL%NOTFOUND THEN
            RAISE_APPLICATION_ERROR(-20030, 'Order ID ' || p_order_id || ' has no items to discount.');
        END IF;

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'ORDER_DISCOUNT_UPDATED',
            p_table_name  => 'ORDERS',
            p_record_id   => TO_CHAR(p_order_id),
            p_old_value   => TO_CHAR(ROUND(v_old_disc * 100, 2)) || '%',
            p_new_value   => TO_CHAR(ROUND(p_new_discount_rate * 100, 2)) || '%'
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' does not exist.');
    END apply_order_discount;

    PROCEDURE submit_order (
        p_user_id      IN  NUMBER,
        p_order_id     IN  NUMBER,
        p_final_status OUT VARCHAR2
    ) IS
        v_min_profit   NUMBER := policy_pkg.get_threshold('MIN_PROFIT_AMOUNT');
        v_ord          orders%ROWTYPE;
        v_item_cnt     NUMBER := 0;
        v_override_cnt NUMBER := 0;
        v_pending_cnt  NUMBER := 0;
    BEGIN
        security_pkg.authorize(p_user_id, 'CREATE_ORDER');

        SELECT * INTO v_ord FROM orders WHERE order_id = p_order_id;

        SELECT COUNT(*) INTO v_item_cnt FROM order_items WHERE order_id = p_order_id;
        IF v_item_cnt = 0 THEN
            RAISE_APPLICATION_ERROR(-20030, 'Order ' || p_order_id || ' has no line items and cannot be submitted.');
        END IF;

        IF v_ord.is_suspected_fraud = 'Y' OR v_ord.order_status = 'SUSPECTED_FRAUD' THEN
            p_final_status := 'SUSPECTED_FRAUD';
            RAISE_APPLICATION_ERROR(-20031, 'Rule 3 Violation: Order ' || p_order_id || ' is flagged as SUSPECTED_FRAUD.');
        END IF;

        -- Rule 2: Block orders whose net profit is below MIN_PROFIT_AMOUNT ($0.00) unless overridden
        IF v_ord.net_profit < v_min_profit THEN
            SELECT COUNT(*)
            INTO v_override_cnt
            FROM risk_reviews
            WHERE order_id = p_order_id
              AND trigger_reason = 'NEGATIVE_PROFIT'
              AND review_status = 'APPROVED_OVERRIDE';

            IF v_override_cnt = 0 THEN
                UPDATE orders
                SET order_status = 'BLOCKED_PROFIT'
                WHERE order_id = p_order_id;

                SELECT COUNT(*)
                INTO v_pending_cnt
                FROM risk_reviews
                WHERE order_id = p_order_id
                  AND trigger_reason = 'NEGATIVE_PROFIT'
                  AND review_status = 'PENDING';

                IF v_pending_cnt = 0 THEN
                    INSERT INTO risk_reviews (
                        review_id, order_id, trigger_reason, review_status, decision_notes, created_at
                    ) VALUES (
                        seq_risk_rev.NEXTVAL, p_order_id, 'NEGATIVE_PROFIT', 'PENDING',
                        'Auto-blocked: Net profit ($' || v_ord.net_profit || ') is below minimum threshold ($' || v_min_profit || ').',
                        SYSTIMESTAMP
                    );
                END IF;

                security_pkg.log_audit(
                    p_user_id     => p_user_id,
                    p_action_type => 'ORDER_BLOCKED_NEGATIVE_PROFIT',
                    p_table_name  => 'ORDERS',
                    p_record_id   => TO_CHAR(p_order_id),
                    p_old_value   => v_ord.order_status,
                    p_new_value   => 'BLOCKED_PROFIT (Profit=$' || v_ord.net_profit || ')'
                );

                COMMIT;
                p_final_status := 'BLOCKED_PROFIT';
                RAISE_APPLICATION_ERROR(
                    -20032,
                    'Rule 2 Violation: Order ' || p_order_id || ' blocked due to negative net profit ($' ||
                    v_ord.net_profit || '). Risk Officer override required.'
                );
            END IF;
        END IF;

        UPDATE orders
        SET order_status = 'APPROVED'
        WHERE order_id = p_order_id;

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'ORDER_APPROVED',
            p_table_name  => 'ORDERS',
            p_record_id   => TO_CHAR(p_order_id),
            p_old_value   => v_ord.order_status,
            p_new_value   => 'APPROVED'
        );

        p_final_status := 'APPROVED';
        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' does not exist.');
    END submit_order;

    PROCEDURE confirm_payment (
        p_user_id  IN NUMBER,
        p_order_id IN NUMBER
    ) IS
        v_old_stat payments.payment_status%TYPE;
        v_sales    orders.net_sales%TYPE;
    BEGIN
        security_pkg.authorize(p_user_id, 'CREATE_ORDER');

        SELECT net_sales INTO v_sales FROM orders WHERE order_id = p_order_id;
        SELECT payment_status INTO v_old_stat FROM payments WHERE order_id = p_order_id;

        UPDATE payments
        SET payment_status = 'PAID',
            amount_paid    = v_sales,
            payment_date   = SYSDATE
        WHERE order_id = p_order_id;

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'PAYMENT_CONFIRMED',
            p_table_name  => 'PAYMENTS',
            p_record_id   => TO_CHAR(p_order_id),
            p_old_value   => v_old_stat,
            p_new_value   => 'PAID ($' || v_sales || ')'
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' or linked payment record not found.');
    END confirm_payment;

    PROCEDURE cancel_order (
        p_user_id  IN NUMBER,
        p_order_id IN NUMBER,
        p_reason   IN VARCHAR2
    ) IS
        v_old_stat orders.order_status%TYPE;
        v_ship_cnt NUMBER := 0;
    BEGIN
        security_pkg.authorize(p_user_id, 'CANCEL_ORDER');

        SELECT order_status INTO v_old_stat FROM orders WHERE order_id = p_order_id;

        SELECT COUNT(*) INTO v_ship_cnt
        FROM shipments
        WHERE order_id = p_order_id
          AND delivery_status IN ('IN_TRANSIT', 'DELIVERED', 'DELAYED_RISK');

        IF v_ship_cnt > 0 THEN
            RAISE_APPLICATION_ERROR(-20033, 'Cannot cancel Order ' || p_order_id || ' because shipment is already in transit or delivered.');
        END IF;

        UPDATE orders
        SET order_status = 'CANCELLED'
        WHERE order_id = p_order_id;

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'ORDER_CANCELLED',
            p_table_name  => 'ORDERS',
            p_record_id   => TO_CHAR(p_order_id),
            p_old_value   => v_old_stat,
            p_new_value   => 'CANCELLED: ' || p_reason
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' does not exist.');
    END cancel_order;

    PROCEDURE flag_suspected_fraud (
        p_user_id  IN NUMBER,
        p_order_id IN NUMBER,
        p_reason   IN VARCHAR2
    ) IS
        v_old_stat orders.order_status%TYPE;
    BEGIN
        security_pkg.authorize(p_user_id, 'BLOCK_ORDER');

        SELECT order_status INTO v_old_stat FROM orders WHERE order_id = p_order_id;

        UPDATE orders
        SET is_suspected_fraud = 'Y',
            order_status       = 'SUSPECTED_FRAUD'
        WHERE order_id = p_order_id;

        INSERT INTO risk_reviews (
            review_id, order_id, trigger_reason, review_status, reviewed_by, decision_notes, created_at, reviewed_at
        ) VALUES (
            seq_risk_rev.NEXTVAL, p_order_id, 'SUSPECTED_FRAUD', 'BLOCKED', p_user_id, p_reason, SYSTIMESTAMP, SYSTIMESTAMP
        );

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'ORDER_FLAGGED_FRAUD',
            p_table_name  => 'ORDERS',
            p_record_id   => TO_CHAR(p_order_id),
            p_old_value   => v_old_stat,
            p_new_value   => 'SUSPECTED_FRAUD: ' || p_reason
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' does not exist.');
    END flag_suspected_fraud;

    PROCEDURE print_order_summary (p_order_id IN NUMBER) IS
        v_ord orders%ROWTYPE;
    BEGIN
        SELECT * INTO v_ord FROM orders WHERE order_id = p_order_id;

        DBMS_OUTPUT.PUT_LINE('=== ORDER #' || v_ord.order_id || ' SUMMARY ===');
        DBMS_OUTPUT.PUT_LINE('Status: ' || v_ord.order_status || ' | Fraud Flag: ' || v_ord.is_suspected_fraud);
        DBMS_OUTPUT.PUT_LINE('Gross: $' || v_ord.gross_amount || ' | Discount: ' || ROUND(v_ord.discount_rate * 100, 2) ||
                             '% | Net Sales: $' || v_ord.net_sales || ' | Net Profit: $' || v_ord.net_profit);

        FOR item IN (
            SELECT oi.order_item_id, p.product_name, oi.quantity, oi.unit_price, oi.line_sales, oi.line_profit
            FROM order_items oi
            JOIN products p ON oi.product_id = p.product_id
            WHERE oi.order_id = p_order_id
        ) LOOP
            DBMS_OUTPUT.PUT_LINE('  - Item #' || item.order_item_id || ': ' || item.product_name ||
                                 ' | Qty=' || item.quantity || ' | Sales=$' || item.line_sales || ' | Profit=$' || item.line_profit);
        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Order ID ' || p_order_id || ' not found.');
    END print_order_summary;

END order_pkg;
/

-- ============================================================================
-- 4. LOGISTICS_PKG: Shipping SLA, Dispatch & Delivery Control (Rules 3, 4, 5, 7)
-- ============================================================================
CREATE OR REPLACE PACKAGE logistics_pkg IS
    -- Checks whether scheduled transit days comply with shipping mode SLA (Rule 4)
    FUNCTION is_sla_compliant (
        p_shipping_mode_id IN NUMBER,
        p_scheduled_days   IN NUMBER
    ) RETURN VARCHAR2;

    -- Calculates delay days (actual - scheduled) for a shipment
    FUNCTION calc_delay_days (p_shipment_id IN NUMBER) RETURN NUMBER;

    -- Assigns shipping mode & scheduled days (enforces Rule 3 & Rule 4)
    PROCEDURE assign_shipment (
        p_user_id            IN  NUMBER,
        p_order_id           IN  NUMBER,
        p_shipping_mode_name IN  VARCHAR2,
        p_carrier_name       IN  VARCHAR2,
        p_scheduled_days     IN  NUMBER,
        p_shipment_id        OUT NUMBER
    );

    -- Records physical dispatch date (enforces Rule 3 & Rule 5 high-value hold)
    PROCEDURE record_dispatch (
        p_user_id       IN NUMBER,
        p_shipment_id   IN NUMBER,
        p_dispatch_date IN DATE DEFAULT SYSDATE
    );

    -- Records actual delivery date & transit days (triggers Rule 7 alert if late)
    PROCEDURE record_delivery (
        p_user_id       IN NUMBER,
        p_shipment_id   IN NUMBER,
        p_delivery_date IN DATE DEFAULT SYSDATE
    );

    -- Resolves an open late-delivery alert
    PROCEDURE resolve_shipment_alert (
        p_user_id          IN NUMBER,
        p_alert_id         IN NUMBER,
        p_resolution_notes IN VARCHAR2
    );

    -- Parameterized explicit cursor report of delayed shipments by market
    PROCEDURE list_delayed_shipments_by_market (p_market IN VARCHAR2);
END logistics_pkg;
/

CREATE OR REPLACE PACKAGE BODY logistics_pkg IS

    FUNCTION is_sla_compliant (
        p_shipping_mode_id IN NUMBER,
        p_scheduled_days   IN NUMBER
    ) RETURN VARCHAR2 IS
        v_max_days shipping_modes.max_sla_days%TYPE;
    BEGIN
        SELECT max_sla_days INTO v_max_days
        FROM shipping_modes
        WHERE shipping_mode_id = p_shipping_mode_id;

        IF p_scheduled_days >= 0 AND p_scheduled_days <= v_max_days THEN
            RETURN 'Y';
        ELSE
            RETURN 'N';
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'N';
    END is_sla_compliant;

    FUNCTION calc_delay_days (p_shipment_id IN NUMBER) RETURN NUMBER IS
        v_sched  shipments.scheduled_transit_days%TYPE;
        v_actual shipments.actual_transit_days%TYPE;
    BEGIN
        SELECT scheduled_transit_days, NVL(actual_transit_days, scheduled_transit_days)
        INTO v_sched, v_actual
        FROM shipments
        WHERE shipment_id = p_shipment_id;

        RETURN GREATEST(v_actual - v_sched, 0);
    END calc_delay_days;

    PROCEDURE assign_shipment (
        p_user_id            IN  NUMBER,
        p_order_id           IN  NUMBER,
        p_shipping_mode_name IN  VARCHAR2,
        p_carrier_name       IN  VARCHAR2,
        p_scheduled_days     IN  NUMBER,
        p_shipment_id        OUT NUMBER
    ) IS
        v_ord       orders%ROWTYPE;
        v_mode_id   shipping_modes.shipping_mode_id%TYPE;
        v_max_sla   shipping_modes.max_sla_days%TYPE;
        v_exist_cnt NUMBER := 0;
    BEGIN
        security_pkg.authorize(p_user_id, 'ASSIGN_SHIPMENT');

        BEGIN
            SELECT * INTO v_ord FROM orders WHERE order_id = p_order_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' does not exist.');
        END;

        -- Rule 3: Block fraudulent or cancelled orders from shipping assignment
        IF v_ord.is_suspected_fraud = 'Y' OR v_ord.order_status IN ('SUSPECTED_FRAUD', 'CANCELLED') THEN
            RAISE_APPLICATION_ERROR(
                -20040,
                'Rule 3 Violation: Cannot assign carrier or shipping mode to order ' || p_order_id ||
                ' (Status=' || v_ord.order_status || ', Fraud=' || v_ord.is_suspected_fraud || ').'
            );
        END IF;

        IF v_ord.order_status = 'BLOCKED_PROFIT' THEN
            RAISE_APPLICATION_ERROR(
                -20041,
                'Rule 2 Violation: Order ' || p_order_id || ' is blocked due to negative profit and awaits Risk Officer override.'
            );
        END IF;

        -- Fetch shipping mode & enforce Rule 4 SLA transit limits
        BEGIN
            SELECT shipping_mode_id, max_sla_days
            INTO v_mode_id, v_max_sla
            FROM shipping_modes
            WHERE LOWER(mode_name) = LOWER(TRIM(p_shipping_mode_name));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20042, 'Invalid shipping mode: ' || p_shipping_mode_name);
        END;

        IF p_scheduled_days IS NULL OR p_scheduled_days < 0 OR p_scheduled_days > v_max_sla THEN
            RAISE_APPLICATION_ERROR(
                -20043,
                'Rule 4 Violation: Scheduled transit days (' || NVL(TO_CHAR(p_scheduled_days), 'NULL') ||
                ') exceed ' || p_shipping_mode_name || ' SLA limit of ' || v_max_sla || ' day(s).'
            );
        END IF;

        SELECT COUNT(*) INTO v_exist_cnt FROM shipments WHERE order_id = p_order_id;

        IF v_exist_cnt = 0 THEN
            p_shipment_id := seq_shipments.NEXTVAL;
            INSERT INTO shipments (
                shipment_id, order_id, shipping_mode_id, carrier_name,
                scheduled_transit_days, delivery_status
            ) VALUES (
                p_shipment_id, p_order_id, v_mode_id, TRIM(p_carrier_name),
                p_scheduled_days, 'SCHEDULED'
            );
        ELSE
            SELECT shipment_id INTO p_shipment_id FROM shipments WHERE order_id = p_order_id;
            UPDATE shipments
            SET shipping_mode_id       = v_mode_id,
                carrier_name           = TRIM(p_carrier_name),
                scheduled_transit_days = p_scheduled_days,
                delivery_status        = 'SCHEDULED'
            WHERE shipment_id = p_shipment_id;
        END IF;

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'SHIPMENT_ASSIGNED',
            p_table_name  => 'SHIPMENTS',
            p_record_id   => TO_CHAR(p_shipment_id),
            p_old_value   => NULL,
            p_new_value   => 'Mode=' || p_shipping_mode_name || ', Carrier=' || p_carrier_name || ', SLA=' || p_scheduled_days || 'd'
        );

        COMMIT;
    END assign_shipment;

    PROCEDURE record_dispatch (
        p_user_id       IN NUMBER,
        p_shipment_id   IN NUMBER,
        p_dispatch_date IN DATE DEFAULT SYSDATE
    ) IS
        v_ship          shipments%ROWTYPE;
        v_ord           orders%ROWTYPE;
        v_pay_status    payments.payment_status%TYPE;
        v_hv_limit      NUMBER := policy_pkg.get_threshold('HIGH_VALUE_LIMIT');
        v_clearance_cnt NUMBER := 0;
    BEGIN
        security_pkg.authorize(p_user_id, 'RECORD_DISPATCH');

        SELECT * INTO v_ship FROM shipments WHERE shipment_id = p_shipment_id;
        SELECT * INTO v_ord  FROM orders    WHERE order_id = v_ship.order_id;
        SELECT payment_status INTO v_pay_status FROM payments WHERE order_id = v_ord.order_id;

        -- Rule 3: Block dispatch for suspected fraud or cancelled orders
        IF v_ord.is_suspected_fraud = 'Y' OR v_ord.order_status IN ('SUSPECTED_FRAUD', 'CANCELLED') THEN
            RAISE_APPLICATION_ERROR(
                -20040,
                'Rule 3 Violation: Dispatch blocked because Order ' || v_ord.order_id ||
                ' is marked ' || v_ord.order_status || '.'
            );
        END IF;

        -- Rule 5: High-value orders (> $1,500) cannot ship while payment is PENDING without Risk clearance
        IF v_ord.net_sales > v_hv_limit AND v_pay_status = 'PENDING' THEN
            SELECT COUNT(*)
            INTO v_clearance_cnt
            FROM risk_reviews
            WHERE order_id = v_ord.order_id
              AND trigger_reason = 'HIGH_VALUE_PENDING_PAY'
              AND review_status = 'APPROVED_OVERRIDE';

            IF v_clearance_cnt = 0 THEN
                RAISE_APPLICATION_ERROR(
                    -20044,
                    'Rule 5 Violation: High-value Order ' || v_ord.order_id || ' ($' || v_ord.net_sales ||
                    ' > $' || v_hv_limit || ') cannot be dispatched while payment status is PENDING without Risk Officer clearance.'
                );
            END IF;
        END IF;

        UPDATE shipments
        SET dispatch_date   = p_dispatch_date,
            delivery_status = 'IN_TRANSIT'
        WHERE shipment_id = p_shipment_id;

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'SHIPMENT_DISPATCHED',
            p_table_name  => 'SHIPMENTS',
            p_record_id   => TO_CHAR(p_shipment_id),
            p_old_value   => v_ship.delivery_status,
            p_new_value   => 'IN_TRANSIT on ' || TO_CHAR(p_dispatch_date, 'YYYY-MM-DD')
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20045, 'Shipment ID ' || p_shipment_id || ' or linked order/payment not found.');
    END record_dispatch;

    PROCEDURE record_delivery (
        p_user_id       IN NUMBER,
        p_shipment_id   IN NUMBER,
        p_delivery_date IN DATE DEFAULT SYSDATE
    ) IS
        v_ship        shipments%ROWTYPE;
        v_actual_days NUMBER;
    BEGIN
        security_pkg.authorize(p_user_id, 'RECORD_DELIVERY');

        SELECT * INTO v_ship FROM shipments WHERE shipment_id = p_shipment_id;

        IF v_ship.dispatch_date IS NULL THEN
            RAISE_APPLICATION_ERROR(-20046, 'Cannot record delivery before shipment dispatch date is recorded.');
        END IF;

        IF p_delivery_date < v_ship.dispatch_date THEN
            RAISE_APPLICATION_ERROR(-20047, 'Delivery date cannot precede dispatch date.');
        END IF;

        v_actual_days := ROUND(p_delivery_date - v_ship.dispatch_date);

        -- Trigger trg_ship_late_delivery_alert (in 05_triggers.sql) enforces Rule 7 automatically
        UPDATE shipments
        SET delivery_date       = p_delivery_date,
            actual_transit_days = v_actual_days,
            delivery_status     = CASE
                                    WHEN v_actual_days > v_ship.scheduled_transit_days THEN 'DELAYED_RISK'
                                    ELSE 'DELIVERED'
                                  END
        WHERE shipment_id = p_shipment_id;

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20045, 'Shipment ID ' || p_shipment_id || ' not found.');
    END record_delivery;

    PROCEDURE resolve_shipment_alert (
        p_user_id          IN NUMBER,
        p_alert_id         IN NUMBER,
        p_resolution_notes IN VARCHAR2
    ) IS
        v_status shipment_alerts.alert_status%TYPE;
    BEGIN
        security_pkg.authorize(p_user_id, 'RESOLVE_ALERT');

        SELECT alert_status INTO v_status FROM shipment_alerts WHERE alert_id = p_alert_id;

        IF v_status = 'RESOLVED' THEN
            RAISE_APPLICATION_ERROR(-20048, 'Alert ID ' || p_alert_id || ' is already resolved.');
        END IF;

        UPDATE shipment_alerts
        SET alert_status     = 'RESOLVED',
            resolved_by      = p_user_id,
            resolution_notes = p_resolution_notes,
            resolved_at      = SYSTIMESTAMP
        WHERE alert_id = p_alert_id;

        security_pkg.log_audit(
            p_user_id     => p_user_id,
            p_action_type => 'SHIPMENT_ALERT_RESOLVED',
            p_table_name  => 'SHIPMENT_ALERTS',
            p_record_id   => TO_CHAR(p_alert_id),
            p_old_value   => 'OPEN',
            p_new_value   => 'RESOLVED: ' || p_resolution_notes
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20049, 'Shipment alert ID ' || p_alert_id || ' not found.');
    END resolve_shipment_alert;

    -- Explicit parameterized cursor demonstration (Course Notes Ch. 3)
    PROCEDURE list_delayed_shipments_by_market (p_market IN VARCHAR2) IS
        CURSOR c_delayed (cp_market VARCHAR2) IS
            SELECT s.shipment_id, o.order_id, g.country, sm.mode_name,
                   s.scheduled_transit_days, s.actual_transit_days
            FROM shipments s
            JOIN orders o         ON s.order_id = o.order_id
            JOIN geo_locations g  ON o.order_location_id = g.location_id
            JOIN shipping_modes sm ON s.shipping_mode_id = sm.shipping_mode_id
            WHERE UPPER(g.market) = UPPER(TRIM(cp_market))
              AND s.delivery_status = 'DELAYED_RISK'
            ORDER BY (s.actual_transit_days - s.scheduled_transit_days) DESC
            FETCH FIRST 10 ROWS ONLY;

        v_rec c_delayed%ROWTYPE;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== TOP DELAYED SHIPMENTS IN MARKET: ' || UPPER(p_market) || ' ===');
        OPEN c_delayed(p_market);
        LOOP
            FETCH c_delayed INTO v_rec;
            EXIT WHEN c_delayed%NOTFOUND;
            DBMS_OUTPUT.PUT_LINE(
                '#' || c_delayed%ROWCOUNT || ' | ShipID=' || v_rec.shipment_id ||
                ' | Order=' || v_rec.order_id || ' | ' || v_rec.country ||
                ' | ' || v_rec.mode_name || ' | Sched=' || v_rec.scheduled_transit_days ||
                'd vs Actual=' || v_rec.actual_transit_days || 'd'
            );
        END LOOP;
        IF c_delayed%ROWCOUNT = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No delayed shipments found for market: ' || p_market);
        END IF;
        CLOSE c_delayed;
    END list_delayed_shipments_by_market;

END logistics_pkg;
/

-- ============================================================================
-- 5. RISK_PKG: Compliance Reviews, Overrides & Clearances (Rules 2 & 5)
-- ============================================================================
CREATE OR REPLACE PACKAGE risk_pkg IS
    -- Classifies an order's risk condition using CASE logic
    FUNCTION evaluate_order_risk (p_order_id IN NUMBER) RETURN VARCHAR2;

    -- Grants Risk Officer clearance for high-value orders with pending payment (Rule 5)
    PROCEDURE clear_high_value_order (
        p_officer_id IN NUMBER,
        p_order_id   IN NUMBER,
        p_notes      IN VARCHAR2
    );

    -- Processes a pending risk review using CURSOR ... FOR UPDATE (Rule 2)
    PROCEDURE process_risk_review (
        p_officer_id IN NUMBER,
        p_review_id  IN NUMBER,
        p_decision   IN VARCHAR2,
        p_notes      IN VARCHAR2
    );

    -- Lists all pending compliance reviews
    PROCEDURE print_pending_reviews;
END risk_pkg;
/

CREATE OR REPLACE PACKAGE BODY risk_pkg IS

    FUNCTION evaluate_order_risk (p_order_id IN NUMBER) RETURN VARCHAR2 IS
        v_ord      orders%ROWTYPE;
        v_hv_limit NUMBER := policy_pkg.get_threshold('HIGH_VALUE_LIMIT');
    BEGIN
        SELECT * INTO v_ord FROM orders WHERE order_id = p_order_id;

        RETURN CASE
            WHEN v_ord.is_suspected_fraud = 'Y' THEN 'CRITICAL_FRAUD'
            WHEN v_ord.net_profit < 0           THEN 'HIGH_LOSS_RISK'
            WHEN v_ord.net_sales > v_hv_limit   THEN 'ELEVATED_HIGH_VALUE'
            ELSE 'LOW_RISK'
        END;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'UNKNOWN_ORDER';
    END evaluate_order_risk;

    PROCEDURE clear_high_value_order (
        p_officer_id IN NUMBER,
        p_order_id   IN NUMBER,
        p_notes      IN VARCHAR2
    ) IS
        v_ord orders%ROWTYPE;
    BEGIN
        security_pkg.authorize(p_officer_id, 'OVERRIDE_RISK');

        SELECT * INTO v_ord FROM orders WHERE order_id = p_order_id;

        IF v_ord.is_suspected_fraud = 'Y' THEN
            RAISE_APPLICATION_ERROR(-20050, 'Cannot grant high-value clearance to a suspected fraud order.');
        END IF;

        INSERT INTO risk_reviews (
            review_id, order_id, trigger_reason, review_status,
            reviewed_by, decision_notes, created_at, reviewed_at
        ) VALUES (
            seq_risk_rev.NEXTVAL, p_order_id, 'HIGH_VALUE_PENDING_PAY', 'APPROVED_OVERRIDE',
            p_officer_id, p_notes, SYSTIMESTAMP, SYSTIMESTAMP
        );

        security_pkg.log_audit(
            p_user_id     => p_officer_id,
            p_action_type => 'HIGH_VALUE_CLEARANCE_GRANTED',
            p_table_name  => 'RISK_REVIEWS',
            p_record_id   => TO_CHAR(p_order_id),
            p_old_value   => 'PENDING_CLEARANCE',
            p_new_value   => 'APPROVED_OVERRIDE: ' || p_notes
        );

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20026, 'Order ID ' || p_order_id || ' does not exist.');
    END clear_high_value_order;

    -- Demonstrates CURSOR ... FOR UPDATE and WHERE CURRENT OF (Course Notes Ch. 3)
    PROCEDURE process_risk_review (
        p_officer_id IN NUMBER,
        p_review_id  IN NUMBER,
        p_decision   IN VARCHAR2,
        p_notes      IN VARCHAR2
    ) IS
        CURSOR c_rev IS
            SELECT review_id, order_id, trigger_reason, review_status
            FROM risk_reviews
            WHERE review_id = p_review_id
            FOR UPDATE OF review_status, reviewed_by, decision_notes, reviewed_at;

        v_rec        c_rev%ROWTYPE;
        v_clean_dec  VARCHAR2(25) := UPPER(TRIM(p_decision));
    BEGIN
        IF v_clean_dec = 'APPROVED_OVERRIDE' THEN
            security_pkg.authorize(p_officer_id, 'OVERRIDE_RISK');
        ELSIF v_clean_dec = 'BLOCKED' THEN
            security_pkg.authorize(p_officer_id, 'BLOCK_ORDER');
        ELSE
            RAISE_APPLICATION_ERROR(-20051, 'Decision must be APPROVED_OVERRIDE or BLOCKED.');
        END IF;

        OPEN c_rev;
        FETCH c_rev INTO v_rec;
        IF c_rev%NOTFOUND THEN
            CLOSE c_rev;
            RAISE_APPLICATION_ERROR(-20052, 'Risk review ID ' || p_review_id || ' not found.');
        END IF;

        IF v_rec.review_status <> 'PENDING' THEN
            CLOSE c_rev;
            RAISE_APPLICATION_ERROR(-20053, 'Risk review ID ' || p_review_id || ' has already been processed.');
        END IF;

        UPDATE risk_reviews
        SET review_status  = v_clean_dec,
            reviewed_by    = p_officer_id,
            decision_notes = p_notes,
            reviewed_at    = SYSTIMESTAMP
        WHERE CURRENT OF c_rev;
        CLOSE c_rev;

        IF v_clean_dec = 'APPROVED_OVERRIDE' THEN
            UPDATE orders
            SET order_status = 'APPROVED'
            WHERE order_id = v_rec.order_id
              AND order_status = 'BLOCKED_PROFIT';
        ELSE
            UPDATE orders
            SET order_status = 'CANCELLED'
            WHERE order_id = v_rec.order_id;
        END IF;

        security_pkg.log_audit(
            p_user_id     => p_officer_id,
            p_action_type => 'RISK_REVIEW_' || v_clean_dec,
            p_table_name  => 'RISK_REVIEWS',
            p_record_id   => TO_CHAR(p_review_id),
            p_old_value   => 'PENDING',
            p_new_value   => v_clean_dec || ' (' || p_notes || ')'
        );

        COMMIT;
    END process_risk_review;

    PROCEDURE print_pending_reviews IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== PENDING RISK & COMPLIANCE REVIEWS ===');
        FOR r IN (
            SELECT rr.review_id, rr.order_id, rr.trigger_reason, o.net_sales, o.net_profit, rr.decision_notes
            FROM risk_reviews rr
            JOIN orders o ON rr.order_id = o.order_id
            WHERE rr.review_status = 'PENDING'
            ORDER BY rr.created_at
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                'Review #' || r.review_id || ' | Order #' || r.order_id ||
                ' | Reason=' || r.trigger_reason || ' | Sales=$' || r.net_sales ||
                ' | Profit=$' || r.net_profit || ' | Note: ' || r.decision_notes
            );
        END LOOP;
    END print_pending_reviews;

END risk_pkg;
/

-- ============================================================================
-- 6. ANALYTICS_PKG: Business Intelligence & Hub Capacity Warnings (Q1 - Q5)
-- ============================================================================
CREATE OR REPLACE PACKAGE analytics_pkg IS
    -- Scalar function calculating late-delivery percentage overall or by market
    FUNCTION get_late_delivery_rate (p_market IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;

    -- Question 1: Shipping mode late-delivery performance across markets
    PROCEDURE report_shipping_performance;

    -- Question 2: Discount band vs. profitability crossover
    PROCEDURE report_discount_profit_crossover;

    -- Question 3: Suspected fraud & cancellation concentration by payment type & market
    PROCEDURE report_fraud_and_cancellations;

    -- Question 4: Destination countries with widest actual vs. scheduled transit gap
    PROCEDURE report_country_delay_gaps (p_top_n IN NUMBER DEFAULT 10);

    -- Question 5: Evaluates predicted monthly demand against POLICY_CONFIG thresholds
    PROCEDURE check_hub_capacity_warning (
        p_predicted_orders   IN NUMBER,
        p_predicted_late_pct IN NUMBER
    );
END analytics_pkg;
/

CREATE OR REPLACE PACKAGE BODY analytics_pkg IS

    FUNCTION get_late_delivery_rate (p_market IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
        v_total NUMBER := 0;
        v_late  NUMBER := 0;
    BEGIN
        SELECT COUNT(*),
               SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END)
        INTO v_total, v_late
        FROM shipments s
        JOIN orders o        ON s.order_id = o.order_id
        JOIN geo_locations g ON o.order_location_id = g.location_id
        WHERE p_market IS NULL OR UPPER(g.market) = UPPER(TRIM(p_market));

        IF v_total = 0 THEN
            RETURN 0;
        END IF;

        RETURN ROUND((v_late / v_total) * 100, 2);
    END get_late_delivery_rate;

    PROCEDURE report_shipping_performance IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Q1: SHIPPING MODE LATE-DELIVERY RATES BY MARKET ===');
        FOR r IN (
            SELECT g.market, sm.mode_name,
                   COUNT(*) AS total_shipments,
                   SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END) AS late_shipments,
                   ROUND(SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 2) AS late_pct
            FROM shipments s
            JOIN shipping_modes sm ON s.shipping_mode_id = sm.shipping_mode_id
            JOIN orders o          ON s.order_id = o.order_id
            JOIN geo_locations g   ON o.order_location_id = g.location_id
            GROUP BY g.market, sm.mode_name
            ORDER BY g.market, late_pct DESC
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(r.market, 16) || ' | ' || RPAD(r.mode_name, 16) ||
                ' | Total=' || LPAD(r.total_shipments, 6) ||
                ' | Late=' || LPAD(r.late_shipments, 6) ||
                ' | LateRate=' || r.late_pct || '%'
            );
        END LOOP;
    END report_shipping_performance;

    PROCEDURE report_discount_profit_crossover IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Q2: DISCOUNT BAND VS AVERAGE LINE PROFIT ===');
        FOR r IN (
            SELECT CASE
                     WHEN item_discount_rate = 0 THEN '0% (No Discount)'
                     WHEN item_discount_rate <= 0.10 THEN '1% - 10%'
                     WHEN item_discount_rate <= 0.15 THEN '11% - 15%'
                     WHEN item_discount_rate <= 0.20 THEN '16% - 20%'
                     ELSE '21% - 25%'
                   END AS discount_band,
                   COUNT(*) AS line_count,
                   ROUND(AVG(line_profit), 2) AS avg_profit,
                   SUM(CASE WHEN line_profit < 0 THEN 1 ELSE 0 END) AS loss_lines
            FROM order_items
            GROUP BY CASE
                       WHEN item_discount_rate = 0 THEN '0% (No Discount)'
                       WHEN item_discount_rate <= 0.10 THEN '1% - 10%'
                       WHEN item_discount_rate <= 0.15 THEN '11% - 15%'
                       WHEN item_discount_rate <= 0.20 THEN '16% - 20%'
                       ELSE '21% - 25%'
                     END
            ORDER BY discount_band
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(r.discount_band, 18) || ' | Items=' || LPAD(r.line_count, 6) ||
                ' | AvgProfit=$' || LPAD(r.avg_profit, 7) || ' | LossItems=' || r.loss_lines
            );
        END LOOP;
    END report_discount_profit_crossover;

    PROCEDURE report_fraud_and_cancellations IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Q3: FRAUD & CANCELLATION CONCENTRATION BY PAYMENT TYPE & MARKET ===');
        FOR r IN (
            SELECT p.payment_type, g.market,
                   COUNT(*) AS total_orders,
                   SUM(CASE WHEN o.is_suspected_fraud = 'Y' THEN 1 ELSE 0 END) AS fraud_orders,
                   SUM(CASE WHEN o.order_status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_orders,
                   ROUND((SUM(CASE WHEN o.is_suspected_fraud = 'Y' OR o.order_status = 'CANCELLED' THEN 1 ELSE 0 END) * 100.0) / COUNT(*), 2) AS risk_pct
            FROM orders o
            JOIN payments p      ON o.order_id = p.order_id
            JOIN geo_locations g ON o.order_location_id = g.location_id
            GROUP BY p.payment_type, g.market
            ORDER BY fraud_orders DESC, risk_pct DESC
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(r.payment_type, 10) || ' | ' || RPAD(r.market, 15) ||
                ' | Orders=' || LPAD(r.total_orders, 6) ||
                ' | Fraud=' || LPAD(r.fraud_orders, 5) ||
                ' | Cancelled=' || LPAD(r.cancelled_orders, 5) ||
                ' | RiskRate=' || r.risk_pct || '%'
            );
        END LOOP;
    END report_fraud_and_cancellations;

    PROCEDURE report_country_delay_gaps (p_top_n IN NUMBER DEFAULT 10) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Q4: TOP ' || p_top_n || ' DESTINATION COUNTRIES BY TRANSIT SLA GAP ===');
        FOR r IN (
            SELECT g.country, g.market,
                   COUNT(*) AS shipments,
                   ROUND(AVG(s.actual_transit_days - s.scheduled_transit_days), 2) AS avg_gap_days
            FROM shipments s
            JOIN orders o        ON s.order_id = o.order_id
            JOIN geo_locations g ON o.order_location_id = g.location_id
            GROUP BY g.country, g.market
            HAVING COUNT(*) >= 50
            ORDER BY avg_gap_days DESC
            FETCH FIRST p_top_n ROWS ONLY
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(r.country, 22) || ' (' || RPAD(r.market, 13) || ') | Shipments=' ||
                LPAD(r.shipments, 5) || ' | AvgGap=+' || r.avg_gap_days || ' days'
            );
        END LOOP;
    END report_country_delay_gaps;

    PROCEDURE check_hub_capacity_warning (
        p_predicted_orders   IN NUMBER,
        p_predicted_late_pct IN NUMBER
    ) IS
        v_cap_limit  NUMBER := policy_pkg.get_threshold('HUB_MONTHLY_CAPACITY');
        v_late_limit NUMBER := policy_pkg.get_threshold('HUB_MAX_LATE_PCT');
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Q5: NEXT-QUARTER HUB CAPACITY & SLA WARNING CHECK ===');
        DBMS_OUTPUT.PUT_LINE('Predicted Monthly Orders: ' || p_predicted_orders || ' (Ceiling: ' || v_cap_limit || ')');
        DBMS_OUTPUT.PUT_LINE('Predicted Late Rate     : ' || p_predicted_late_pct || '% (Ceiling: ' || v_late_limit || '%)');

        IF p_predicted_orders > v_cap_limit OR p_predicted_late_pct > v_late_limit THEN
            DBMS_OUTPUT.PUT_LINE('[WARNING] Hub capacity or late-delivery threshold exceeded! Pre-allocate carrier slots and safety stock.');
        ELSE
            DBMS_OUTPUT.PUT_LINE('[OK] Predicted volume and SLA metrics remain within configured hub operating limits.');
        END IF;
    END check_hub_capacity_warning;

END analytics_pkg;
/

PROMPT >>> 04_packages.sql compiled successfully.
