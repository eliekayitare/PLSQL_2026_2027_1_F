-- ============================================================================
-- SCRIPT  : 02b_unstructured_etl_cleaning.sql
-- PROJECT : Rwanda Farm Rainfall Risk Advisor (INSY 8311 Final Project)
-- STUDENT : IRADUKUNDA Diane | ID: 20251SEN123 | Group F
-- PURPOSE : Stage and clean unstructured field-station & SMS text reports
--           using Regular Expressions (REGEXP_SUBSTR), load NDVI data in
--           batches via BULK COLLECT + FORALL, and expose read-only view
--           v_ai_district_risk for plain-language Farmer Q&A.
-- ============================================================================

SET SERVEROUTPUT ON;

-- ----------------------------------------------------------------------------
-- 1. UNSTRUCTURED STAGING TABLE & RAW SMS / FIELD LOG RECORDS
-- ----------------------------------------------------------------------------
CREATE SEQUENCE seq_raw_unstruct_id START WITH 1 INCREMENT BY 1;

CREATE TABLE stg_unstructured_reports (
    raw_id   NUMBER DEFAULT seq_raw_unstruct_id.NEXTVAL PRIMARY KEY,
    raw_line VARCHAR2(1000) NOT NULL
);

INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('SMS_LOG|2026-11-11|District: Bugesera (RW57) | Rain=12.4mm | LTA=44.2 mm | Anomaly=28.1% | Note: Very dry dekad, bean leaves wilting');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('FIELD_RPT [11/11/2026] district=Nyagatare code=rw52 rainfall: 14.0 mm normal: 42.5mm rfq: 32.9% -- urgent dry spell');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('STATION_DUMP:: 2026.11.11 :: Rubavu (RW33) :: rfh=112.6MM :: avg=53.0mm :: rfq=212.5% :: heavy storm flooding');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('SMS_LOG|2026-11-21|District: Bugesera (RW57) | Rain=9.8mm | LTA=41.0 mm | Anomaly=23.9% | Note: Second consecutive dry period');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('SMS_LOG|2026-12-01|District: Bugesera (RW57) | Rain=8.5mm | LTA=36.7 mm | Anomaly=23.2% | Note: Third consecutive dry period - drought risk');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('FIELD_RPT [11/21/2026] district=Musanze code=RW43 rainfall: 108.4 mm normal: 55.1mm rfq: 196.7% -- heavy runoff');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('CORRUPT_SMS|2026-12-01|District: UnknownZone (RW99) | Rain=45.0mm | LTA=40.0mm | Anomaly=112.5% | Error: Invalid district code');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('BAD_READING|2026-12-01|District: Huye (RW24) | Rain=-15.2mm | LTA=48.0mm | Anomaly=-31.7% | Error: Negative sensor reading');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('MALFORMED_LINE ### sensor timeout at Kigali station -- no rainfall value recorded ###');
INSERT INTO stg_unstructured_reports (raw_line) VALUES
    ('DUPLICATE_SMS|2026-12-01|District: Bugesera (RW57) | Rain=8.5mm | LTA=36.7 mm | Anomaly=23.2% | Resent duplicate SMS');
COMMIT;

-- ----------------------------------------------------------------------------
-- 2. PL/SQL REGEX CLEANING & VALIDATION PROCEDURE (UNSTRUCTURED -> STRUCTURED)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_clean_unstructured_reports (
    p_cleaned_count  OUT NUMBER,
    p_rejected_count OUT NUMBER
) IS
    v_pcode        VARCHAR2(10);
    v_date_raw     VARCHAR2(20);
    v_period_date  DATE;
    v_rfh          NUMBER;
    v_lta          NUMBER;
    v_rfq          NUMBER;
    v_district_id  districts.district_id%TYPE;
    v_exists       NUMBER;
    v_year         NUMBER(4);
    v_month        NUMBER(2);
    v_dekad_in_m   NUMBER(1);
    v_dekad_of_y   NUMBER(2);
BEGIN
    p_cleaned_count  := 0;
    p_rejected_count := 0;

    FOR rec IN (SELECT raw_id, raw_line FROM stg_unstructured_reports ORDER BY raw_id) LOOP
        BEGIN
            -- Extract District PCODE (case-insensitive, e.g., RW57, rw52)
            v_pcode    := UPPER(TRIM(REGEXP_SUBSTR(rec.raw_line, 'RW[0-9]{2}', 1, 1, 'i')));
            -- Extract mixed date formats (YYYY-MM-DD, YYYY.MM.DD, or MM/DD/YYYY)
            v_date_raw := REGEXP_SUBSTR(rec.raw_line, '([0-9]{4}[-.][0-9]{2}[-.][0-9]{2}|[0-9]{2}/[0-9]{2}/[0-9]{4})');
            -- Extract numeric rainfall, LTA normal, and anomaly values stripping units
            v_rfh      := TO_NUMBER(REGEXP_SUBSTR(rec.raw_line, '(Rain=|rainfall:\s*|rfh=)(-?[0-9]+(\.[0-9]+)?)', 1, 1, 'i', 2));
            v_lta      := TO_NUMBER(REGEXP_SUBSTR(rec.raw_line, '(LTA=|normal:\s*|avg=)(-?[0-9]+(\.[0-9]+)?)', 1, 1, 'i', 2));
            v_rfq      := TO_NUMBER(REGEXP_SUBSTR(rec.raw_line, '(Anomaly=|rfq:\s*)(-?[0-9]+(\.[0-9]+)?)', 1, 1, 'i', 2));

            -- Reject lines missing mandatory extracted fields
            IF v_pcode IS NULL OR v_date_raw IS NULL OR v_rfh IS NULL THEN
                INSERT INTO rejected_rainfall_rows (
                    reject_id, stg_id, raw_pcode, raw_date, raw_rainfall_mm, rejection_reason
                ) VALUES (
                    seq_reject_id.NEXTVAL, rec.raw_id, v_pcode, v_date_raw, v_rfh,
                    'Unstructured parse failure: missing PCODE, date, or rainfall value'
                );
                p_rejected_count := p_rejected_count + 1;
                CONTINUE;
            END IF;

            -- Reject negative rainfall sensor errors
            IF v_rfh < 0 THEN
                INSERT INTO rejected_rainfall_rows (
                    reject_id, stg_id, raw_pcode, raw_date, raw_rainfall_mm, rejection_reason
                ) VALUES (
                    seq_reject_id.NEXTVAL, rec.raw_id, v_pcode, v_date_raw, v_rfh,
                    'Unstructured validation failure: negative rainfall (' || v_rfh || ' mm)'
                );
                p_rejected_count := p_rejected_count + 1;
                CONTINUE;
            END IF;

            -- Standardize date formats into Oracle DATE
            IF INSTR(v_date_raw, '/') > 0 THEN
                v_period_date := TO_DATE(v_date_raw, 'MM/DD/YYYY');
            ELSE
                v_period_date := TO_DATE(REPLACE(v_date_raw, '.', '-'), 'YYYY-MM-DD');
            END IF;

            -- Validate PCODE against DISTRICTS lookup table
            BEGIN
                SELECT district_id INTO v_district_id
                FROM districts
                WHERE district_pcode = v_pcode;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    INSERT INTO rejected_rainfall_rows (
                        reject_id, stg_id, raw_pcode, raw_date, raw_rainfall_mm, rejection_reason
                    ) VALUES (
                        seq_reject_id.NEXTVAL, rec.raw_id, v_pcode, v_date_raw, v_rfh,
                        'Unstructured validation failure: unknown district PCODE ' || v_pcode
                    );
                    p_rejected_count := p_rejected_count + 1;
                    CONTINUE;
            END;

            -- Prevent duplicate district-period records
            SELECT COUNT(*) INTO v_exists
            FROM rainfall_records
            WHERE district_id = v_district_id
              AND period_date = v_period_date;

            IF v_exists > 0 THEN
                INSERT INTO rejected_rainfall_rows (
                    reject_id, stg_id, raw_pcode, raw_date, raw_rainfall_mm, rejection_reason
                ) VALUES (
                    seq_reject_id.NEXTVAL, rec.raw_id, v_pcode, v_date_raw, v_rfh,
                    'Unstructured duplicate report for ' || v_pcode || ' on ' || TO_CHAR(v_period_date, 'YYYY-MM-DD')
                );
                p_rejected_count := p_rejected_count + 1;
                CONTINUE;
            END IF;

            -- Compute dekad attributes and insert clean row (fires trg_check_rainfall_risk)
            v_year       := EXTRACT(YEAR FROM v_period_date);
            v_month      := EXTRACT(MONTH FROM v_period_date);
            v_dekad_in_m := CASE
                                WHEN EXTRACT(DAY FROM v_period_date) <= 10 THEN 1
                                WHEN EXTRACT(DAY FROM v_period_date) <= 20 THEN 2
                                ELSE 3
                            END;
            v_dekad_of_y := ((v_month - 1) * 3) + v_dekad_in_m;

            INSERT INTO rainfall_records (
                record_id, district_id, period_date, record_year, record_month,
                dekad_in_month, dekad_of_year, rainfall_mm, long_term_avg_mm, anomaly_pct, data_version
            ) VALUES (
                seq_rainfall_id.NEXTVAL, v_district_id, v_period_date, v_year, v_month,
                v_dekad_in_m, v_dekad_of_y, v_rfh, NVL(v_lta, v_rfh), NVL(v_rfq, 100), 'cleaned_sms'
            );
            p_cleaned_count := p_cleaned_count + 1;

        EXCEPTION
            WHEN OTHERS THEN
                INSERT INTO rejected_rainfall_rows (
                    reject_id, stg_id, raw_pcode, raw_date, raw_rainfall_mm, rejection_reason
                ) VALUES (
                    seq_reject_id.NEXTVAL, rec.raw_id, v_pcode, v_date_raw, v_rfh,
                    'Unstructured parse error: ' || SUBSTR(SQLERRM, 1, 200)
                );
                p_rejected_count := p_rejected_count + 1;
        END;
    END LOOP;
END pr_clean_unstructured_reports;
/

-- ----------------------------------------------------------------------------
-- 3. BULK COLLECT WITH FORALL BATCH LOADER (NDVI VEGETATION READINGS)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_load_ndvi_bulk (
    p_loaded_count OUT NUMBER
) IS
    TYPE t_ndvi_rec IS RECORD (
        district_id  districts.district_id%TYPE,
        period_date  DATE,
        ndvi_value   NUMBER(5,4),
        ndvi_avg     NUMBER(5,4),
        ndvi_anomaly NUMBER(6,2)
    );
    TYPE t_ndvi_tab IS TABLE OF t_ndvi_rec INDEX BY PLS_INTEGER;
    v_batch t_ndvi_tab;

    CURSOR c_clean_ndvi IS
        SELECT DISTINCT
            d.district_id,
            TO_DATE(SUBSTR(s.date_str, 1, 10), 'YYYY-MM-DD') AS period_date,
            s.vim,
            s.vim_avg,
            s.viq
        FROM stg_ndvi_import s
        JOIN districts d
            ON d.district_pcode = TRIM(s.pcode)
        WHERE s.adm_level = 2
          AND s.vim IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM vegetation_readings vr
              WHERE vr.district_id = d.district_id
                AND vr.period_date = TO_DATE(SUBSTR(s.date_str, 1, 10), 'YYYY-MM-DD')
          );
BEGIN
    p_loaded_count := 0;
    OPEN c_clean_ndvi;
    LOOP
        FETCH c_clean_ndvi BULK COLLECT INTO v_batch LIMIT 1000;
        EXIT WHEN v_batch.COUNT = 0;

        FORALL i IN 1 .. v_batch.COUNT
            INSERT INTO vegetation_readings (
                veg_id, district_id, period_date, ndvi_value, ndvi_avg, ndvi_anomaly
            ) VALUES (
                seq_veg_id.NEXTVAL,
                v_batch(i).district_id,
                v_batch(i).period_date,
                v_batch(i).ndvi_value,
                v_batch(i).ndvi_avg,
                v_batch(i).ndvi_anomaly
            );

        p_loaded_count := p_loaded_count + v_batch.COUNT;
    END LOOP;
    CLOSE c_clean_ndvi;
END pr_load_ndvi_bulk;
/

-- ----------------------------------------------------------------------------
-- 4. READ-ONLY VIEW FOR "ASK YOUR SYSTEM" AI Q&A (RUBRIC ITEM 9)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_district_risk AS
SELECT
    d.district_id,
    d.district_pcode,
    d.district_name,
    d.province_name,
    r.period_date,
    r.rainfall_mm,
    r.long_term_avg_mm,
    r.anomaly_pct,
    v.ndvi_value,
    v.ndvi_anomaly,
    (SELECT COUNT(*) FROM alerts a
     WHERE a.district_id = d.district_id AND a.status = 'OPEN') AS open_alerts_count,
    (SELECT MAX(adv.advisory_title || ' via ' || adv.dissemination_channel)
     FROM advisories adv
     WHERE adv.district_id = d.district_id) AS latest_advisory
FROM districts d
JOIN rainfall_records r
    ON d.district_id = r.district_id
LEFT JOIN vegetation_readings v
    ON d.district_id = v.district_id
   AND r.period_date = v.period_date;