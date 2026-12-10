-- =====================================================
-- FILE   : 03_staging.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: a raw copy of the CSV inside Oracle. Nothing is cleaned or removed here.
-- =====================================================

-- Table stg_owid_co2: all columns are text, so a bad value can never stop the loading.
CREATE TABLE stg_owid_co2 (
    stg_id          NUMBER GENERATED ALWAYS AS IDENTITY,  -- Oracle gives the next number by itself
    country         VARCHAR2(100),   -- country or region name, as in the file
    data_year       VARCHAR2(20),    -- year, as text
    iso_code        VARCHAR2(20),    -- 3-letter code (empty for regions)
    population      VARCHAR2(50),
    gdp             VARCHAR2(50),
    co2             VARCHAR2(50),
    co2_per_capita  VARCHAR2(50),
    oil_co2         VARCHAR2(50),
    gas_co2         VARCHAR2(50),
    cement_co2      VARCHAR2(50),
    methane         VARCHAR2(50),
    total_ghg       VARCHAR2(50),
    loaded_at       DATE DEFAULT SYSDATE NOT NULL,        -- when the row was copied
    CONSTRAINT pk_stg_owid_co2 PRIMARY KEY (stg_id)       -- each staging row has its own number
);

-- Copy every row from the external table (the CSV) into the staging table.
INSERT INTO stg_owid_co2 (country, data_year, iso_code, population, gdp, co2,
                          co2_per_capita, oil_co2, gas_co2, cement_co2, methane, total_ghg)
SELECT external_owid_co2.country, external_owid_co2.year, external_owid_co2.iso_code,
       external_owid_co2.population, external_owid_co2.gdp, external_owid_co2.co2,
       external_owid_co2.co2_per_capita, external_owid_co2.oil_co2, external_owid_co2.gas_co2,
       external_owid_co2.cement_co2, external_owid_co2.methane, external_owid_co2.total_ghg
FROM external_owid_co2;

COMMIT;  -- save the work

-- Check 1: should show 56269 (all rows copied)
SELECT COUNT(*) FROM stg_owid_co2;

-- Check 2: rows with no ISO code. Should show 7963 (the regions in your proposal)
SELECT COUNT(*) FROM stg_owid_co2 WHERE stg_owid_co2.iso_code IS NULL;

-- Check 3: rows with empty CO2. Should show 26050 (the 46% in your proposal)
SELECT COUNT(*) FROM stg_owid_co2 WHERE stg_owid_co2.co2 IS NULL;