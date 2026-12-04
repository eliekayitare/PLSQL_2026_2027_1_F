-- =====================================================================
-- tests/04_load_tests.sql
-- Purpose: load the real data and show the load report.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
  v_steward      NUMBER;
  v_cmpl_load_id NUMBER;
  v_rcl_load_id  NUMBER;
BEGIN
  SELECT user_id INTO v_steward FROM users WHERE username = 'steward_claire';

  nhtsa_etl_pkg.stage_from_external(p_user_id => v_steward, p_max_rows => 25000);
  nhtsa_etl_pkg.load_complaints(p_user_id => v_steward, p_load_id => v_cmpl_load_id);
  nhtsa_etl_pkg.load_recalls(p_user_id => v_steward, p_load_id => v_rcl_load_id);
END;
/

-- B. Load summary: rows read, loaded and rejected for each run
SELECT load_id, source_name, rows_read, rows_loaded, rows_rejected,
       ROUND((CAST(finished_at AS DATE) - CAST(started_at AS DATE)) * 86400) AS seconds
FROM   load_runs
ORDER  BY load_id;

-- C. Rejections grouped by source, rule and reason
SELECT source_name, rule_code,
       CASE WHEN reason LIKE '%model year:%' OR reason LIKE 'Duplicate%'
            THEN SUBSTR(reason, 1, INSTR(reason, ':')) ELSE reason END AS reason_group,
       COUNT(*) AS rows_rejected
FROM   rejected_rows
GROUP  BY source_name, rule_code,
       CASE WHEN reason LIKE '%model year:%' OR reason LIKE 'Duplicate%'
            THEN SUBSTR(reason, 1, INSTR(reason, ':')) ELSE reason END
ORDER  BY rows_rejected DESC;

-- D. A few rejected rows, so you can explain each cleaning decision
SELECT reject_id, source_name, source_key, rule_code, reason, raw_data
FROM   rejected_rows
FETCH FIRST 10 ROWS ONLY;

-- E. Row counts in the clean tables
SELECT (SELECT COUNT(*) FROM complaints) AS complaints,
       (SELECT COUNT(*) FROM recalls)    AS recalls,
       (SELECT COUNT(*) FROM makes)      AS makes,
       (SELECT COUNT(*) FROM models)     AS models,
       (SELECT COUNT(*) FROM components) AS components
FROM   dual;
