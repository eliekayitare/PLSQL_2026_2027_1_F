-- ============================================================================
-- PROJECT: MoMo-Guard - Real-Time Mobile Money Fraud & Anomaly Detection System
-- FILE:    04_packages_rbac.sql
-- AUTHOR:  Guy Nkubana (ID: 29056)
-- DESC:    Role-Based Access Control (RBAC), Risk Scoring Function, and
--          Operational PL/SQL Packages
-- ============================================================================

SET SERVEROUTPUT ON;
SET DEFINE OFF;

-- ============================================================================
-- 1. SECURITY & ANALYTICS PACKAGE SPECIFICATION
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_momo_guard_security AS
    -- Verifies user is ACTIVE and meets minimum required role hierarchy
    FUNCTION fn_verify_role(
        p_user_id       IN NUMBER,
        p_required_role IN VARCHAR2
    ) RETURN VARCHAR2;

    -- Computes a 0-100 dynamic fraud risk score for a given wallet
    FUNCTION fn_calculate_wallet_risk_score(
        p_wallet_id IN NUMBER
    ) RETURN NUMBER;
END pkg_momo_guard_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_momo_guard_security AS

    FUNCTION get_role_rank(p_role_name IN VARCHAR2) RETURN NUMBER IS
    BEGIN
        CASE UPPER(TRIM(p_role_name))
            WHEN 'SUPPORT_AGENT' THEN RETURN 1;
            WHEN 'FRAUD_OFFICER' THEN RETURN 2;
            WHEN 'SYS_ADMIN'     THEN RETURN 3;
            ELSE RETURN 0;
        END CASE;
    END get_role_rank;

    FUNCTION fn_verify_role(
        p_user_id       IN NUMBER,
        p_required_role IN VARCHAR2
    ) RETURN VARCHAR2 IS
        v_status    staff_users.status%TYPE;
        v_role_name roles.role_name%TYPE;
        v_full_name staff_users.full_name%TYPE;
    BEGIN
        SELECT s.status, r.role_name, s.full_name
          INTO v_status, v_role_name, v_full_name
          FROM staff_users s
          JOIN roles r ON r.role_id = s.role_id
         WHERE s.user_id = p_user_id;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(
                -20010,
                'Access Denied: Staff account (' || v_full_name || ') is ' || v_status || '.'
            );
        END IF;

        IF get_role_rank(v_role_name) < get_role_rank(p_required_role) THEN
            RAISE_APPLICATION_ERROR(
                -20011,
                'Authorization Failed: User ' || v_full_name || ' (' || v_role_name ||
                ') lacks required privilege (' || p_required_role || ').'
            );
        END IF;

        RETURN v_role_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20010, 'Access Denied: Unknown staff user ID ' || p_user_id || '.');
    END fn_verify_role;

    FUNCTION fn_calculate_wallet_risk_score(
        p_wallet_id IN NUMBER
    ) RETURN NUMBER IS
        v_status         wallets.status%TYPE;
        v_open_alerts    NUMBER := 0;
        v_max_drain_pct  NUMBER := 0;
        v_recent_senders NUMBER := 0;
        v_score          NUMBER := 0;
    BEGIN
        SELECT status INTO v_status
          FROM wallets
         WHERE wallet_id = p_wallet_id;

        -- Base points if wallet is already frozen or suspended
        IF v_status = 'FROZEN' THEN
            v_score := v_score + 40;
        ELSIF v_status = 'SUSPENDED' THEN
            v_score := v_score + 30;
        END IF;

        -- Points for open/confirmed fraud alerts on this wallet
        SELECT COUNT(*)
          INTO v_open_alerts
          FROM fraud_alerts
         WHERE wallet_id = p_wallet_id
           AND alert_status IN ('OPEN', 'CONFIRMED_FRAUD');

        v_score := v_score + LEAST(35, v_open_alerts * 15);

        -- Points for highest single-transaction balance drain percentage
        SELECT NVL(MAX(CASE WHEN old_balance_orig > 0 THEN (amount / old_balance_orig) * 100 ELSE 0 END), 0)
          INTO v_max_drain_pct
          FROM transactions
         WHERE sender_wallet_id = p_wallet_id
           AND txn_type IN ('TRANSFER', 'CASH-OUT');

        IF v_max_drain_pct >= 90 THEN
            v_score := v_score + 20;
        ELSIF v_max_drain_pct >= 70 THEN
            v_score := v_score + 10;
        END IF;

        -- Points for distinct incoming senders (mule indicator)
        SELECT COUNT(DISTINCT sender_wallet_id)
          INTO v_recent_senders
          FROM transactions
         WHERE dest_wallet_id = p_wallet_id;

        IF v_recent_senders >= 3 THEN
            v_score := v_score + 15;
        END IF;

        RETURN LEAST(100, ROUND(v_score, 2));
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN -1;
    END fn_calculate_wallet_risk_score;

END pkg_momo_guard_security;
/

-- ============================================================================
-- 2. OPERATIONAL & COMPLIANCE PACKAGE SPECIFICATION
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_momo_guard_ops AS

    -- Processes a new real-time mobile money transaction and updates balances
    PROCEDURE proc_process_transaction(
        p_step_hour        IN NUMBER,
        p_txn_type         IN VARCHAR2,
        p_amount           IN NUMBER,
        p_sender_wallet_id IN NUMBER,
        p_dest_wallet_id   IN NUMBER DEFAULT NULL,
        p_dest_merchant_id IN NUMBER DEFAULT NULL,
        p_agent_id         IN NUMBER DEFAULT NULL,
        p_txn_id_out       OUT NUMBER
    );

    -- Logs a customer fraud dispute (SUPPORT_AGENT or higher)
    PROCEDURE proc_log_dispute(
        p_staff_user_id IN NUMBER,
        p_txn_id        IN NUMBER,
        p_wallet_id     IN NUMBER,
        p_statement     IN VARCHAR2,
        p_priority      IN VARCHAR2 DEFAULT 'NORMAL',
        p_dispute_id    OUT NUMBER
    );

    -- Resolves an alert and optionally unfreezes/suspends wallet with mandatory justification (FRAUD_OFFICER or higher)
    PROCEDURE proc_review_alert_and_wallet(
        p_officer_id        IN NUMBER,
        p_alert_id          IN NUMBER,
        p_alert_resolution  IN VARCHAR2,
        p_new_wallet_status IN VARCHAR2,
        p_justification     IN VARCHAR2
    );

    -- Updates an agent's daily cash-out limit with audit log (FRAUD_OFFICER or higher)
    PROCEDURE proc_set_agent_limit(
        p_officer_id    IN NUMBER,
        p_agent_id      IN NUMBER,
        p_new_limit     IN NUMBER,
        p_justification IN VARCHAR2
    );

    -- Updates fraud rule thresholds in VELOCITY_RULES (SYS_ADMIN only)
    PROCEDURE proc_update_rule_threshold(
        p_admin_id        IN NUMBER,
        p_rule_code       IN VARCHAR2,
        p_new_threshold   IN NUMBER,
        p_new_secondary   IN NUMBER DEFAULT NULL,
        p_is_active       IN CHAR DEFAULT 'Y',
        p_justification   IN VARCHAR2
    );

    -- Activates or deactivates a staff user account (SYS_ADMIN only)
    PROCEDURE proc_toggle_staff_status(
        p_admin_id       IN NUMBER,
        p_target_user_id IN NUMBER,
        p_new_status     IN VARCHAR2,
        p_justification  IN VARCHAR2
    );

END pkg_momo_guard_ops;
/

CREATE OR REPLACE PACKAGE BODY pkg_momo_guard_ops AS

    PROCEDURE proc_process_transaction(
        p_step_hour        IN NUMBER,
        p_txn_type         IN VARCHAR2,
        p_amount           IN NUMBER,
        p_sender_wallet_id IN NUMBER,
        p_dest_wallet_id   IN NUMBER DEFAULT NULL,
        p_dest_merchant_id IN NUMBER DEFAULT NULL,
        p_agent_id         IN NUMBER DEFAULT NULL,
        p_txn_id_out       OUT NUMBER
    ) IS
        v_old_orig NUMBER(18, 2);
        v_new_orig NUMBER(18, 2);
        v_old_dest NUMBER(18, 2) := 0;
        v_new_dest NUMBER(18, 2) := 0;
        v_type     VARCHAR2(20) := UPPER(TRIM(p_txn_type));
    BEGIN
        IF p_amount IS NULL OR p_amount <= 0 THEN
            RAISE_APPLICATION_ERROR(-20020, 'Transaction amount must be greater than zero.');
        END IF;

        -- Lock sender wallet row and check balance
        SELECT current_balance
          INTO v_old_orig
          FROM wallets
         WHERE wallet_id = p_sender_wallet_id
           FOR UPDATE;

        IF v_type = 'CASH-IN' THEN
            v_new_orig := v_old_orig + p_amount;
        ELSE
            IF v_old_orig < p_amount THEN
                RAISE_APPLICATION_ERROR(-20021, 'Insufficient wallet balance for transaction.');
            END IF;
            v_new_orig := v_old_orig - p_amount;
        END IF;

        -- If destination is a customer wallet, lock and compute new destination balance
        IF p_dest_wallet_id IS NOT NULL THEN
            SELECT current_balance
              INTO v_old_dest
              FROM wallets
             WHERE wallet_id = p_dest_wallet_id
               FOR UPDATE;

            v_new_dest := v_old_dest + p_amount;
        END IF;

        -- Insert transaction (fires trg_txn_guard_compound automatically)
        INSERT INTO transactions (
            step_hour, txn_type, amount, sender_wallet_id,
            old_balance_orig, new_balance_orig,
            dest_wallet_id, dest_merchant_id, agent_id,
            old_balance_dest, new_balance_dest
        ) VALUES (
            p_step_hour, v_type, p_amount, p_sender_wallet_id,
            v_old_orig, v_new_orig,
            p_dest_wallet_id, p_dest_merchant_id, p_agent_id,
            v_old_dest, v_new_dest
        )
        RETURNING txn_id INTO p_txn_id_out;

        -- Update wallet balances
        UPDATE wallets
           SET current_balance = v_new_orig
         WHERE wallet_id = p_sender_wallet_id;

        IF p_dest_wallet_id IS NOT NULL THEN
            UPDATE wallets
               SET current_balance = v_new_dest
             WHERE wallet_id = p_dest_wallet_id;
        END IF;

        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END proc_process_transaction;

    PROCEDURE proc_log_dispute(
        p_staff_user_id IN NUMBER,
        p_txn_id        IN NUMBER,
        p_wallet_id     IN NUMBER,
        p_statement     IN VARCHAR2,
        p_priority      IN VARCHAR2 DEFAULT 'NORMAL',
        p_dispute_id    OUT NUMBER
    ) IS
        v_role VARCHAR2(30);
    BEGIN
        v_role := pkg_momo_guard_security.fn_verify_role(p_staff_user_id, 'SUPPORT_AGENT');

        IF TRIM(p_statement) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20012, 'Customer statement cannot be empty.');
        END IF;

        INSERT INTO dispute_cases (
            txn_id, wallet_id, logged_by, customer_statement, priority, dispute_status
        ) VALUES (
            p_txn_id, p_wallet_id, p_staff_user_id, TRIM(p_statement), UPPER(TRIM(p_priority)), 'OPEN'
        )
        RETURNING dispute_id INTO p_dispute_id;

        COMMIT;
    END proc_log_dispute;

    PROCEDURE proc_review_alert_and_wallet(
        p_officer_id        IN NUMBER,
        p_alert_id          IN NUMBER,
        p_alert_resolution  IN VARCHAR2,
        p_new_wallet_status IN VARCHAR2,
        p_justification     IN VARCHAR2
    ) IS
        v_role      VARCHAR2(30);
        v_wallet_id NUMBER;
        v_res       VARCHAR2(20) := UPPER(TRIM(p_alert_resolution));
        v_w_status  VARCHAR2(15) := UPPER(TRIM(p_new_wallet_status));
    BEGIN
        v_role := pkg_momo_guard_security.fn_verify_role(p_officer_id, 'FRAUD_OFFICER');

        IF TRIM(p_justification) IS NULL OR LENGTH(TRIM(p_justification)) < 10 THEN
            RAISE_APPLICATION_ERROR(
                -20012,
                'Compliance Error: A detailed justification (minimum 10 characters) is required.'
            );
        END IF;

        IF v_res NOT IN ('CONFIRMED_FRAUD', 'FALSE_POSITIVE') THEN
            RAISE_APPLICATION_ERROR(-20013, 'Resolution must be CONFIRMED_FRAUD or FALSE_POSITIVE.');
        END IF;

        SELECT wallet_id INTO v_wallet_id
          FROM fraud_alerts
         WHERE alert_id = p_alert_id;

        UPDATE fraud_alerts
           SET alert_status    = v_res,
               resolved_by     = p_officer_id,
               resolution_note = TRIM(p_justification),
               resolved_at     = SYSTIMESTAMP
         WHERE alert_id        = p_alert_id;

        -- Pass officer ID and justification to trg_wallet_status_audit via context package
        pkg_audit_ctx.set_context(p_officer_id, TRIM(p_justification));

        UPDATE wallets
           SET status        = v_w_status,
               freeze_reason = CASE WHEN v_w_status = 'ACTIVE' THEN NULL ELSE TRIM(p_justification) END,
               frozen_at     = CASE WHEN v_w_status = 'ACTIVE' THEN NULL ELSE SYSTIMESTAMP END
         WHERE wallet_id     = v_wallet_id;

        pkg_audit_ctx.clear_context;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            pkg_audit_ctx.clear_context;
            ROLLBACK;
            RAISE;
    END proc_review_alert_and_wallet;

    PROCEDURE proc_set_agent_limit(
        p_officer_id    IN NUMBER,
        p_agent_id      IN NUMBER,
        p_new_limit     IN NUMBER,
        p_justification IN VARCHAR2
    ) IS
        v_role      VARCHAR2(30);
        v_old_limit NUMBER(18, 2);
    BEGIN
        v_role := pkg_momo_guard_security.fn_verify_role(p_officer_id, 'FRAUD_OFFICER');

        IF TRIM(p_justification) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20012, 'Justification is required when modifying agent limits.');
        END IF;

        SELECT daily_cashout_limit INTO v_old_limit
          FROM agents
         WHERE agent_id = p_agent_id;

        UPDATE agents
           SET daily_cashout_limit = p_new_limit
         WHERE agent_id = p_agent_id;

        INSERT INTO compliance_audit_log (
            action_type, target_table, target_record_id,
            performed_by, old_value, new_value, justification
        ) VALUES (
            'AGENT_LIMIT_UPDATE', 'AGENTS', TO_CHAR(p_agent_id),
            p_officer_id, TO_CHAR(v_old_limit), TO_CHAR(p_new_limit), TRIM(p_justification)
        );

        COMMIT;
    END proc_set_agent_limit;

    PROCEDURE proc_update_rule_threshold(
        p_admin_id        IN NUMBER,
        p_rule_code       IN VARCHAR2,
        p_new_threshold   IN NUMBER,
        p_new_secondary   IN NUMBER DEFAULT NULL,
        p_is_active       IN CHAR DEFAULT 'Y',
        p_justification   IN VARCHAR2
    ) IS
        v_role VARCHAR2(30);
    BEGIN
        v_role := pkg_momo_guard_security.fn_verify_role(p_admin_id, 'SYS_ADMIN');

        IF TRIM(p_justification) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20012, 'Admin justification is required to alter global rules.');
        END IF;

        pkg_audit_ctx.set_context(p_admin_id, TRIM(p_justification));

        UPDATE velocity_rules
           SET threshold_value = p_new_threshold,
               secondary_value = NVL(p_new_secondary, secondary_value),
               is_active       = UPPER(TRIM(p_is_active)),
               updated_by      = p_admin_id,
               updated_at      = SYSTIMESTAMP
         WHERE rule_code       = UPPER(TRIM(p_rule_code));

        IF SQL%ROWCOUNT = 0 THEN
            pkg_audit_ctx.clear_context;
            RAISE_APPLICATION_ERROR(-20014, 'Rule code not found: ' || p_rule_code);
        END IF;

        pkg_audit_ctx.clear_context;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            pkg_audit_ctx.clear_context;
            ROLLBACK;
            RAISE;
    END proc_update_rule_threshold;

    PROCEDURE proc_toggle_staff_status(
        p_admin_id       IN NUMBER,
        p_target_user_id IN NUMBER,
        p_new_status     IN VARCHAR2,
        p_justification  IN VARCHAR2
    ) IS
        v_role       VARCHAR2(30);
        v_old_status VARCHAR2(15);
        v_clean_stat VARCHAR2(15) := UPPER(TRIM(p_new_status));
    BEGIN
        v_role := pkg_momo_guard_security.fn_verify_role(p_admin_id, 'SYS_ADMIN');

        IF TRIM(p_justification) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20012, 'Justification is required to change staff account status.');
        END IF;

        SELECT status INTO v_old_status
          FROM staff_users
         WHERE user_id = p_target_user_id;

        UPDATE staff_users
           SET status = v_clean_stat
         WHERE user_id = p_target_user_id;

        INSERT INTO compliance_audit_log (
            action_type, target_table, target_record_id,
            performed_by, old_value, new_value, justification
        ) VALUES (
            'STAFF_STATUS_CHANGE', 'STAFF_USERS', TO_CHAR(p_target_user_id),
            p_admin_id, v_old_status, v_clean_stat, TRIM(p_justification)
        );

        COMMIT;
    END proc_toggle_staff_status;

END pkg_momo_guard_ops;
/
-- ============================================================================
-- 3. OPTION B: SQL DEVELOPER INTERACTIVE USER-ACTION INTERFACE (DBMS_OUTPUT)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_momo_guard_ui AS
    PROCEDURE ui_process_transaction(
        p_step_hour        IN NUMBER,
        p_txn_type         IN VARCHAR2,
        p_amount           IN NUMBER,
        p_sender_wallet_id IN NUMBER,
        p_dest_wallet_id   IN NUMBER DEFAULT NULL,
        p_dest_merchant_id IN NUMBER DEFAULT NULL,
        p_agent_id         IN NUMBER DEFAULT NULL
    );

    PROCEDURE ui_log_dispute(
        p_staff_user_id IN NUMBER,
        p_txn_id        IN NUMBER,
        p_wallet_id     IN NUMBER,
        p_statement     IN VARCHAR2,
        p_priority      IN VARCHAR2 DEFAULT 'NORMAL'
    );

    PROCEDURE ui_review_alert(
        p_officer_id        IN NUMBER,
        p_alert_id          IN NUMBER,
        p_alert_resolution  IN VARCHAR2,
        p_new_wallet_status IN VARCHAR2,
        p_justification     IN VARCHAR2
    );

    PROCEDURE ui_update_rule(
        p_admin_id      IN NUMBER,
        p_rule_code     IN VARCHAR2,
        p_new_threshold IN NUMBER,
        p_justification IN VARCHAR2
    );

    PROCEDURE ui_inspect_wallet(
        p_staff_user_id IN NUMBER,
        p_wallet_id     IN NUMBER
    );
END pkg_momo_guard_ui;
/

CREATE OR REPLACE PACKAGE BODY pkg_momo_guard_ui AS

    PROCEDURE ui_process_transaction(
        p_step_hour        IN NUMBER,
        p_txn_type         IN VARCHAR2,
        p_amount           IN NUMBER,
        p_sender_wallet_id IN NUMBER,
        p_dest_wallet_id   IN NUMBER DEFAULT NULL,
        p_dest_merchant_id IN NUMBER DEFAULT NULL,
        p_agent_id         IN NUMBER DEFAULT NULL
    ) IS
        v_txn_id NUMBER;
        v_status VARCHAR2(15);
    BEGIN
        pkg_momo_guard_ops.proc_process_transaction(
            p_step_hour, p_txn_type, p_amount, p_sender_wallet_id,
            p_dest_wallet_id, p_dest_merchant_id, p_agent_id, v_txn_id
        );
        SELECT txn_status INTO v_status FROM transactions WHERE txn_id = v_txn_id;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('[MOMO-GUARD TXN RECEIPT] TXN #' || v_txn_id || ' | Type: ' || UPPER(p_txn_type));
        DBMS_OUTPUT.PUT_LINE('  Amount: ' || TO_CHAR(p_amount, '999,999,990.00') || ' | Final Status: ' || v_status);
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    END ui_process_transaction;

    PROCEDURE ui_log_dispute(
        p_staff_user_id IN NUMBER,
        p_txn_id        IN NUMBER,
        p_wallet_id     IN NUMBER,
        p_statement     IN VARCHAR2,
        p_priority      IN VARCHAR2 DEFAULT 'NORMAL'
    ) IS
        v_dispute_id NUMBER;
    BEGIN
        pkg_momo_guard_ops.proc_log_dispute(
            p_staff_user_id, p_txn_id, p_wallet_id, p_statement, p_priority, v_dispute_id
        );
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('[DISPUTE LOGGED] Case #' || v_dispute_id || ' | Priority: ' || UPPER(p_priority));
        DBMS_OUTPUT.PUT_LINE('  Wallet ID: ' || p_wallet_id || ' | TXN ID: ' || p_txn_id);
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    END ui_log_dispute;

    PROCEDURE ui_review_alert(
        p_officer_id        IN NUMBER,
        p_alert_id          IN NUMBER,
        p_alert_resolution  IN VARCHAR2,
        p_new_wallet_status IN VARCHAR2,
        p_justification     IN VARCHAR2
    ) IS
    BEGIN
        pkg_momo_guard_ops.proc_review_alert_and_wallet(
            p_officer_id, p_alert_id, p_alert_resolution, p_new_wallet_status, p_justification
        );
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('[FRAUD OFFICER DECISION] Alert #' || p_alert_id || ' -> ' || UPPER(p_alert_resolution));
        DBMS_OUTPUT.PUT_LINE('  New Wallet Status: ' || UPPER(p_new_wallet_status) || ' | Logged to COMPLIANCE_AUDIT_LOG');
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    END ui_review_alert;

    PROCEDURE ui_update_rule(
        p_admin_id      IN NUMBER,
        p_rule_code     IN VARCHAR2,
        p_new_threshold IN NUMBER,
        p_justification IN VARCHAR2
    ) IS
    BEGIN
        pkg_momo_guard_ops.proc_update_rule_threshold(
            p_admin_id, p_rule_code, p_new_threshold, NULL, 'Y', p_justification
        );
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('[SYS_ADMIN RULE UPDATE] Rule ' || UPPER(p_rule_code) || ' -> ' || p_new_threshold);
        DBMS_OUTPUT.PUT_LINE('  Justification recorded in COMPLIANCE_AUDIT_LOG.');
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    END ui_update_rule;

    PROCEDURE ui_inspect_wallet(
        p_staff_user_id IN NUMBER,
        p_wallet_id     IN NUMBER
    ) IS
        v_role   VARCHAR2(30);
        v_acct   wallets.account_code%TYPE;
        v_holder wallets.holder_name%TYPE;
        v_bal    wallets.current_balance%TYPE;
        v_stat   wallets.status%TYPE;
        v_score  NUMBER;
    BEGIN
        v_role := pkg_momo_guard_security.fn_verify_role(p_staff_user_id, 'SUPPORT_AGENT');
        SELECT account_code, holder_name, current_balance, status
          INTO v_acct, v_holder, v_bal, v_stat
          FROM wallets
         WHERE wallet_id = p_wallet_id;

        v_score := pkg_momo_guard_security.fn_calculate_wallet_risk_score(p_wallet_id);

        DBMS_OUTPUT.PUT_LINE('============================================================');
        DBMS_OUTPUT.PUT_LINE('  WALLET RISK PROFILE (Queried by ' || v_role || ')');
        DBMS_OUTPUT.PUT_LINE('  Account : ' || v_acct || ' (' || v_holder || ')');
        DBMS_OUTPUT.PUT_LINE('  Status  : ' || v_stat || ' | Balance: ' || TO_CHAR(v_bal, '999,999,990.00'));
        DBMS_OUTPUT.PUT_LINE('  Risk    : ' || v_score || ' / 100');
        DBMS_OUTPUT.PUT_LINE('============================================================');
    END ui_inspect_wallet;

END pkg_momo_guard_ui;
/