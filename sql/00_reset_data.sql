-- Empties the loaded data and everything derived from it.
-- Keeps the tables, roles, users, the default threshold and the audit history.
ALTER TRIGGER trg_cmpl_update_totals   DISABLE;
ALTER TRIGGER trg_cmpl_threshold_alert DISABLE;

DELETE FROM alerts;
DELETE FROM model_totals;
DELETE FROM predictions;
DELETE FROM rejected_rows;
DELETE FROM complaints;
DELETE FROM recalls;
DELETE FROM load_runs;
DELETE FROM thresholds WHERE model_id IS NOT NULL;
DELETE FROM models;
DELETE FROM components;
DELETE FROM makes;
COMMIT;

TRUNCATE TABLE stg_complaints;
TRUNCATE TABLE stg_recalls;

ALTER TRIGGER trg_cmpl_update_totals   ENABLE;
ALTER TRIGGER trg_cmpl_threshold_alert ENABLE;

SELECT (SELECT COUNT(*) FROM complaints) AS complaints,
       (SELECT COUNT(*) FROM recalls)    AS recalls,
       (SELECT COUNT(*) FROM alerts)     AS alerts,
       (SELECT COUNT(*) FROM users)      AS users,
       (SELECT COUNT(*) FROM thresholds) AS thresholds
FROM   dual;
