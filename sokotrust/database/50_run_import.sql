-- =====================================================================
-- SokoTrust | 50_run_import.sql   (run as SOKOTRUST after load_staging.py)
-- Runs the complete Olist import and prints the import report.
-- Expect several minutes for ~550,000 staging rows.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET TIMING ON
SPOOL import_run.log
PROMPT Staging row counts before import:
SELECT 'stg_customers' tbl, COUNT(*) n FROM stg_customers UNION ALL
SELECT 'stg_sellers', COUNT(*) FROM stg_sellers UNION ALL
SELECT 'stg_products', COUNT(*) FROM stg_products UNION ALL
SELECT 'stg_orders', COUNT(*) FROM stg_orders UNION ALL
SELECT 'stg_order_items', COUNT(*) FROM stg_order_items UNION ALL
SELECT 'stg_payments', COUNT(*) FROM stg_payments UNION ALL
SELECT 'stg_reviews', COUNT(*) FROM stg_reviews UNION ALL
SELECT 'stg_category_translation', COUNT(*) FROM stg_category_translation;

DECLARE
  v_batch NUMBER;
BEGIN
  v_batch := import_pkg.run_full_import;
  DBMS_OUTPUT.PUT_LINE('Import batch ' || v_batch || ' finished.');
  report_pkg.print_import_report(v_batch);
END;
/

PROMPT Running the complaint forecast on the imported history...
DECLARE
  v_run NUMBER;
BEGIN
  v_run := prediction_pkg.run_forecast;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Forecast run ' || v_run);
END;
/
EXEC report_pkg.print_findings;

PROMPT Core table counts after import:
SELECT 'customers' tbl, COUNT(*) n FROM customers UNION ALL
SELECT 'sellers', COUNT(*) FROM sellers UNION ALL
SELECT 'seller_licences', COUNT(*) FROM seller_licences UNION ALL
SELECT 'products', COUNT(*) FROM products UNION ALL
SELECT 'orders', COUNT(*) FROM orders UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items UNION ALL
SELECT 'payments', COUNT(*) FROM payments UNION ALL
SELECT 'reviews', COUNT(*) FROM reviews UNION ALL
SELECT 'complaints', COUNT(*) FROM complaints UNION ALL
SELECT 'violations', COUNT(*) FROM violations UNION ALL
SELECT 'compliance_alerts', COUNT(*) FROM compliance_alerts UNION ALL
SELECT 'trust_scores', COUNT(*) FROM trust_scores;
SPOOL OFF
