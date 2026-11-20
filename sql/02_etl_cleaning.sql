-- ============================================================================
-- PROJECT: MoMo-Guard - Real-Time Mobile Money Fraud & Anomaly Detection System
-- FILE:    02_etl_cleaning.sql
-- AUTHOR:  Guy Nkubana (ID: 29056)
-- DESC:    PL/SQL ETL Cleaning & Normalization using BULK COLLECT and FORALL
-- ============================================================================

SET SERVEROUTPUT ON;
SET DEFINE OFF;

DECLARE
    -- Batch size for memory-efficient BULK COLLECT processing
    c_batch_limit CONSTANT PLS_INTEGER := 10000;

    -- Cursor over staging rows with window-function duplicate detection
    CURSOR cur_staging IS
        SELECT
            stg_id,
            step_val,
            REPLACE(UPPER(TRIM(txn_type)), '_', '-') AS clean_type,
            amount,
            TRIM(name_orig) AS clean_orig,
            oldbalance_orig,
            newbalance_orig,
            TRIM(name_dest) AS clean_dest,
            oldbalance_dest,
            newbalance_dest,
            NVL(is_fraud, 0) AS is_fraud,
            NVL(is_flagged_fraud, 0) AS is_flagged_fraud,
            ROW_NUMBER() OVER (
                PARTITION BY step_val, UPPER(TRIM(txn_type)), amount,
                             TRIM(name_orig), TRIM(name_dest),
                             oldbalance_orig, newbalance_orig
                ORDER BY stg_id
            ) AS dup_rank
        FROM stg_paysim_raw;

    -- Collection types for staging validation
    TYPE t_num_tab  IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    TYPE t_str_tab  IS TABLE OF VARCHAR2(250) INDEX BY PLS_INTEGER;

    v_stg_id        t_num_tab;
    v_step          t_num_tab;
    v_type          t_str_tab;
    v_amount        t_num_tab;
    v_orig          t_str_tab;
    v_old_orig      t_num_tab;
    v_new_orig      t_num_tab;
    v_dest          t_str_tab;
    v_old_dest      t_num_tab;
    v_new_dest      t_num_tab;
    v_fraud         t_num_tab;
    v_flagged       t_num_tab;
    v_dup_rank      t_num_tab;

    -- Collections for rejected rows (FORALL insert into ETL_ERROR_LOG)
    e_stg_id        t_num_tab;
    e_step          t_num_tab;
    e_type          t_str_tab;
    e_amount        t_num_tab;
    e_orig          t_str_tab;
    e_dest          t_str_tab;
    e_reason        t_str_tab;

    -- Collections for status updates
    u_valid_ids     t_num_tab;
    u_reject_ids    t_num_tab;

    v_reason        VARCHAR2(250);
    v_err_idx       PLS_INTEGER;
    v_val_idx       PLS_INTEGER;
    v_total_staged  NUMBER := 0;
    v_total_valid   NUMBER := 0;
    v_total_reject  NUMBER := 0;

    -- Cursor for loading clean, normalized rows into TRANSACTIONS
    CURSOR cur_clean_txns IS
        SELECT
            s.stg_id,
            s.step_val,
            REPLACE(UPPER(TRIM(s.txn_type)), '_', '-') AS clean_type,
            s.amount,
            w_orig.wallet_id AS sender_wallet_id,
            s.oldbalance_orig,
            s.newbalance_orig,
            w_dest.wallet_id AS dest_wallet_id,
            m_dest.merchant_id AS dest_merchant_id,
            CASE
                WHEN REPLACE(UPPER(TRIM(s.txn_type)), '_', '-') = 'CASH-OUT'
                THEN MOD(s.stg_id, 3) + 1
                ELSE NULL
            END AS agent_id,
            NVL(s.oldbalance_dest, 0) AS old_balance_dest,
            NVL(s.newbalance_dest, 0) AS new_balance_dest,
            NVL(s.is_fraud, 0) AS is_fraud_actual,
            NVL(s.is_flagged_fraud, 0) AS is_flagged_system,
            CASE
                WHEN NVL(s.is_flagged_fraud, 0) = 1 THEN 'FLAGGED'
                ELSE 'COMPLETED'
            END AS txn_status
        FROM stg_paysim_raw s
        JOIN wallets w_orig
            ON w_orig.account_code = TRIM(s.name_orig)
        LEFT JOIN wallets w_dest
            ON w_dest.account_code = TRIM(s.name_dest)
           AND SUBSTR(TRIM(s.name_dest), 1, 1) = 'C'
        LEFT JOIN merchants m_dest
            ON m_dest.merchant_code = TRIM(s.name_dest)
           AND SUBSTR(TRIM(s.name_dest), 1, 1) = 'M'
        WHERE s.load_status = 'VALIDATED';

    t_stg_id        t_num_tab;
    t_step          t_num_tab;
    t_type          t_str_tab;
    t_amount        t_num_tab;
    t_sender_id     t_num_tab;
    t_old_orig      t_num_tab;
    t_new_orig      t_num_tab;
    t_dest_w_id     t_num_tab;
    t_dest_m_id     t_num_tab;
    t_agent_id      t_num_tab;
    t_old_dest      t_num_tab;
    t_new_dest      t_num_tab;
    t_fraud         t_num_tab;
    t_flagged       t_num_tab;
    t_status        t_str_tab;

    v_loaded_txns   NUMBER := 0;
    v_wallet_cnt    NUMBER := 0;
    v_merchant_cnt  NUMBER := 0;

BEGIN
    DBMS_OUTPUT.PUT_LINE('============================================================');
    DBMS_OUTPUT.PUT_LINE('  MOMO-GUARD ETL PIPELINE: CLEANING & NORMALIZATION STARTED ');
    DBMS_OUTPUT.PUT_LINE('============================================================');

    -- 0. Reset target tables so ETL script is safely re-runnable
    DELETE FROM fraud_alerts;
    DELETE FROM dispute_cases;
    DELETE FROM transactions;
    DELETE FROM wallets;
    DELETE FROM merchants;
    DELETE FROM etl_error_log;
    UPDATE stg_paysim_raw SET load_status = 'PENDING';
    COMMIT;

    -- 1. Validate staging rows in batches via BULK COLLECT & FORALL
    OPEN cur_staging;
    LOOP
        FETCH cur_staging BULK COLLECT INTO
            v_stg_id, v_step, v_type, v_amount, v_orig,
            v_old_orig, v_new_orig, v_dest, v_old_dest, v_new_dest,
            v_fraud, v_flagged, v_dup_rank
        LIMIT c_batch_limit;

        EXIT WHEN v_stg_id.COUNT = 0;

        e_stg_id.DELETE; e_step.DELETE; e_type.DELETE; e_amount.DELETE;
        e_orig.DELETE;   e_dest.DELETE; e_reason.DELETE;
        u_valid_ids.DELETE; u_reject_ids.DELETE;

        v_err_idx := 0;
        v_val_idx := 0;

        FOR i IN 1 .. v_stg_id.COUNT LOOP
            v_total_staged := v_total_staged + 1;
            v_reason := NULL;

            -- Data Quality Check 1: Duplicate record
            IF v_dup_rank(i) > 1 THEN
                v_reason := 'Duplicate transaction record in staging batch';

            -- Data Quality Check 2: Zero or negative amount
            ELSIF v_amount(i) IS NULL OR v_amount(i) <= 0 THEN
                v_reason := 'Invalid transaction amount (must be greater than 0)';

            -- Data Quality Check 3: Invalid transaction type
            ELSIF v_type(i) NOT IN ('CASH-IN', 'CASH-OUT', 'DEBIT', 'PAYMENT', 'TRANSFER') THEN
                v_reason := 'Unsupported transaction type: ' || NVL(v_type(i), 'NULL');

            -- Data Quality Check 4: Negative balances
            ELSIF NVL(v_old_orig(i), -1) < 0 OR NVL(v_new_orig(i), -1) < 0
               OR NVL(v_old_dest(i), -1) < 0 OR NVL(v_new_dest(i), -1) < 0 THEN
                v_reason := 'Negative account balance detected';

            -- Data Quality Check 5: Malformed sender or recipient prefix
            ELSIF v_orig(i) IS NULL OR v_dest(i) IS NULL
               OR SUBSTR(v_orig(i), 1, 1) <> 'C'
               OR SUBSTR(v_dest(i), 1, 1) NOT IN ('C', 'M') THEN
                v_reason := 'Malformed sender or recipient account identifier';
            END IF;

            IF v_reason IS NOT NULL THEN
                v_err_idx := v_err_idx + 1;
                e_stg_id(v_err_idx) := v_stg_id(i);
                e_step(v_err_idx)   := v_step(i);
                e_type(v_err_idx)   := v_type(i);
                e_amount(v_err_idx) := v_amount(i);
                e_orig(v_err_idx)   := v_orig(i);
                e_dest(v_err_idx)   := v_dest(i);
                e_reason(v_err_idx) := v_reason;

                u_reject_ids(v_err_idx) := v_stg_id(i);
                v_total_reject := v_total_reject + 1;
            ELSE
                v_val_idx := v_val_idx + 1;
                u_valid_ids(v_val_idx) := v_stg_id(i);
                v_total_valid := v_total_valid + 1;
            END IF;
        END LOOP;

        -- Bulk insert rejected rows into ETL_ERROR_LOG using FORALL
        IF e_stg_id.COUNT > 0 THEN
            FORALL j IN 1 .. e_stg_id.COUNT
                INSERT INTO etl_error_log (
                    stg_id, step_val, txn_type, amount, name_orig, name_dest, rejection_reason
                ) VALUES (
                    e_stg_id(j), e_step(j), e_type(j), e_amount(j), e_orig(j), e_dest(j), e_reason(j)
                );

            FORALL j IN 1 .. u_reject_ids.COUNT
                UPDATE stg_paysim_raw
                   SET load_status = 'REJECTED'
                 WHERE stg_id = u_reject_ids(j);
        END IF;

        -- Bulk mark valid staging rows using FORALL
        IF u_valid_ids.COUNT > 0 THEN
            FORALL k IN 1 .. u_valid_ids.COUNT
                UPDATE stg_paysim_raw
                   SET load_status = 'VALIDATED'
                 WHERE stg_id = u_valid_ids(k);
        END IF;

        COMMIT;
    END LOOP;
    CLOSE cur_staging;

    -- 2. Populate normalized WALLETS table (all unique 'C...' accounts)
    INSERT INTO wallets (account_code, holder_name, current_balance, status)
    SELECT
        acct_code,
        'Customer ' || SUBSTR(acct_code, 2, 8),
        MAX(latest_bal),
        'ACTIVE'
    FROM (
        SELECT TRIM(name_orig) AS acct_code, newbalance_orig AS latest_bal
          FROM stg_paysim_raw
         WHERE load_status = 'VALIDATED'
        UNION ALL
        SELECT TRIM(name_dest) AS acct_code, newbalance_dest AS latest_bal
          FROM stg_paysim_raw
         WHERE load_status = 'VALIDATED'
           AND SUBSTR(TRIM(name_dest), 1, 1) = 'C'
    )
    GROUP BY acct_code;

    v_wallet_cnt := SQL%ROWCOUNT;
    COMMIT;

    -- 3. Populate normalized MERCHANTS table (all unique 'M...' zero-balance accounts)
    INSERT INTO merchants (merchant_code, business_name, category, is_verified)
    SELECT DISTINCT
        TRIM(name_dest),
        'Merchant ' || SUBSTR(TRIM(name_dest), 2, 8),
        'RETAIL',
        'Y'
    FROM stg_paysim_raw
    WHERE load_status = 'VALIDATED'
      AND SUBSTR(TRIM(name_dest), 1, 1) = 'M';

    v_merchant_cnt := SQL%ROWCOUNT;
    COMMIT;

    -- 4. Bulk load normalized rows into TRANSACTIONS via BULK COLLECT & FORALL
    OPEN cur_clean_txns;
    LOOP
        FETCH cur_clean_txns BULK COLLECT INTO
            t_stg_id, t_step, t_type, t_amount, t_sender_id,
            t_old_orig, t_new_orig, t_dest_w_id, t_dest_m_id, t_agent_id,
            t_old_dest, t_new_dest, t_fraud, t_flagged, t_status
        LIMIT c_batch_limit;

        EXIT WHEN t_stg_id.COUNT = 0;

        FORALL m IN 1 .. t_stg_id.COUNT
            INSERT INTO transactions (
                step_hour, txn_type, amount, sender_wallet_id,
                old_balance_orig, new_balance_orig,
                dest_wallet_id, dest_merchant_id, agent_id,
                old_balance_dest, new_balance_dest,
                is_fraud_actual, is_flagged_system, txn_status
            ) VALUES (
                t_step(m), t_type(m), t_amount(m), t_sender_id(m),
                t_old_orig(m), t_new_orig(m),
                t_dest_w_id(m), t_dest_m_id(m), t_agent_id(m),
                t_old_dest(m), t_new_dest(m),
                t_fraud(m), t_flagged(m), t_status(m)
            );

        FORALL m IN 1 .. t_stg_id.COUNT
            UPDATE stg_paysim_raw
               SET load_status = 'LOADED'
             WHERE stg_id = t_stg_id(m);

        v_loaded_txns := v_loaded_txns + t_stg_id.COUNT;
        COMMIT;
    END LOOP;
    CLOSE cur_clean_txns;

    -- 5. Print ETL Cleaning & Load Summary Report
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('  ETL SUMMARY REPORT');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('  Total Staging Rows Inspected : ' || v_total_staged);
    DBMS_OUTPUT.PUT_LINE('  Clean Rows Loaded            : ' || v_loaded_txns);
    DBMS_OUTPUT.PUT_LINE('  Dirty Rows Quarantined       : ' || v_total_reject);
    DBMS_OUTPUT.PUT_LINE('  Unique Customer Wallets      : ' || v_wallet_cnt);
    DBMS_OUTPUT.PUT_LINE('  Unique Registered Merchants  : ' || v_merchant_cnt);
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('  REJECTION BREAKDOWN (ETL_ERROR_LOG):');

    FOR r IN (
        SELECT rejection_reason, COUNT(*) AS cnt
        FROM etl_error_log
        GROUP BY rejection_reason
        ORDER BY cnt DESC
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('   - ' || RPAD(r.rejection_reason, 50) || ': ' || r.cnt);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('============================================================');
END;
/