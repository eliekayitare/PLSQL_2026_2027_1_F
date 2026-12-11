-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Identify raw agricultural data quality issues

set serveroutput on;
set feedback on;
set heading on;
set pagesize 100;
set linesize 200;

prompt === 2022 RECORD ID VERIFICATION ===

select count(*) as total_records,
       count(distinct id) as unique_ids,
       count(*) - count(id) as missing_ids,
       count(id) - count(distinct id) as duplicate_ids
from stg_production_2022;

prompt === 2024 RECORD ID VERIFICATION ===

select count(*) as total_records,
       count(distinct id) as unique_ids,
       count(*) - count(id) as missing_ids,
       count(id) - count(distinct id) as duplicate_ids
from stg_production_2024;

prompt === 2022 MISSING VALUES ===

select count(*) - count(trim(s1q1)) as missing_province,
       count(*) - count(trim(s1q2)) as missing_district,
       count(*) - count(trim(s2q4)) as missing_crop,
       count(*) - count(trim(s2q2)) as missing_area,
       count(*) - count(trim(s2q21)) as missing_harvest
from stg_production_2022;

prompt === 2024 MISSING VALUES ===

select count(*) - count(trim(s1q1)) as missing_province,
       count(*) - count(trim(s1q2)) as missing_district,
       count(*) - count(trim(s2q4)) as missing_crop,
       count(*) - count(trim(s2q2)) as missing_area,
       count(*) - count(trim(s2q21)) as missing_harvest
from stg_production_2024;

prompt === INITIAL DATA PROFILING COMPLETE ===



prompt === 2022 MISSING HARVEST INVESTIGATION ===

select count(*) as missing_harvest,
       count(trim(s2q19_3)) as harvested_available,
       count(trim(s2q20_2)) as remaining_available,
       count(case
           when trim(s2q19_3) is not null
           and trim(s2q20_2) is not null
           then 1
       end) as both_available
from stg_production_2022
where trim(s2q21) is null;

prompt === 2024 MISSING HARVEST INVESTIGATION ===

select count(*) as missing_harvest,
       count(trim(s2q19_3)) as harvested_available,
       count(trim(s2q20_2)) as remaining_available,
       count(case
           when trim(s2q19_3) is not null
           and trim(s2q20_2) is not null
           then 1
       end) as both_available
from stg_production_2024
where trim(s2q21) is null;

prompt === 2022 INVALID NUMERIC VALUES ===

select count(case when validate_conversion(
           trim(s2q2) as number) = 0
           then 1 end) as invalid_area,
       count(case when validate_conversion(
           trim(s2q21) as number) = 0
           then 1 end) as invalid_harvest
from stg_production_2022;

prompt === 2024 INVALID NUMERIC VALUES ===

select count(case when validate_conversion(
           trim(s2q2) as number) = 0
           then 1 end) as invalid_area,
       count(case when validate_conversion(
           trim(s2q21) as number) = 0
           then 1 end) as invalid_harvest
from stg_production_2024;

prompt === 2022 NEGATIVE VALUES ===

select count(case when
           to_number(s2q2 default null on conversion error) < 0
           then 1 end) as negative_area,
       count(case when
           to_number(s2q21 default null on conversion error) < 0
           then 1 end) as negative_harvest
from stg_production_2022;

prompt === 2024 NEGATIVE VALUES ===

select count(case when
           to_number(s2q2 default null on conversion error) < 0
           then 1 end) as negative_area,
       count(case when
           to_number(s2q21 default null on conversion error) < 0
           then 1 end) as negative_harvest
from stg_production_2024;

prompt === ADVANCED DATA PROFILING COMPLETE ===


prompt === 2022 PROVINCE VALUES ===

select distinct s1q1 as province
from stg_production_2022
order by s1q1;

prompt === 2024 PROVINCE VALUES ===

select distinct s1q1 as province
from stg_production_2024
order by s1q1;

prompt === 2022 DISTRICT VALUES ===

select distinct s1q2 as district
from stg_production_2022
order by s1q2;

prompt === 2024 DISTRICT VALUES ===

select distinct s1q2 as district
from stg_production_2024
order by s1q2;

prompt === 2022 CROP CATEGORIES ===

select distinct cropcategory
from stg_production_2022
order by cropcategory;

prompt === 2024 CROP CATEGORIES ===

select distinct cropcategory
from stg_production_2024
order by cropcategory;

prompt === 2022 MEASUREMENT UNITS ===

select distinct s2q19_1 as measurement_unit
from stg_production_2022
order by s2q19_1;

prompt === 2024 MEASUREMENT UNITS ===

select distinct s2q19_1 as measurement_unit
from stg_production_2024
order by s2q19_1;

prompt === DATA STANDARDIZATION ANALYSIS COMPLETE ===


set linesize 200;
set pagesize 100;
set feedback on;

column farmer_type format a40;

prompt === 2022 FARMER TYPES ===

select trim(s1q7) as farmer_type, count(*) as total_records
from stg_production_2022
group by trim(s1q7)
order by farmer_type;

prompt === 2024 FARMER TYPES ===

select trim(s1q7) as farmer_type, count(*) as total_records
from stg_production_2024
group by trim(s1q7)
order by farmer_type;

prompt === 2022 UNIQUE FARMERS ===

select count(*) as unique_farmers
from (
    select distinct trim(s1q2), trim(segment_id), trim(s1q6)
    from stg_production_2022
);

prompt === 2024 UNIQUE FARMERS ===

select count(*) as unique_farmers
from (
    select distinct trim(s1q2), trim(segment_id), trim(s1q6)
    from stg_production_2024
);

prompt === 2022 UNIQUE PLOTS ===

select count(*) as unique_plots
from (
    select distinct trim(s1q2), trim(segment_id),
                    trim(s1q6), trim(s2q1)
    from stg_production_2022
);

prompt === 2024 UNIQUE PLOTS ===

select count(*) as unique_plots
from (
    select distinct trim(s1q2), trim(segment_id),
                    trim(s1q6), trim(s2q1)
    from stg_production_2024
);

prompt === FARMER AND PLOT ANALYSIS COMPLETE ===


alter session set nls_numeric_characters = '.,';

prompt === 2022 CONFLICTING FARMER TYPES ===

select count(*) as conflicting_farmers
from (
    select trim(s1q2), trim(segment_id), trim(s1q6)
    from stg_production_2022
    group by trim(s1q2), trim(segment_id), trim(s1q6)
    having count(distinct trim(s1q7)) > 1
);

prompt === 2024 CONFLICTING FARMER TYPES ===

select count(*) as conflicting_farmers
from (
    select trim(s1q2), trim(segment_id), trim(s1q6)
    from stg_production_2024
    group by trim(s1q2), trim(segment_id), trim(s1q6)
    having count(distinct trim(s1q7)) > 1
);

prompt === 2022 CONFLICTING PLOT AREAS ===

select count(*) as conflicting_plots
from (
    select trim(s1q2), trim(segment_id),
           trim(s1q6), trim(s2q1)
    from stg_production_2022
    group by trim(s1q2), trim(segment_id),
             trim(s1q6), trim(s2q1)
    having count(distinct to_number(trim(s2q2)
        default null on conversion error)) > 1
);

prompt === 2024 CONFLICTING PLOT AREAS ===

select count(*) as conflicting_plots
from (
    select trim(s1q2), trim(segment_id),
           trim(s1q6), trim(s2q1)
    from stg_production_2024
    group by trim(s1q2), trim(segment_id),
             trim(s1q6), trim(s2q1)
    having count(distinct to_number(trim(s2q2)
        default null on conversion error)) > 1
);

prompt === FARMER AND PLOT CONSISTENCY CHECK COMPLETE ===
