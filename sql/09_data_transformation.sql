-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Load and verify cleaned agricultural data

set serveroutput on;
set feedback on;
set heading on;
set linesize 200;
set pagesize 100;
set autocommit off;

whenever sqlerror exit sql.sqlcode rollback;

alter session set nls_numeric_characters = '.,';

prompt === LOADING 2022 AGRICULTURAL DATA ===

begin
    data_load_pkg.load_year(2022);
end;
/

prompt === LOADING 2024 AGRICULTURAL DATA ===

begin
    data_load_pkg.load_year(2024);
end;
/

prompt === DATA LOAD SUMMARY ===

column load_status format a15;

select s.survey_year,
       l.total_records,
       l.accepted_records,
       l.rejected_records,
       l.load_status
from data_load_log l
join agricultural_seasons s
on l.season_id = s.season_id
order by s.survey_year;

prompt === DESTINATION TABLE VERIFICATION ===

column table_name format a25;

select 'FARMERS' as table_name, count(*) as total_records from farmers
union all
select 'PLOTS', count(*) from plots
union all
select 'PRODUCTION_RECORDS', count(*) from production_records
union all
select 'PRODUCTION_USAGE', count(*) from production_usage
union all
select 'POST_HARVEST_LOSSES', count(*) from post_harvest_losses
union all
select 'DATA_LOAD_LOG', count(*) from data_load_log
union all
select 'REJECTED_RECORDS', count(*) from rejected_records;

prompt === REJECTED RECORD SUMMARY ===

column rejection_reason format a100;

select rejection_reason, count(*) as total_records
from rejected_records
group by rejection_reason
order by total_records desc;

prompt === FINAL DATA RECONCILIATION ===

select sum(total_records) as raw_records,
       sum(accepted_records) as accepted_records,
       sum(rejected_records) as rejected_records,
       sum(total_records) -
       sum(accepted_records) -
       sum(rejected_records) as difference
from data_load_log;

prompt === DATA TRANSFORMATION COMPLETE ===
prompt === REVIEW RESULTS BEFORE COMMIT ===
