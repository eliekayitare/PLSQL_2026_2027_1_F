-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/05_etl_pkg.sql
-- Purpose: PL/SQL cleaning and loading of the raw AguaH staging rows.
--          Implements: cursor, BULK COLLECT, FORALL, custom exceptions,
--          validation rules, rejection quarantine and batch reporting.
-- ============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE wlg_etl_pkg AS
    -- BR1 is checked first: only an ACTIVE ADMIN may run the ETL.
    PROCEDURE run_batch(
        p_actor_user_id   IN  NUMBER,
        p_batch_id        IN  VARCHAR2,
        p_rows_read       OUT NUMBER,
        p_rows_loaded     OUT NUMBER,
        p_rows_rejected   OUT NUMBER,
        p_records_written OUT NUMBER,
        p_commit          IN  BOOLEAN DEFAULT TRUE
    );
END wlg_etl_pkg;
/

CREATE OR REPLACE PACKAGE BODY wlg_etl_pkg AS

    TYPE t_agg_rec IS RECORD (
        zone_id   NUMBER,
        period_id NUMBER,
        billed    NUMBER,
        observed  NUMBER,
        missing   NUMBER,
        zero_cnt  NUMBER
    );
    TYPE t_agg_tab IS TABLE OF t_agg_rec INDEX BY VARCHAR2(80);

    TYPE t_num_tab     IS TABLE OF NUMBER         INDEX BY PLS_INTEGER;
    TYPE t_vc_tab      IS TABLE OF VARCHAR2(1000) INDEX BY PLS_INTEGER;
    TYPE t_num_tab_map IS TABLE OF NUMBER         INDEX BY VARCHAR2(80);

    PROCEDURE run_batch(
        p_actor_user_id   IN  NUMBER,
        p_batch_id        IN  VARCHAR2,
        p_rows_read       OUT NUMBER,
        p_rows_loaded     OUT NUMBER,
        p_rows_rejected   OUT NUMBER,
        p_records_written OUT NUMBER,
        p_commit          IN  BOOLEAN DEFAULT TRUE
    ) IS
        CURSOR c_stg IS
            SELECT stg_id,
                   row_hash,
                   use_code_raw,
                   tariff_raw,
                   meter_model_raw,
                   reading_unit_raw,
                   period_code_raw,
                   reading_raw,
                   ROW_NUMBER() OVER (
                       PARTITION BY batch_id, row_hash, period_code_raw
                       ORDER BY stg_id
                   ) AS rn
              FROM stg_aguah_raw
             WHERE batch_id  = p_batch_id
               AND load_status = 'PENDING'
             ORDER BY stg_id;

        TYPE t_stg_tab IS TABLE OF c_stg%ROWTYPE INDEX BY PLS_INTEGER;

        v_rows        t_stg_tab;
        v_agg         t_agg_tab;
        v_zone_map    t_num_tab_map;
        v_period_map  t_num_tab_map;

        v_clean_stg   t_num_tab;
        v_rej_stg     t_num_tab;
        v_rej_code    t_vc_tab;
        v_rej_reason  t_vc_tab;
        v_rej_payload t_vc_tab;

        v_key          VARCHAR2(80);
        v_zone_key     VARCHAR2(80);
        v_zone_id      NUMBER;
        v_period_id    NUMBER;
        v_reading      NUMBER;
        v_reading_txt  VARCHAR2(30);
        v_reason       VARCHAR2(400);
        v_code         VARCHAR2(30);
        v_payload      VARCHAR2(1000);
        v_max_reading  NUMBER := 10000;
        v_valid_cnt    NUMBER;
        v_avg          NUMBER;
        v_unbilled     NUMBER;
        v_supplied     NUMBER;
        v_batch_exists NUMBER;
        v_agg_zone_id  NUMBER;
        v_agg_period   NUMBER;
        v_agg_billed   NUMBER;
        v_agg_observed NUMBER;
        v_agg_missing  NUMBER;
        v_agg_zero     NUMBER;
    BEGIN
        -- ------------------------------------------------------------------
        -- Security gate (BR1)
        -- ------------------------------------------------------------------
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN');
        v_max_reading := wlg_core_pkg.get_param('MAX_VALID_READING');

        -- ------------------------------------------------------------------
        -- Ensure the batch control row exists
        -- ------------------------------------------------------------------
        SELECT COUNT(*) INTO v_batch_exists
          FROM etl_batches
         WHERE batch_id = p_batch_id;

        IF v_batch_exists = 0 THEN
            INSERT INTO etl_batches (batch_id, source_name, run_by, status)
            VALUES (p_batch_id, 'AguaH.csv (public Kaggle water-meter dataset)',
                    p_actor_user_id, 'RUNNING');
        ELSE
            UPDATE etl_batches
               SET status     = 'RUNNING',
                   run_by     = p_actor_user_id,
                   started_at = SYSTIMESTAMP,
                   finished_at = NULL
             WHERE batch_id = p_batch_id;
        END IF;

        -- ------------------------------------------------------------------
        -- Auto-create the zones present in this batch (TU x USO2013)
        -- ------------------------------------------------------------------
        MERGE INTO water_zones z
        USING (
            SELECT zone_code,
                   MAX(tariff_raw)   AS tariff_category,
                   MAX(use_code_raw) AS use_category
              FROM (
                    SELECT DISTINCT
                           SUBSTR(REGEXP_REPLACE(UPPER(TRIM(tariff_raw) || '_' ||
                                                      TRIM(use_code_raw)),
                                                 '[^A-Z0-9]+', '_'), 1, 40) AS zone_code,
                           tariff_raw,
                           use_code_raw
                      FROM stg_aguah_raw
                     WHERE batch_id = p_batch_id
                       AND TRIM(tariff_raw)   IS NOT NULL
                       AND TRIM(use_code_raw) IS NOT NULL
              )
             GROUP BY zone_code
        ) s
        ON (z.zone_code = s.zone_code)
        WHEN NOT MATCHED THEN
            INSERT (zone_code, zone_name, tariff_category, use_category, loss_threshold_pct)
            VALUES (s.zone_code,
                    INITCAP(s.tariff_category) || ' / ' || s.use_category,
                    s.tariff_category,
                    s.use_category,
                    20);

        -- ------------------------------------------------------------------
        -- Load dimension lookup maps
        -- ------------------------------------------------------------------
        FOR r IN (SELECT zone_code, zone_id FROM water_zones) LOOP
            v_zone_map(r.zone_code) := r.zone_id;
        END LOOP;

        FOR r IN (SELECT period_code, period_id FROM reporting_periods) LOOP
            v_period_map(r.period_code) := r.period_id;
        END LOOP;

        -- ------------------------------------------------------------------
        -- Read and validate the staging rows in bulk
        -- ------------------------------------------------------------------
        p_rows_read       := 0;
        p_rows_loaded     := 0;
        p_rows_rejected   := 0;
        p_records_written := 0;

        OPEN c_stg;
        LOOP
            FETCH c_stg BULK COLLECT INTO v_rows LIMIT 5000;
            EXIT WHEN v_rows.COUNT = 0;

            FOR i IN 1 .. v_rows.COUNT LOOP
                p_rows_read := p_rows_read + 1;
                v_reason    := NULL;
                v_code      := NULL;
                v_zone_id   := NULL;
                v_period_id := NULL;
                v_reading   := NULL;
                v_payload   := 'use='   || NVL(v_rows(i).use_code_raw, '') ||
                               '|tariff=' || NVL(v_rows(i).tariff_raw, '') ||
                               '|model=' || NVL(v_rows(i).meter_model_raw, '') ||
                               '|unit='  || NVL(v_rows(i).reading_unit_raw, '') ||
                               '|period='|| NVL(v_rows(i).period_code_raw, '') ||
                               '|reading=' || NVL(v_rows(i).reading_raw, '');

                IF v_rows(i).rn > 1 THEN
                    -- BR7: exact duplicate raw row (same hash and period)
                    v_code   := 'DUPLICATE';
                    v_reason := 'Duplicate raw row: the same meter/period/reading already exists in this batch.';
                ELSE
                    -- Resolve the zone
                    IF TRIM(v_rows(i).use_code_raw) IS NULL
                       OR TRIM(v_rows(i).tariff_raw) IS NULL THEN
                        v_code   := 'MISSING_ZONE';
                        v_reason := 'Missing use code (USO2013) or tariff category (TU); zone cannot be identified.';
                    ELSE
                        v_zone_key := wlg_core_pkg.make_zone_code(v_rows(i).tariff_raw,
                                                                  v_rows(i).use_code_raw);
                        IF NOT v_zone_map.EXISTS(v_zone_key) THEN
                            v_code   := 'UNKNOWN_ZONE';
                            v_reason := 'Zone code ' || v_zone_key || ' does not exist.';
                        ELSE
                            v_zone_id := v_zone_map(v_zone_key);
                        END IF;
                    END IF;

                    -- Resolve the reporting period (BR3)
                    IF v_zone_id IS NOT NULL THEN
                        IF TRIM(v_rows(i).period_code_raw) IS NULL
                           OR NOT v_period_map.EXISTS(TRIM(v_rows(i).period_code_raw)) THEN
                            v_code   := 'INVALID_PERIOD';
                            v_reason := 'Invalid or missing reporting period: ' ||
                                        NVL(v_rows(i).period_code_raw, 'NULL');
                            v_zone_id := NULL;
                        ELSE
                            v_period_id := v_period_map(TRIM(v_rows(i).period_code_raw));
                        END IF;
                    END IF;

                    -- Only valid zone+period rows are aggregated, even when
                    -- their reading is bad (so data-quality counts stay honest).
                    IF v_zone_id IS NOT NULL AND v_period_id IS NOT NULL THEN
                        v_key := v_zone_id || '|' || v_period_id;
                        IF NOT v_agg.EXISTS(v_key) THEN
                            v_agg(v_key).zone_id   := v_zone_id;
                            v_agg(v_key).period_id := v_period_id;
                            v_agg(v_key).billed    := 0;
                            v_agg(v_key).observed  := 0;
                            v_agg(v_key).missing   := 0;
                            v_agg(v_key).zero_cnt  := 0;
                        END IF;
                        v_agg(v_key).observed := v_agg(v_key).observed + 1;

                        v_reading_txt := TRIM(v_rows(i).reading_raw);
                        IF v_reading_txt IS NULL
                           OR UPPER(v_reading_txt) IN ('NA','N/A','NULL','-') THEN
                            v_code   := 'MISSING_READING';
                            v_reason := 'Missing meter reading (blank/NA).';
                        ELSE
                            BEGIN
                                v_reading := TO_NUMBER(REPLACE(v_reading_txt, ',', ''));
                            EXCEPTION
                                WHEN VALUE_ERROR THEN
                                    v_code   := 'NON_NUMERIC_READING';
                                    v_reason := 'Non-numeric meter reading: ' || v_reading_txt;
                            END;
                        END IF;

                        IF v_reason IS NULL AND v_reading < 0 THEN
                            v_code   := 'NEGATIVE_READING';
                            v_reason := 'Negative meter reading: ' || v_reading;
                        ELSIF v_reason IS NULL AND v_reading > v_max_reading THEN
                            v_code   := 'OUTLIER_READING';
                            v_reason := 'Outlier reading above ' || v_max_reading ||
                                        ' m3: ' || v_reading;
                        END IF;

                        IF v_reason IS NULL THEN
                            IF v_reading = 0 THEN
                                v_agg(v_key).zero_cnt := v_agg(v_key).zero_cnt + 1;
                            ELSE
                                v_agg(v_key).billed := v_agg(v_key).billed + v_reading;
                            END IF;
                        ELSE
                            -- Invalid reading: treated as unaccounted volume
                            v_agg(v_key).missing := v_agg(v_key).missing + 1;
                        END IF;
                    END IF;
                END IF;

                -- ----------------------------------------------------------
                -- Keep clean ids or quarantine the rejected row
                -- ----------------------------------------------------------
                IF v_reason IS NULL THEN
                    v_clean_stg(v_clean_stg.COUNT + 1) := v_rows(i).stg_id;
                ELSE
                    p_rows_rejected := p_rows_rejected + 1;
                    v_rej_stg(v_rej_stg.COUNT + 1)         := v_rows(i).stg_id;
                    v_rej_code(v_rej_code.COUNT + 1)       := v_code;
                    v_rej_reason(v_rej_reason.COUNT + 1)   := v_reason;
                    v_rej_payload(v_rej_payload.COUNT + 1) := SUBSTR(v_payload, 1, 1000);
                END IF;
            END LOOP;
        END LOOP;
        CLOSE c_stg;

        -- ------------------------------------------------------------------
        -- Write one clean NRW record per zone/period
        -- supplied = billed + (missing + zero meters) * average valid reading
        -- ------------------------------------------------------------------
        v_key := v_agg.FIRST;
        WHILE v_key IS NOT NULL LOOP
            v_agg_zone_id  := v_agg(v_key).zone_id;
            v_agg_period   := v_agg(v_key).period_id;
            v_agg_billed   := v_agg(v_key).billed;
            v_agg_observed := v_agg(v_key).observed;
            v_agg_missing  := v_agg(v_key).missing;
            v_agg_zero     := v_agg(v_key).zero_cnt;

            v_valid_cnt := v_agg_observed - v_agg_missing - v_agg_zero;
            v_avg       := CASE WHEN v_valid_cnt > 0
                                THEN v_agg_billed / v_valid_cnt
                                ELSE 0 END;
            v_unbilled  := ROUND((v_agg_missing + v_agg_zero) * v_avg, 2);
            v_supplied  := ROUND(v_agg_billed + v_unbilled, 2);

            MERGE INTO water_records t
            USING (SELECT v_agg_zone_id  AS zone_id,
                          v_agg_period   AS period_id,
                          v_agg_billed   AS billed_vol,
                          v_supplied     AS supplied_vol,
                          v_agg_observed AS meters_observed,
                          v_agg_missing  AS meters_missing,
                          v_agg_zero     AS meters_zero
                     FROM dual) s
            ON (t.zone_id = s.zone_id AND t.period_id = s.period_id)
            WHEN MATCHED THEN
                UPDATE SET t.billed_vol      = s.billed_vol,
                           t.supplied_vol    = s.supplied_vol,
                           t.meters_observed = s.meters_observed,
                           t.meters_missing  = s.meters_missing,
                           t.meters_zero     = s.meters_zero,
                           t.record_status   = 'VERIFIED',
                           t.created_by      = p_actor_user_id,
                           t.updated_at      = SYSTIMESTAMP
            WHEN NOT MATCHED THEN
                INSERT (zone_id, period_id, billed_vol, supplied_vol,
                        meters_observed, meters_missing, meters_zero,
                        record_status, created_by)
                VALUES (s.zone_id, s.period_id, s.billed_vol, s.supplied_vol,
                        s.meters_observed, s.meters_missing, s.meters_zero,
                        'VERIFIED', p_actor_user_id);

            p_records_written := p_records_written + 1;
            v_key := v_agg.NEXT(v_key);
        END LOOP;

        -- ------------------------------------------------------------------
        -- BR5: period-over-period drop, computed once for all records
        -- ------------------------------------------------------------------
        MERGE INTO water_records t
        USING (
            SELECT record_id,
                   ROUND(GREATEST(LEAST(
                       CASE WHEN prev_billed > 0
                            THEN (prev_billed - billed_vol) / prev_billed * 100
                            ELSE 0 END, 100), 0), 2) AS drop_pct
              FROM (
                    SELECT record_id,
                           billed_vol,
                           LAG(billed_vol) OVER (PARTITION BY zone_id ORDER BY period_id) AS prev_billed
                      FROM water_records
              )
        ) s
        ON (t.record_id = s.record_id)
        WHEN MATCHED THEN
            UPDATE SET t.drop_pct = s.drop_pct;

        -- ------------------------------------------------------------------
        -- Insert rejected rows (nothing is lost) and update staging statuses
        -- ------------------------------------------------------------------
        IF v_rej_stg.COUNT > 0 THEN
            FORALL j IN 1 .. v_rej_stg.COUNT
                INSERT INTO etl_rejected_rows
                       (batch_id, stg_id, reject_code, reject_reason, raw_payload)
                VALUES (p_batch_id, v_rej_stg(j), v_rej_code(j),
                        v_rej_reason(j), v_rej_payload(j));
        END IF;

        IF v_clean_stg.COUNT > 0 THEN
            FORALL j IN 1 .. v_clean_stg.COUNT
                UPDATE stg_aguah_raw
                   SET load_status = 'CLEANED'
                 WHERE stg_id = v_clean_stg(j);
        END IF;

        IF v_rej_stg.COUNT > 0 THEN
            FORALL j IN 1 .. v_rej_stg.COUNT
                UPDATE stg_aguah_raw
                   SET load_status = 'REJECTED'
                 WHERE stg_id = v_rej_stg(j);
        END IF;

        p_rows_loaded := v_clean_stg.COUNT;

        -- ------------------------------------------------------------------
        -- Close the batch and write history
        -- ------------------------------------------------------------------
        UPDATE etl_batches
           SET rows_read       = p_rows_read,
               rows_loaded     = p_rows_loaded,
               rows_rejected   = p_rows_rejected,
               status          = 'COMPLETED',
               finished_at     = SYSTIMESTAMP
         WHERE batch_id = p_batch_id;

        wlg_core_pkg.log_audit(
            p_user_id  => p_actor_user_id,
            p_action   => 'ETL_BATCH',
            p_table    => 'ETL_BATCHES',
            p_key      => p_batch_id,
            p_old_value=> 'Batch started',
            p_new_value=> 'read=' || p_rows_read || ', loaded=' || p_rows_loaded ||
                          ', rejected=' || p_rows_rejected ||
                          ', records=' || p_records_written
        );

        IF p_commit THEN
            COMMIT;
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            -- Do not keep half-loaded data: roll back, then mark the batch
            -- FAILED in a clean transaction so the caller gets the real error.
            IF p_commit THEN
                ROLLBACK;
            END IF;

            MERGE INTO etl_batches b
            USING (SELECT p_batch_id AS batch_id FROM dual) s
            ON (b.batch_id = s.batch_id)
            WHEN MATCHED THEN
                UPDATE SET b.status = 'FAILED', b.finished_at = SYSTIMESTAMP
            WHEN NOT MATCHED THEN
                INSERT (batch_id, source_name, run_by, status, finished_at)
                VALUES (p_batch_id, 'AguaH.csv (public Kaggle water-meter dataset)',
                        p_actor_user_id, 'FAILED', SYSTIMESTAMP);

            wlg_core_pkg.log_audit(
                p_user_id  => p_actor_user_id,
                p_action   => 'ETL_FAILED',
                p_table    => 'ETL_BATCHES',
                p_key      => p_batch_id,
                p_old_value=> 'Batch running',
                p_new_value=> 'FAILED: ' || SUBSTR(SQLERRM, 1, 800)
            );

            IF p_commit THEN
                COMMIT;
            END IF;
            RAISE;
    END run_batch;

END wlg_etl_pkg;
/
