ALTER TRIGGER trg_cmpl_update_totals DISABLE;

-- 1. Fill severity_class for rows loaded before trigger T1 existed
--    (same rule as T1: CRITICAL if crash, fire or death; SERIOUS if injured)
UPDATE complaints
SET    severity_class = CASE
                          WHEN crash_flag = 'Y' OR fire_flag = 'Y' OR deaths > 0 THEN 'CRITICAL'
                          WHEN injured > 0 THEN 'SERIOUS'
                          ELSE 'MINOR'
                        END
WHERE  severity_class IS NULL;
COMMIT;

-- 2. Rebuild model_totals from the complaints
DELETE FROM model_totals;
INSERT INTO model_totals (model_id, total_complaints, serious_complaints,
                          critical_complaints, last_updated)
SELECT model_id,
       COUNT(*),
       COUNT(CASE WHEN severity_class = 'SERIOUS'  THEN 1 END),
       COUNT(CASE WHEN severity_class = 'CRITICAL' THEN 1 END),
       SYSTIMESTAMP
FROM   complaints
GROUP  BY model_id;
COMMIT;

ALTER TRIGGER trg_cmpl_update_totals ENABLE;

-- 3. Check
SELECT (SELECT COUNT(*) FROM complaints)                  AS complaints_rows,
       (SELECT NVL(SUM(total_complaints), 0) FROM model_totals) AS totals_sum
FROM   dual;
