-- phase 2: data profile, finding the real problems in the raw data

-- 1 rows that are regions or income groups, not countries
select count(distinct entity) as region_entities, count(*) as region_rows
from ext_vaccination
where code is null or code like 'OWID%' or code like 'WHO%';

-- 2 empty values in each vaccine column
select count(*) as total_rows,
sum(case when hepb3 is null then 1 else 0 end) as hepb3_empty,
sum(case when hib3 is null then 1 else 0 end) as hib3_empty,
sum(case when ipv1 is null then 1 else 0 end) as ipv1_empty,
sum(case when mcv1 is null then 1 else 0 end) as mcv1_empty,
sum(case when pcv3 is null then 1 else 0 end) as pcv3_empty,
sum(case when pol3 is null then 1 else 0 end) as pol3_empty,
sum(case when rcv1 is null then 1 else 0 end) as rcv1_empty,
sum(case when rotac is null then 1 else 0 end) as rotac_empty,
sum(case when dtp3 is null then 1 else 0 end) as dtp3_empty
from ext_vaccination;

-- 3 coverage records (one per country, year and vaccine), and the bad ones
select count(*) as records,
sum(case when validate_conversion(v as number) = 0 then 1 else 0 end) as not_numbers,
sum(case when validate_conversion(v as number) = 1 and (to_number(v) < 0 or to_number(v) > 100) then 1 else 0 end) as out_of_range
from ext_vaccination
unpivot (v for vaccine in (hepb3, hib3, ipv1, mcv1, pcv3, pol3, rcv1, rotac, dtp3));

-- 4 duplicate country and year pairs
select count(*) as duplicate_pairs
from (select entity, year from ext_vaccination group by entity, year having count(*) > 1);

-- 5 countries of the vaccination file that are not in the world bank file
select distinct entity, code
from ext_vaccination
where code is not null and code not like 'OWID%' and code not like 'WHO%'
and code not in (select country_code from ext_population);

-- 6 empty values in the last year of the world bank files
select 'population' as file_name, count(*) as total_rows, sum(case when y2025 is null then 1 else 0 end) as y2025_empty from ext_population
union all
select 'birthrate', count(*), sum(case when y2025 is null then 1 else 0 end) from ext_birthrate;