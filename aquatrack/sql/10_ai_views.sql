SET SERVEROUTPUT ON
/*
 * File:      10_ai_views.sql
 * Purpose:   Create read-only v_ai_* views for Ask AquaTrack and grant SELECT on
 *            ONLY the v_ai_* views to AI_READER (never exposing emails, password hashes,
 *            or raw audit logs). Also grant SELECT on v_ai_* to AQUATRACK_APP.
 * Run Order: 10 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

CREATE OR REPLACE VIEW v_ai_district_summary AS
SELECT d.district_name,
       p.province_name,
       COUNT(wp.point_id) AS total_points,
       COUNT(CASE WHEN wp.data_origin = 'WPDX_IMPORT' THEN 1 END) AS imported_points,
       COUNT(CASE WHEN wp.data_origin = 'APP_SUBMISSION' THEN 1 END) AS app_submitted_points,
       COUNT(CASE WHEN wp.data_origin = 'TEST_DATA' THEN 1 END) AS test_points,
       COUNT(CASE WHEN fs_imp.code = 'FUNCTIONAL' THEN 1 END) AS functional_count,
       COUNT(CASE WHEN fs_imp.code = 'PARTIAL' THEN 1 END) AS partial_count,
       COUNT(CASE WHEN fs_imp.code = 'NON_FUNCTIONAL' THEN 1 END) AS non_functional_count,
       COUNT(CASE WHEN fs_imp.code = 'UNKNOWN' THEN 1 END) AS unknown_count,
       ROUND(
           NVL(
               COUNT(CASE WHEN fs_imp.code = 'NON_FUNCTIONAL' THEN 1 END) * 100 /
               NULLIF(COUNT(CASE WHEN fs_imp.code <> 'UNKNOWN' THEN 1 END), 0),
               0
           ),
           2
       ) AS non_functional_rate_pct,
       (
           SELECT COUNT(*)
             FROM maintenance_request mr
             JOIN water_point w2 ON w2.point_id = mr.point_id
            WHERE w2.district_id = d.district_id
              AND mr.status IN ('OPEN', 'ASSIGNED')
       ) AS open_requests,
       (
           SELECT COUNT(*)
             FROM alert a
             JOIN water_point w3 ON w3.point_id = a.point_id
            WHERE w3.district_id = d.district_id
              AND a.is_resolved = 'N'
       ) AS unresolved_alerts
  FROM district d
  JOIN province p ON p.province_id = d.province_id
  LEFT JOIN water_point wp ON wp.district_id = d.district_id
  LEFT JOIN functionality_status fs_imp ON fs_imp.status_id = wp.imported_status_id
 GROUP BY d.district_id, d.district_name, p.province_name;

CREATE OR REPLACE VIEW v_ai_point_status AS
SELECT wp.point_id,
       wp.source_code,
       wp.point_name,
       d.district_name,
       p.province_name,
       wst.label AS water_source_type,
       wp.install_year,
       fs_imp.code AS imported_status,
       fs_rep.code AS reported_status,
       COALESCE(fs_rep.code, fs_imp.code) AS effective_status,
       wp.data_origin,
       wp.last_reported_at
  FROM water_point wp
  JOIN district d ON d.district_id = wp.district_id
  JOIN province p ON p.province_id = d.province_id
  JOIN water_source_type wst ON wst.type_id = wp.type_id
  JOIN functionality_status fs_imp ON fs_imp.status_id = wp.imported_status_id
  LEFT JOIN functionality_status fs_rep ON fs_rep.status_id = wp.reported_status_id;

CREATE OR REPLACE VIEW v_ai_open_requests AS
SELECT mr.request_id,
       mr.point_id,
       wp.source_code,
       wp.point_name,
       d.district_name,
       p.province_name,
       mr.status,
       mr.description,
       mr.data_origin,
       mr.opened_at,
       ROUND(CAST(SYSTIMESTAMP AS DATE) - CAST(mr.opened_at AS DATE), 2) AS days_open,
       CASE WHEN asg.assignment_id IS NOT NULL THEN 'Y' ELSE 'N' END AS has_assigned_technician
  FROM maintenance_request mr
  JOIN water_point wp ON wp.point_id = mr.point_id
  JOIN district d ON d.district_id = wp.district_id
  JOIN province p ON p.province_id = d.province_id
  LEFT JOIN assignment asg ON asg.request_id = mr.request_id AND asg.is_active = 'Y'
 WHERE mr.status IN ('OPEN', 'ASSIGNED');

CREATE OR REPLACE VIEW v_ai_predictions AS
WITH ranked AS (
    SELECT pr.prediction_id,
           pr.point_id,
           pr.model_name,
           pr.run_id,
           pr.risk_score,
           pr.created_at,
           ROW_NUMBER() OVER (
               PARTITION BY pr.point_id
               ORDER BY pr.created_at DESC, pr.prediction_id DESC
           ) AS rn
      FROM prediction pr
)
SELECT rk.prediction_id,
       rk.point_id,
       wp.source_code,
       wp.point_name,
       d.district_name,
       p.province_name,
       wst.label AS water_source_type,
       wp.install_year,
       rk.model_name,
       rk.run_id,
       rk.risk_score,
       wp.data_origin,
       rk.created_at
  FROM ranked rk
  JOIN water_point wp ON wp.point_id = rk.point_id
  JOIN district d ON d.district_id = wp.district_id
  JOIN province p ON p.province_id = d.province_id
  JOIN water_source_type wst ON wst.type_id = wp.type_id
 WHERE rk.rn = 1;

CREATE OR REPLACE VIEW v_ai_alerts AS
SELECT a.alert_id,
       a.point_id,
       wp.source_code,
       wp.point_name,
       d.district_name,
       p.province_name,
       a.alert_type,
       a.message,
       a.is_resolved,
       wp.data_origin,
       a.created_at,
       a.resolved_at
  FROM alert a
  JOIN water_point wp ON wp.point_id = a.point_id
  JOIN district d ON d.district_id = wp.district_id
  JOIN province p ON p.province_id = d.province_id;

GRANT SELECT ON v_ai_district_summary TO ai_reader;
GRANT SELECT ON v_ai_point_status TO ai_reader;
GRANT SELECT ON v_ai_open_requests TO ai_reader;
GRANT SELECT ON v_ai_predictions TO ai_reader;
GRANT SELECT ON v_ai_alerts TO ai_reader;

GRANT SELECT ON v_ai_district_summary TO aquatrack_app;
GRANT SELECT ON v_ai_point_status TO aquatrack_app;
GRANT SELECT ON v_ai_open_requests TO aquatrack_app;
GRANT SELECT ON v_ai_predictions TO aquatrack_app;
GRANT SELECT ON v_ai_alerts TO aquatrack_app;

SELECT view_name
FROM user_views
WHERE view_name LIKE 'V\_AI\_%' ESCAPE '\'
ORDER BY view_name;
