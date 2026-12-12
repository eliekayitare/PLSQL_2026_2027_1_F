SET SERVEROUTPUT ON;
DECLARE
    v_rain_loaded   NUMBER;
    v_rain_rejected NUMBER;
    v_ndvi_loaded   NUMBER;
    v_ndvi_skipped  NUMBER;
BEGIN
    pr_load_rainfall_data(v_rain_loaded, v_rain_rejected);
    DBMS_OUTPUT.PUT_LINE('Rainfall Loaded:   ' || v_rain_loaded);
    DBMS_OUTPUT.PUT_LINE('Rainfall Rejected: ' || v_rain_rejected);

    pr_load_ndvi_data(v_ndvi_loaded, v_ndvi_skipped);
    DBMS_OUTPUT.PUT_LINE('NDVI Loaded:       ' || v_ndvi_loaded);
    DBMS_OUTPUT.PUT_LINE('NDVI Skipped:      ' || v_ndvi_skipped);

    COMMIT;
END;
/

SELECT name, line, position, text
FROM user_errors
WHERE name = 'TRG_CHECK_RAINFALL_RISK'
ORDER BY sequence;

CREATE OR REPLACE TRIGGER trg_check_rainfall_risk
FOR INSERT ON rainfall_records
COMPOUND TRIGGER

    TYPE t_rec_info IS RECORD (
        record_id   rainfall_records.record_id%TYPE,
        district_id rainfall_records.district_id%TYPE,
        period_date rainfall_records.period_date%TYPE,
        rainfall_mm rainfall_records.rainfall_mm%TYPE,
        anomaly_pct rainfall_records.anomaly_pct%TYPE
    );
    TYPE t_rec_tab IS TABLE OF t_rec_info INDEX BY PLS_INTEGER;
    g_new_rows t_rec_tab;

    AFTER EACH ROW IS
        v_idx PLS_INTEGER := g_new_rows.COUNT + 1;
    BEGIN
        g_new_rows(v_idx).record_id   := :NEW.record_id;
        g_new_rows(v_idx).district_id := :NEW.district_id;
        g_new_rows(v_idx).period_date := :NEW.period_date;
        g_new_rows(v_idx).rainfall_mm := :NEW.rainfall_mm;
        g_new_rows(v_idx).anomaly_pct := :NEW.anomaly_pct;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_drought_pct  thresholds.drought_anomaly_pct%TYPE;
        v_consec_n     thresholds.consecutive_periods_n%TYPE;
        v_heavy_mm     thresholds.heavy_rain_mm%TYPE;
        v_heavy_pct    thresholds.heavy_rain_anomaly_pct%TYPE;
        v_dry_streak   NUMBER;
        v_recent_cnt   NUMBER;
        v_already_open NUMBER;
        v_dist_name    districts.district_name%TYPE;

        CURSOR c_recent_dekads(p_dist_id NUMBER, p_dt DATE) IS
            SELECT anomaly_pct
            FROM rainfall_records
            WHERE district_id = p_dist_id
              AND period_date <= p_dt
            ORDER BY period_date DESC;
    BEGIN
        IF g_new_rows.COUNT > 0 THEN
            SELECT drought_anomaly_pct, consecutive_periods_n, heavy_rain_mm, heavy_rain_anomaly_pct
            INTO v_drought_pct, v_consec_n, v_heavy_mm, v_heavy_pct
            FROM thresholds
            WHERE parameter_name = 'NATIONAL_DEFAULT_THRESHOLDS';

            FOR i IN 1 .. g_new_rows.COUNT LOOP
                SELECT district_name INTO v_dist_name
                FROM districts
                WHERE district_id = g_new_rows(i).district_id;

                -- A. FLOOD-RISK CHECK (Rule 5)
                IF g_new_rows(i).rainfall_mm >= v_heavy_mm
                   OR g_new_rows(i).anomaly_pct >= v_heavy_pct THEN
                    INSERT INTO alerts (
                        alert_id, district_id, record_id, period_date, alert_type,
                        severity, trigger_metric, threshold_used, consecutive_count, alert_message
                    ) VALUES (
                        seq_alert_id.NEXTVAL,
                        g_new_rows(i).district_id,
                        g_new_rows(i).record_id,
                        g_new_rows(i).period_date,
                        'FLOOD_RISK',
                        CASE WHEN g_new_rows(i).rainfall_mm >= v_heavy_mm * 1.3 THEN 'CRITICAL' ELSE 'HIGH' END,
                        g_new_rows(i).rainfall_mm,
                        v_heavy_mm,
                        1,
                        'Heavy rainfall alert in ' || v_dist_name || ': ' ||
                        ROUND(g_new_rows(i).rainfall_mm, 1) || ' mm (' ||
                        ROUND(g_new_rows(i).anomaly_pct, 1) || '% of normal). Advise drainage & flood protection.'
                    );
                END IF;

                -- B. CONSECUTIVE DROUGHT CHECK (Rule 4)
                IF g_new_rows(i).anomaly_pct <= v_drought_pct THEN
                    v_recent_cnt := 0;
                    v_dry_streak := 0;

                    FOR rec IN c_recent_dekads(g_new_rows(i).district_id, g_new_rows(i).period_date) LOOP
                        v_recent_cnt := v_recent_cnt + 1;
                        IF rec.anomaly_pct <= v_drought_pct THEN
                            v_dry_streak := v_dry_streak + 1;
                        END IF;
                        EXIT WHEN v_recent_cnt = v_consec_n;
                    END LOOP;

                    IF v_recent_cnt = v_consec_n AND v_dry_streak = v_consec_n THEN
                        SELECT COUNT(*) INTO v_already_open
                        FROM alerts
                        WHERE district_id = g_new_rows(i).district_id
                          AND period_date = g_new_rows(i).period_date
                          AND alert_type  = 'DROUGHT';

                        IF v_already_open = 0 THEN
                            INSERT INTO alerts (
                                alert_id, district_id, record_id, period_date, alert_type,
                                severity, trigger_metric, threshold_used, consecutive_count, alert_message
                            ) VALUES (
                                seq_alert_id.NEXTVAL,
                                g_new_rows(i).district_id,
                                g_new_rows(i).record_id,
                                g_new_rows(i).period_date,
                                'DROUGHT',
                                CASE WHEN g_new_rows(i).anomaly_pct <= 50 THEN 'CRITICAL' ELSE 'HIGH' END,
                                g_new_rows(i).anomaly_pct,
                                v_drought_pct,
                                v_consec_n,
                                'Drought spell alert in ' || v_dist_name || ': ' || v_consec_n ||
                                ' consecutive dekads below ' || v_drought_pct || '% normal rainfall (latest: ' ||
                                ROUND(g_new_rows(i).anomaly_pct, 1) || '%). Advise moisture conservation.'
                            );
                        END IF;
                    END IF;
                END IF;
            END LOOP;

            g_new_rows.DELETE;
        END IF;
    END AFTER STATEMENT;
END trg_check_rainfall_risk;
/

SELECT 'RAINFALL_RECORDS' AS tbl, COUNT(*) AS row_count FROM rainfall_records
UNION ALL SELECT 'VEGETATION_READINGS', COUNT(*) FROM vegetation_readings
UNION ALL SELECT 'REJECTED_RAINFALL_ROWS', COUNT(*) FROM rejected_rainfall_rows
UNION ALL SELECT 'ALERTS (DROUGHT)', COUNT(*) FROM alerts WHERE alert_type = 'DROUGHT'
UNION ALL SELECT 'ALERTS (FLOOD_RISK)', COUNT(*) FROM alerts WHERE alert_type = 'FLOOD_RISK';
