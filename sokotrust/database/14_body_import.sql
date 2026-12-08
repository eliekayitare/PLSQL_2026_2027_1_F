-- =====================================================================
-- SokoTrust | 14_body_import.sql   (run as SOKOTRUST)
-- IMPORT_PKG: Olist staging tables -> SokoTrust core tables.
--
-- Every entity follows the same 5 steps:
--   1. a validation query labels each staging row with a reason code
--      (NULL = valid): missing values, invalid formats, duplicates,
--      orphan references and business-rule failures;
--   2. BULK COLLECT ... LIMIT 10000 reads the rows in chunks;
--   3. valid rows are inserted with FORALL ... SAVE EXCEPTIONS, so a row
--      refused by a constraint or trigger is captured instead of
--      stopping the batch;
--   4. invalid rows go to IMPORT_REJECTS (FORALL) with reason + raw data;
--   5. IMPORT_RUNS stores processed / imported / rejected / duration.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE PACKAGE BODY import_pkg AS

  c_limit CONSTANT PLS_INTEGER := 10000;
  g_rate  NUMBER;                       -- RWF per BRL for this run
  e_bulk  EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bulk, -24381);

  TYPE t_rej  IS RECORD (stg_id NUMBER, source_key VARCHAR2(200), reason_code VARCHAR2(40),
                         reason_detail VARCHAR2(1000), raw_data VARCHAR2(4000));
  TYPE t_rejs IS TABLE OF t_rej INDEX BY PLS_INTEGER;

  -- ------------------------------------------------------------ helpers
  PROCEDURE init_session IS
  BEGIN
    EXECUTE IMMEDIATE 'ALTER SESSION SET NLS_NUMERIC_CHARACTERS = ''.,''';
    g_rate := util_pkg.cfg('BRL_TO_RWF');
    ctx_pkg.set_mode('IMPORT');
  END init_session;

  FUNCTION start_run(p_batch IN NUMBER, p_entity IN VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    INSERT INTO import_runs (batch_id, entity_name) VALUES (p_batch, p_entity)
    RETURNING import_id INTO v_id;
    COMMIT;
    RETURN v_id;
  END start_run;

  PROCEDURE finish_run(p_run IN NUMBER, p_processed IN NUMBER, p_imported IN NUMBER,
                       p_rejected IN NUMBER, p_msg IN VARCHAR2 DEFAULT NULL) IS
    v_status VARCHAR2(12);
    v_entity VARCHAR2(30);
  BEGIN
    v_status := CASE WHEN p_rejected = 0 THEN 'SUCCESS'
                     WHEN p_imported > 0 THEN 'PARTIAL'
                     ELSE 'FAILED' END;
    UPDATE import_runs
       SET finished_at = SYSTIMESTAMP, rows_processed = p_processed, rows_imported = p_imported,
           rows_rejected = p_rejected, import_status = v_status, message = SUBSTR(p_msg, 1, 1000)
     WHERE import_id = p_run
    RETURNING entity_name INTO v_entity;
    util_pkg.audit('IMPORT', v_entity, p_run, NULL,
                   'processed=' || p_processed || '; imported=' || p_imported || '; rejected=' || p_rejected
                   || '; status=' || v_status);
    COMMIT;
  END finish_run;

  PROCEDURE fail_run(p_run IN NUMBER, p_msg IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    UPDATE import_runs SET finished_at = SYSTIMESTAMP, import_status = 'FAILED', message = SUBSTR(p_msg, 1, 1000)
     WHERE import_id = p_run;
    COMMIT;
  END fail_run;

  PROCEDURE add_reject(p_rejs IN OUT NOCOPY t_rejs, p_stg IN NUMBER, p_key IN VARCHAR2,
                       p_code IN VARCHAR2, p_detail IN VARCHAR2, p_raw IN VARCHAR2) IS
    i PLS_INTEGER := p_rejs.COUNT + 1;
  BEGIN
    p_rejs(i).stg_id        := p_stg;
    p_rejs(i).source_key    := SUBSTR(p_key, 1, 200);
    p_rejs(i).reason_code   := p_code;
    p_rejs(i).reason_detail := SUBSTR(p_detail, 1, 1000);
    p_rejs(i).raw_data      := SUBSTR(p_raw, 1, 4000);
  END add_reject;

  PROCEDURE flush_rejects(p_run IN NUMBER, p_rejs IN OUT NOCOPY t_rejs) IS
  BEGIN
    FORALL i IN 1 .. p_rejs.COUNT
      INSERT INTO import_rejects (import_id, stg_id, source_key, reason_code, reason_detail, raw_data)
      VALUES (p_run, p_rejs(i).stg_id, p_rejs(i).source_key, p_rejs(i).reason_code,
              p_rejs(i).reason_detail, p_rejs(i).raw_data);
    p_rejs.DELETE;
  END flush_rejects;

  -- Readable text for errors captured by SAVE EXCEPTIONS
  FUNCTION db_reason(p_code IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN 1     THEN 'Unique constraint violated (duplicate)'
             WHEN 1400  THEN 'Mandatory value missing'
             WHEN 2290  THEN 'Check constraint violated'
             WHEN 2291  THEN 'Parent record not found'
             WHEN 20040 THEN 'Rule 4 trigger refused the review'
             WHEN 20060 THEN 'Rule 6 trigger refused the order'
             WHEN 20061 THEN 'Rule 6 trigger refused the payment'
             WHEN 20020 THEN 'Rule 2/3 trigger refused the complaint'
             ELSE 'ORA-' || LPAD(p_code, 5, '0')
           END || ' | ' || SQLERRM(-p_code);
  END db_reason;

  FUNCTION ts(p_txt IN VARCHAR2) RETURN DATE IS
  BEGIN
    RETURN TO_DATE(TRIM(p_txt) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS');
  END ts;

  -- ========================================================= CUSTOMERS
  PROCEDURE import_customers(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT x.*,
             CASE
               WHEN x.cust_id IS NULL THEN 'MISSING_KEY'
               WHEN NOT REGEXP_LIKE(x.cust_id, '^[0-9a-fA-F]{32}$') THEN 'INVALID_ID'
               WHEN x.rn > 1 THEN 'DUPLICATE'
               WHEN x.state IS NULL THEN 'MISSING_VALUE'
               WHEN x.district_id IS NULL THEN 'UNKNOWN_REGION'
             END AS reason
        FROM (SELECT s.stg_id, TRIM(s.customer_id) cust_id, TRIM(s.customer_unique_id) unique_id,
                     SUBSTR(TRIM(s.customer_zip_code_prefix), 1, 5) zip, UPPER(TRIM(s.customer_state)) state,
                     rm.district_id,
                     ROW_NUMBER() OVER (PARTITION BY TRIM(s.customer_id) ORDER BY s.stg_id) rn,
                     SUBSTR(s.customer_id || '|' || s.customer_unique_id || '|' || s.customer_zip_code_prefix
                            || '|' || s.customer_city || '|' || s.customer_state, 1, 4000) raw_data
                FROM stg_customers s
                LEFT JOIN region_map rm ON rm.source_state = UPPER(TRIM(s.customer_state))) x;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_ok t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; k PLS_INTEGER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'CUSTOMERS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_ok.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc := v_proc + 1;
        IF v_rows(i).reason IS NULL THEN
          v_ok(v_ok.COUNT + 1) := v_rows(i);
        ELSE
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).cust_id, v_rows(i).reason, NULL, v_rows(i).raw_data);
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_ok.COUNT SAVE EXCEPTIONS
          INSERT INTO customers (source_customer_id, source_unique_id, full_name, district_id, zip_prefix)
          VALUES (v_ok(i).cust_id, v_ok(i).unique_id, 'Olist customer ' || SUBSTR(v_ok(i).cust_id, 1, 8),
                  v_ok(i).district_id, v_ok(i).zip);
        v_imp := v_imp + v_ok.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_ok.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_ok(k).stg_id, v_ok(k).cust_id, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_ok(k).raw_data);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad, 'Brazilian state mapped to Rwandan district via REGION_MAP');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_customers;

  -- =========================================================== SELLERS
  PROCEDURE import_sellers(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT x.*,
             CASE
               WHEN x.sel_id IS NULL THEN 'MISSING_KEY'
               WHEN NOT REGEXP_LIKE(x.sel_id, '^[0-9a-fA-F]{32}$') THEN 'INVALID_ID'
               WHEN x.rn > 1 THEN 'DUPLICATE'
               WHEN x.state IS NULL THEN 'MISSING_VALUE'
               WHEN x.district_id IS NULL THEN 'UNKNOWN_REGION'
             END AS reason
        FROM (SELECT s.stg_id, TRIM(s.seller_id) sel_id, UPPER(TRIM(s.seller_state)) state, rm.district_id,
                     ROW_NUMBER() OVER (PARTITION BY TRIM(s.seller_id) ORDER BY s.stg_id) rn,
                     -- simulated 9-digit RDB code, prefix 9 = test data (see docs)
                     '9' || LPAD(DENSE_RANK() OVER (ORDER BY TRIM(s.seller_id)), 8, '0') rdb,
                     SUBSTR(s.seller_id || '|' || s.seller_zip_code_prefix || '|' || s.seller_city
                            || '|' || s.seller_state, 1, 4000) raw_data
                FROM stg_sellers s
                LEFT JOIN region_map rm ON rm.source_state = UPPER(TRIM(s.seller_state))) x;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_ok t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; k PLS_INTEGER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'SELLERS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_ok.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc := v_proc + 1;
        IF v_rows(i).reason IS NULL THEN
          v_ok(v_ok.COUNT + 1) := v_rows(i);
        ELSE
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).sel_id, v_rows(i).reason, NULL, v_rows(i).raw_data);
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_ok.COUNT SAVE EXCEPTIONS
          INSERT INTO sellers (source_seller_id, business_name, rdb_reg_number, district_id, is_test_data)
          VALUES (v_ok(i).sel_id, 'Olist Seller ' || UPPER(SUBSTR(v_ok(i).sel_id, 1, 6)),
                  v_ok(i).rdb, v_ok(i).district_id, 'Y');
        v_imp := v_imp + v_ok.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_ok.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_ok(k).stg_id, v_ok(k).sel_id, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_ok(k).raw_data);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad, 'Business names and RDB numbers are SIMULATED (prefix 9)');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_sellers;

  -- ================================================ SIMULATED LICENCES
  -- RDB licence data is not public. Each imported seller receives ONE
  -- clearly marked test licence (is_simulated = 'Y'). The bucket comes from
  -- ORA_HASH of the Olist seller id, so the result is reproducible:
  --   0-79 VERIFIED, 80-84 VERIFIED expiring within 30 days, 85-89 EXPIRED,
  --   90-93 SUSPENDED by RDB, 94-96 REJECTED, 97-99 SUBMITTED (pending)
  PROCEDURE generate_test_licences(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT seller_id, source_seller_id, rdb_reg_number,
             MOD(ORA_HASH(source_seller_id, 4294967295, 7), 100) bucket,
             MOD(ORA_HASH(source_seller_id, 4294967295, 13), 700) h
        FROM sellers WHERE source_seller_id IS NOT NULL;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_lic  IS TABLE OF seller_licences%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_lic t_lic; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; k PLS_INTEGER;
    v_issue DATE;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'TEST_LICENCES');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_lic.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc  := v_proc + 1;
        v_issue := DATE '2015-06-01' + MOD(v_rows(i).h, 365);
        v_lic(i).seller_id      := v_rows(i).seller_id;
        v_lic(i).licence_number := 'SIM-LIC-' || LPAD(v_rows(i).seller_id, 6, '0');
        v_lic(i).rdb_reg_number := v_rows(i).rdb_reg_number;
        v_lic(i).issue_date     := v_issue;
        v_lic(i).submitted_at   := v_issue;
        v_lic(i).is_simulated   := 'Y';
        v_lic(i).verified_by    := NULL;
        v_lic(i).decision_at    := v_issue + 7;
        v_lic(i).decision_note  := 'SIMULATED test licence - not an RDB record';
        CASE
          WHEN v_rows(i).bucket < 80 THEN
            v_lic(i).licence_status := 'VERIFIED';
            v_lic(i).expiry_date    := TRUNC(SYSDATE) + 60 + v_rows(i).h;
          WHEN v_rows(i).bucket < 85 THEN
            v_lic(i).licence_status := 'VERIFIED';
            v_lic(i).expiry_date    := TRUNC(SYSDATE) + 5 + MOD(v_rows(i).h, 25);
          WHEN v_rows(i).bucket < 90 THEN
            v_lic(i).licence_status := 'EXPIRED';
            v_lic(i).expiry_date    := TRUNC(SYSDATE) - 1 - MOD(v_rows(i).h, 300);
            v_lic(i).decision_at    := v_lic(i).expiry_date + 1;
          WHEN v_rows(i).bucket < 94 THEN
            v_lic(i).licence_status := 'SUSPENDED';
            v_lic(i).expiry_date    := TRUNC(SYSDATE) + 200 + v_rows(i).h;
          WHEN v_rows(i).bucket < 97 THEN
            v_lic(i).licence_status := 'REJECTED';
            v_lic(i).expiry_date    := TRUNC(SYSDATE) + 365;
          ELSE
            v_lic(i).licence_status := 'SUBMITTED';
            v_lic(i).expiry_date    := TRUNC(SYSDATE) + 365;
            v_lic(i).decision_at    := NULL;
            v_lic(i).decision_note  := 'SIMULATED test licence awaiting RDB verification';
            v_lic(i).submitted_at   := TRUNC(SYSDATE) - MOD(v_rows(i).h, 20);
        END CASE;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_lic.COUNT SAVE EXCEPTIONS
          INSERT INTO seller_licences (seller_id, licence_number, rdb_reg_number, issue_date, expiry_date,
                                       licence_status, submitted_at, verified_by, decision_at, decision_note, is_simulated)
          VALUES (v_lic(i).seller_id, v_lic(i).licence_number, v_lic(i).rdb_reg_number, v_lic(i).issue_date,
                  v_lic(i).expiry_date, v_lic(i).licence_status, v_lic(i).submitted_at, v_lic(i).verified_by,
                  v_lic(i).decision_at, v_lic(i).decision_note, v_lic(i).is_simulated);
        v_imp := v_imp + v_lic.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_lic.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, NULL, v_lic(k).licence_number, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), NULL);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad, 'Simulated licences (is_simulated=Y); seller status synchronised by trigger');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END generate_test_licences;

  -- ========================================================== PRODUCTS
  -- Olist products are not owned by one seller, so SokoTrust creates one
  -- listing per (product, seller) pair found in the order items.
  PROCEDURE import_products(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT x.*,
             CASE
               WHEN x.prod_id IS NULL THEN 'MISSING_KEY'
               WHEN NOT REGEXP_LIKE(x.prod_id, '^[0-9a-fA-F]{32}$') THEN 'INVALID_ID'
               WHEN x.rn > 1 THEN 'DUPLICATE'
               WHEN x.pair_product IS NULL THEN 'NO_SALES'
               WHEN x.core_seller_id IS NULL THEN 'UNKNOWN_SELLER'
               WHEN x.avg_price IS NULL OR x.avg_price <= 0 THEN 'INVALID_AMOUNT'
             END AS reason
        FROM (SELECT p.stg_id, p.prod_id, p.rn, pr.product_id pair_product, pr.seller_src,
                     sl.seller_id core_seller_id,
                     COALESCE(TRIM(t.product_category_name_english), p.cat, 'uncategorised') category,
                     CASE WHEN p.cat IS NULL THEN 'Y' ELSE 'N' END imputed,
                     pr.avg_price,
                     CASE WHEN sl.seller_id IS NOT NULL THEN seller_pkg.can_sell(sl.seller_id) END can_sell,
                     p.raw_data
                FROM (SELECT s.stg_id, TRIM(s.product_id) prod_id, TRIM(s.product_category_name) cat,
                             ROW_NUMBER() OVER (PARTITION BY TRIM(s.product_id) ORDER BY s.stg_id) rn,
                             SUBSTR(s.product_id || '|' || s.product_category_name || '|' || s.product_weight_g, 1, 4000) raw_data
                        FROM stg_products s) p
                LEFT JOIN (SELECT TRIM(i.product_id) product_id, TRIM(i.seller_id) seller_src,
                                  AVG(TO_NUMBER(TRIM(i.price) DEFAULT NULL ON CONVERSION ERROR)) avg_price
                             FROM stg_order_items i
                            GROUP BY TRIM(i.product_id), TRIM(i.seller_id)) pr ON pr.product_id = p.prod_id
                LEFT JOIN sellers sl ON sl.source_seller_id = pr.seller_src
                LEFT JOIN stg_category_translation t ON TRIM(t.product_category_name) = p.cat) x;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_ok t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER; v_imp NUMBER; v_listings NUMBER := 0; v_imputed NUMBER := 0; k PLS_INTEGER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'PRODUCTS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_ok.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        IF v_rows(i).reason IS NULL THEN
          v_ok(v_ok.COUNT + 1) := v_rows(i);
          IF v_rows(i).imputed = 'Y' THEN v_imputed := v_imputed + 1; END IF;
        ELSE
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).prod_id || '/' || v_rows(i).seller_src,
                     v_rows(i).reason, NULL, v_rows(i).raw_data);
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_ok.COUNT SAVE EXCEPTIONS
          INSERT INTO products (seller_id, source_product_id, product_name, category_name, unit_price_rwf,
                                stock_qty, is_visible, hidden_reason)
          VALUES (v_ok(i).core_seller_id, v_ok(i).prod_id,
                  INITCAP(REPLACE(v_ok(i).category, '_', ' ')) || ' #' || UPPER(SUBSTR(v_ok(i).prod_id, 1, 6)),
                  SUBSTR(v_ok(i).category, 1, 80),
                  GREATEST(1, ROUND(v_ok(i).avg_price * g_rate)), 50,
                  NVL(v_ok(i).can_sell, 'N'),
                  CASE WHEN NVL(v_ok(i).can_sell, 'N') = 'N' THEN 'LICENCE' END);
        v_listings := v_listings + v_ok.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_listings := v_listings + v_ok.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_ok(k).stg_id, v_ok(k).prod_id || '/' || v_ok(k).seller_src, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_ok(k).raw_data);
          END LOOP;
      END;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    SELECT COUNT(*) INTO v_proc FROM stg_products;
    SELECT COUNT(DISTINCT source_product_id) INTO v_imp FROM products WHERE source_product_id IS NOT NULL;
    finish_run(v_run, v_proc, v_imp, v_proc - v_imp,
               v_listings || ' seller listings created; ' || v_imputed
               || ' listings with missing category imputed as "uncategorised"');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_products;

  -- ============================================================ ORDERS
  PROCEDURE import_orders(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT y.*,
             CASE
               WHEN y.ord_id IS NULL THEN 'MISSING_KEY'
               WHEN NOT REGEXP_LIKE(y.ord_id, '^[0-9a-fA-F]{32}$') THEN 'INVALID_ID'
               WHEN y.rn > 1 THEN 'DUPLICATE'
               WHEN y.core_customer_id IS NULL THEN 'UNKNOWN_CUSTOMER'
               WHEN y.new_status IS NULL THEN 'INVALID_STATUS'
               WHEN y.purchase_ts IS NULL OR y.est_ts IS NULL THEN 'INVALID_DATE'
               WHEN y.n_items IS NULL THEN 'NO_ITEMS'
               WHEN y.bad_items > 0 THEN 'INVALID_ITEMS'
               WHEN y.paid_brl IS NULL THEN 'NO_PAYMENT'
               WHEN ABS(y.paid_brl - y.total_brl) > 0.01 THEN 'RULE6_PAYMENT_MISMATCH'
               WHEN y.new_status IN ('SHIPPED','DELIVERED') AND y.carrier_ts IS NULL THEN 'MISSING_VALUE'
               WHEN y.new_status = 'DELIVERED' AND y.delivered_ts IS NULL THEN 'MISSING_VALUE'
               WHEN y.approved_ts < y.purchase_ts
                 OR (y.new_status IN ('SHIPPED','DELIVERED') AND y.carrier_ts < y.purchase_ts)
                 OR (y.new_status = 'DELIVERED' AND y.delivered_ts < y.carrier_ts) THEN 'INVALID_SEQUENCE'
             END AS reason
        FROM (SELECT o.*, cu.customer_id core_customer_id, it.n_items, it.total_rwf, it.total_brl, it.bad_items,
                     pay.paid_brl,
                     CASE o.st WHEN 'delivered'  THEN 'DELIVERED' WHEN 'shipped'  THEN 'SHIPPED'
                               WHEN 'invoiced'   THEN 'APPROVED'  WHEN 'processing' THEN 'APPROVED'
                               WHEN 'approved'   THEN 'APPROVED'  WHEN 'created'  THEN 'CREATED'
                               WHEN 'canceled'   THEN 'CANCELLED' WHEN 'unavailable' THEN 'CANCELLED' END new_status
                FROM (SELECT s.stg_id, TRIM(s.order_id) ord_id, TRIM(s.customer_id) cust_src,
                             LOWER(TRIM(s.order_status)) st,
                             TO_DATE(TRIM(s.order_purchase_timestamp) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS') purchase_ts,
                             TO_DATE(TRIM(s.order_approved_at) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS') approved_ts,
                             TO_DATE(TRIM(s.order_delivered_carrier_date) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS') carrier_ts,
                             TO_DATE(TRIM(s.order_delivered_customer_date) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS') delivered_ts,
                             TO_DATE(TRIM(s.order_estimated_delivery_date) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS') est_ts,
                             ROW_NUMBER() OVER (PARTITION BY TRIM(s.order_id) ORDER BY s.stg_id) rn,
                             SUBSTR(s.order_id || '|' || s.customer_id || '|' || s.order_status || '|'
                                    || s.order_purchase_timestamp || '|' || s.order_approved_at || '|'
                                    || s.order_delivered_carrier_date || '|' || s.order_delivered_customer_date
                                    || '|' || s.order_estimated_delivery_date, 1, 4000) raw_data
                        FROM stg_orders s) o
                LEFT JOIN customers cu ON cu.source_customer_id = o.cust_src
                LEFT JOIN (SELECT TRIM(i.order_id) ord_id, COUNT(*) n_items,
                                  SUM(ROUND(TO_NUMBER(TRIM(i.price) DEFAULT NULL ON CONVERSION ERROR) * g_rate)
                                    + ROUND(NVL(TO_NUMBER(TRIM(i.freight_value) DEFAULT NULL ON CONVERSION ERROR), 0) * g_rate)) total_rwf,
                                  SUM(TO_NUMBER(TRIM(i.price) DEFAULT NULL ON CONVERSION ERROR)
                                    + NVL(TO_NUMBER(TRIM(i.freight_value) DEFAULT NULL ON CONVERSION ERROR), 0)) total_brl,
                                  SUM(CASE WHEN NVL(TO_NUMBER(TRIM(i.price) DEFAULT NULL ON CONVERSION ERROR), 0) <= 0
                                             OR sl.seller_id IS NULL OR pr.product_id IS NULL THEN 1 ELSE 0 END) bad_items
                             FROM stg_order_items i
                             LEFT JOIN sellers sl  ON sl.source_seller_id = TRIM(i.seller_id)
                             LEFT JOIN products pr ON pr.source_product_id = TRIM(i.product_id) AND pr.seller_id = sl.seller_id
                            GROUP BY TRIM(i.order_id)) it ON it.ord_id = o.ord_id
                LEFT JOIN (SELECT TRIM(order_id) ord_id,
                                  SUM(TO_NUMBER(TRIM(payment_value) DEFAULT NULL ON CONVERSION ERROR)) paid_brl
                             FROM stg_payments GROUP BY TRIM(order_id)) pay ON pay.ord_id = o.ord_id) y;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_ok t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; v_imputed NUMBER := 0; k PLS_INTEGER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'ORDERS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_ok.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc := v_proc + 1;
        IF v_rows(i).reason IS NULL THEN
          -- Missing-value handling: approval time missing on a progressed order -> purchase time
          IF v_rows(i).approved_ts IS NULL AND v_rows(i).new_status IN ('APPROVED','SHIPPED','DELIVERED') THEN
            v_rows(i).approved_ts := v_rows(i).purchase_ts;
            v_imputed := v_imputed + 1;
          END IF;
          IF v_rows(i).new_status NOT IN ('SHIPPED','DELIVERED') THEN v_rows(i).carrier_ts := NULL; END IF;
          IF v_rows(i).new_status <> 'DELIVERED' THEN v_rows(i).delivered_ts := NULL; END IF;
          v_ok(v_ok.COUNT + 1) := v_rows(i);
        ELSE
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).ord_id, v_rows(i).reason,
                     CASE v_rows(i).reason
                       WHEN 'RULE6_PAYMENT_MISMATCH' THEN 'Paid ' || v_rows(i).paid_brl || ' BRL vs order total '
                                                          || v_rows(i).total_brl || ' BRL'
                       WHEN 'INVALID_STATUS' THEN 'Unknown status ' || v_rows(i).st
                     END, v_rows(i).raw_data);
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_ok.COUNT SAVE EXCEPTIONS
          INSERT INTO orders (source_order_id, customer_id, order_status, purchase_ts, approved_ts, shipped_ts,
                              delivered_ts, estimated_delivery_date, order_total_rwf, is_late, late_days, is_imported)
          VALUES (v_ok(i).ord_id, v_ok(i).core_customer_id, v_ok(i).new_status, v_ok(i).purchase_ts,
                  v_ok(i).approved_ts, v_ok(i).carrier_ts, v_ok(i).delivered_ts, TRUNC(v_ok(i).est_ts),
                  v_ok(i).total_rwf,
                  CASE WHEN v_ok(i).new_status = 'DELIVERED' AND TRUNC(v_ok(i).delivered_ts) > TRUNC(v_ok(i).est_ts)
                       THEN 'Y' ELSE 'N' END,
                  CASE WHEN v_ok(i).new_status = 'DELIVERED' AND TRUNC(v_ok(i).delivered_ts) > TRUNC(v_ok(i).est_ts)
                       THEN TRUNC(v_ok(i).delivered_ts) - TRUNC(v_ok(i).est_ts) ELSE 0 END,
                  'Y');
        v_imp := v_imp + v_ok.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_ok.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_ok(k).stg_id, v_ok(k).ord_id, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_ok(k).raw_data);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad,
               'Status mapped to CREATED/APPROVED/SHIPPED/DELIVERED/CANCELLED; ' || v_imputed
               || ' missing approval times imputed with purchase time; late = delivered after estimated date');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_orders;

  -- ======================================================= ORDER ITEMS
  PROCEDURE import_order_items(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT x.*,
             CASE
               WHEN x.core_order_id IS NULL THEN 'PARENT_ORDER_REJECTED'
               WHEN x.seq IS NULL THEN 'INVALID_VALUE'
               WHEN x.rn > 1 THEN 'DUPLICATE'
               WHEN x.core_product_id IS NULL THEN 'UNKNOWN_PRODUCT'
               WHEN x.price IS NULL OR x.price <= 0 THEN 'INVALID_AMOUNT'
             END AS reason
        FROM (SELECT s.stg_id, TRIM(s.order_id) ord_src,
                     TO_NUMBER(TRIM(s.order_item_id) DEFAULT NULL ON CONVERSION ERROR) seq,
                     TO_NUMBER(TRIM(s.price) DEFAULT NULL ON CONVERSION ERROR) price,
                     NVL(TO_NUMBER(TRIM(s.freight_value) DEFAULT NULL ON CONVERSION ERROR), 0) freight,
                     TO_DATE(TRIM(s.shipping_limit_date) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS') limit_ts,
                     o.order_id core_order_id, sl.seller_id core_seller_id, pr.product_id core_product_id,
                     ROW_NUMBER() OVER (PARTITION BY TRIM(s.order_id), TRIM(s.order_item_id) ORDER BY s.stg_id) rn,
                     SUBSTR(s.order_id || '|' || s.order_item_id || '|' || s.product_id || '|' || s.seller_id
                            || '|' || s.price || '|' || s.freight_value, 1, 4000) raw_data
                FROM stg_order_items s
                LEFT JOIN orders o    ON o.source_order_id = TRIM(s.order_id)
                LEFT JOIN sellers sl  ON sl.source_seller_id = TRIM(s.seller_id)
                LEFT JOIN products pr ON pr.source_product_id = TRIM(s.product_id) AND pr.seller_id = sl.seller_id) x;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_ok t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; k PLS_INTEGER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'ORDER_ITEMS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_ok.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc := v_proc + 1;
        IF v_rows(i).reason IS NULL THEN
          v_ok(v_ok.COUNT + 1) := v_rows(i);
        ELSE
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).ord_src || '#' || v_rows(i).seq,
                     v_rows(i).reason, NULL, v_rows(i).raw_data);
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_ok.COUNT SAVE EXCEPTIONS
          INSERT INTO order_items (order_id, item_seq, product_id, seller_id, quantity, unit_price_rwf,
                                   freight_rwf, shipping_limit_date)
          VALUES (v_ok(i).core_order_id, v_ok(i).seq, v_ok(i).core_product_id, v_ok(i).core_seller_id, 1,
                  GREATEST(1, ROUND(v_ok(i).price * g_rate)), ROUND(v_ok(i).freight * g_rate), v_ok(i).limit_ts);
        v_imp := v_imp + v_ok.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_ok.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_ok(k).stg_id, v_ok(k).ord_src || '#' || v_ok(k).seq, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_ok(k).raw_data);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad, 'Prices and freight converted BRL -> RWF at ' || g_rate);
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_order_items;

  -- ========================================================== PAYMENTS
  -- credit_card / debit_card -> MTN_MOMO ; boleto / voucher -> AIRTEL_MONEY.
  -- Rounding to whole RWF is absorbed by the last valid payment of each
  -- order so that payments equal the order total exactly (Rule 6).
  PROCEDURE import_payments(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT v.*,
             CASE WHEN v.reason IS NULL THEN
                    ROUND(v.val * g_rate)
                    + CASE WHEN v.seq = MAX(CASE WHEN v.reason IS NULL THEN v.seq END) OVER (PARTITION BY v.core_order_id)
                           THEN v.order_total_rwf
                                - SUM(CASE WHEN v.reason IS NULL THEN ROUND(v.val * g_rate) END) OVER (PARTITION BY v.core_order_id)
                           ELSE 0 END
             END AS amount_rwf
        FROM (SELECT p.*,
                     CASE
                       WHEN p.core_order_id IS NULL THEN 'PARENT_ORDER_REJECTED'
                       WHEN p.seq IS NULL THEN 'INVALID_VALUE'
                       WHEN p.rn > 1 THEN 'DUPLICATE'
                       WHEN p.ptype NOT IN ('credit_card','debit_card','boleto','voucher') OR p.ptype IS NULL THEN 'INVALID_METHOD'
                       WHEN p.val IS NULL THEN 'INVALID_AMOUNT'
                       WHEN p.val <= 0 THEN 'ZERO_AMOUNT'
                     END AS reason
                FROM (SELECT s.stg_id, TRIM(s.order_id) ord_src,
                             TO_NUMBER(TRIM(s.payment_sequential) DEFAULT NULL ON CONVERSION ERROR) seq,
                             LOWER(TRIM(s.payment_type)) ptype,
                             TO_NUMBER(TRIM(s.payment_installments) DEFAULT NULL ON CONVERSION ERROR) inst,
                             TO_NUMBER(TRIM(s.payment_value) DEFAULT NULL ON CONVERSION ERROR) val,
                             o.order_id core_order_id, o.order_total_rwf, NVL(o.approved_ts, o.purchase_ts) paid_at,
                             ROW_NUMBER() OVER (PARTITION BY TRIM(s.order_id), TRIM(s.payment_sequential) ORDER BY s.stg_id) rn,
                             SUBSTR(s.order_id || '|' || s.payment_sequential || '|' || s.payment_type || '|'
                                    || s.payment_installments || '|' || s.payment_value, 1, 4000) raw_data
                        FROM stg_payments s
                        LEFT JOIN orders o ON o.source_order_id = TRIM(s.order_id)) p) v;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_ok t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; k PLS_INTEGER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'PAYMENTS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_ok.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc := v_proc + 1;
        IF v_rows(i).reason IS NULL THEN
          v_ok(v_ok.COUNT + 1) := v_rows(i);
        ELSE
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).ord_src || '#' || v_rows(i).seq,
                     v_rows(i).reason, NULL, v_rows(i).raw_data);
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_ok.COUNT SAVE EXCEPTIONS
          INSERT INTO payments (order_id, payment_seq, payment_method, source_payment_type, amount_rwf,
                                installments, payment_status, paid_at)
          VALUES (v_ok(i).core_order_id, v_ok(i).seq,
                  CASE WHEN v_ok(i).ptype IN ('credit_card','debit_card') THEN 'MTN_MOMO' ELSE 'AIRTEL_MONEY' END,
                  v_ok(i).ptype, v_ok(i).amount_rwf, GREATEST(1, NVL(v_ok(i).inst, 1)), 'COMPLETED', v_ok(i).paid_at);
        v_imp := v_imp + v_ok.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_ok.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_ok(k).stg_id, v_ok(k).ord_src || '#' || v_ok(k).seq, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_ok(k).raw_data);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad,
               'credit/debit card -> MTN_MOMO, boleto/voucher -> AIRTEL_MONEY; rounding absorbed by last payment');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_payments;

  -- =========================================================== REVIEWS
  PROCEDURE import_reviews(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT z.*,
             NVL(z.base_reason,
                 CASE WHEN ROW_NUMBER() OVER (PARTITION BY z.core_order_id, NVL2(z.base_reason, 1, 0)
                                              ORDER BY z.rdate, z.stg_id) > 1
                      THEN 'RULE4_ONCE_PER_ORDER' END) AS reason
        FROM (SELECT r.*,
                     CASE
                       WHEN r.rev_id IS NULL THEN 'MISSING_KEY'
                       WHEN NOT REGEXP_LIKE(r.rev_id, '^[0-9a-fA-F]{32}$') THEN 'INVALID_ID'
                       WHEN r.rn_id > 1 THEN 'DUPLICATE'
                       WHEN r.core_order_id IS NULL THEN 'PARENT_ORDER_REJECTED'
                       WHEN r.score IS NULL OR r.score NOT BETWEEN 1 AND 5 OR r.score <> TRUNC(r.score) THEN 'RULE4_INVALID_SCORE'
                       WHEN r.rdate IS NULL THEN 'INVALID_DATE'
                       WHEN r.order_status <> 'DELIVERED' THEN 'RULE4_NOT_DELIVERED'
                       WHEN r.rdate < r.delivered_ts THEN 'RULE4_BEFORE_DELIVERY'
                     END AS base_reason
                FROM (SELECT s.stg_id, TRIM(s.review_id) rev_id,
                             TO_NUMBER(TRIM(s.review_score) DEFAULT NULL ON CONVERSION ERROR) score,
                             SUBSTR(TRIM(s.review_comment_title), 1, 100) title,
                             SUBSTR(TRIM(s.review_comment_message), 1, 1000) msg,
                             COALESCE(TO_DATE(TRIM(s.review_answer_timestamp) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS'),
                                      TO_DATE(TRIM(s.review_creation_date) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS')) rdate,
                             ROW_NUMBER() OVER (PARTITION BY TRIM(s.review_id) ORDER BY s.stg_id) rn_id,
                             o.order_id core_order_id, o.customer_id, o.order_status, o.delivered_ts,
                             SUBSTR(s.review_id || '|' || s.order_id || '|' || s.review_score || '|'
                                    || s.review_creation_date || '|' || s.review_answer_timestamp, 1, 4000) raw_data
                        FROM stg_reviews s
                        LEFT JOIN orders o ON o.source_order_id = TRIM(s.order_id)) r) z;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_ok t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; k PLS_INTEGER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'REVIEWS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_ok.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc := v_proc + 1;
        IF v_rows(i).reason IS NULL THEN
          v_ok(v_ok.COUNT + 1) := v_rows(i);
        ELSE
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).rev_id, v_rows(i).reason, NULL, v_rows(i).raw_data);
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_ok.COUNT SAVE EXCEPTIONS
          INSERT INTO reviews (source_review_id, order_id, customer_id, seller_id, review_score,
                               review_title, review_comment, review_date, is_suspicious)
          VALUES (v_ok(i).rev_id, v_ok(i).core_order_id, v_ok(i).customer_id, NULL, v_ok(i).score,
                  v_ok(i).title, v_ok(i).msg, v_ok(i).rdate, 'N');
        v_imp := v_imp + v_ok.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_ok.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_ok(k).stg_id, v_ok(k).rev_id, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_ok(k).raw_data);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad,
               'Rule 4 applied: delivered orders only, after delivery, once per order, score 1-5. '
               || 'Review date = customer answer timestamp');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_reviews;

  -- ======================================================== COMPLAINTS
  -- 1-2 star reviews WITH a comment become complaint test records.
  -- Filing time is real (customer answer time); seller handling times are
  -- SIMULATED (handling_simulated = 'Y') because Olist has no such data.
  PROCEDURE import_complaints(p_batch IN NUMBER) IS
    CURSOR c IS
      SELECT r.*, fs.seller_id core_seller_id, sl.source_seller_id seller_src,
             MOD(ORA_HASH(sl.source_seller_id, 999999, 11), 100) seller_bucket,
             MOD(ORA_HASH(r.rev_id, 999999, 21), 100) r1,
             MOD(ORA_HASH(r.rev_id, 999999, 31), 100) r2,
             MOD(ORA_HASH(r.rev_id, 999999, 41), 1000) / 1000 r3,
             CASE
               WHEN r.rev_id IS NULL OR NOT REGEXP_LIKE(r.rev_id, '^[0-9a-fA-F]{32}$') THEN 'INVALID_ID'
               WHEN r.rn_id > 1 THEN 'DUPLICATE'
               WHEN r.core_order_id IS NULL THEN 'PARENT_ORDER_REJECTED'
               WHEN r.filed IS NULL THEN 'INVALID_DATE'
               WHEN fs.seller_id IS NULL THEN 'UNKNOWN_SELLER'
             END AS reason
        FROM (SELECT s.stg_id, TRIM(s.review_id) rev_id,
                     SUBSTR(NVL2(TRIM(s.review_comment_title), TRIM(s.review_comment_title) || ': ', '')
                            || TRIM(s.review_comment_message), 1, 1000) txt,
                     COALESCE(TO_DATE(TRIM(s.review_answer_timestamp) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS'),
                              TO_DATE(TRIM(s.review_creation_date) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD HH24:MI:SS')) filed,
                     ROW_NUMBER() OVER (PARTITION BY TRIM(s.review_id) ORDER BY s.stg_id) rn_id,
                     o.order_id core_order_id, o.customer_id,
                     SUBSTR(s.review_id || '|' || s.order_id || '|' || s.review_score || '|' || s.review_answer_timestamp, 1, 4000) raw_data
                FROM stg_reviews s
                LEFT JOIN orders o ON o.source_order_id = TRIM(s.order_id)
               WHERE TO_NUMBER(TRIM(s.review_score) DEFAULT NULL ON CONVERSION ERROR) IN (1, 2)
                 AND TRIM(s.review_comment_message) IS NOT NULL) r
        LEFT JOIN (SELECT order_id, MIN(seller_id) KEEP (DENSE_RANK FIRST ORDER BY item_seq) seller_id
                     FROM order_items GROUP BY order_id) fs ON fs.order_id = r.core_order_id
        LEFT JOIN sellers sl ON sl.seller_id = fs.seller_id;
    TYPE t_rows IS TABLE OF c%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_cmp  IS TABLE OF complaints%ROWTYPE INDEX BY PLS_INTEGER;
    v_rows t_rows; v_cmp t_cmp; v_keys t_rows; v_rej t_rejs;
    v_run NUMBER; v_proc NUMBER := 0; v_imp NUMBER := 0; v_bad NUMBER := 0; k PLS_INTEGER; n PLS_INTEGER;
    v_poor_pct NUMBER := util_pkg.cfg('SIM_POOR_SELLER_PCT');
    v_ack_good NUMBER := util_pkg.cfg('SIM_ACK_LATE_PCT_GOOD');
    v_ack_poor NUMBER := util_pkg.cfg('SIM_ACK_LATE_PCT_POOR');
    v_rsp_good NUMBER := util_pkg.cfg('SIM_RESP_LATE_PCT_GOOD');
    v_rsp_poor NUMBER := util_pkg.cfg('SIM_RESP_LATE_PCT_POOR');
    v_poor BOOLEAN; v_ack_days NUMBER;
  BEGIN
    init_session;
    v_run := start_run(p_batch, 'COMPLAINTS');
    OPEN c;
    LOOP
      FETCH c BULK COLLECT INTO v_rows LIMIT c_limit;
      EXIT WHEN v_rows.COUNT = 0;
      v_cmp.DELETE; v_keys.DELETE;
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_proc := v_proc + 1;
        IF v_rows(i).reason IS NOT NULL THEN
          add_reject(v_rej, v_rows(i).stg_id, v_rows(i).rev_id, v_rows(i).reason, NULL, v_rows(i).raw_data);
        ELSE
          n := v_cmp.COUNT + 1;
          v_keys(n) := v_rows(i);
          v_poor := v_rows(i).seller_bucket < v_poor_pct;
          IF v_rows(i).r1 < CASE WHEN v_poor THEN v_ack_poor ELSE v_ack_good END THEN
            v_ack_days := (73 + v_rows(i).r3 * 120) / 24;   -- late: 73..193 hours
          ELSE
            v_ack_days := (1 + v_rows(i).r3 * 70) / 24;     -- on time: 1..71 hours
          END IF;
          v_cmp(n).order_id           := v_rows(i).core_order_id;
          v_cmp(n).customer_id        := v_rows(i).customer_id;
          v_cmp(n).seller_id          := v_rows(i).core_seller_id;
          v_cmp(n).complaint_text     := v_rows(i).txt;
          v_cmp(n).source_review_id   := v_rows(i).rev_id;
          v_cmp(n).filed_at           := v_rows(i).filed;
          v_cmp(n).acknowledged_at    := v_rows(i).filed + v_ack_days;
          IF v_rows(i).r2 < CASE WHEN v_poor THEN v_rsp_poor ELSE v_rsp_good END THEN
            v_cmp(n).responded_at := v_rows(i).filed + 16 + v_rows(i).r3 * 10;                  -- late: day 16..26
          ELSE
            v_cmp(n).responded_at := v_rows(i).filed + v_ack_days + v_rows(i).r3 * (14.9 - v_ack_days);  -- on time
          END IF;
          v_cmp(n).response_text      := 'SIMULATED formal response (historical test record)';
          v_cmp(n).complaint_status   := 'CLOSED';
        END IF;
      END LOOP;
      BEGIN
        FORALL i IN 1 .. v_cmp.COUNT SAVE EXCEPTIONS
          INSERT INTO complaints (order_id, customer_id, seller_id, complaint_text, complaint_source, source_review_id,
                                  filed_at, ack_deadline, response_deadline, acknowledged_at, responded_at,
                                  response_text, complaint_status, handling_simulated)
          VALUES (v_cmp(i).order_id, v_cmp(i).customer_id, v_cmp(i).seller_id, v_cmp(i).complaint_text,
                  'IMPORTED_REVIEW', v_cmp(i).source_review_id, v_cmp(i).filed_at,
                  v_cmp(i).filed_at + 3, v_cmp(i).filed_at + 15,         -- recomputed by the trigger
                  v_cmp(i).acknowledged_at, v_cmp(i).responded_at, v_cmp(i).response_text,
                  v_cmp(i).complaint_status, 'Y');
        v_imp := v_imp + v_cmp.COUNT;
      EXCEPTION
        WHEN e_bulk THEN
          v_imp := v_imp + v_cmp.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            k := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_rej, v_keys(k).stg_id, v_keys(k).rev_id, 'DB_REJECTED',
                       db_reason(SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_keys(k).raw_data);
          END LOOP;
      END;
      v_bad := v_bad + v_rej.COUNT;
      flush_rejects(v_run, v_rej);
      COMMIT;
    END LOOP;
    CLOSE c;
    finish_run(v_run, v_proc, v_imp, v_bad,
               'Source: 1-2 star reviews with a comment. Filing time real; acknowledgement/response times SIMULATED');
  EXCEPTION
    WHEN OTHERS THEN
      IF c%ISOPEN THEN CLOSE c; END IF;
      fail_run(v_run, SQLERRM);
      RAISE;
  END import_complaints;

  -- ================================================== POST-PROCESSING
  PROCEDURE post_import_processing(p_batch IN NUMBER) IS
    v_run    NUMBER;
    v_alerts NUMBER;
    v_viol   NUMBER;
    v_flags  NUMBER;
    v_susp   NUMBER;
  BEGIN
    v_run := start_run(p_batch, 'POST_PROCESSING');

    -- Rule 2 on history: late acknowledgements -> alerts (historical, closed at import)
    INSERT INTO compliance_alerts (seller_id, alert_type, related_table, related_id, message, severity,
                                   alert_status, raised_at, resolved_at, resolution_note)
    SELECT seller_id, 'ACK_DEADLINE_MISSED', 'COMPLAINTS', complaint_id,
           'Rule 2: complaint ' || complaint_id || ' acknowledged after the 72-hour deadline (historical, simulated handling)',
           'MEDIUM', 'RESOLVED', ack_deadline, acknowledged_at, 'Historical record created by import'
      FROM complaints
     WHERE complaint_source = 'IMPORTED_REVIEW' AND ack_alert_raised = 'Y';
    v_alerts := SQL%ROWCOUNT;

    -- Rule 3 on history: late formal responses -> violations dated at the missed deadline
    INSERT INTO violations (seller_id, violation_type, related_table, related_id, violation_date, description,
                            violation_status)
    SELECT seller_id, 'RESPONSE_DEADLINE_MISSED', 'COMPLAINTS', complaint_id, response_deadline,
           'Rule 3: no formal response to complaint ' || complaint_id || ' within 15 days (historical, simulated handling)',
           'OPEN'
      FROM complaints
     WHERE complaint_source = 'IMPORTED_REVIEW' AND resp_violation_raised = 'Y';
    v_viol := SQL%ROWCOUNT;
    COMMIT;

    -- Rule 5 on real review data
    compliance_pkg.detect_all_suspicious_reviews;
    SELECT COUNT(*) INTO v_flags FROM suspicious_review_flags;
    COMMIT;

    -- Trust Scores + Rule 8 for every seller, in NORMAL mode so that the
    -- standard evidence and audit trail is written
    ctx_pkg.set_mode('NORMAL');
    trust_pkg.recalculate_all('INITIAL_IMPORT');
    COMMIT;
    seller_pkg.expire_licences;       -- also raises LICENCE_EXPIRING warnings, commits
    ctx_pkg.set_mode('IMPORT');

    SELECT COUNT(*) INTO v_susp FROM sellers WHERE seller_status = 'SUSPENDED';
    finish_run(v_run, v_alerts + v_viol + v_flags, v_alerts + v_viol + v_flags, 0,
               v_alerts || ' historical ACK alerts; ' || v_viol || ' RESPONSE_DEADLINE_MISSED violations; '
               || v_flags || ' suspicious-review days flagged; Trust Scores calculated; '
               || v_susp || ' sellers automatically suspended (Rule 8)');
  EXCEPTION
    WHEN OTHERS THEN
      fail_run(v_run, SQLERRM);
      ctx_pkg.set_mode('IMPORT');
      RAISE;
  END post_import_processing;

  -- ============================================================ DRIVER
  FUNCTION run_full_import RETURN NUMBER IS
    v_batch NUMBER;
    v_cnt   NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM sellers WHERE source_seller_id IS NOT NULL;
    IF v_cnt > 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'Olist data is already imported. History tables are immutable: '
                                       || 'reinstall the schema (run_all.sql) to import again.');
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM stg_orders;
    IF v_cnt = 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'Staging tables are empty - run data/load_staging.py first');
    END IF;
    v_batch := seq_import_batch.NEXTVAL;
    init_session;

    import_customers(v_batch);
    import_sellers(v_batch);
    generate_test_licences(v_batch);
    import_products(v_batch);
    import_orders(v_batch);
    import_order_items(v_batch);
    import_payments(v_batch);
    import_reviews(v_batch);
    import_complaints(v_batch);
    post_import_processing(v_batch);

    ctx_pkg.set_mode('NORMAL');
    RETURN v_batch;
  EXCEPTION
    WHEN OTHERS THEN
      ctx_pkg.set_mode('NORMAL');
      RAISE;
  END run_full_import;
END import_pkg;
/

PROMPT 14_body_import.sql completed
