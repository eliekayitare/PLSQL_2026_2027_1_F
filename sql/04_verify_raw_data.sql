-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Verify imported raw agricultural records

set serveroutput on;
prompt === RAW DATA IMPORT SUMMARY ===
select '2022' as survey_year, count(*) as total_records from stg_production_2022
union all
select '2024', count(*) from stg_production_2024;

prompt === COMBINED RECORD COUNT ===
select (select count(*) from stg_production_2022) + (select count(*) from stg_production_2024) as total_raw_records from dual;

prompt === STAGING COLUMN VERIFICATION ===
select table_name, count(*) as total_columns from user_tab_columns
where table_name in ('STG_PRODUCTION_2022', 'STG_PRODUCTION_2024')
group by table_name order by table_name;

