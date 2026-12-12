-- =====================================================================
-- SokoTrust | 15_views.sql   (run as SOKOTRUST)
--   v_*      application views (read by the Streamlit app via SOKO_APP)
--   v_q1..q6 analytical views answering the six project questions
--   v_rica_* read-only evidence views for RICA inspectors
--   ai_*     the ONLY objects the AI assistant account may read
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

-- ---------------------------------------------------------------------
-- Application views
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_seller_directory AS
SELECT s.seller_id, s.business_name, s.rdb_reg_number, d.district_name, d.province,
       s.seller_status, s.status_reason, s.current_trust_score, s.is_test_data, s.user_id,
       (SELECT l.licence_status FROM seller_licences l
         WHERE l.licence_id = (SELECT MAX(l2.licence_id) FROM seller_licences l2 WHERE l2.seller_id = s.seller_id)) latest_licence_status,
       (SELECT MAX(l.expiry_date) FROM seller_licences l
         WHERE l.seller_id = s.seller_id AND l.licence_status = 'VERIFIED') licence_expiry,
       seller_pkg.can_sell(s.seller_id) can_sell
  FROM sellers s JOIN districts d ON d.district_id = s.district_id;

-- Rule 1: consumers only ever see products of sellers that can sell
CREATE OR REPLACE VIEW v_public_products AS
SELECT p.product_id, p.product_name, p.category_name, p.unit_price_rwf, p.stock_qty,
       s.seller_id, s.business_name, d.district_name, s.current_trust_score
  FROM products p
  JOIN sellers s   ON s.seller_id = p.seller_id
  JOIN districts d ON d.district_id = s.district_id
 WHERE p.is_visible = 'Y' AND p.stock_qty > 0
   AND s.seller_status = 'ACTIVE'
   AND seller_pkg.can_sell(s.seller_id) = 'Y';

CREATE OR REPLACE VIEW v_seller_products AS
SELECT p.product_id, p.seller_id, p.product_name, p.category_name, p.unit_price_rwf, p.stock_qty,
       p.is_visible, p.hidden_reason, p.created_at
  FROM products p;

CREATE OR REPLACE VIEW v_order_details AS
SELECT o.order_id, o.source_order_id, o.customer_id, c.user_id customer_user_id, c.full_name customer_name,
       cd.district_name customer_district, o.order_status, o.purchase_ts, o.approved_ts, o.shipped_ts,
       o.delivered_ts, o.estimated_delivery_date, o.order_total_rwf, o.is_late, o.late_days, o.is_imported,
       (SELECT NVL(SUM(p.amount_rwf), 0) FROM payments p
         WHERE p.order_id = o.order_id AND p.payment_status = 'COMPLETED') paid_rwf,
       (SELECT MIN(oi.seller_id) FROM order_items oi WHERE oi.order_id = o.order_id) main_seller_id,
       (SELECT COUNT(*) FROM order_items oi WHERE oi.order_id = o.order_id) item_count,
       (SELECT r.refund_status FROM refunds r WHERE r.order_id = o.order_id) refund_status,
       (SELECT COUNT(*) FROM reviews rv WHERE rv.order_id = o.order_id) review_count
  FROM orders o
  JOIN customers c  ON c.customer_id = o.customer_id
  JOIN districts cd ON cd.district_id = c.district_id;

CREATE OR REPLACE VIEW v_order_items_detail AS
SELECT oi.order_id, oi.item_seq, oi.product_id, p.product_name, oi.seller_id, s.business_name,
       oi.quantity, oi.unit_price_rwf, oi.freight_rwf, oi.quantity * oi.unit_price_rwf + oi.freight_rwf line_total_rwf
  FROM order_items oi
  JOIN products p ON p.product_id = oi.product_id
  JOIN sellers s  ON s.seller_id = oi.seller_id;

CREATE OR REPLACE VIEW v_complaint_status AS
SELECT c.complaint_id, c.order_id, c.customer_id, cu.user_id customer_user_id, c.seller_id, s.business_name,
       c.complaint_text, c.complaint_source, c.handling_simulated, c.filed_at, c.ack_deadline, c.response_deadline,
       c.acknowledged_at, c.responded_at, c.response_text, c.complaint_status,
       c.ack_alert_raised, c.resp_violation_raised,
       ROUND((c.acknowledged_at - c.filed_at) * 24, 1) hours_to_ack,
       ROUND(c.responded_at - c.filed_at, 1) days_to_response,
       CASE WHEN c.acknowledged_at > c.ack_deadline OR (c.acknowledged_at IS NULL AND SYSDATE > c.ack_deadline)
            THEN 'Y' ELSE 'N' END ack_missed,
       CASE WHEN c.responded_at > c.response_deadline OR (c.responded_at IS NULL AND SYSDATE > c.response_deadline)
            THEN 'Y' ELSE 'N' END response_missed,
       CASE WHEN c.complaint_status = 'OPEN' THEN ROUND((c.ack_deadline - SYSDATE) * 24, 1) END hours_left_to_ack,
       CASE WHEN c.complaint_status IN ('OPEN','ACKNOWLEDGED') THEN ROUND(c.response_deadline - SYSDATE, 1) END days_left_to_respond
  FROM complaints c
  JOIN sellers s    ON s.seller_id = c.seller_id
  JOIN customers cu ON cu.customer_id = c.customer_id;

CREATE OR REPLACE VIEW v_licence_applications AS
SELECT l.licence_id, l.seller_id, s.business_name, s.rdb_reg_number seller_rdb_number, l.licence_number,
       l.rdb_reg_number licence_rdb_number, l.issue_date, l.expiry_date, l.licence_status, l.submitted_at,
       l.verified_by, u.full_name officer_name, l.decision_at, l.decision_note, l.is_simulated,
       s.seller_status, d.district_name
  FROM seller_licences l
  JOIN sellers s   ON s.seller_id = l.seller_id
  JOIN districts d ON d.district_id = s.district_id
  LEFT JOIN users u ON u.user_id = l.verified_by;

CREATE OR REPLACE VIEW v_alert_queue AS
SELECT a.alert_id, a.seller_id, s.business_name, a.alert_type, a.severity, a.message, a.alert_status,
       a.raised_at, a.related_table, a.related_id, a.resolved_at, a.resolution_note, s.seller_status,
       s.current_trust_score
  FROM compliance_alerts a JOIN sellers s ON s.seller_id = a.seller_id;

CREATE OR REPLACE VIEW v_violation_list AS
SELECT v.violation_id, v.seller_id, s.business_name, v.violation_type, vt.severity, v.violation_date,
       v.description, v.violation_status, v.related_table, v.related_id, v.recorded_at, s.seller_status
  FROM violations v
  JOIN violation_types vt ON vt.violation_type = v.violation_type
  JOIN sellers s ON s.seller_id = v.seller_id;

CREATE OR REPLACE VIEW v_trust_score_history AS
SELECT t.score_id, t.seller_id, s.business_name, t.score_value, t.late_penalty, t.complaint_penalty,
       t.review_penalty, t.violation_penalty, t.delivered_orders, t.late_orders, t.complaints_total,
       t.ack_missed, t.resp_missed, t.suspicious_days, t.active_violations, t.trigger_event, t.calculated_at
  FROM trust_scores t JOIN sellers s ON s.seller_id = t.seller_id;

CREATE OR REPLACE VIEW v_user_accounts AS
SELECT u.user_id, u.username, u.full_name, u.email, u.phone, u.account_status, u.failed_logins,
       u.created_at, u.last_login_at, security_pkg.user_roles_csv(u.user_id) roles
  FROM users u;

CREATE OR REPLACE VIEW v_refunds AS
SELECT r.refund_id, r.order_id, r.customer_id, c.user_id customer_user_id, r.amount_rwf, r.refund_status,
       r.requested_at, r.decided_at, o.late_days,
       (SELECT MIN(oi.seller_id) FROM order_items oi WHERE oi.order_id = r.order_id) seller_id
  FROM refunds r JOIN orders o ON o.order_id = r.order_id JOIN customers c ON c.customer_id = r.customer_id;

CREATE OR REPLACE VIEW v_import_report AS
SELECT r.batch_id, r.import_id, r.entity_name, r.rows_processed, r.rows_imported, r.rows_rejected,
       r.import_status, r.started_at, r.finished_at,
       ROUND(EXTRACT(DAY FROM (r.finished_at - r.started_at)) * 86400
           + EXTRACT(HOUR FROM (r.finished_at - r.started_at)) * 3600
           + EXTRACT(MINUTE FROM (r.finished_at - r.started_at)) * 60
           + EXTRACT(SECOND FROM (r.finished_at - r.started_at)), 2) duration_seconds,
       r.message
  FROM import_runs r;

CREATE OR REPLACE VIEW v_import_reject_reasons AS
SELECT r.batch_id, r.entity_name, j.reason_code, COUNT(*) rejected_rows, MIN(j.reason_detail) example_detail
  FROM import_rejects j JOIN import_runs r ON r.import_id = j.import_id
 GROUP BY r.batch_id, r.entity_name, j.reason_code;

-- ---------------------------------------------------------------------
-- Dashboard views
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_dashboard_kpis AS
SELECT (SELECT COUNT(*) FROM sellers) total_sellers,
       (SELECT COUNT(*) FROM sellers s WHERE seller_pkg.has_valid_licence(s.seller_id) = 'Y') verified_sellers,
       (SELECT COUNT(*) FROM sellers s WHERE seller_pkg.has_valid_licence(s.seller_id) = 'N') unverified_sellers,
       (SELECT COUNT(*) FROM sellers WHERE seller_status = 'SUSPENDED') suspended_sellers,
       (SELECT COUNT(*) FROM sellers WHERE seller_status = 'BLOCKED') blocked_sellers,
       (SELECT COUNT(*) FROM orders) total_orders,
       (SELECT COUNT(*) FROM orders WHERE order_status = 'DELIVERED') delivered_orders,
       (SELECT COUNT(*) FROM orders WHERE is_late = 'Y') late_deliveries,
       (SELECT COUNT(*) FROM complaints) total_complaints,
       (SELECT COUNT(*) FROM complaints WHERE responded_at IS NULL) unanswered_complaints,
       (SELECT COUNT(*) FROM compliance_alerts WHERE alert_status <> 'RESOLVED') open_alerts,
       (SELECT COUNT(*) FROM violations WHERE violation_status <> 'DISMISSED') active_violations,
       (SELECT COUNT(*) FROM suspicious_review_flags) suspicious_review_days,
       (SELECT ROUND(AVG(current_trust_score), 1) FROM sellers) avg_trust_score
  FROM dual;

CREATE OR REPLACE VIEW v_violations_by_category AS
SELECT v.violation_type, vt.severity, COUNT(*) violations,
       SUM(CASE WHEN v.violation_status = 'DISMISSED' THEN 0 ELSE 1 END) active_violations,
       COUNT(DISTINCT v.seller_id) sellers_involved
  FROM violations v JOIN violation_types vt ON vt.violation_type = v.violation_type
 GROUP BY v.violation_type, vt.severity;

CREATE OR REPLACE VIEW v_trust_score_distribution AS
SELECT band, band_order, COUNT(*) sellers
  FROM (SELECT CASE WHEN current_trust_score < 40 THEN '0-39 (suspension zone)'
                    WHEN current_trust_score < 60 THEN '40-59'
                    WHEN current_trust_score < 80 THEN '60-79'
                    WHEN current_trust_score < 90 THEN '80-89'
                    ELSE '90-100' END band,
               CASE WHEN current_trust_score < 40 THEN 1 WHEN current_trust_score < 60 THEN 2
                    WHEN current_trust_score < 80 THEN 3 WHEN current_trust_score < 90 THEN 4 ELSE 5 END band_order
          FROM sellers)
 GROUP BY band, band_order;

-- ---------------------------------------------------------------------
-- Q1. Which sellers break the rules most often, and which rules?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q1_seller_violations AS
SELECT s.seller_id, s.business_name, s.seller_status, s.current_trust_score,
       COUNT(*) total_violations,
       SUM(CASE WHEN v.violation_type = 'RESPONSE_DEADLINE_MISSED' THEN 1 ELSE 0 END) response_deadline_missed,
       SUM(CASE WHEN v.violation_type = 'FAKE_REVIEWS'             THEN 1 ELSE 0 END) fake_reviews,
       SUM(CASE WHEN v.violation_type = 'UNLICENSED_SELLING'       THEN 1 ELSE 0 END) unlicensed_selling,
       SUM(CASE WHEN v.violation_type = 'REFUND_NOT_HONOURED'      THEN 1 ELSE 0 END) refund_not_honoured,
       SUM(CASE WHEN v.violation_type NOT IN ('RESPONSE_DEADLINE_MISSED','FAKE_REVIEWS',
                                              'UNLICENSED_SELLING','REFUND_NOT_HONOURED') THEN 1 ELSE 0 END) other_violations,
       (SELECT COUNT(*) FROM compliance_alerts a WHERE a.seller_id = s.seller_id
           AND a.alert_type = 'ACK_DEADLINE_MISSED') ack_deadline_alerts,
       DENSE_RANK() OVER (ORDER BY COUNT(*) DESC) violation_rank
  FROM violations v JOIN sellers s ON s.seller_id = v.seller_id
 WHERE v.violation_status <> 'DISMISSED'
 GROUP BY s.seller_id, s.business_name, s.seller_status, s.current_trust_score;

-- ---------------------------------------------------------------------
-- Q2. How quickly are complaints acknowledged and answered?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q2_complaint_timeliness AS
SELECT complaint_source, handling_simulated,
       COUNT(*) complaints,
       ROUND(AVG(hours_to_ack), 1) avg_hours_to_ack,
       ROUND(MEDIAN(hours_to_ack), 1) median_hours_to_ack,
       ROUND(AVG(days_to_response), 1) avg_days_to_response,
       ROUND(MEDIAN(days_to_response), 1) median_days_to_response,
       SUM(CASE WHEN ack_missed = 'Y' THEN 1 ELSE 0 END) missed_ack_deadline,
       ROUND(100 * SUM(CASE WHEN ack_missed = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 2) pct_missed_ack,
       SUM(CASE WHEN response_missed = 'Y' THEN 1 ELSE 0 END) missed_response_deadline,
       ROUND(100 * SUM(CASE WHEN response_missed = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 2) pct_missed_response
  FROM v_complaint_status
 GROUP BY complaint_source, handling_simulated;

CREATE OR REPLACE VIEW v_q2_timeliness_by_month AS
SELECT TRUNC(filed_at, 'MM') month_start, COUNT(*) complaints,
       ROUND(AVG(hours_to_ack), 1) avg_hours_to_ack,
       ROUND(AVG(days_to_response), 1) avg_days_to_response,
       SUM(CASE WHEN ack_missed = 'Y' THEN 1 ELSE 0 END) missed_ack,
       SUM(CASE WHEN response_missed = 'Y' THEN 1 ELSE 0 END) missed_response
  FROM v_complaint_status
 GROUP BY TRUNC(filed_at, 'MM');

-- ---------------------------------------------------------------------
-- Q3. Which sellers show suspicious review patterns?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q3_suspicious_reviews AS
SELECT s.seller_id, s.business_name, s.seller_status, s.current_trust_score,
       COUNT(f.flag_id) flagged_days,
       MAX(f.five_star_count) max_five_star_in_one_day,
       MIN(f.review_day) first_flagged_day, MAX(f.review_day) last_flagged_day,
       (SELECT COUNT(*) FROM reviews r WHERE r.seller_id = s.seller_id) total_reviews,
       (SELECT COUNT(*) FROM reviews r WHERE r.seller_id = s.seller_id AND r.review_score = 5) five_star_reviews,
       (SELECT COUNT(*) FROM reviews r WHERE r.seller_id = s.seller_id AND r.is_suspicious = 'Y') suspicious_reviews
  FROM suspicious_review_flags f JOIN sellers s ON s.seller_id = f.seller_id
 GROUP BY s.seller_id, s.business_name, s.seller_status, s.current_trust_score;

-- ---------------------------------------------------------------------
-- Q4. What percentage of orders are delivered late, and where?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q4_late_by_district AS
SELECT d.district_id, d.district_name, d.province,
       COUNT(*) delivered_orders,
       SUM(CASE WHEN o.is_late = 'Y' THEN 1 ELSE 0 END) late_orders,
       ROUND(100 * SUM(CASE WHEN o.is_late = 'Y' THEN 1 ELSE 0 END) / COUNT(*), 2) late_pct,
       ROUND(AVG(CASE WHEN o.is_late = 'Y' THEN o.late_days END), 1) avg_days_late,
       ROUND(AVG(o.delivered_ts - o.purchase_ts), 1) avg_delivery_days
  FROM orders o
  JOIN customers c ON c.customer_id = o.customer_id
  JOIN districts d ON d.district_id = c.district_id
 WHERE o.order_status = 'DELIVERED'
 GROUP BY d.district_id, d.district_name, d.province;

CREATE OR REPLACE VIEW v_q4_late_overall AS
SELECT COUNT(*) delivered_orders,
       SUM(CASE WHEN is_late = 'Y' THEN 1 ELSE 0 END) late_orders,
       ROUND(100 * SUM(CASE WHEN is_late = 'Y' THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 2) late_pct
  FROM orders WHERE order_status = 'DELIVERED';

-- ---------------------------------------------------------------------
-- Q5. Do late deliveries lead to more complaints and lower scores?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q5_late_vs_complaints AS
SELECT CASE WHEN o.is_late = 'Y' THEN 'LATE' ELSE 'ON TIME' END delivery_group,
       COUNT(*) delivered_orders,
       SUM(CASE WHEN c.order_id IS NOT NULL THEN 1 ELSE 0 END) orders_with_complaint,
       ROUND(100 * SUM(CASE WHEN c.order_id IS NOT NULL THEN 1 ELSE 0 END) / COUNT(*), 2) complaint_rate_pct,
       COUNT(r.review_id) reviewed_orders,
       ROUND(AVG(r.review_score), 2) avg_review_score,
       ROUND(100 * SUM(CASE WHEN r.review_score <= 2 THEN 1 ELSE 0 END) / NULLIF(COUNT(r.review_id), 0), 2) pct_1_2_star
  FROM orders o
  LEFT JOIN (SELECT DISTINCT order_id FROM complaints) c ON c.order_id = o.order_id
  LEFT JOIN reviews r ON r.order_id = o.order_id
 WHERE o.order_status = 'DELIVERED'
 GROUP BY CASE WHEN o.is_late = 'Y' THEN 'LATE' ELSE 'ON TIME' END;

CREATE OR REPLACE VIEW v_q5_by_days_late AS
SELECT bucket, bucket_order, COUNT(*) delivered_orders,
       ROUND(100 * SUM(has_complaint) / COUNT(*), 2) complaint_rate_pct,
       ROUND(AVG(review_score), 2) avg_review_score
  FROM (SELECT CASE WHEN o.late_days = 0 THEN 'On time' WHEN o.late_days <= 3 THEN '1-3 days late'
                    WHEN o.late_days <= 7 THEN '4-7 days late' WHEN o.late_days <= 14 THEN '8-14 days late'
                    ELSE '15+ days late' END bucket,
               CASE WHEN o.late_days = 0 THEN 1 WHEN o.late_days <= 3 THEN 2 WHEN o.late_days <= 7 THEN 3
                    WHEN o.late_days <= 14 THEN 4 ELSE 5 END bucket_order,
               CASE WHEN EXISTS (SELECT 1 FROM complaints c WHERE c.order_id = o.order_id) THEN 1 ELSE 0 END has_complaint,
               (SELECT r.review_score FROM reviews r WHERE r.order_id = o.order_id) review_score
          FROM orders o WHERE o.order_status = 'DELIVERED')
 GROUP BY bucket, bucket_order;

-- Correlation coefficient between days late and review score
CREATE OR REPLACE VIEW v_q5_correlation AS
SELECT ROUND(CORR(o.late_days, r.review_score), 4) corr_days_late_vs_score,
       COUNT(*) reviewed_delivered_orders
  FROM orders o JOIN reviews r ON r.order_id = o.order_id
 WHERE o.order_status = 'DELIVERED';

-- ---------------------------------------------------------------------
-- Q6. Monthly complaint series and forecasts
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_q6_monthly_complaints AS
SELECT m.month_start, m.orders_placed, NVL(c.complaints, 0) complaints,
       CASE WHEN m.orders_placed >= (SELECT config_value FROM system_config WHERE config_key = 'PRED_MIN_MONTH_SHARE')
                                    * (SELECT MEDIAN(n) FROM (SELECT COUNT(*) n FROM orders GROUP BY TRUNC(purchase_ts, 'MM')))
            THEN 'Y' ELSE 'N' END complete_month
  FROM (SELECT TRUNC(purchase_ts, 'MM') month_start, COUNT(*) orders_placed
          FROM orders GROUP BY TRUNC(purchase_ts, 'MM')) m
  LEFT JOIN (SELECT TRUNC(filed_at, 'MM') month_start, COUNT(*) complaints
               FROM complaints GROUP BY TRUNC(filed_at, 'MM')) c ON c.month_start = m.month_start;

CREATE OR REPLACE VIEW v_q6_predictions AS
SELECT p.run_id, r.run_at, r.first_month, r.last_month, r.months_used, r.test_months, r.ma_window,
       r.best_method, p.method, p.prediction_kind, p.target_month, p.predicted_value, p.actual_value,
       p.abs_error, p.mae, p.is_best, p.model_params
  FROM predictions p JOIN prediction_runs r ON r.run_id = p.run_id;

CREATE OR REPLACE VIEW v_q6_latest_forecast AS
SELECT * FROM v_q6_predictions
 WHERE run_id = (SELECT MAX(run_id) FROM prediction_runs) AND prediction_kind = 'FORECAST';

-- Forecast warnings for Compliance Officers (newest first in the app)
CREATE OR REPLACE VIEW v_forecast_warnings AS
SELECT w.warning_id, w.run_id, w.target_month, w.method, w.predicted_value, w.mae, w.baseline_value,
       w.pct_above, w.severity, w.message, w.warning_status, w.raised_at,
       w.acknowledged_at, u.full_name acknowledged_by_name, w.ack_note
  FROM forecast_warnings w LEFT JOIN users u ON u.user_id = w.acknowledged_by;

-- ---------------------------------------------------------------------
-- RICA inspector views (read-only evidence)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_rica_evidence AS
SELECT e.evidence_id, e.seller_id, s.business_name, s.seller_status current_seller_status,
       e.evidence_type, e.related_table, e.related_id, e.summary,
       e.seller_status_at_time, e.trust_score_at_time, e.recorded_by, u.full_name recorded_by_name, e.recorded_at
  FROM evidence_records e
  JOIN sellers s ON s.seller_id = e.seller_id
  LEFT JOIN users u ON u.user_id = e.recorded_by;

CREATE OR REPLACE VIEW v_rica_violations AS
SELECT * FROM v_violation_list;

CREATE OR REPLACE VIEW v_rica_decisions AS
SELECT d.decision_id, d.seller_id, s.business_name, d.decision_type, d.reason, d.alert_id, d.violation_id,
       d.decided_by, NVL(u.full_name, 'SYSTEM (automatic)') decided_by_name, d.decided_at
  FROM compliance_decisions d
  JOIN sellers s ON s.seller_id = d.seller_id
  LEFT JOIN users u ON u.user_id = d.decided_by;

CREATE OR REPLACE VIEW v_rica_audit AS
SELECT a.audit_id, a.action_ts, a.app_user_id, u.username app_username, a.db_user, a.action, a.table_name,
       a.record_id, a.old_value, a.new_value, a.compliance_decision, a.outcome
  FROM audit_logs a LEFT JOIN users u ON u.user_id = a.app_user_id;

CREATE OR REPLACE VIEW v_rica_compliance_report AS
SELECT s.seller_id, s.business_name, d.district_name, s.seller_status, s.current_trust_score,
       (SELECT COUNT(*) FROM violations v WHERE v.seller_id = s.seller_id AND v.violation_status <> 'DISMISSED') active_violations,
       (SELECT COUNT(*) FROM complaints c WHERE c.seller_id = s.seller_id) complaints,
       (SELECT COUNT(*) FROM compliance_alerts a WHERE a.seller_id = s.seller_id) alerts,
       (SELECT COUNT(*) FROM suspicious_review_flags f WHERE f.seller_id = s.seller_id) suspicious_review_days,
       (SELECT COUNT(*) FROM evidence_records e WHERE e.seller_id = s.seller_id) evidence_items
  FROM sellers s JOIN districts d ON d.district_id = s.district_id;

-- ---------------------------------------------------------------------
-- AI assistant views: no customer identities, no hashes, no audit detail
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW ai_seller_compliance AS
SELECT s.seller_id, s.business_name, d.district_name, d.province, s.seller_status, s.status_reason,
       s.current_trust_score, s.is_test_data,
       (SELECT l.licence_status FROM seller_licences l
         WHERE l.licence_id = (SELECT MAX(l2.licence_id) FROM seller_licences l2 WHERE l2.seller_id = s.seller_id)) licence_status,
       (SELECT COUNT(*) FROM violations v WHERE v.seller_id = s.seller_id AND v.violation_status <> 'DISMISSED') active_violations,
       (SELECT COUNT(*) FROM complaints c WHERE c.seller_id = s.seller_id) complaints,
       (SELECT COUNT(*) FROM suspicious_review_flags f WHERE f.seller_id = s.seller_id) suspicious_review_days
  FROM sellers s JOIN districts d ON d.district_id = s.district_id;

CREATE OR REPLACE VIEW ai_trust_score_breakdown AS
SELECT t.seller_id, t.score_value, t.late_penalty, t.complaint_penalty, t.review_penalty, t.violation_penalty,
       t.delivered_orders, t.late_orders, t.complaints_total, t.ack_missed, t.resp_missed,
       t.suspicious_days, t.active_violations, t.trigger_event, t.calculated_at
  FROM trust_scores t
 WHERE t.score_id = (SELECT MAX(t2.score_id) FROM trust_scores t2 WHERE t2.seller_id = t.seller_id);

CREATE OR REPLACE VIEW ai_violations AS
SELECT v.violation_id, v.seller_id, s.business_name, v.violation_type, vt.severity, v.violation_date,
       v.violation_status, v.description
  FROM violations v JOIN violation_types vt ON vt.violation_type = v.violation_type
  JOIN sellers s ON s.seller_id = v.seller_id;

CREATE OR REPLACE VIEW ai_violations_by_type      AS SELECT * FROM v_violations_by_category;
CREATE OR REPLACE VIEW ai_top_violators           AS SELECT * FROM v_q1_seller_violations;
CREATE OR REPLACE VIEW ai_complaint_timeliness    AS SELECT * FROM v_q2_complaint_timeliness;
CREATE OR REPLACE VIEW ai_suspicious_reviews      AS SELECT * FROM v_q3_suspicious_reviews;
CREATE OR REPLACE VIEW ai_late_by_district        AS SELECT * FROM v_q4_late_by_district;
CREATE OR REPLACE VIEW ai_late_vs_complaints      AS SELECT * FROM v_q5_late_vs_complaints;
CREATE OR REPLACE VIEW ai_monthly_complaints      AS SELECT * FROM v_q6_monthly_complaints;
CREATE OR REPLACE VIEW ai_complaint_forecast      AS SELECT * FROM v_q6_predictions;
CREATE OR REPLACE VIEW ai_kpis                    AS SELECT * FROM v_dashboard_kpis;
CREATE OR REPLACE VIEW ai_trust_score_distribution AS SELECT * FROM v_trust_score_distribution;
CREATE OR REPLACE VIEW ai_business_rules AS
SELECT config_key, config_value, description FROM system_config
 WHERE config_key NOT LIKE 'SIM\_%' ESCAPE '\';

PROMPT 15_views.sql completed
