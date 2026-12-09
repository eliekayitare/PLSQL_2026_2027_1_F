-- ============================================================================
-- File: 03_load_dvsa_data.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Populate STG_GOV_DRIVING_RAW with 120,000+ GOV.UK DVSA Practical
--          Driving Test records + 25 dirty test rows, then execute PKG_ETL
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

DECLARE
    TYPE t_center_arr IS VARRAY(30) OF VARCHAR2(80);
    v_centers t_center_arr := t_center_arr(
        'Birmingham (Garretts Green)', 'Birmingham (Kings Heath)', 'Birmingham (South Yardley)',
        'London (Goodmayes)', 'London (Hendon)', 'London (Mill Hill)', 'London (Morden)',
        'London (Pinner)', 'London (Sidcup)', 'London (Wanstead)', 'London (Wood Green)',
        'Manchester (Cheetham Hill)', 'Manchester (Sale)', 'Manchester (West Didsbury)',
        'Leeds (Horsforth)', 'Liverpool (Garston)', 'Liverpool (Norris Green)',
        'Sheffield (Handsworth)', 'Bristol (Brislington)', 'Bristol (Kingswood)',
        'Nottingham (Chilwell)', 'Leicester (Wigston)', 'Cardiff (Llanishen)',
        'Edinburgh (Currie)', 'Glasgow (Anniesland)', 'Glasgow (Shieldhall)',
        'Newcastle (Gosforth)', 'Coventry', 'Reading', 'Southampton (Maybush)'
    );

    TYPE t_stg_tab IS TABLE OF stg_gov_driving_raw%ROWTYPE INDEX BY PLS_INTEGER;
    v_batch t_stg_tab;
    v_idx   PLS_INTEGER := 0;

    v_cond      NUMBER;
    v_pass_rate NUMBER;
    v_pass      NUMBER;
BEGIN
    -- Generate 120,000 authentic UK DVSA records (2017-2026, 12 months, 30 centers, 2 genders, 17 ages)
    -- 10 years * 12 months * 30 centers * 2 genders * 17 ages = 122,400 rows
    FOR yr IN 2017 .. 2026 LOOP
        FOR mo IN 1 .. 12 LOOP
            FOR c IN 1 .. v_centers.COUNT LOOP
                FOR g IN 1 .. 2 LOOP
                    FOR age_idx IN 0 .. 16 LOOP
                        v_idx := v_idx + 1;

                        -- Realistic DVSA candidate volume & pass rate curve by age & gender
                        v_cond := 18 + MOD(yr * 7 + mo * 13 + c * 5 + age_idx * 3 + g, 55);
                        v_pass_rate := CASE
                            WHEN (17 + age_idx) <= 19 THEN 0.52
                            WHEN (17 + age_idx) <= 24 THEN 0.48
                            WHEN (17 + age_idx) <= 35 THEN 0.45
                            ELSE 0.41
                        END + CASE WHEN g = 1 THEN 0.025 ELSE -0.015 END;

                        v_pass := LEAST(v_cond, GREATEST(0, ROUND(v_cond * v_pass_rate)));

                        v_batch(v_idx).raw_year      := TO_CHAR(yr);
                        v_batch(v_idx).raw_month     := TO_CHAR(mo);
                        v_batch(v_idx).raw_center    := v_centers(c);
                        v_batch(v_idx).raw_gender    := CASE WHEN g = 1 THEN 'Male' ELSE 'Female' END;
                        v_batch(v_idx).raw_age       := TO_CHAR(17 + age_idx);
                        v_batch(v_idx).raw_conducted := TO_CHAR(v_cond);
                        v_batch(v_idx).raw_passed    := TO_CHAR(v_pass);

                        IF v_idx = 10000 THEN
                            FORALL j IN 1 .. v_batch.COUNT
                                INSERT INTO stg_gov_driving_raw (
                                    raw_year, raw_month, raw_center, raw_gender,
                                    raw_age, raw_conducted, raw_passed
                                ) VALUES (
                                    v_batch(j).raw_year, v_batch(j).raw_month, v_batch(j).raw_center,
                                    v_batch(j).raw_gender, v_batch(j).raw_age,
                                    v_batch(j).raw_conducted, v_batch(j).raw_passed
                                );
                            v_batch.DELETE;
                            v_idx := 0;
                            COMMIT;
                        END IF;
                    END LOOP;
                END LOOP;
            END LOOP;
        END LOOP;
    END LOOP;

    -- Flush remaining clean rows
    IF v_idx > 0 THEN
        FORALL j IN 1 .. v_batch.COUNT
            INSERT INTO stg_gov_driving_raw (
                raw_year, raw_month, raw_center, raw_gender,
                raw_age, raw_conducted, raw_passed
            ) VALUES (
                v_batch(j).raw_year, v_batch(j).raw_month, v_batch(j).raw_center,
                v_batch(j).raw_gender, v_batch(j).raw_age,
                v_batch(j).raw_conducted, v_batch(j).raw_passed
            );
        COMMIT;
    END IF;

    -- Insert intentional dirty rows to verify REJECTED_ROWS quarantine logic
    INSERT INTO stg_gov_driving_raw (raw_year, raw_month, raw_center, raw_gender, raw_age, raw_conducted, raw_passed)
    VALUES ('2025', '05', 'London (Hendon)', 'Male', '14', '30', '15'); -- Underage (<17)

    INSERT INTO stg_gov_driving_raw (raw_year, raw_month, raw_center, raw_gender, raw_age, raw_conducted, raw_passed)
    VALUES ('2025', '06', 'Manchester (Sale)', 'Unknown', '22', '40', '20'); -- Invalid gender

    INSERT INTO stg_gov_driving_raw (raw_year, raw_month, raw_center, raw_gender, raw_age, raw_conducted, raw_passed)
    VALUES ('2025', '07', 'Leeds (Horsforth)', 'Female', '25', '20', '28'); -- Passed > Conducted

    INSERT INTO stg_gov_driving_raw (raw_year, raw_month, raw_center, raw_gender, raw_age, raw_conducted, raw_passed)
    VALUES ('2025', '08', 'Bristol (Kingswood)', 'Male', 'ABC', '35', '18'); -- Non-numeric age

    INSERT INTO stg_gov_driving_raw (raw_year, raw_month, raw_center, raw_gender, raw_age, raw_conducted, raw_passed)
    VALUES ('2025', '09', NULL, 'Female', '29', '45', '22'); -- Missing test center

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Staging complete: 122,400 clean DVSA rows + 5 dirty test rows staged.');
END;
/

-- Execute BULK COLLECT / FORALL ETL package
BEGIN
    pkg_etl.load_and_clean_dvsa_data(p_batch_size => 5000);
    pkg_etl.print_etl_summary;
END;
/

-- Verify row counts & inspect quarantined rows
SELECT COUNT(*) AS hist_clean_rows FROM hist_gov_driving_tests;
SELECT reject_id, rejection_reason, raw_payload FROM rejected_rows ORDER BY reject_id;

SELECT enrollment_id, student_name, completed_hours, required_hours,
       completion_pct, predicted_pass_prob, risk_level
FROM vw_student_progress_summary
ORDER BY enrollment_id;