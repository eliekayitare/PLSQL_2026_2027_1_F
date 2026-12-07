SET SERVEROUTPUT ON
/*
 * File:      03_staging.sql
 * Purpose:   Create staging table STG_WPDX_RAW with raw text VARCHAR2 columns
 *            matching all 54 CSV header columns of wpdx_enhanced.csv in order,
 *            with load_run_id and staging_row_no metadata and no business constraints.
 * Run Order: 03 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

DECLARE
    ex_table_missing EXCEPTION;
    PRAGMA EXCEPTION_INIT(ex_table_missing, -942);
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE stg_wpdx_raw PURGE';
    DBMS_OUTPUT.PUT_LINE('Dropped existing STG_WPDX_RAW.');
EXCEPTION
    WHEN ex_table_missing THEN
        NULL;
END;
/

CREATE TABLE stg_wpdx_raw (
    load_run_id             NUMBER,
    staging_row_no          NUMBER(10),
    lat_deg                 VARCHAR2(255),
    lon_deg                 VARCHAR2(255),
    status_id               VARCHAR2(255),
    report_date             VARCHAR2(255),
    source                  VARCHAR2(255),
    water_source_clean      VARCHAR2(255),
    water_tech_clean        VARCHAR2(255),
    clean_country_id        VARCHAR2(255),
    clean_country_name      VARCHAR2(255),
    clean_adm1              VARCHAR2(255),
    clean_adm2              VARCHAR2(255),
    clean_adm3              VARCHAR2(255),
    clean_adm4              VARCHAR2(255),
    activity_id             VARCHAR2(255),
    scheme_id               VARCHAR2(255),
    wpdx_id                 VARCHAR2(255),
    install_year            VARCHAR2(255),
    installer               VARCHAR2(255),
    rehab_year              VARCHAR2(255),
    rehabilitator           VARCHAR2(255),
    management_clean        VARCHAR2(255),
    pay_clean               VARCHAR2(255),
    status_clean            VARCHAR2(255),
    fecal_coliform_presence VARCHAR2(255),
    fecal_coliform_value    VARCHAR2(255),
    subjective_quality      VARCHAR2(255),
    notes                   VARCHAR2(1000),
    local_population        VARCHAR2(255),
    assigned_population     VARCHAR2(255),
    facility_type           VARCHAR2(255),
    water_source_category   VARCHAR2(255),
    water_tech_category     VARCHAR2(255),
    created_timestamp       VARCHAR2(255),
    dataset_title           VARCHAR2(255),
    rehab_priority          VARCHAR2(255),
    would_gain_access       VARCHAR2(255),
    usage_cap               VARCHAR2(255),
    criticality             VARCHAR2(255),
    pressure                VARCHAR2(255),
    distance_to_primary     VARCHAR2(255),
    distance_to_secondary   VARCHAR2(255),
    distance_to_tertiary    VARCHAR2(255),
    distance_to_city        VARCHAR2(255),
    distance_to_town        VARCHAR2(255),
    is_urban                VARCHAR2(255),
    days_since_report       VARCHAR2(255),
    staleness               VARCHAR2(255),
    prediction_yes_0y       VARCHAR2(255),
    prediction_yes_2y       VARCHAR2(255),
    prediction_no_0y        VARCHAR2(255),
    prediction_no_2y        VARCHAR2(255),
    predicted_status_0y     VARCHAR2(255),
    predicted_status_2y     VARCHAR2(255),
    predicted_category      VARCHAR2(255)
);

COMMENT ON TABLE stg_wpdx_raw IS 'Raw landing table for WPdx Rwanda CSV rows (no business constraints; cleaned only via pkg_load).';
COMMENT ON COLUMN stg_wpdx_raw.load_run_id IS 'Load run identifier linking staged rows to LOAD_RUN.';
COMMENT ON COLUMN stg_wpdx_raw.staging_row_no IS 'Original 1-based data row number from the CSV file.';

CREATE INDEX ix_stg_wpdx_run_row ON stg_wpdx_raw(load_run_id, staging_row_no);

GRANT INSERT, SELECT ON stg_wpdx_raw TO aquatrack_app;

SELECT COUNT(*) AS stg_column_count
FROM user_tab_columns
WHERE table_name = 'STG_WPDX_RAW';

SELECT column_id, column_name, data_type, data_length
FROM user_tab_columns
WHERE table_name = 'STG_WPDX_RAW'
ORDER BY column_id;
