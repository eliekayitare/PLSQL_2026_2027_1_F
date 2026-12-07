-- ============================================================================
-- PROJECT: MoMo-Guard - Real-Time Mobile Money Fraud & Anomaly Detection System
-- FILE:    06_master_verification_demo.sql
-- AUTHOR:  Guy Nkubana (ID: 29056)
-- DESC:    End-to-End System Verification & Live Defense Demonstration Script
-- ============================================================================

SET SERVEROUTPUT ON;
SET DEFINE OFF;
-- ============================================================================
-- VERIFICATION: Schema Constraint Summary Across All 13 Tables
-- ============================================================================
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END) AS pk_count,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END) AS fk_count,
       COUNT(CASE WHEN constraint_type = 'C' THEN 1 END) AS check_count
FROM   user_constraints
WHERE  table_name IN (
       'ROLES','STAFF_USERS','VELOCITY_RULES','COMPLIANCE_AUDIT_LOG',
       'WALLETS','MERCHANTS','AGENTS','TRANSACTIONS','FRAUD_ALERTS',
       'DISPUTE_CASES','STG_PAYSIM_RAW','ETL_ERROR_LOG','FRAUD_FORECASTS'
)
GROUP BY table_name
ORDER BY table_name;

-- 0. Clean up any prior C_DEMO_% test accounts so this demo script is re-runnable
BEGIN
    DELETE FROM dispute_cases
     WHERE wallet_id IN (SELECT wallet_id FROM wallets WHERE account_code LIKE 'C_DEMO_%');

    DELETE FROM fraud_alerts
     WHERE wallet_id IN (SELECT wallet_id FROM wallets WHERE account_code LIKE 'C_DEMO_%');

    DELETE FROM transactions
     WHERE sender_wallet_id IN (SELECT wallet_id FROM wallets WHERE account_code LIKE 'C_DEMO_%')
        OR dest_wallet_id   IN (SELECT wallet_id FROM wallets WHERE account_code LIKE 'C_DEMO_%');

    DELETE FROM wallets
     WHERE account_code LIKE 'C_DEMO_%';

    COMMIT;
END;
/

-- 1. Verify Schema Object Inventory (13 Tables, 6 Views, 2 Packages, 5 Triggers)
SELECT object_type, COUNT(*) AS object_count
  FROM user_objects
 WHERE object_type IN ('TABLE', 'VIEW', 'PACKAGE', 'PACKAGE BODY', 'TRIGGER')
 GROUP BY object_type
 ORDER BY object_type;

-- 2. End-to-End Live Fraud, Trigger, RBAC & Audit Demonstration
DECLARE
    v_mule_id    NUMBER;
    v_s1_id      NUMBER;
    v_s2_id      NUMBER;
    v_s3_id      NUMBER;
    v_txn_id     NUMBER;
    v_alert_id   NUMBER;
    v_dispute_id NUMBER;
    v_risk_score NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('============================================================');
    DBMS_OUTPUT.PUT_LINE('  MOMO-GUARD LIVE END-TO-END SYSTEM VERIFICATION');
    DBMS_OUTPUT.PUT_LINE('============================================================');

    -- Create demo wallets (1 suspected mule target + 3 distinct senders)
    INSERT INTO wallets (account_code, holder_name, current_balance, status)
    VALUES ('C_DEMO_MULE', 'Suspected Mule Wallet', 5000, 'ACTIVE')
    RETURNING wallet_id INTO v_mule_id;

    INSERT INTO wallets (account_code, holder_name, current_balance, status)
    VALUES ('C_DEMO_SND1', 'Sender One', 200000, 'ACTIVE')
    RETURNING wallet_id INTO v_s1_id;

    INSERT INTO wallets (account_code, holder_name, current_balance, status)
    VALUES ('C_DEMO_SND2', 'Sender Two', 200000, 'ACTIVE')
    RETURNING wallet_id INTO v_s2_id;

    INSERT INTO wallets (account_code, holder_name, current_balance, status)
    VALUES ('C_DEMO_SND3', 'Sender Three', 200000, 'ACTIVE')
    RETURNING wallet_id INTO v_s3_id;
    COMMIT;

    -- Step A: Execute 3 transfers from 3 distinct senders into C_DEMO_MULE within step_hour 800
    pkg_momo_guard_ops.proc_process_transaction(800, 'TRANSFER', 45000, v_s1_id, v_mule_id, NULL, NULL, v_txn_id);
    pkg_momo_guard_ops.proc_process_transaction(800, 'TRANSFER', 50000, v_s2_id, v_mule_id, NULL, NULL, v_txn_id);
    pkg_momo_guard_ops.proc_process_transaction(800, 'TRANSFER', 55000, v_s3_id, v_mule_id, NULL, NULL, v_txn_id);
    DBMS_OUTPUT.PUT_LINE('[1] Mule Rule Triggered: 3 distinct senders transferred to C_DEMO_MULE (Auto-Frozen).');

    -- Step B: Confirm C_DEMO_MULE is blocked from cashing out while frozen
    BEGIN
        pkg_momo_guard_ops.proc_process_transaction(800, 'CASH-OUT', 100000, v_mule_id, NULL, 1, 1, v_txn_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[2] Frozen Wallet Blocked: ' || SQLERRM);
    END;

    -- Step C: Support Agent (Eric Mugisha, ID 3) logs customer dispute
    pkg_momo_guard_ops.proc_log_dispute(
        3, v_txn_id, v_mule_id,
        'Account owner visited Kigali service desk requesting review of incoming group contributions.',
        'HIGH', v_dispute_id
    );
    DBMS_OUTPUT.PUT_LINE('[3] Support Agent Logged Dispute #' || v_dispute_id);

    -- Step D: Support Agent attempts to unfreeze wallet -> Denied by RBAC
    SELECT MAX(alert_id) INTO v_alert_id FROM fraud_alerts WHERE wallet_id = v_mule_id;
    BEGIN
        pkg_momo_guard_ops.proc_review_alert_and_wallet(3, v_alert_id, 'FALSE_POSITIVE', 'ACTIVE', 'Unauthorized attempt');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[4] RBAC Privilege Escalation Blocked: ' || SQLERRM);
    END;

    -- Step E: Fraud Officer (Alice Uwase, ID 2) resolves alert and unfreezes wallet with justification
    pkg_momo_guard_ops.proc_review_alert_and_wallet(
        2, v_alert_id, 'FALSE_POSITIVE', 'ACTIVE',
        'Verified registered savings cooperative (Ikibina) receipts; legitimate group pooling.'
    );
    v_risk_score := pkg_momo_guard_security.fn_calculate_wallet_risk_score(v_mule_id);
    DBMS_OUTPUT.PUT_LINE('[5] Fraud Officer Approved Override; Updated Wallet Risk Score = ' || v_risk_score);

    -- Step F: Verify COMPLIANCE_AUDIT_LOG cannot be altered or deleted
    BEGIN
        UPDATE compliance_audit_log SET justification = 'Tampered record' WHERE ROWNUM = 1;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[6] Audit Log Immutability Verified: ' || SQLERRM);
    END;

    DBMS_OUTPUT.PUT_LINE('============================================================');
END;
/

-- 3. Final Executive Verification Queries
SELECT * FROM vw_txn_type_risk_summary;
SELECT * FROM vw_compliance_audit_trail ORDER BY audit_id DESC FETCH FIRST 6 ROWS ONLY;

-- ============================================================================
-- STEP 5 DEMO HELPER: ETL Rejection Summary & Sample Quarantined Rows
-- (Place cursor inside each SELECT and press Ctrl+Enter during Step 5)
-- ============================================================================
SELECT rejection_reason, COUNT(*) AS rejected_count
FROM   etl_error_log
GROUP BY rejection_reason
ORDER BY rejected_count DESC;

SELECT error_id, stg_id, txn_type, amount, name_orig, rejection_reason
FROM   etl_error_log
FETCH FIRST 3 ROWS ONLY;

-- ============================================================================
-- STEP 7B DEMO HELPER: Inactive Staff Account Blocked Inside PL/SQL
-- (Highlight this BEGIN...END;/ block and click Run Script during Step 7)
-- ============================================================================
BEGIN
    pkg_momo_guard_ops.proc_toggle_staff_status(
        p_admin_id       => 1,
        p_target_user_id => 2,
        p_new_status     => 'INACTIVE',
        p_justification  => 'Suspend officer account for inactive-user security check'
    );

    BEGIN
        pkg_momo_guard_ops.proc_review_alert_and_wallet(2, 1, 'CONFIRMED_FRAUD', 'FROZEN', 'Inactive user test');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[INACTIVE USER BLOCKED] ' || SQLERRM);
    END;

    pkg_momo_guard_ops.proc_toggle_staff_status(
        p_admin_id       => 1,
        p_target_user_id => 2,
        p_new_status     => 'ACTIVE',
        p_justification  => 'Re-activate officer account after inactive-user check'
    );
END;
/

-- ============================================================================
-- STEP 8 DEMO HELPER: List All Active MoMo-Guard Triggers & Firing Events
-- (Place cursor inside this SELECT and press Ctrl+Enter during Step 8)
-- ============================================================================
SELECT trigger_name, triggering_event, table_name, status
FROM   user_triggers
WHERE  table_name IN (
       'ROLES','STAFF_USERS','VELOCITY_RULES','COMPLIANCE_AUDIT_LOG',
       'WALLETS','MERCHANTS','AGENTS','TRANSACTIONS','FRAUD_ALERTS',
       'DISPUTE_CASES','STG_PAYSIM_RAW','ETL_ERROR_LOG','FRAUD_FORECASTS'
)
ORDER BY table_name, trigger_name;

-- ============================================================================
-- STEP 9 DEMO HELPER: Audit Trail Showing Application Staff Username
-- (Place cursor inside this SELECT and press Ctrl+Enter during Step 9)
-- ============================================================================
SELECT a.action_timestamp,
       u.username        AS app_user,
       r.role_name,
       a.action_type,
       a.target_table,
       a.target_record_id,
       a.new_value,
       a.justification
FROM   compliance_audit_log a
JOIN   staff_users u ON u.user_id = a.performed_by
JOIN   roles       r ON r.role_id = u.role_id
ORDER BY a.audit_id DESC
FETCH FIRST 5 ROWS ONLY;

-- ============================================================================
-- STEP 11 DEMO HELPER: Saved Predictions Used by TRG_FORECAST_SPIKE_ALERT
-- (Place cursor inside this SELECT and press Ctrl+Enter during Step 11)
-- ============================================================================
SELECT * FROM fraud_forecasts FETCH FIRST 5 ROWS ONLY;

-- ============================================================================
-- STEP 13 (OPTION B): Clean PL/SQL Staff Interface (Uses PKG_MOMO_GUARD_UI)
-- Demonstrates ui_process_transaction & ui_inspect_wallet with zero rules in UI
-- ============================================================================
DECLARE
    v_sender_id   wallets.wallet_id%TYPE;
    v_receiver_id wallets.wallet_id%TYPE;
BEGIN
    SELECT wallet_id INTO v_sender_id   FROM wallets WHERE status = 'ACTIVE' AND current_balance > 1000 AND ROWNUM = 1;
    SELECT wallet_id INTO v_receiver_id FROM wallets WHERE status = 'ACTIVE' AND wallet_id <> v_sender_id AND ROWNUM = 1;

    -- 1. Attempt an oversized transfer via Option B UI (blocked cleanly by DB rule)
    BEGIN
        pkg_momo_guard_ui.ui_process_transaction(
            p_step_hour        => 500,
            p_txn_type         => 'TRANSFER',
            p_amount           => 999999999,
            p_sender_wallet_id => v_sender_id,
            p_dest_wallet_id   => v_receiver_id
        );
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[BLOCKED BY DATABASE RULE] ' || SQLERRM);
    END;

    -- 2. Submit a valid small transfer via Option B UI (succeeds cleanly)
    pkg_momo_guard_ui.ui_process_transaction(
        p_step_hour        => 500,
        p_txn_type         => 'TRANSFER',
        p_amount           => 500,
        p_sender_wallet_id => v_sender_id,
        p_dest_wallet_id   => v_receiver_id
    );

    -- 3. Inspect the sender wallet via Option B UI
    pkg_momo_guard_ui.ui_inspect_wallet(
        p_staff_user_id => 1,
        p_wallet_id     => v_sender_id
    );
END;
/

-- ============================================================================
-- STEP 14 DEMO HELPER: Live Rule Threshold Change (Without Touching Triggers)
-- Uses PROC_UPDATE_RULE_THRESHOLD as SYS_ADMIN (guy.admin, user_id = 1)
-- ============================================================================
DECLARE
    v_sender_id   wallets.wallet_id%TYPE;
    v_receiver_id wallets.wallet_id%TYPE;
    v_bal         wallets.current_balance%TYPE;
    v_small_amt   NUMBER;
    v_drain_amt   NUMBER;
BEGIN
    -- Pick two active wallets (ensure sender has >= 250,000 RWF for drain math)
    SELECT wallet_id, current_balance
    INTO   v_sender_id, v_bal
    FROM   wallets
    WHERE  status = 'ACTIVE' AND ROWNUM = 1;

    IF v_bal < 250000 THEN
        UPDATE wallets SET current_balance = 250000 WHERE wallet_id = v_sender_id;
        v_bal := 250000;
    END IF;

    SELECT wallet_id INTO v_receiver_id
    FROM   wallets
    WHERE  status = 'ACTIVE' AND wallet_id <> v_sender_id AND ROWNUM = 1;

    -- 1. Tighten DRAIN_90_PCT threshold live from 0.90 (90%) down to 0.70 (70%)
    pkg_momo_guard_ops.proc_update_rule_threshold(
        p_admin_id      => 1,
        p_rule_code     => 'DRAIN_90_PCT',
        p_new_threshold => 0.70,
        p_new_secondary => 100000,
        p_is_active     => 'Y',
        p_justification => 'Live defense demo: tighten drain limit from 90% to 70%'
    );
    DBMS_OUTPUT.PUT_LINE('[RULE UPDATED] DRAIN_90_PCT tightened from 0.90 -> 0.70');

    -- 2. Test 20% transfer (below tightened 70% threshold -> passes cleanly)
    v_small_amt := ROUND(v_bal * 0.20, 2);
    pkg_momo_guard_ui.ui_process_transaction(
        p_step_hour        => 501,
        p_txn_type         => 'TRANSFER',
        p_amount           => v_small_amt,
        p_sender_wallet_id => v_sender_id,
        p_dest_wallet_id   => v_receiver_id
    );

    -- 3. Test 80% drain of remaining balance (would pass at 90%, now caught at 70%)
    v_drain_amt := ROUND((v_bal - v_small_amt) * 0.80, 2);
    pkg_momo_guard_ui.ui_process_transaction(
        p_step_hour        => 501,
        p_txn_type         => 'TRANSFER',
        p_amount           => v_drain_amt,
        p_sender_wallet_id => v_sender_id,
        p_dest_wallet_id   => v_receiver_id
    );

    -- 4. Restore default 0.90 threshold so baseline remains intact
    pkg_momo_guard_ops.proc_update_rule_threshold(
        p_admin_id      => 1,
        p_rule_code     => 'DRAIN_90_PCT',
        p_new_threshold => 0.90,
        p_new_secondary => 100000,
        p_is_active     => 'Y',
        p_justification => 'Restore default 90% drain threshold after demo test'
    );
    DBMS_OUTPUT.PUT_LINE('[RULE RESTORED] DRAIN_90_PCT reset to 0.90');
END;
/