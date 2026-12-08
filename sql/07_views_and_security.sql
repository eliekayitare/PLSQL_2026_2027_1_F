-- ============================================================================
-- PROJECT: SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
-- SCRIPT : 07_views_and_security.sql
-- PURPOSE: Creates 7 WITH READ ONLY analytical and AI-access views answering
--          Proposal Questions 1-5 and exposing policy/risk summaries safely.
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;

-- ============================================================================
-- VIEW 1 (QUESTION 1): SHIPPING MODE LATE-DELIVERY PERFORMANCE BY MARKET
-- Compares Africa against other global markets across all 4 shipping modes.
-- ============================================================================
CREATE OR REPLACE VIEW vw_ai_shipping_performance AS
SELECT g.market,
       CASE WHEN UPPER(g.market) = 'AFRICA' THEN 'Africa' ELSE 'Other Regions' END AS region_group,
       sm.mode_name AS shipping_mode,
       sm.max_sla_days,
       COUNT(s.shipment_id) AS total_shipments,
       SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END) AS late_shipments,
       SUM(CASE WHEN s.delivery_status <> 'DELAYED_RISK' THEN 1 ELSE 0 END) AS on_time_shipments,
       ROUND(
           SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END) * 100.0
           / NULLIF(COUNT(s.shipment_id), 0),
           2
       ) AS late_delivery_rate_pct,
       ROUND(AVG(s.actual_transit_days - s.scheduled_transit_days), 2) AS avg_delay_variance_days
FROM shipments s
JOIN shipping_modes sm ON s.shipping_mode_id = sm.shipping_mode_id
JOIN orders o          ON s.order_id = o.order_id
JOIN geo_locations g   ON o.order_location_id = g.location_id
GROUP BY g.market,
         CASE WHEN UPPER(g.market) = 'AFRICA' THEN 'Africa' ELSE 'Other Regions' END,
         sm.mode_name,
         sm.max_sla_days
WITH READ ONLY;

-- ============================================================================
-- VIEW 2 (QUESTION 2): DISCOUNT BAND VS. PROFITABILITY CROSSOVER BY CATEGORY
-- Shows where product categories transition from positive profit to loss.
-- ============================================================================
CREATE OR REPLACE VIEW vw_ai_discount_profitability AS
SELECT pc.category_name,
       CASE
           WHEN oi.item_discount_rate = 0    THEN '0% (No Discount)'
           WHEN oi.item_discount_rate <= 0.05 THEN '1% - 5%'
           WHEN oi.item_discount_rate <= 0.10 THEN '6% - 10%'
           WHEN oi.item_discount_rate <= 0.15 THEN '11% - 15%'
           WHEN oi.item_discount_rate <= 0.20 THEN '16% - 20%'
           ELSE '21% - 25%'
       END AS discount_band,
       CASE
           WHEN oi.item_discount_rate = 0    THEN 1
           WHEN oi.item_discount_rate <= 0.05 THEN 2
           WHEN oi.item_discount_rate <= 0.10 THEN 3
           WHEN oi.item_discount_rate <= 0.15 THEN 4
           WHEN oi.item_discount_rate <= 0.20 THEN 5
           ELSE 6
       END AS band_sort_order,
       COUNT(oi.order_item_id) AS item_count,
       ROUND(AVG(oi.item_discount_rate) * 100, 2) AS avg_discount_pct,
       ROUND(SUM(oi.line_sales), 2) AS total_net_sales,
       ROUND(SUM(oi.line_profit), 2) AS total_net_profit,
       ROUND(AVG(oi.line_profit), 2) AS avg_line_profit,
       SUM(CASE WHEN oi.line_profit < 0 THEN 1 ELSE 0 END) AS loss_item_count,
       ROUND(
           SUM(CASE WHEN oi.line_profit < 0 THEN 1 ELSE 0 END) * 100.0
           / NULLIF(COUNT(oi.order_item_id), 0),
           2
       ) AS loss_item_rate_pct
FROM order_items oi
JOIN products p            ON oi.product_id = p.product_id
JOIN product_categories pc ON p.category_id = pc.category_id
GROUP BY pc.category_name,
         CASE
             WHEN oi.item_discount_rate = 0    THEN '0% (No Discount)'
             WHEN oi.item_discount_rate <= 0.05 THEN '1% - 5%'
             WHEN oi.item_discount_rate <= 0.10 THEN '6% - 10%'
             WHEN oi.item_discount_rate <= 0.15 THEN '11% - 15%'
             WHEN oi.item_discount_rate <= 0.20 THEN '16% - 20%'
             ELSE '21% - 25%'
         END,
         CASE
             WHEN oi.item_discount_rate = 0    THEN 1
             WHEN oi.item_discount_rate <= 0.05 THEN 2
             WHEN oi.item_discount_rate <= 0.10 THEN 3
             WHEN oi.item_discount_rate <= 0.15 THEN 4
             WHEN oi.item_discount_rate <= 0.20 THEN 5
             ELSE 6
         END
WITH READ ONLY;

-- ============================================================================
-- VIEW 3 (QUESTION 3): FRAUD & CANCELLATION CONCENTRATION BY PAYMENT & MARKET
-- Identifies payment methods and markets generating highest fraud/cancel risk.
-- ============================================================================
CREATE OR REPLACE VIEW vw_ai_fraud_cancellations AS
SELECT p.payment_type,
       g.market,
       COUNT(o.order_id) AS total_orders,
       SUM(CASE WHEN o.is_suspected_fraud = 'Y' THEN 1 ELSE 0 END) AS suspected_fraud_orders,
       SUM(CASE WHEN o.order_status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_orders,
       SUM(CASE WHEN o.is_suspected_fraud = 'Y' OR o.order_status = 'CANCELLED' THEN 1 ELSE 0 END) AS total_risk_orders,
       ROUND(
           SUM(CASE WHEN o.is_suspected_fraud = 'Y' THEN 1 ELSE 0 END) * 100.0
           / NULLIF(COUNT(o.order_id), 0),
           2
       ) AS fraud_rate_pct,
       ROUND(
           SUM(CASE WHEN o.order_status = 'CANCELLED' THEN 1 ELSE 0 END) * 100.0
           / NULLIF(COUNT(o.order_id), 0),
           2
       ) AS cancellation_rate_pct,
       ROUND(
           SUM(CASE WHEN o.is_suspected_fraud = 'Y' OR o.order_status = 'CANCELLED' THEN 1 ELSE 0 END) * 100.0
           / NULLIF(COUNT(o.order_id), 0),
           2
       ) AS combined_risk_rate_pct
FROM orders o
JOIN payments p      ON o.order_id = p.order_id
JOIN geo_locations g ON o.order_location_id = g.location_id
GROUP BY p.payment_type, g.market
WITH READ ONLY;

-- ============================================================================
-- VIEW 4 (QUESTION 4): DESTINATION COUNTRY SLA TRANSIT DELAY GAPS
-- Ranks countries by average gap between actual transit days and scheduled SLA.
-- ============================================================================
CREATE OR REPLACE VIEW vw_ai_country_delay_gaps AS
SELECT g.country,
       g.market,
       COUNT(s.shipment_id) AS total_shipments,
       ROUND(AVG(s.scheduled_transit_days), 2) AS avg_scheduled_days,
       ROUND(AVG(s.actual_transit_days), 2) AS avg_actual_days,
       ROUND(AVG(s.actual_transit_days - s.scheduled_transit_days), 2) AS avg_delay_gap_days,
       ROUND(
           SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END) * 100.0
           / NULLIF(COUNT(s.shipment_id), 0),
           2
       ) AS late_delivery_rate_pct
FROM shipments s
JOIN orders o        ON s.order_id = o.order_id
JOIN geo_locations g ON o.order_location_id = g.location_id
GROUP BY g.country, g.market
HAVING COUNT(s.shipment_id) >= 50
WITH READ ONLY;

-- ============================================================================
-- VIEW 5 (QUESTION 5 & FORECASTING): MONTHLY HISTORICAL ORDER & LATE-RATE SERIES
-- Provides clean monthly time series for next-quarter forecasting models.
-- ============================================================================
CREATE OR REPLACE VIEW vw_ai_monthly_demand_series AS
SELECT TO_CHAR(o.order_date, 'YYYY-MM') AS year_month,
       EXTRACT(YEAR FROM o.order_date)  AS order_year,
       EXTRACT(MONTH FROM o.order_date) AS order_month,
       COUNT(DISTINCT o.order_id) AS monthly_orders,
       ROUND(SUM(o.net_sales), 2) AS monthly_net_sales,
       ROUND(SUM(o.net_profit), 2) AS monthly_net_profit,
       COUNT(s.shipment_id) AS monthly_shipments,
       SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END) AS monthly_late_shipments,
       ROUND(
           SUM(CASE WHEN s.delivery_status = 'DELAYED_RISK' THEN 1 ELSE 0 END) * 100.0
           / NULLIF(COUNT(s.shipment_id), 0),
           2
       ) AS monthly_late_rate_pct
FROM orders o
LEFT JOIN shipments s ON o.order_id = s.order_id
GROUP BY TO_CHAR(o.order_date, 'YYYY-MM'),
         EXTRACT(YEAR FROM o.order_date),
         EXTRACT(MONTH FROM o.order_date)
HAVING COUNT(DISTINCT o.order_id) >= 50
WITH READ ONLY;

-- ============================================================================
-- VIEW 6: READ-ONLY POLICY THRESHOLDS (FOR FORECAST WARNINGS & AI Q&A)
-- ============================================================================
CREATE OR REPLACE VIEW vw_ai_policy_thresholds AS
SELECT policy_key,
       policy_value,
       unit,
       description,
       updated_at
FROM policy_config
WITH READ ONLY;

-- ============================================================================
-- VIEW 7: READ-ONLY RISK REVIEWS & SHIPMENT ALERTS SUMMARY (FOR AI Q&A)
-- ============================================================================
CREATE OR REPLACE VIEW vw_ai_risk_alerts_summary AS
SELECT 'RISK_REVIEW' AS governance_type,
       trigger_reason AS category_reason,
       review_status  AS current_status,
       COUNT(*)       AS record_count
FROM risk_reviews
GROUP BY trigger_reason, review_status
UNION ALL
SELECT 'SHIPMENT_ALERT' AS governance_type,
       'LATE_DELIVERY_SLA_BREACH' AS category_reason,
       alert_status   AS current_status,
       COUNT(*)       AS record_count
FROM shipment_alerts
GROUP BY alert_status
WITH READ ONLY;

PROMPT >>> 07_views_and_security.sql compiled successfully (7 WITH READ ONLY views).

