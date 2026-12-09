--=====================updated the assment date ==============
--The assessment date was the same so i changed it so that they can be different

SET SERVEROUTPUT OFF;

UPDATE HEALTH_RECORDS
SET assessment_date =
    ADD_MONTHS(
        DATE '2021-01-01',
        MOD(record_id * 13, 60)
    )
    + MOD(record_id * 7, 28);

COMMIT;

SET SERVEROUTPUT ON SIZE UNLIMITED;

--=============created view so that it will be used in python to see charts
CREATE OR REPLACE VIEW v_risk_and_alert_summary AS
SELECT
    pr.risk_level_id,
    COUNT(DISTINCT h.record_id) AS total_assessments,
    ROUND(AVG(h.ap_hi), 1) AS avg_systolic,
    ROUND(AVG(h.ap_lo), 1) AS avg_diastolic,
    COUNT(a.alert_id) AS critical_alert_count
FROM HEALTH_RECORDS h
LEFT JOIN PREDICTIONS pr
    ON pr.patient_id = h.patient_id
LEFT JOIN ALERTS a
    ON a.record_id = h.record_id
   AND a.severity = 'CRITICAL'
GROUP BY pr.risk_level_id
ORDER BY pr.risk_level_id;