SET SERVEROUTPUT ON
/*
 * File:      07_reports.sql
 * Purpose:   Create pkg_reports (explicit cursor loop for district summaries,
 *            f_non_functional_rate, f_avg_days_open) and read-only reporting views
 *            for the web application (v_water_points_all, v_records_by_origin, v_app_*).
 * Run Order: 07 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

CREATE OR REPLACE PACKAGE pkg_reports AS
    TYPE t_district_summary_rec IS RECORD (
        district_id         NUMBER,
        district_name       VARCHAR2(80),
        province_name       VARCHAR2(80),
        total_points        NUMBER,
        known_status_points NUMBER,
        non_functional_cnt  NUMBER,
        non_functional_rate NUMBER,
        open_requests_cnt   NUMBER,
        avg_days_open       NUMBER
    );
    TYPE t_district_summary_tab IS TABLE OF t_district_summary_rec;

    FUNCTION f_non_functional_rate(p_district_id IN NUMBER DEFAULT NULL) RETURN NUMBER;
    FUNCTION f_avg_days_open(p_district_id IN NUMBER DEFAULT NULL) RETURN NUMBER;
    FUNCTION f_district_summaries RETURN t_district_summary_tab PIPELINED;
    PROCEDURE print_district_summary;
END pkg_reports;
/

CREATE OR REPLACE PACKAGE BODY pkg_reports AS
    FUNCTION f_non_functional_rate(p_district_id IN NUMBER DEFAULT NULL) RETURN NUMBER IS
        v_rate NUMBER;
    BEGIN
        SELECT ROUND(
                   NVL(
                       COUNT(CASE WHEN fs_imp.code = 'NON_FUNCTIONAL' THEN 1 END) /
                       NULLIF(COUNT(CASE WHEN fs_imp.code <> 'UNKNOWN' THEN 1 END), 0),
                       0
                   ),
                   4
               )
          INTO v_rate
          FROM water_point wp
          JOIN functionality_status fs_imp ON fs_imp.status_id = wp.imported_status_id
         WHERE (p_district_id IS NULL OR wp.district_id = p_district_id);

        RETURN v_rate;
    END f_non_functional_rate;

    FUNCTION f_avg_days_open(p_district_id IN NUMBER DEFAULT NULL) RETURN NUMBER IS
        v_avg NUMBER;
    BEGIN
        SELECT ROUND(
                   NVL(
                       AVG(CAST(NVL(mr.closed_at, SYSTIMESTAMP) AS DATE) - CAST(mr.opened_at AS DATE)),
                       0
                   ),
                   2
               )
          INTO v_avg
          FROM maintenance_request mr
          JOIN water_point wp ON wp.point_id = mr.point_id
         WHERE (p_district_id IS NULL OR wp.district_id = p_district_id);

        RETURN v_avg;
    END f_avg_days_open;

    FUNCTION f_district_summaries RETURN t_district_summary_tab PIPELINED IS
        CURSOR c_districts IS
            SELECT d.district_id,
                   d.district_name,
                   p.province_name,
                   COUNT(wp.point_id) AS total_points,
                   COUNT(CASE WHEN fs_imp.code <> 'UNKNOWN' THEN 1 END) AS known_status_points,
                   COUNT(CASE WHEN fs_imp.code = 'NON_FUNCTIONAL' THEN 1 END) AS non_functional_cnt
              FROM district d
              JOIN province p ON p.province_id = d.province_id
              LEFT JOIN water_point wp ON wp.district_id = d.district_id
              LEFT JOIN functionality_status fs_imp ON fs_imp.status_id = wp.imported_status_id
             GROUP BY d.district_id, d.district_name, p.province_name
             ORDER BY d.district_name;

        v_row c_districts%ROWTYPE;
        v_rec t_district_summary_rec;
    BEGIN
        OPEN c_districts;
        LOOP
            FETCH c_districts INTO v_row;
            EXIT WHEN c_districts%NOTFOUND;

            v_rec.district_id         := v_row.district_id;
            v_rec.district_name       := v_row.district_name;
            v_rec.province_name       := v_row.province_name;
            v_rec.total_points        := v_row.total_points;
            v_rec.known_status_points := v_row.known_status_points;
            v_rec.non_functional_cnt  := v_row.non_functional_cnt;

            IF v_row.known_status_points > 0 THEN
                v_rec.non_functional_rate := ROUND(v_row.non_functional_cnt / v_row.known_status_points, 4);
            ELSE
                v_rec.non_functional_rate := 0;
            END IF;

            SELECT COUNT(*)
              INTO v_rec.open_requests_cnt
              FROM maintenance_request mr
              JOIN water_point wp ON wp.point_id = mr.point_id
             WHERE wp.district_id = v_row.district_id
               AND mr.status IN ('OPEN', 'ASSIGNED');

            v_rec.avg_days_open := f_avg_days_open(v_row.district_id);

            PIPE ROW (v_rec);
        END LOOP;
        CLOSE c_districts;
        RETURN;
    EXCEPTION
        WHEN OTHERS THEN
            IF c_districts%ISOPEN THEN
                CLOSE c_districts;
            END IF;
            RAISE;
    END f_district_summaries;

    PROCEDURE print_district_summary IS
        CURSOR c_dist IS
            SELECT d.district_id, d.district_name, p.province_name
              FROM district d
              JOIN province p ON p.province_id = d.province_id
             ORDER BY d.district_name;

        v_dist_id   district.district_id%TYPE;
        v_dist_name district.district_name%TYPE;
        v_prov_name province.province_name%TYPE;
        v_rate      NUMBER;
        v_days      NUMBER;
    BEGIN
        OPEN c_dist;
        LOOP
            FETCH c_dist INTO v_dist_id, v_dist_name, v_prov_name;
            EXIT WHEN c_dist%NOTFOUND;

            v_rate := f_non_functional_rate(v_dist_id);
            v_days := f_avg_days_open(v_dist_id);
            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_dist_name, 16) || ' | ' ||
                RPAD(v_prov_name, 13) || ' | NF Rate=' ||
                TO_CHAR(v_rate * 100, '990.0') || '% | Avg Days Open=' ||
                TO_CHAR(v_days, '990.00')
            );
        END LOOP;
        CLOSE c_dist;
    EXCEPTION
        WHEN OTHERS THEN
            IF c_dist%ISOPEN THEN
                CLOSE c_dist;
            END IF;
            RAISE;
    END print_district_summary;
END pkg_reports;
/

CREATE OR REPLACE VIEW v_water_points_all AS
SELECT wp.point_id,
       wp.source_code,
       wp.source_id,
       wp.point_name,
       d.district_id,
       d.district_name,
       p.province_id,
       p.province_name,
       wst.type_id,
       wst.type_code AS source_type_code,
       wst.label AS source_type_label,
       fs_imp.code AS imported_status,
       fs_rep.code AS reported_status,
       COALESCE(fs_rep.code, fs_imp.code) AS effective_status,
       wp.install_year,
       wp.latitude,
       wp.longitude,
       wp.data_origin,
       wp.report_date,
       wp.last_reported_at,
       wp.created_at
  FROM water_point wp
  JOIN district d ON d.district_id = wp.district_id
  JOIN province p ON p.province_id = d.province_id
  JOIN water_source_type wst ON wst.type_id = wp.type_id
  JOIN functionality_status fs_imp ON fs_imp.status_id = wp.imported_status_id
  LEFT JOIN functionality_status fs_rep ON fs_rep.status_id = wp.reported_status_id;

CREATE OR REPLACE VIEW v_records_by_origin AS
SELECT 'WATER_POINT' AS table_name, data_origin, COUNT(*) AS record_count
  FROM water_point
 GROUP BY data_origin
UNION ALL
SELECT 'APP_USER', data_origin, COUNT(*)
  FROM app_user
 GROUP BY data_origin
UNION ALL
SELECT 'MAINTENANCE_REQUEST', data_origin, COUNT(*)
  FROM maintenance_request
 GROUP BY data_origin;

CREATE OR REPLACE VIEW v_app_districts AS
SELECT d.district_id, d.district_name, p.province_id, p.province_name
  FROM district d
  JOIN province p ON p.province_id = d.province_id;

CREATE OR REPLACE VIEW v_app_source_types AS
SELECT type_id, type_code, label
  FROM water_source_type;

CREATE OR REPLACE VIEW v_app_statuses AS
SELECT status_id, code, label, is_working
  FROM functionality_status;

CREATE OR REPLACE VIEW v_app_demo_accounts AS
SELECT u.user_id,
       u.full_name,
       r.role_code,
       d.district_name,
       u.email,
       u.is_active,
       u.data_origin
  FROM app_user u
  JOIN role r ON r.role_id = u.role_id
  LEFT JOIN district d ON d.district_id = u.district_id
 WHERE u.data_origin = 'TEST_DATA';

CREATE OR REPLACE VIEW v_app_users AS
SELECT u.user_id,
       u.full_name,
       r.role_code,
       u.district_id,
       d.district_name,
       u.email,
       u.is_active,
       u.data_origin,
       u.created_at
  FROM app_user u
  JOIN role r ON r.role_id = u.role_id
  LEFT JOIN district d ON d.district_id = u.district_id;

CREATE OR REPLACE VIEW v_app_requests AS
SELECT mr.request_id,
       mr.point_id,
       wp.source_code,
       wp.point_name,
       wp.district_id,
       d.district_name,
       p.province_name,
       mr.opened_by,
       ou.full_name AS opened_by_name,
       mr.description,
       mr.status,
       mr.data_origin,
       mr.opened_at,
       mr.closed_at,
       ROUND(CAST(NVL(mr.closed_at, SYSTIMESTAMP) AS DATE) - CAST(mr.opened_at AS DATE), 2) AS days_open,
       asg.technician_id,
       tu.full_name AS technician_name,
       asg.assigned_at,
       cls.closing_note,
       cu.full_name AS closed_by_name
  FROM maintenance_request mr
  JOIN water_point wp ON wp.point_id = mr.point_id
  JOIN district d ON d.district_id = wp.district_id
  JOIN province p ON p.province_id = d.province_id
  JOIN app_user ou ON ou.user_id = mr.opened_by
  LEFT JOIN assignment asg ON asg.request_id = mr.request_id AND asg.is_active = 'Y'
  LEFT JOIN app_user tu ON tu.user_id = asg.technician_id
  LEFT JOIN closure cls ON cls.request_id = mr.request_id
  LEFT JOIN app_user cu ON cu.user_id = cls.closed_by;

CREATE OR REPLACE VIEW v_app_alerts AS
SELECT a.alert_id,
       a.point_id,
       wp.source_code,
       wp.point_name,
       wp.district_id,
       d.district_name,
       p.province_name,
       a.alert_type,
       a.message,
       a.is_resolved,
       a.resolved_by,
       ru.full_name AS resolved_by_name,
       wp.data_origin,
       a.created_at,
       a.resolved_at
  FROM alert a
  JOIN water_point wp ON wp.point_id = a.point_id
  JOIN district d ON d.district_id = wp.district_id
  JOIN province p ON p.province_id = d.province_id
  LEFT JOIN app_user ru ON ru.user_id = a.resolved_by;

CREATE OR REPLACE VIEW v_app_audit_log AS
SELECT al.audit_id,
       al.table_name,
       al.record_id,
       al.action,
       al.old_value,
       al.new_value,
       al.app_user_id,
       au.full_name AS app_user_name,
       al.db_user,
       al.changed_at
  FROM audit_log al
  LEFT JOIN app_user au ON au.user_id = al.app_user_id;

CREATE OR REPLACE VIEW v_app_load_runs AS
SELECT lr.load_run_id,
       ds.source_name,
       ds.source_url,
       ds.download_date,
       ds.sha256,
       ds.verified_row_count,
       lr.started_at,
       lr.finished_at,
       lr.rows_read,
       lr.rows_loaded,
       lr.rows_rejected,
       lr.status
  FROM load_run lr
  JOIN data_source ds ON ds.source_id = lr.source_id;

CREATE OR REPLACE VIEW v_app_rejected_rows AS
SELECT rr.reject_id,
       rr.load_run_id,
       rr.staging_row_no,
       rr.reason_code,
       rr.reason_text,
       rr.raw_payload,
       rr.rejected_at
  FROM rejected_rows rr;

GRANT EXECUTE ON pkg_reports TO aquatrack_app;
GRANT SELECT ON v_water_points_all TO aquatrack_app;
GRANT SELECT ON v_records_by_origin TO aquatrack_app;
GRANT SELECT ON v_app_districts TO aquatrack_app;
GRANT SELECT ON v_app_source_types TO aquatrack_app;
GRANT SELECT ON v_app_statuses TO aquatrack_app;
GRANT SELECT ON v_app_demo_accounts TO aquatrack_app;
GRANT SELECT ON v_app_users TO aquatrack_app;
GRANT SELECT ON v_app_requests TO aquatrack_app;
GRANT SELECT ON v_app_alerts TO aquatrack_app;
GRANT SELECT ON v_app_audit_log TO aquatrack_app;
GRANT SELECT ON v_app_load_runs TO aquatrack_app;
GRANT SELECT ON v_app_rejected_rows TO aquatrack_app;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('PKG_REPORTS', 'V_WATER_POINTS_ALL', 'V_RECORDS_BY_ORIGIN')
ORDER BY object_name, object_type;
