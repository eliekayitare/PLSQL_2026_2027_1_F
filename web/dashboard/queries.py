"""Read-only dashboard queries. Every column used here was confirmed in the schema export.
No user input is ever placed in these statements.

SYNTHETIC FLAG (heuristic, stated on the page): an inspection is flagged synthetic/demo when its
REPORT_NOTES contain 'synthetic', 'demonstration' or the standalone word 'demo'. A risk assessment is
also flagged when its ASSESSMENT_METHOD contains 'DEMO'. Records without such a marker are NOT
asserted to be real inspections."""

SYNTH_NOTES = "REGEXP_LIKE(i.report_notes, 'synthetic|demonstration|(^|[^a-z])demo([^a-z]|$)', 'i')"

QUERIES = {
    # ---- 2017 census (ESTABLISHMENTS_CLEAN; size from CENSUS_STAGING via SOURCE_RECORD_ID) ----
    "census_total": "SELECT COUNT(*) AS total FROM establishments_clean",
    "census_province": """
        SELECT NVL(TRIM(province_code), '(blank)') AS code, COUNT(*) AS n,
               COUNT(*) OVER () AS distinct_n
        FROM establishments_clean
        GROUP BY NVL(TRIM(province_code), '(blank)')
        ORDER BY n DESC""",
    "census_district": """
        SELECT NVL(TRIM(district_code), '(blank)') AS code, COUNT(*) AS n,
               COUNT(*) OVER () AS distinct_n
        FROM establishments_clean
        GROUP BY NVL(TRIM(district_code), '(blank)')
        ORDER BY n DESC
        FETCH FIRST 15 ROWS ONLY""",
    "census_size": """
        SELECT NVL(TRIM(s.size2), '(blank)') AS code, COUNT(*) AS n,
               COUNT(*) OVER () AS distinct_n
        FROM establishments_clean c
        LEFT JOIN census_staging s ON s.source_record_id = c.source_record_id
        GROUP BY NVL(TRIM(s.size2), '(blank)')
        ORDER BY n DESC
        FETCH FIRST 10 ROWS ONLY""",
    "census_activity": """
        SELECT NVL(TRIM(economic_activity_code), '(blank)') AS code, COUNT(*) AS n,
               COUNT(*) OVER () AS distinct_n
        FROM establishments_clean
        GROUP BY NVL(TRIM(economic_activity_code), '(blank)')
        ORDER BY n DESC
        FETCH FIRST 10 ROWS ONLY""",
    # ---- inspection workflow records ----
    "insp_status": f"""
        SELECT i.inspection_status AS status, COUNT(*) AS n,
               SUM(CASE WHEN {SYNTH_NOTES} THEN 1 ELSE 0 END) AS synthetic_n
        FROM inspections i
        GROUP BY i.inspection_status""",
    "actions": f"""
        SELECT COUNT(*) AS total_n,
               SUM(CASE WHEN a.action_status <> 'COMPLETED' THEN 1 ELSE 0 END) AS outstanding_n,
               SUM(CASE WHEN a.action_status <> 'COMPLETED' AND a.due_date < TRUNC(SYSDATE) THEN 1 ELSE 0 END) AS overdue_n,
               SUM(CASE WHEN a.action_status <> 'COMPLETED' AND {SYNTH_NOTES} THEN 1 ELSE 0 END) AS outstanding_synth_n,
               SUM(CASE WHEN (a.action_status = 'COMPLETED' AND a.completion_date IS NULL)
                          OR (a.action_status <> 'COMPLETED' AND a.completion_date IS NOT NULL) THEN 1 ELSE 0 END) AS inconsistent_n
        FROM corrective_actions a
        JOIN inspection_findings f ON f.finding_id = a.finding_id
        JOIN inspections i ON i.inspection_id = f.inspection_id""",
    "findings": f"""
        SELECT COUNT(*) AS total_n,
               SUM(CASE WHEN f.finding_status = 'OPEN' THEN 1 ELSE 0 END) AS open_n,
               SUM(CASE WHEN f.severity = 'CRITICAL' AND f.finding_status = 'OPEN' THEN 1 ELSE 0 END) AS open_critical_n,
               SUM(CASE WHEN f.severity = 'CRITICAL' AND f.finding_status = 'OPEN' AND {SYNTH_NOTES} THEN 1 ELSE 0 END) AS open_critical_synth_n,
               SUM(CASE WHEN f.severity = 'HIGH' AND f.finding_status = 'OPEN' THEN 1 ELSE 0 END) AS open_high_n
        FROM inspection_findings f
        JOIN inspections i ON i.inspection_id = f.inspection_id""",
    "risk_latest": f"""
        WITH latest AS (
            SELECT ra.inspection_id, ra.risk_level, ra.assessment_method,
                   ROW_NUMBER() OVER (PARTITION BY ra.inspection_id
                                      ORDER BY ra.assessed_at DESC NULLS LAST, ra.assessment_id DESC) AS rn
            FROM risk_assessments ra)
        SELECT l.risk_level, COUNT(*) AS n,
               SUM(CASE WHEN UPPER(l.assessment_method) LIKE '%DEMO%' OR {SYNTH_NOTES} THEN 1 ELSE 0 END) AS synthetic_n
        FROM latest l
        JOIN inspections i ON i.inspection_id = l.inspection_id
        WHERE l.rn = 1
        GROUP BY l.risk_level""",
    "risk_rows": """
        SELECT COUNT(*) AS total_n,
               SUM(CASE WHEN UPPER(assessment_method) LIKE '%DEMO%' THEN 1 ELSE 0 END) AS demo_method_n
        FROM risk_assessments""",
    "recent_inspections": f"""
        SELECT i.inspection_id, i.establishment_id, c.province_code, c.district_code,
               i.inspection_type, i.scheduled_date, i.inspection_date, i.inspection_status, i.overall_result,
               CASE WHEN {SYNTH_NOTES} THEN 1 ELSE 0 END AS is_synthetic
        FROM inspections i
        LEFT JOIN establishments e ON e.establishment_id = i.establishment_id
        LEFT JOIN establishments_clean c ON c.source_record_id = e.source_record_id
        ORDER BY NVL(i.inspection_date, i.scheduled_date) DESC NULLS LAST, i.inspection_id DESC
        FETCH FIRST 8 ROWS ONLY""",
    "outstanding_actions": f"""
        SELECT a.action_id, SUBSTR(a.action_description, 1, 90) AS description, a.assigned_to,
               a.due_date, a.action_status, f.severity, f.inspection_id,
               CASE WHEN a.due_date < TRUNC(SYSDATE) THEN 1 ELSE 0 END AS is_overdue,
               CASE WHEN a.due_date < TRUNC(SYSDATE) THEN TRUNC(SYSDATE) - TRUNC(a.due_date) ELSE 0 END AS days_past_due,
               CASE WHEN {SYNTH_NOTES} THEN 1 ELSE 0 END AS is_synthetic
        FROM corrective_actions a
        JOIN inspection_findings f ON f.finding_id = a.finding_id
        JOIN inspections i ON i.inspection_id = f.inspection_id
        WHERE a.action_status <> 'COMPLETED'
        ORDER BY a.due_date ASC NULLS LAST, a.action_id
        FETCH FIRST 50 ROWS ONLY""",
    # ---- explainable risk: highest latest assessments, with the stored explanation text ----
    "risk_top": f"""
        WITH latest AS (
            SELECT ra.inspection_id, ra.risk_score, ra.risk_level, ra.assessment_method, ra.risk_explanation,
                   ra.assessed_at,
                   ROW_NUMBER() OVER (PARTITION BY ra.inspection_id
                                      ORDER BY ra.assessed_at DESC NULLS LAST, ra.assessment_id DESC) AS rn
            FROM risk_assessments ra)
        SELECT l.inspection_id, l.risk_score, l.risk_level, l.assessment_method, l.risk_explanation, l.assessed_at,
               CASE WHEN UPPER(l.assessment_method) LIKE '%DEMO%' OR {SYNTH_NOTES} THEN 1 ELSE 0 END AS is_synthetic
        FROM latest l
        JOIN inspections i ON i.inspection_id = l.inspection_id
        WHERE l.rn = 1
        ORDER BY l.risk_score DESC, l.inspection_id
        FETCH FIRST 5 ROWS ONLY""",
    # ---- management attention: counts that drive the rule-based recommendations ----
    "attention": """
        SELECT
          (SELECT COUNT(*) FROM inspections WHERE inspection_status = 'COMPLETED' AND approved_by IS NULL) AS unapproved_n,
          (SELECT COUNT(*) FROM inspections i WHERE i.inspection_status <> 'CANCELLED'
             AND NOT EXISTS (SELECT 1 FROM risk_assessments r WHERE r.inspection_id = i.inspection_id)) AS unassessed_n,
          (SELECT COUNT(*) FROM inspection_findings f WHERE f.requires_action = 'Y' AND f.finding_status = 'OPEN'
             AND NOT EXISTS (SELECT 1 FROM corrective_actions a WHERE a.finding_id = f.finding_id)) AS no_action_n,
          (SELECT COUNT(*) FROM inspections WHERE inspection_status = 'PLANNED' AND scheduled_date < TRUNC(SYSDATE)) AS late_planned_n,
          (SELECT COUNT(*) FROM corrective_actions a WHERE a.action_status = 'COMPLETED'
             AND NOT EXISTS (SELECT 1 FROM follow_up_inspections u WHERE u.action_id = a.action_id)) AS unverified_n
        FROM dual""",
}

# (table, column) pairs these queries rely on - verified by selftest.py against the live schema
COLUMNS_USED = {
    "ESTABLISHMENTS_CLEAN": ["ESTABLISHMENT_ID", "SOURCE_RECORD_ID", "PROVINCE_CODE", "DISTRICT_CODE", "ECONOMIC_ACTIVITY_CODE"],
    "ESTABLISHMENTS": ["ESTABLISHMENT_ID", "SOURCE_RECORD_ID"],
    "CENSUS_STAGING": ["SOURCE_RECORD_ID", "SIZE2"],
    "INSPECTIONS": ["INSPECTION_ID", "ESTABLISHMENT_ID", "INSPECTION_TYPE", "SCHEDULED_DATE", "INSPECTION_DATE",
                    "INSPECTION_STATUS", "OVERALL_RESULT", "REPORT_NOTES", "APPROVED_BY"],
    "INSPECTION_FINDINGS": ["FINDING_ID", "INSPECTION_ID", "SEVERITY", "FINDING_STATUS", "REQUIRES_ACTION"],
    "CORRECTIVE_ACTIONS": ["ACTION_ID", "FINDING_ID", "ACTION_DESCRIPTION", "ASSIGNED_TO", "DUE_DATE",
                           "ACTION_STATUS", "COMPLETION_DATE"],
    "RISK_ASSESSMENTS": ["ASSESSMENT_ID", "INSPECTION_ID", "RISK_SCORE", "RISK_LEVEL", "ASSESSMENT_METHOD", "RISK_EXPLANATION", "ASSESSED_AT"],
    "FOLLOW_UP_INSPECTIONS": ["FOLLOW_UP_ID", "ACTION_ID"],
    "APP_USERS": ["USER_ID", "ROLE_ID", "USERNAME", "FULL_NAME", "IS_ACTIVE"],
    "APP_ROLES": ["ROLE_ID", "ROLE_NAME"],
    "APP_USER_CREDENTIALS": ["USER_ID", "PASSWORD_HASH", "CREATED_AT", "UPDATED_AT"],
}
