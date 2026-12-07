-- =====================================================================
-- TechWorth | Step 2A, part 2 of 2
-- =====================================================================

CREATE TABLE stg_survey_2025 (
    response_id   VARCHAR2(30),
    country       VARCHAR2(200),
    dev_type      VARCHAR2(500),
    ed_level      VARCHAR2(200),
    work_exp      VARCHAR2(50),
    years_code    VARCHAR2(50),
    employment    VARCHAR2(500),
    currency      VARCHAR2(200),
    pay_usd       VARCHAR2(50),
    languages     VARCHAR2(1000),
    dbs           VARCHAR2(1000),
    platforms     VARCHAR2(1000),
    webframes     VARCHAR2(1000),
    ai_models     VARCHAR2(1000)
)
ORGANIZATION EXTERNAL (
    TYPE ORACLE_LOADER
    DEFAULT DIRECTORY techworth_dir
    ACCESS PARAMETERS (
        RECORDS DELIMITED BY DETECTED NEWLINE
        SKIP 1                                   -- skip the header line
        NOBADFILE NODISCARDFILE NOLOGFILE        -- no extra files to write
        FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
        MISSING FIELD VALUES ARE NULL            -- empty cell = NULL
        (
            response_id  CHAR(30),
            country      CHAR(200),
            dev_type     CHAR(500),
            ed_level     CHAR(200),
            work_exp     CHAR(50),
            years_code   CHAR(50),
            employment   CHAR(500),
            currency     CHAR(200),
            pay_usd      CHAR(50),
            languages    CHAR(1000),
            dbs          CHAR(1000),
            platforms    CHAR(1000),
            webframes    CHAR(1000),
            ai_models    CHAR(1000)
        )
    )
    LOCATION ('survey_2025_slim.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- Checks. Expected: 49191 rows, then 5 sample rows.
-- SELECT COUNT(*) FROM stg_survey_2025;
-- SELECT response_id, country, dev_type, pay_usd, languages
--   FROM stg_survey_2025 FETCH FIRST 5 ROWS ONLY;
-- ---------------------------------------------------------------------
