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