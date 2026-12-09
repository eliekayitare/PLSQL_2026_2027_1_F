-- ============================================================================
-- PROJECT: RWANDA NATIONAL HEALTH FACILITY & MEDICAL SUPPLY TRACKING SYSTEM
-- STUDENT: Carmel Niyokwizigirwa (ID: 29559)
-- COURSE:  INSY 8311 - Database Development with PL/SQL
-- PHASE 5: Analytical Views & Restricted Read-Only AI Access (RHF_AI_READONLY)
-- ============================================================================

SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- ============================================================================
-- VIEW 1 (Question 1): Health Facility Distribution & Healthcare Access by District
-- ============================================================================
CREATE OR REPLACE VIEW vw_facility_coverage_by_district AS
SELECT p.province_name,
       d.district_id,
       d.district_name,
       d.total_population,
       d.hospital_access_60m_pct,
       d.phc_access_60m_pct,
       d.is_rural_priority,
       COUNT(hf.facility_id) AS total_facilities,
       SUM(CASE WHEN hf.facility_type = 'HOSPITAL'      THEN 1 ELSE 0 END) AS hospital_count,
       SUM(CASE WHEN hf.facility_type = 'HEALTH_CENTER' THEN 1 ELSE 0 END) AS health_center_count,
       SUM(CASE WHEN hf.facility_type = 'CLINIC'        THEN 1 ELSE 0 END) AS clinic_count,
       SUM(CASE WHEN hf.facility_type = 'PHARMACY'      THEN 1 ELSE 0 END) AS pharmacy_count
  FROM provinces p
  JOIN districts d          ON p.province_id = d.province_id
  LEFT JOIN health_facilities hf ON d.district_id = hf.district_id
 GROUP BY p.province_name, d.district_id, d.district_name, d.total_population,
          d.hospital_access_60m_pct, d.phc_access_60m_pct, d.is_rural_priority;

-- ============================================================================
-- VIEW 2 (Question 2): Clinical Triage Workload & Average Waiting Times
-- ============================================================================
CREATE OR REPLACE VIEW vw_clinical_triage_performance AS
SELECT hf.facility_id,
       hf.facility_name,
       hf.facility_type,
       NVL(d.district_name, 'Unassigned District') AS district_name,
       c.triage_priority,
       COUNT(c.consultation_id) AS total_consultations,
       ROUND(AVG(c.wait_time_minutes), 2) AS avg_wait_minutes,
       MAX(c.wait_time_minutes) AS max_wait_minutes,
       SUM(CASE WHEN c.consultation_status = 'FINALIZED' THEN 1 ELSE 0 END) AS finalized_count
  FROM consultations c
  JOIN health_facilities hf ON c.facility_id = hf.facility_id
  LEFT JOIN districts d     ON hf.district_id = d.district_id
 GROUP BY hf.facility_id, hf.facility_name, hf.facility_type,
          d.district_name, c.triage_priority;

-- ============================================================================
-- VIEW 3 (Question 3): Real-Time Facility Medicine Inventory & Stockout Risk
-- ============================================================================
CREATE OR REPLACE VIEW vw_pharmacy_stock_health AS
SELECT fi.inventory_id,
       hf.facility_id,
       hf.facility_name,
       hf.facility_type,
       NVL(d.district_name, 'Unassigned District') AS district_name,
       mc.category_name,
       m.medicine_id,
       m.drug_code,
       m.generic_name,
       m.unit_of_measure,
       fi.quantity_on_hand,
       fi.reorder_threshold,
       CASE
           WHEN fi.quantity_on_hand = 0                    THEN 'STOCK_OUT'
           WHEN fi.quantity_on_hand < fi.reorder_threshold THEN 'LOW_STOCK'
           ELSE 'ADEQUATE'
       END AS stock_status,
       ROUND(fi.quantity_on_hand * m.unit_cost_rwf, 2) AS stock_value_rwf
  FROM facility_inventory fi
  JOIN health_facilities hf   ON fi.facility_id = hf.facility_id
  LEFT JOIN districts d       ON hf.district_id = d.district_id
  JOIN medicines m            ON fi.medicine_id = m.medicine_id
  JOIN medicine_categories mc ON m.category_id  = mc.category_id;

-- ============================================================================
-- VIEW 4 (Question 4): Monthly Dispensation Trends & Essential Drug Consumption
-- ============================================================================
CREATE OR REPLACE VIEW vw_monthly_medicine_demand AS
SELECT TO_CHAR(dp.dispensed_at, 'YYYY-MM') AS dispensation_month,
       mc.category_name,
       m.medicine_id,
       m.drug_code,
       m.generic_name,
       COUNT(dp.dispensation_id) AS dispensation_transactions,
       SUM(dp.quantity_dispensed) AS total_units_dispensed,
       ROUND(SUM(dp.quantity_dispensed * m.unit_cost_rwf), 2) AS total_dispensed_value_rwf
  FROM dispensations dp
  JOIN medicines m            ON dp.medicine_id = m.medicine_id
  JOIN medicine_categories mc ON m.category_id  = mc.category_id
 GROUP BY TO_CHAR(dp.dispensed_at, 'YYYY-MM'),
          mc.category_name, m.medicine_id, m.drug_code, m.generic_name;

-- ============================================================================
-- VIEW 5 (Question 5): 2-Method Forecast vs. Live Stock Shortage Risk
-- ============================================================================
CREATE OR REPLACE VIEW vw_shortage_forecast_risk AS
SELECT pr.prediction_id,
       hf.facility_id,
       hf.facility_name,
       m.medicine_id,
       m.drug_code,
       m.generic_name,
       pr.target_month,
       pr.model_name,
       pr.predicted_demand,
       pr.model_mae,
       NVL(fi.quantity_on_hand, 0) AS current_stock_on_hand,
       ROUND(NVL(fi.quantity_on_hand, 0) - pr.predicted_demand, 2) AS projected_net_balance,
       pr.shortage_risk_flag
  FROM demand_predictions pr
  JOIN health_facilities hf      ON pr.facility_id = hf.facility_id
  JOIN medicines m               ON pr.medicine_id = m.medicine_id
  LEFT JOIN facility_inventory fi ON pr.facility_id = fi.facility_id
                                 AND pr.medicine_id = fi.medicine_id;

-- ============================================================================
-- VIEW 6: Active System Alerts Summary (for Monitoring & Read-Only AI Q&A)
-- ============================================================================
CREATE OR REPLACE VIEW vw_system_alerts_summary AS
SELECT sa.alert_id,
       hf.facility_name,
       NVL(m.generic_name, 'Clinical Triage / General') AS medicine_or_area,
       sa.alert_type,
       sa.severity,
       sa.alert_message,
       sa.is_resolved,
       sa.created_at
  FROM system_alerts sa
  JOIN health_facilities hf ON sa.facility_id = hf.facility_id
  LEFT JOIN medicines m     ON sa.medicine_id = m.medicine_id;

-- ============================================================================
-- GRANT STRICT READ-ONLY SELECT ONLY ON VIEWS TO RHF_AI_READONLY
-- (Zero access to underlying base tables or DML operations)
-- ============================================================================
GRANT SELECT ON vw_facility_coverage_by_district TO rhf_ai_readonly;
GRANT SELECT ON vw_clinical_triage_performance   TO rhf_ai_readonly;
GRANT SELECT ON vw_pharmacy_stock_health         TO rhf_ai_readonly;
GRANT SELECT ON vw_monthly_medicine_demand       TO rhf_ai_readonly;
GRANT SELECT ON vw_shortage_forecast_risk        TO rhf_ai_readonly;
GRANT SELECT ON vw_system_alerts_summary         TO rhf_ai_readonly;

-- ============================================================================
-- PHASE 5 SQL VERIFICATION QUERY
-- ============================================================================
SELECT view_name, text_length
  FROM user_views
 WHERE view_name LIKE 'VW_%'
 ORDER BY view_name;

SELECT grantee, table_name, privilege
  FROM user_tab_privs
 WHERE grantee = 'RHF_AI_READONLY'
 ORDER BY table_name;