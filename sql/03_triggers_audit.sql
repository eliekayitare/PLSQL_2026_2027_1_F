-- ============================================================================
-- PROJECT: MoMo-Guard - Real-Time Mobile Money Fraud & Anomaly Detection System
-- FILE:    03_triggers_audit.sql
-- AUTHOR:  Guy Nkubana (ID: 29056)
-- DESC:    Compound Fraud Detection Trigger, Forecast Alert Trigger, and
--          Immutable Compliance Audit Logging
-- ============================================================================

SET SERVEROUTPUT ON;
SET DEFINE OFF;

-- 1. Lightweight context package to pass active staff user & reason to triggers
CREATE OR REPLACE PACKAGE pkg_audit_ctx AS
    g_staff_user_id NUMBER := 1; -- Defaults to SYS_ADMIN (guy.admin)
    g_justification VARCHAR2(300) := NULL;

    PROCEDURE set_context(p_user_id IN NUMBER, p_reason IN VARCHAR2);
    PROCEDURE clear_context;
END pkg_audit_ctx;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit_ctx AS
    PROCEDURE set_context(p_user_id IN NUMBER, p_reason IN VARCHAR2) IS
    BEGIN
        g_staff_user_id := NVL(p_user_id, 1);
        g_justification := p_reason;
    END set_context;

    PROCEDURE clear_context IS
    BEGIN
        g_staff_user_id := 1;
        g_justification := NULL;
    END clear_context;
END pkg_audit_ctx;
/

-- 2. Compound Trigger on TRANSACTIONS: Blocks frozen wallets/agent overflows
--    and evaluates Drain, Cash-Out Velocity, and Mule Account rules safely
CREATE OR REPLACE TRIGGER trg_txn_guard_compound
FOR INSERT ON transactions
COMPOUND TRIGGER

    TYPE t_txn_rec IS RECORD (
        txn_id           transactions.txn_id%TYPE,
        step_hour        transactions.step_hour%TYPE,
        txn_type         transactions.txn_type%TYPE,
        amount           transactions.amount%TYPE,
        sender_wallet_id transactions.sender_wallet_id%TYPE,
        old_balance_orig transactions.old_balance_orig%TYPE,
        dest_wallet_id   transactions.dest_wallet_id%TYPE
    );

    TYPE t_txn_tab IS TABLE OF t_txn_rec INDEX BY PLS_INTEGER;
    g_txns t_txn_tab;

    BEFORE EACH ROW IS
        v_wallet_status wallets.status%TYPE;
        v_agent_status  agents.status%TYPE;
        v_agent_limit   agents.daily_cashout_limit%TYPE;
    BEGIN
        -- Block transactions from FROZEN or SUSPENDED sender wallets
        SELECT status INTO v_wallet_status
        FROM wallets
        WHERE wallet_id = :NEW.sender_wallet_id;

        IF v_wallet_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(
                -20001,
                'Transaction Blocked: Sender wallet (ID ' || :NEW.sender_wallet_id ||
                ') is currently ' || v_wallet_status || '.'
            );
        END IF;

        -- Enforce Agent status and cash-out limit on CASH-OUT transactions
        IF :NEW.txn_type = 'CASH-OUT' AND :NEW.agent_id IS NOT NULL THEN
            SELECT status, daily_cashout_limit
            INTO v_agent_status, v_agent_limit
            FROM agents
            WHERE agent_id = :NEW.agent_id;

            IF v_agent_status <> 'ACTIVE' THEN
                RAISE_APPLICATION_ERROR(
                    -20002,
                    'Transaction Blocked: Agent (ID ' || :NEW.agent_id || ') is SUSPENDED.'
                );
            ELSIF :NEW.amount > v_agent_limit THEN
                RAISE_APPLICATION_ERROR(
                    -20003,
                    'Transaction Blocked: Cash-out amount (' || :NEW.amount ||
                    ') exceeds agent limit (' || v_agent_limit || ').'
                );
            END IF;
        END IF;
    END BEFORE EACH ROW;

    AFTER EACH ROW IS
        v_idx PLS_INTEGER := g_txns.COUNT + 1;
    BEGIN
        g_txns(v_idx).txn_id           := :NEW.txn_id;
        g_txns(v_idx).step_hour        := :NEW.step_hour;
        g_txns(v_idx).txn_type         := :NEW.txn_type;
        g_txns(v_idx).amount           := :NEW.amount;
        g_txns(v_idx).sender_wallet_id := :NEW.sender_wallet_id;
        g_txns(v_idx).old_balance_orig := :NEW.old_balance_orig;
        g_txns(v_idx).dest_wallet_id   := :NEW.dest_wallet_id;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_drain_pct      NUMBER := 0.90;
        v_drain_min_amt  NUMBER := 100000;
        v_drain_active   CHAR(1) := 'Y';

        v_cash_max_cnt   NUMBER := 3;
        v_cash_win_hrs   NUMBER := 2;
        v_cash_active    CHAR(1) := 'Y';

        v_mule_min_snd   NUMBER := 3;
        v_mule_win_hrs   NUMBER := 1;
        v_mule_active    CHAR(1) := 'Y';

        v_cashout_cnt    NUMBER;
        v_distinct_snd   NUMBER;
        v_flagged        BOOLEAN;
    BEGIN
        -- Load live configurable thresholds from VELOCITY_RULES
        FOR r IN (
            SELECT rule_code, threshold_value, secondary_value, window_minutes, is_active
            FROM velocity_rules
        ) LOOP
            IF r.rule_code = 'DRAIN_90_PCT' THEN
                v_drain_pct     := r.threshold_value;
                v_drain_min_amt := NVL(r.secondary_value, 100000);
                v_drain_active  := r.is_active;
            ELSIF r.rule_code = 'CASHOUT_VELOCITY' THEN
                v_cash_max_cnt  := r.threshold_value;
                v_cash_win_hrs  := GREATEST(1, ROUND(r.window_minutes / 60));
                v_cash_active   := r.is_active;
            ELSIF r.rule_code = 'MULE_ACCOUNT' THEN
                v_mule_min_snd  := r.threshold_value;
                v_mule_win_hrs  := GREATEST(1, ROUND(r.window_minutes / 60));
                v_mule_active   := r.is_active;
            END IF;
        END LOOP;

        FOR i IN 1 .. g_txns.COUNT LOOP
            v_flagged := FALSE;

            -- RULE 1: 90%+ Balance Drain above minimum threshold
            IF v_drain_active = 'Y'
               AND g_txns(i).txn_type IN ('TRANSFER', 'CASH-OUT')
               AND g_txns(i).old_balance_orig > 0
               AND g_txns(i).amount >= v_drain_min_amt
               AND (g_txns(i).amount / g_txns(i).old_balance_orig) >= v_drain_pct THEN

                INSERT INTO fraud_alerts (txn_id, wallet_id, alert_type, risk_score, alert_status)
                VALUES (g_txns(i).txn_id, g_txns(i).sender_wallet_id, 'DRAIN_90_PCT', 95.00, 'OPEN');

                pkg_audit_ctx.set_context(1, 'Automated freeze: 90%+ balance drain detected on TXN #' || g_txns(i).txn_id);
                UPDATE wallets
                   SET status        = 'FROZEN',
                       freeze_reason = 'Auto-Frozen: 90%+ balance drain (' || g_txns(i).amount || ')',
                       frozen_at     = SYSTIMESTAMP
                 WHERE wallet_id     = g_txns(i).sender_wallet_id
                   AND status        = 'ACTIVE';
                pkg_audit_ctx.clear_context;

                v_flagged := TRUE;
            END IF;

            -- RULE 2: Cash-Out Velocity (> 3 Cash-Outs in 2-hour window)
            IF v_cash_active = 'Y' AND g_txns(i).txn_type = 'CASH-OUT' THEN
                SELECT COUNT(*)
                INTO v_cashout_cnt
                FROM transactions
                WHERE sender_wallet_id = g_txns(i).sender_wallet_id
                  AND txn_type         = 'CASH-OUT'
                  AND step_hour BETWEEN (g_txns(i).step_hour - v_cash_win_hrs + 1) AND g_txns(i).step_hour;

                IF v_cashout_cnt > v_cash_max_cnt THEN
                    INSERT INTO fraud_alerts (txn_id, wallet_id, alert_type, risk_score, alert_status)
                    VALUES (g_txns(i).txn_id, g_txns(i).sender_wallet_id, 'CASHOUT_VELOCITY', 85.00, 'OPEN');

                    v_flagged := TRUE;
                END IF;
            END IF;

            -- RULE 3: Mule Account (3+ distinct senders into one wallet within 1 hour)
            IF v_mule_active = 'Y'
               AND g_txns(i).dest_wallet_id IS NOT NULL
               AND g_txns(i).txn_type IN ('TRANSFER', 'CASH-IN') THEN

                SELECT COUNT(DISTINCT sender_wallet_id)
                INTO v_distinct_snd
                FROM transactions
                WHERE dest_wallet_id = g_txns(i).dest_wallet_id
                  AND step_hour BETWEEN (g_txns(i).step_hour - v_mule_win_hrs + 1) AND g_txns(i).step_hour;

                IF v_distinct_snd >= v_mule_min_snd THEN
                    INSERT INTO fraud_alerts (txn_id, wallet_id, alert_type, risk_score, alert_status)
                    VALUES (g_txns(i).txn_id, g_txns(i).dest_wallet_id, 'MULE_ACCOUNT', 92.50, 'OPEN');

                    pkg_audit_ctx.set_context(1, 'Automated freeze: Suspected mule wallet (' || v_distinct_snd || ' distinct senders)');
                    UPDATE wallets
                       SET status        = 'FROZEN',
                           freeze_reason = 'Auto-Frozen: Mule account velocity (' || v_distinct_snd || ' senders/hr)',
                           frozen_at     = SYSTIMESTAMP
                     WHERE wallet_id     = g_txns(i).dest_wallet_id
                       AND status        = 'ACTIVE';
                    pkg_audit_ctx.clear_context;

                    v_flagged := TRUE;
                END IF;
            END IF;

            -- Mark transaction as FLAGGED if any fraud rule fired
            IF v_flagged THEN
                UPDATE transactions
                   SET is_flagged_system = 1,
                       txn_status        = 'FLAGGED'
                 WHERE txn_id            = g_txns(i).txn_id;
            END IF;
        END LOOP;

        g_txns.DELETE;
    END AFTER STATEMENT;
END trg_txn_guard_compound;
/

-- 3. Audit Trigger on WALLETS: Logs every status change (ACTIVE <-> FROZEN/SUSPENDED)
CREATE OR REPLACE TRIGGER trg_wallet_status_audit
AFTER UPDATE OF status ON wallets
FOR EACH ROW
WHEN (OLD.status <> NEW.status)
BEGIN
    INSERT INTO compliance_audit_log (
        action_type, target_table, target_record_id,
        performed_by, old_value, new_value, justification
    ) VALUES (
        'WALLET_STATUS_CHANGE',
        'WALLETS',
        TO_CHAR(:NEW.wallet_id),
        NVL(pkg_audit_ctx.g_staff_user_id, 1),
        :OLD.status,
        :NEW.status,
        NVL(pkg_audit_ctx.g_justification, NVL(:NEW.freeze_reason, 'Direct wallet status update'))
    );
END trg_wallet_status_audit;
/

-- 4. Audit Trigger on VELOCITY_RULES: Logs threshold or status changes
CREATE OR REPLACE TRIGGER trg_velocity_rule_audit
AFTER UPDATE ON velocity_rules
FOR EACH ROW
BEGIN
    INSERT INTO compliance_audit_log (
        action_type, target_table, target_record_id,
        performed_by, old_value, new_value, justification
    ) VALUES (
        'RULE_THRESHOLD_UPDATE',
        'VELOCITY_RULES',
        :NEW.rule_code,
        NVL(:NEW.updated_by, NVL(pkg_audit_ctx.g_staff_user_id, 1)),
        'thresh=' || :OLD.threshold_value || ', active=' || :OLD.is_active,
        'thresh=' || :NEW.threshold_value || ', active=' || :NEW.is_active,
        NVL(pkg_audit_ctx.g_justification, 'Updated fraud detection threshold')
    );
END trg_velocity_rule_audit;
/

-- 5. Early-Warning Trigger on FRAUD_FORECASTS: Creates alert on predicted spike
CREATE OR REPLACE TRIGGER trg_forecast_spike_alert
AFTER INSERT ON fraud_forecasts
FOR EACH ROW
DECLARE
    v_spike_threshold NUMBER := 15;
    v_ref_wallet_id   NUMBER;
BEGIN
    SELECT threshold_value INTO v_spike_threshold
    FROM velocity_rules
    WHERE rule_code = 'FORECAST_SPIKE';

    IF :NEW.predicted_fraud_count >= v_spike_threshold
       OR :NEW.warning_level IN ('ELEVATED', 'CRITICAL') THEN

        SELECT MIN(wallet_id) INTO v_ref_wallet_id FROM wallets;

        IF v_ref_wallet_id IS NOT NULL THEN
            INSERT INTO fraud_alerts (
                txn_id, wallet_id, alert_type, risk_score, alert_status, resolution_note
            ) VALUES (
                NULL,
                v_ref_wallet_id,
                'FORECAST_SPIKE',
                LEAST(99.00, 70 + :NEW.predicted_fraud_count),
                'OPEN',
                'ML Forecast Spike at step ' || :NEW.forecast_step_hour ||
                ': predicted ' || :NEW.predicted_fraud_count || ' fraud txns (' || :NEW.model_name || ')'
            );
        END IF;
    END IF;
END trg_forecast_spike_alert;
/

-- 6. Immutability Trigger on COMPLIANCE_AUDIT_LOG: Prevents tampering/deletion
CREATE OR REPLACE TRIGGER trg_immutable_audit_log
BEFORE UPDATE OR DELETE ON compliance_audit_log
FOR EACH ROW
BEGIN
    RAISE_APPLICATION_ERROR(
        -20099,
        'Security Violation: COMPLIANCE_AUDIT_LOG is strictly immutable; updates and deletes are prohibited.'
    );
END trg_immutable_audit_log;
/