SELECT table_name FROM user_tables
WHERE table_name IN (
    'ROLES', 'DISTRICTS', 'USERS', 'OFFICER_DISTRICTS', 'THRESHOLDS',
    'RAINFALL_RECORDS', 'VEGETATION_READINGS', 'ALERTS', 'ADVISORIES',
    'FARMER_QUESTIONS', 'STG_RAINFALL_IMPORT', 'REJECTED_RAINFALL_ROWS', 'AUDIT_LOG'
)
ORDER BY table_name;
SET SERVEROUTPUT ON;
-- ============================================================================
-- INSY 8311: Database Development with PL/SQL - Final Project
-- Project: Rwanda Farm Rainfall Risk Advisor
-- Author: IRADUKUNDA Diane (20251SEN123) - Group F
-- File: 02_seed_lookup_and_etl.sql
-- Purpose: Seeds Roles, 30 Rwanda Districts, Sample Users, Officer Assignments,
--          Thresholds, NDVI Staging Table, and PL/SQL ETL Validation Procedures.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. SEED ROLES
-- ----------------------------------------------------------------------------
INSERT INTO roles VALUES (seq_role_id.NEXTVAL, 'ADMIN', 'System administrator: manages users, thresholds, and audit logs');
INSERT INTO roles VALUES (seq_role_id.NEXTVAL, 'EXTENSION_OFFICER', 'Agricultural extension officer: monitors assigned districts and disseminates advisories');
INSERT INTO roles VALUES (seq_role_id.NEXTVAL, 'FARMER', 'Smallholder farmer: accesses district rainfall/vegetation risk status and advisories');

-- ----------------------------------------------------------------------------
-- 2. SEED ALL 30 RWANDA DISTRICTS (Matches WFP/HDX PCODE RW11 - RW57)
-- ----------------------------------------------------------------------------
-- Kigali City (RW1)
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW11', 'Nyarugenge', 'RW1', 'Kigali City');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW12', 'Gasabo',     'RW1', 'Kigali City');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW13', 'Kicukiro',   'RW1', 'Kigali City');

-- Southern Province (RW2)
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW21', 'Nyanza',     'RW2', 'Southern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW22', 'Gisagara',   'RW2', 'Southern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW23', 'Nyaruguru',  'RW2', 'Southern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW24', 'Huye',       'RW2', 'Southern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW25', 'Nyamagabe',  'RW2', 'Southern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW26', 'Ruhango',    'RW2', 'Southern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW27', 'Muhanga',    'RW2', 'Southern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW28', 'Kamonyi',    'RW2', 'Southern');

-- Western Province (RW3)
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW31', 'Karongi',    'RW3', 'Western');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW32', 'Rutsiro',    'RW3', 'Western');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW33', 'Rubavu',     'RW3', 'Western');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW34', 'Nyabihu',    'RW3', 'Western');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW35', 'Ngororero',  'RW3', 'Western');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW36', 'Rusizi',     'RW3', 'Western');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW37', 'Nyamasheke', 'RW3', 'Western');

-- Northern Province (RW4)
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW41', 'Rulindo',    'RW4', 'Northern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW42', 'Gakenke',    'RW4', 'Northern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW43', 'Musanze',    'RW4', 'Northern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW44', 'Burera',     'RW4', 'Northern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW45', 'Gicumbi',    'RW4', 'Northern');

-- Eastern Province (RW5)
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW51', 'Rwamagana',  'RW5', 'Eastern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW52', 'Nyagatare',  'RW5', 'Eastern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW53', 'Gatsibo',    'RW5', 'Eastern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW54', 'Kayonza',    'RW5', 'Eastern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW55', 'Kirehe',     'RW5', 'Eastern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW56', 'Ngoma',      'RW5', 'Eastern');
INSERT INTO districts VALUES (seq_district_id.NEXTVAL, 'RW57', 'Bugesera',   'RW5', 'Eastern');

-- ----------------------------------------------------------------------------
-- 3. SEED SAMPLE USERS (Admins, Extension Officers, and Farmers)
-- ----------------------------------------------------------------------------
-- Admin (user_id = 1001)
INSERT INTO users (user_id, full_name, phone_number, email, role_id, district_id, is_active, has_smartphone)
VALUES (seq_user_id.NEXTVAL, 'Diane Iradukunda', '+250788100001', 'admin@rwarain.rw',
        (SELECT role_id FROM roles WHERE role_name = 'ADMIN'),
        (SELECT district_id FROM districts WHERE district_pcode = 'RW12'), 'Y', 'Y');

-- Active Extension Officers (user_id = 1002, 1003) & Inactive Officer (user_id = 1004)
INSERT INTO users (user_id, full_name, phone_number, email, role_id, district_id, is_active, has_smartphone)
VALUES (seq_user_id.NEXTVAL, 'Jean Bosco Habimana', '+250788200001', 'j.habimana@minagri.gov.rw',
        (SELECT role_id FROM roles WHERE role_name = 'EXTENSION_OFFICER'),
        (SELECT district_id FROM districts WHERE district_pcode = 'RW57'), 'Y', 'Y');

INSERT INTO users (user_id, full_name, phone_number, email, role_id, district_id, is_active, has_smartphone)
VALUES (seq_user_id.NEXTVAL, 'Claudine Uwimana', '+250788200002', 'c.uwimana@minagri.gov.rw',
        (SELECT role_id FROM roles WHERE role_name = 'EXTENSION_OFFICER'),
        (SELECT district_id FROM districts WHERE district_pcode = 'RW33'), 'Y', 'Y');

INSERT INTO users (user_id, full_name, phone_number, email, role_id, district_id, is_active, has_smartphone)
VALUES (seq_user_id.NEXTVAL, 'Patrick Ndayishimiye', '+250788200003', 'p.ndayishimiye@minagri.gov.rw',
        (SELECT role_id FROM roles WHERE role_name = 'EXTENSION_OFFICER'),
        (SELECT district_id FROM districts WHERE district_pcode = 'RW24'), 'N', 'Y');

-- Farmers (Including farmers without smartphones served via Extension Officer outreach)
INSERT INTO users (user_id, full_name, phone_number, email, role_id, district_id, is_active, has_smartphone)
VALUES (seq_user_id.NEXTVAL, 'Emmanuel Mugisha', '+250788300001', 'e.mugisha@farmer.rw',
        (SELECT role_id FROM roles WHERE role_name = 'FARMER'),
        (SELECT district_id FROM districts WHERE district_pcode = 'RW57'), 'Y', 'Y');

INSERT INTO users (user_id, full_name, phone_number, email, role_id, district_id, is_active, has_smartphone)
VALUES (seq_user_id.NEXTVAL, 'Esperance Mukamana', '+250788300002', NULL,
        (SELECT role_id FROM roles WHERE role_name = 'FARMER'),
        (SELECT district_id FROM districts WHERE district_pcode = 'RW57'), 'Y', 'N');

INSERT INTO users (user_id, full_name, phone_number, email, role_id, district_id, is_active, has_smartphone)
VALUES (seq_user_id.NEXTVAL, 'Theogene Hakizimana', '+250788300003', NULL,
        (SELECT role_id FROM roles WHERE role_name = 'FARMER'),
        (SELECT district_id FROM districts WHERE district_pcode = 'RW33'), 'Y', 'N');

-- ----------------------------------------------------------------------------
-- 4. ASSIGN EXTENSION OFFICERS TO DISTRICTS (Enforces Rule 3)
-- ----------------------------------------------------------------------------
-- Jean Bosco (1002) covers Eastern drought-prone districts: Bugesera (RW57) & Nyagatare (RW52)
INSERT INTO officer_districts VALUES (
    seq_assignment_id.NEXTVAL, 1002,
    (SELECT district_id FROM districts WHERE district_pcode = 'RW57'), SYSDATE, 'Y'
);
INSERT INTO officer_districts VALUES (
    seq_assignment_id.NEXTVAL, 1002,
    (SELECT district_id FROM districts WHERE district_pcode = 'RW52'), SYSDATE, 'N'
);

-- Claudine (1003) covers Western high-rainfall districts: Rubavu (RW33) & Nyabihu (RW34)
INSERT INTO officer_districts VALUES (
    seq_assignment_id.NEXTVAL, 1003,
    (SELECT district_id FROM districts WHERE district_pcode = 'RW33'), SYSDATE, 'Y'
);
INSERT INTO officer_districts VALUES (
    seq_assignment_id.NEXTVAL, 1003,
    (SELECT district_id FROM districts WHERE district_pcode = 'RW34'), SYSDATE, 'N'
);

-- ----------------------------------------------------------------------------
-- 5. SEED DEFAULT RISK THRESHOLDS
-- ----------------------------------------------------------------------------
INSERT INTO thresholds (
    threshold_id, parameter_name, drought_anomaly_pct, consecutive_periods_n,
    heavy_rain_mm, heavy_rain_anomaly_pct, updated_by
) VALUES (
    seq_threshold_id.NEXTVAL, 'NATIONAL_DEFAULT_THRESHOLDS',
    75.00,  -- Drought flag when rainfall anomaly <= 75% of normal
    3,      -- Trigger DROUGHT alert after 3 consecutive dry dekads
    95.00,  -- Flood-risk flag when 10-day rainfall >= 95 mm
    175.00, -- Or when anomaly >= 175% of normal
    1001
);

COMMIT;

-- ----------------------------------------------------------------------------
-- 6. NDVI STAGING TABLE (For rwa-ndvi-subnat-full.csv Import)
-- ----------------------------------------------------------------------------
CREATE TABLE stg_ndvi_import (
    stg_ndvi_id NUMBER PRIMARY KEY,
    date_str    VARCHAR2(20),
    adm_level   NUMBER,
    adm_id      NUMBER,
    pcode       VARCHAR2(20),
    n_pixels    NUMBER,
    vim         NUMBER,
    vim_avg     NUMBER,
    viq         NUMBER
);

CREATE SEQUENCE seq_stg_ndvi_id START WITH 1 INCREMENT BY 1;

-- ----------------------------------------------------------------------------
-- 7. PL/SQL ETL PROCEDURE: VALIDATE & LOAD RAINFALL DATA (Enforces Rule 6)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_load_rainfall_data (
    p_loaded_count   OUT NUMBER,
    p_rejected_count OUT NUMBER
) IS
    v_district_id   districts.district_id%TYPE;
    v_period_date   DATE;
    v_year          NUMBER(4);
    v_month         NUMBER(2);
    v_dekad_in_m    NUMBER(1);
    v_dekad_of_y    NUMBER(2);
    v_exists        NUMBER;
BEGIN
    p_loaded_count   := 0;
    p_rejected_count := 0;

    FOR r IN (SELECT * FROM stg_rainfall_import ORDER BY stg_id) LOOP
        -- Validation 1: Reject province-level rows (adm_level != 2)
        IF NVL(r.adm_level, 0) != 2 THEN
            INSERT INTO rejected_rainfall_rows (
                reject_id, stg_id, raw_pcode, raw_date, raw_adm_level, raw_rainfall_mm, rejection_reason
            ) VALUES (
                seq_reject_id.NEXTVAL, r.stg_id, r.pcode, r.date_str, r.adm_level, r.rfh,
                'Non-district aggregation level (adm_level=' || NVL(TO_CHAR(r.adm_level), 'NULL') || ')'
            );
            p_rejected_count := p_rejected_count + 1;
            CONTINUE;
        END IF;

        -- Validation 2: Reject negative or missing rainfall/period
        IF r.rfh IS NULL OR r.rfh < 0 OR r.date_str IS NULL OR r.pcode IS NULL THEN
            INSERT INTO rejected_rainfall_rows (
                reject_id, stg_id, raw_pcode, raw_date, raw_adm_level, raw_rainfall_mm, rejection_reason
            ) VALUES (
                seq_reject_id.NEXTVAL, r.stg_id, r.pcode, r.date_str, r.adm_level, r.rfh,
                'Invalid or negative rainfall amount, missing PCODE, or missing date'
            );
            p_rejected_count := p_rejected_count + 1;
            CONTINUE;
        END IF;

        -- Validation 3: Lookup district_id from PCODE
        BEGIN
            SELECT district_id INTO v_district_id
            FROM districts
            WHERE district_pcode = TRIM(r.pcode);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                INSERT INTO rejected_rainfall_rows (
                    reject_id, stg_id, raw_pcode, raw_date, raw_adm_level, raw_rainfall_mm, rejection_reason
                ) VALUES (
                    seq_reject_id.NEXTVAL, r.stg_id, r.pcode, r.date_str, r.adm_level, r.rfh,
                    'Unknown district PCODE: ' || r.pcode
                );
                p_rejected_count := p_rejected_count + 1;
                CONTINUE;
        END;

        v_period_date := TO_DATE(SUBSTR(r.date_str, 1, 10), 'YYYY-MM-DD');

        -- Validation 4: Reject duplicate (district_id, period_date) e.g., secondary RW36 polygon
        SELECT COUNT(*) INTO v_exists
        FROM rainfall_records
        WHERE district_id = v_district_id
          AND period_date = v_period_date;

        IF v_exists > 0 THEN
            INSERT INTO rejected_rainfall_rows (
                reject_id, stg_id, raw_pcode, raw_date, raw_adm_level, raw_rainfall_mm, rejection_reason
            ) VALUES (
                seq_reject_id.NEXTVAL, r.stg_id, r.pcode, r.date_str, r.adm_level, r.rfh,
                'Duplicate district-period record (e.g., secondary adm_id polygon for ' || r.pcode || ')'
            );
            p_rejected_count := p_rejected_count + 1;
            CONTINUE;
        END IF;

        -- Compute year, month, dekad_in_month (1,2,3), and dekad_of_year (1..36)
        v_year       := EXTRACT(YEAR FROM v_period_date);
        v_month      := EXTRACT(MONTH FROM v_period_date);
        v_dekad_in_m := CASE
                            WHEN EXTRACT(DAY FROM v_period_date) <= 10 THEN 1
                            WHEN EXTRACT(DAY FROM v_period_date) <= 20 THEN 2
                            ELSE 3
                        END;
        v_dekad_of_y := ((v_month - 1) * 3) + v_dekad_in_m;

        -- Insert clean record
        INSERT INTO rainfall_records (
            record_id, district_id, adm_id, period_date, record_year, record_month,
            dekad_in_month, dekad_of_year, rainfall_mm, long_term_avg_mm, anomaly_pct,
            r1h_mm, r3h_mm, data_version
        ) VALUES (
            seq_rainfall_id.NEXTVAL, v_district_id, r.adm_id, v_period_date, v_year, v_month,
            v_dekad_in_m, v_dekad_of_y, r.rfh, r.rfh_avg, r.rfq,
            r.r1h, r.r3h, NVL(r.version_str, 'final')
        );
        p_loaded_count := p_loaded_count + 1;
    END LOOP;
END pr_load_rainfall_data;
/

-- ----------------------------------------------------------------------------
-- 8. PL/SQL ETL PROCEDURE: VALIDATE & LOAD NDVI VEGETATION DATA
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_load_ndvi_data (
    p_loaded_count  OUT NUMBER,
    p_skipped_count OUT NUMBER
) IS
    v_district_id districts.district_id%TYPE;
    v_period_date DATE;
    v_exists      NUMBER;
BEGIN
    p_loaded_count  := 0;
    p_skipped_count := 0;

    FOR n IN (SELECT * FROM stg_ndvi_import ORDER BY stg_ndvi_id) LOOP
        IF NVL(n.adm_level, 0) != 2 OR n.vim IS NULL OR n.date_str IS NULL THEN
            p_skipped_count := p_skipped_count + 1;
            CONTINUE;
        END IF;

        BEGIN
            SELECT district_id INTO v_district_id
            FROM districts
            WHERE district_pcode = TRIM(n.pcode);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_skipped_count := p_skipped_count + 1;
                CONTINUE;
        END;

        v_period_date := TO_DATE(SUBSTR(n.date_str, 1, 10), 'YYYY-MM-DD');

        SELECT COUNT(*) INTO v_exists
        FROM vegetation_readings
        WHERE district_id = v_district_id
          AND period_date = v_period_date;

        IF v_exists > 0 THEN
            p_skipped_count := p_skipped_count + 1;
            CONTINUE;
        END IF;

        INSERT INTO vegetation_readings (
            veg_id, district_id, period_date, ndvi_value, ndvi_avg, ndvi_anomaly
        ) VALUES (
            seq_veg_id.NEXTVAL, v_district_id, v_period_date, n.vim, n.vim_avg, n.viq
        );
        p_loaded_count := p_loaded_count + 1;
    END LOOP;
END pr_load_ndvi_data;
/

SELECT 'ROLES' AS tbl, COUNT(*) AS cnt FROM roles
UNION ALL SELECT 'DISTRICTS', COUNT(*) FROM districts
UNION ALL SELECT 'USERS', COUNT(*) FROM users
UNION ALL SELECT 'OFFICER_DISTRICTS', COUNT(*) FROM officer_districts
UNION ALL SELECT 'THRESHOLDS', COUNT(*) FROM thresholds;