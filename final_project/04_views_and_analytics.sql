-- ============================================================================
-- KU_WAD Reporting Views & Dashboard Analytics
-- ============================================================================

-- 1. MASTER OPERATIONAL VIEW: Reports + Geography + Tasks + Staff
CREATE OR REPLACE VIEW vw_report_operations AS
SELECT
    r.report_id,
    r.created_at AS reported_at,
    r.updated_at,
    r.resolved_at,
    d.province_name,
    d.district_name,
    s.sector_name,
    c.cell_id,
    c.cell_name,
    c.drainage_risk,
    r.reporter_name,
    r.reporter_phone,
    r.waste_category,
    r.severity_level,
    r.status AS report_status,
    r.description,
    adm.full_name AS handled_by_admin_name,
    t.task_id,
    t.assigned_officer AS officer_id,
    offc.full_name AS officer_name,
    t.collected_kg,
    t.task_status
FROM waste_reports r
JOIN cells c
    ON r.cell_id = c.cell_id
JOIN sectors s
    ON c.sector_id = s.sector_id
JOIN districts d
    ON s.district_id = d.district_id
LEFT JOIN users adm
    ON r.handled_by_admin = adm.user_id
LEFT JOIN collection_tasks t
    ON r.report_id = t.report_id
LEFT JOIN users offc
    ON t.assigned_officer = offc.user_id;

-- 2. CELL RISK & DRAINAGE HOTSPOT DASHBOARD VIEW
CREATE OR REPLACE VIEW vw_cell_risk_dashboard AS
SELECT
    c.cell_id,
    c.cell_name,
    s.sector_name,
    d.district_name,
    d.province_name,
    c.est_households,
    c.drainage_risk,
    COUNT(r.report_id) AS total_reports,
    NVL(SUM(CASE WHEN NVL(r.status, 'OPEN') <> 'RESOLVED' THEN 1 ELSE 0 END), 0)  AS open_reports,
    NVL(SUM(CASE WHEN r.status = 'RESOLVED' THEN 1 ELSE 0 END), 0) AS resolved_reports,
    NVL(SUM(CASE WHEN r.waste_category = 'BLOCKED_DRAINAGE' AND NVL(r.status, 'OPEN') <> 'RESOLVED' THEN 1 ELSE 0 END), 0)  AS open_blocked_drainage,
    NVL(SUM(t.collected_kg), 0) AS total_collected_kg,
    kuwad_core.calc_cell_risk_score(c.cell_id) AS live_risk_score
FROM cells c
JOIN sectors s
    ON c.sector_id = s.sector_id
JOIN districts d
    ON s.district_id = d.district_id
LEFT JOIN waste_reports r
    ON c.cell_id = r.cell_id
LEFT JOIN collection_tasks t
    ON r.report_id = t.report_id
GROUP BY
    c.cell_id,
    c.cell_name,
    s.sector_name,
    d.district_name,
    d.province_name,
    c.est_households,
    c.drainage_risk;

-- 3. OFFICER WORKLOAD & COLLECTION PERFORMANCE VIEW
CREATE OR REPLACE VIEW vw_officer_performance AS
SELECT
u.user_id AS officer_id, u.full_name AS officer_name, u.email, u.role, u.is_active,
COUNT(t.task_id) AS total_tasks,
    NVL(SUM(CASE WHEN t.task_status = 'ASSIGNED' THEN 1 ELSE 0 END), 0) AS assigned_tasks,
    NVL(SUM(CASE WHEN t.task_status = 'IN_PROGRESS' THEN 1 ELSE 0 END), 0) AS in_progress_tasks,
    NVL(SUM(CASE WHEN t.task_status = 'COMPLETED' THEN 1 ELSE 0 END), 0)   AS completed_tasks,
    NVL(SUM(t.collected_kg), 0) AS total_collected_kg,
    ROUND(NVL(AVG(CASE WHEN t.task_status = 'COMPLETED' THEN t.collected_kg END), 0), 2) AS avg_kg_per_completed_task
FROM users u
LEFT JOIN collection_tasks t
    ON u.user_id = t.assigned_officer
WHERE u.role IN ('OFFICER', 'ADMIN')
GROUP BY
    u.user_id,
    u.full_name,
    u.email,
    u.role,
    u.is_active;

-- 4. DISTRICT EXECUTIVE SUMMARY VIEW
CREATE OR REPLACE VIEW vw_district_waste_summary AS
SELECT d.district_id, d.province_name, d.district_name,
COUNT(DISTINCT c.cell_id) AS active_cells, COUNT(r.report_id) AS total_reports,
NVL(SUM(CASE WHEN r.status = 'RESOLVED' THEN 1 ELSE 0 END), 0) AS resolved_reports,
ROUND( CASE WHEN COUNT(r.report_id) = 0 THEN 0
ELSE (SUM(CASE WHEN r.status = 'RESOLVED' THEN 1 ELSE 0 END) / COUNT(r.report_id)) * 100
END, 1
) AS resolution_rate_pct,
ROUND(NVL(AVG(r.severity_level), 0), 2) AS avg_severity,
NVL(SUM(CASE WHEN r.waste_category = 'BLOCKED_DRAINAGE' THEN 1 ELSE 0 END), 0) AS blocked_drainage_reports,
NVL(SUM(t.collected_kg), 0) AS total_collected_kg
FROM districts d
JOIN sectors s
    ON d.district_id = s.district_id
JOIN cells c
    ON s.sector_id = c.sector_id
LEFT JOIN waste_reports r
    ON c.cell_id = r.cell_id
LEFT JOIN collection_tasks t
    ON r.report_id = t.report_id
GROUP BY
    d.district_id,
    d.province_name,
    d.district_name;