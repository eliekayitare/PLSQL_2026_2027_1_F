-- ============================================================================
-- PROJECT: MoMo-Guard - Real-Time Mobile Money Fraud & Anomaly Detection System
-- FILE:    05_analytics_views.sql
-- AUTHOR:  Guy Nkubana (ID: 29056)
-- DESC:    Analytical Views with Window Functions & Read-Only Semantic Layer
--          for ML Forecasting and AI Assistant Queries
-- ============================================================================

SET SERVEROUTPUT ON;
SET DEFINE OFF;

-- 1. HOURLY FRAUD TRENDS (Window Functions: LAG, Moving Average, Running Total)
CREATE OR REPLACE VIEW vw_hourly_fraud_trends AS
WITH hourly_base AS (
    SELECT
        step_hour,
        COUNT(*) AS total_txns,
        SUM(amount) AS total_volume,
        SUM(is_fraud_actual) AS fraud_txns,
        SUM(CASE WHEN is_fraud_actual = 1 THEN amount ELSE 0 END) AS fraud_volume,
        SUM(is_flagged_system) AS system_flagged_txns
    FROM transactions
    GROUP BY step_hour
)
SELECT
    step_hour,
    total_txns,
    ROUND(total_volume, 2) AS total_volume,
    fraud_txns,
    ROUND(fraud_volume, 2) AS fraud_volume,
    system_flagged_txns,
    ROUND((fraud_txns / NULLIF(total_txns, 0)) * 100, 2) AS fraud_rate_pct,
    -- Hour-over-hour change in fraud count
    fraud_txns - NVL(LAG(fraud_txns, 1) OVER (ORDER BY step_hour), 0) AS fraud_delta_prev_hr,
    -- 3-hour rolling moving average of fraud transactions
    ROUND(
        AVG(fraud_txns) OVER (
            ORDER BY step_hour
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ), 2
    ) AS fraud_3hr_moving_avg,
    -- Cumulative fraud financial loss over time
    ROUND(
        SUM(fraud_volume) OVER (
            ORDER BY step_hour
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ), 2
    ) AS cumulative_fraud_loss
FROM hourly_base;

-- 2. TRANSACTION TYPE RISK SUMMARY (Window Functions: RANK, RATIO_TO_REPORT)
CREATE OR REPLACE VIEW vw_txn_type_risk_summary AS
SELECT
    txn_type,
    COUNT(*) AS total_txns,
    ROUND(SUM(amount), 2) AS total_amount,
    SUM(is_fraud_actual) AS confirmed_fraud_txns,
    ROUND(SUM(CASE WHEN is_fraud_actual = 1 THEN amount ELSE 0 END), 2) AS confirmed_fraud_amount,
    ROUND((SUM(is_fraud_actual) / NULLIF(COUNT(*), 0)) * 100, 3) AS fraud_rate_pct,
    ROUND(
        RATIO_TO_REPORT(SUM(CASE WHEN is_fraud_actual = 1 THEN amount ELSE 0 END)) OVER () * 100,
        2
    ) AS pct_of_total_fraud_loss,
    RANK() OVER (
        ORDER BY SUM(CASE WHEN is_fraud_actual = 1 THEN amount ELSE 0 END) DESC
    ) AS fraud_loss_rank
FROM transactions
GROUP BY txn_type;

-- 3. HIGH-RISK & FLAGGED WALLETS (Window Function: DENSE_RANK + PL/SQL Risk Score)
CREATE OR REPLACE VIEW vw_high_risk_wallets AS
WITH suspect_wallets AS (
    SELECT
        w.wallet_id,
        w.account_code,
        w.holder_name,
        w.current_balance,
        w.status AS wallet_status,
        w.freeze_reason,
        (SELECT COUNT(*) FROM fraud_alerts fa WHERE fa.wallet_id = w.wallet_id) AS total_alerts,
        (SELECT COUNT(*) FROM fraud_alerts fa WHERE fa.wallet_id = w.wallet_id AND fa.alert_status = 'OPEN') AS open_alerts,
        (SELECT NVL(SUM(t.amount), 0) FROM transactions t WHERE t.sender_wallet_id = w.wallet_id) AS total_outflow,
        (SELECT COUNT(DISTINCT t.sender_wallet_id) FROM transactions t WHERE t.dest_wallet_id = w.wallet_id) AS distinct_incoming_senders,
        pkg_momo_guard_security.fn_calculate_wallet_risk_score(w.wallet_id) AS dynamic_risk_score
    FROM wallets w
    WHERE w.status <> 'ACTIVE'
       OR EXISTS (SELECT 1 FROM fraud_alerts fa WHERE fa.wallet_id = w.wallet_id)
       OR EXISTS (SELECT 1 FROM transactions t WHERE t.sender_wallet_id = w.wallet_id AND t.is_fraud_actual = 1)
)
SELECT
    DENSE_RANK() OVER (ORDER BY dynamic_risk_score DESC, total_outflow DESC) AS risk_rank,
    wallet_id,
    account_code,
    holder_name,
    wallet_status,
    ROUND(current_balance, 2) AS current_balance,
    ROUND(total_outflow, 2) AS total_outflow,
    distinct_incoming_senders,
    total_alerts,
    open_alerts,
    dynamic_risk_score,
    freeze_reason
FROM suspect_wallets;

-- 4. AGENT CASH-OUT & FRAUD EXPOSURE ANALYTICS (Partitioned Window RANK)
CREATE OR REPLACE VIEW vw_agent_cashout_analytics AS
SELECT
    a.agent_id,
    a.agent_code,
    a.agent_name,
    a.district,
    a.status AS agent_status,
    a.daily_cashout_limit,
    COUNT(t.txn_id) AS total_cashout_txns,
    ROUND(NVL(SUM(t.amount), 0), 2) AS total_cashout_volume,
    SUM(NVL(t.is_fraud_actual, 0)) AS fraud_cashout_txns,
    ROUND(NVL(SUM(CASE WHEN t.is_fraud_actual = 1 THEN t.amount ELSE 0 END), 0), 2) AS fraud_cashout_volume,
    RANK() OVER (
        PARTITION BY a.district
        ORDER BY NVL(SUM(t.amount), 0) DESC
    ) AS district_volume_rank
FROM agents a
LEFT JOIN transactions t
    ON t.agent_id = a.agent_id
   AND t.txn_type = 'CASH-OUT'
GROUP BY
    a.agent_id, a.agent_code, a.agent_name,
    a.district, a.status, a.daily_cashout_limit;

-- 5. COMPLIANCE & GOVERNANCE AUDIT TRAIL (Human-Readable Semantic View)
CREATE OR REPLACE VIEW vw_compliance_audit_trail AS
SELECT
    c.audit_id,
    c.action_timestamp,
    c.action_type,
    c.target_table,
    c.target_record_id,
    c.old_value,
    c.new_value,
    c.justification,
    s.user_id AS staff_user_id,
    s.username AS staff_username,
    s.full_name AS staff_full_name,
    r.role_name AS staff_role
FROM compliance_audit_log c
JOIN staff_users s ON s.user_id = c.performed_by
JOIN roles r ON r.role_id = s.role_id;

-- 6. DISPUTE OPERATIONS BOARD (Support & Fraud Investigation Queue)
CREATE OR REPLACE VIEW vw_dispute_operations_board AS
SELECT
    d.dispute_id,
    d.priority,
    d.dispute_status,
    d.created_at AS logged_at,
    w.account_code AS wallet_account,
    w.holder_name AS customer_name,
    w.status AS wallet_status,
    t.txn_id,
    t.txn_type,
    t.amount AS disputed_amount,
    t.txn_status,
    s.full_name AS logged_by_staff,
    d.customer_statement
FROM dispute_cases d
JOIN wallets w ON w.wallet_id = d.wallet_id
JOIN transactions t ON t.txn_id = d.txn_id
JOIN staff_users s ON s.user_id = d.logged_by;