-- ============================================================================
-- 02_data_cleaning_and_validation.sql
-- KU_WAD Post-Import Data Audit, Standardization & Deduplication
-- ============================================================================

-- PART A: PRE-CLEANING AUDIT (Run first to see exact anomalies)
SELECT 'UNTRIMMED_OR_UNSTANDARDIZED_REPORTS' AS check_name, COUNT(*) AS issue_count
FROM waste_reports
WHERE reporter_name != INITCAP(TRIM(reporter_name))
   OR reporter_phone != REGEXP_REPLACE(TRIM(reporter_phone), '[^0-9+]', '')
   OR waste_category != UPPER(TRIM(waste_category))
   OR status != UPPER(TRIM(status))
UNION ALL
SELECT 'INVALID_SEVERITY_LEVEL', COUNT(*)
FROM waste_reports
WHERE severity_level IS NULL OR severity_level NOT BETWEEN 1 AND 5
UNION ALL
SELECT 'DUPLICATE_WASTE_REPORTS', COUNT(*)
FROM waste_reports r1
WHERE r1.rowid > (
    SELECT MIN(r2.rowid)
    FROM waste_reports r2
    WHERE r2.reporter_phone = r1.reporter_phone
      AND r2.cell_id = r1.cell_id
      AND r2.waste_category = r1.waste_category
      AND TRUNC(r2.created_at) = TRUNC(r1.created_at)
)
UNION ALL
SELECT 'UNSTANDARDIZED_USERS', COUNT(*)
FROM users
WHERE email != LOWER(TRIM(email))
   OR full_name != INITCAP(TRIM(full_name))
   OR role != UPPER(TRIM(role))
   OR is_active NOT IN ('Y', 'N')
UNION ALL
SELECT 'UNTRIMMED_EICV7_BASELINES', COUNT(*)
FROM eicv7_hh_baselines
WHERE district_name != INITCAP(TRIM(district_name))
   OR province_name != INITCAP(TRIM(province_name));

-- PART B: EXECUTE CLEANING & STANDARDIZATION

-- 1. Standardize reporter names, phone numbers, categories, statuses, and descriptions
UPDATE waste_reports
SET reporter_name  = INITCAP(TRIM(reporter_name)),
    reporter_phone = REGEXP_REPLACE(TRIM(reporter_phone), '[^0-9+]', ''),
    waste_category = UPPER(TRIM(waste_category)),
    status         = UPPER(TRIM(status)),
    description    = TRIM(description)
WHERE reporter_name != INITCAP(TRIM(reporter_name))
   OR reporter_phone != REGEXP_REPLACE(TRIM(reporter_phone), '[^0-9+]', '')
   OR waste_category != UPPER(TRIM(waste_category))
   OR status != UPPER(TRIM(status))
   OR description != TRIM(description);

-- 2. Clamp any out-of-range or null SEVERITY_LEVEL to valid 1-5 bounds (default 3)
UPDATE waste_reports
SET severity_level = CASE
    WHEN severity_level IS NULL THEN 3
    WHEN severity_level < 1 THEN 1
    WHEN severity_level > 5 THEN 5
    ELSE severity_level
END
WHERE severity_level IS NULL OR severity_level NOT BETWEEN 1 AND 5;

-- 3. Remove duplicate reports (same phone, cell, category, and date) not yet linked to a task
DELETE FROM waste_reports r1
WHERE r1.rowid > (
    SELECT MIN(r2.rowid)
    FROM waste_reports r2
    WHERE r2.reporter_phone = r1.reporter_phone
      AND r2.cell_id = r1.cell_id
      AND r2.waste_category = r1.waste_category
      AND TRUNC(r2.created_at) = TRUNC(r1.created_at)
)
AND NOT EXISTS (
    SELECT 1 FROM collection_tasks t WHERE t.report_id = r1.report_id
);

-- 4. Standardize USERS emails, names, roles, and active flags
UPDATE users
SET email     = LOWER(TRIM(email)),
    full_name = INITCAP(TRIM(full_name)),
    role      = UPPER(TRIM(role)),
    is_active = UPPER(TRIM(is_active))
WHERE email != LOWER(TRIM(email))
   OR full_name != INITCAP(TRIM(full_name))
   OR role != UPPER(TRIM(role))
   OR is_active != UPPER(TRIM(is_active));

-- 5. Standardize COLLECTION_TASKS statuses and ensure non-negative collected weight
UPDATE collection_tasks
SET task_status  = UPPER(TRIM(task_status)),
    collected_kg = NVL(GREATEST(collected_kg, 0), 0)
WHERE task_status != UPPER(TRIM(task_status))
   OR collected_kg IS NULL
   OR collected_kg < 0;

-- 6. Harmonize EICV7_HH_BASELINES district/province names so joins with DISTRICTS match cleanly
UPDATE eicv7_hh_baselines
SET province_name = INITCAP(TRIM(province_name)),
    district_name = INITCAP(TRIM(district_name)),
    rubbish_disposal = TRIM(rubbish_disposal),
    toilet_type = TRIM(toilet_type)
WHERE province_name != INITCAP(TRIM(province_name))
   OR district_name != INITCAP(TRIM(district_name));

COMMIT;

-- PART C: POST-CLEANING VERIFICATION SUMMARY
SELECT 'TOTAL_CLEAN_REPORTS' AS metric, COUNT(*) AS val FROM waste_reports
UNION ALL
SELECT 'TOTAL_ACTIVE_USERS', COUNT(*) FROM users WHERE is_active = 'Y'
UNION ALL
SELECT 'TOTAL_EICV7_BASELINES', COUNT(*) FROM eicv7_hh_baselines
UNION ALL
SELECT 'TOTAL_COLLECTION_TASKS', COUNT(*) FROM collection_tasks;