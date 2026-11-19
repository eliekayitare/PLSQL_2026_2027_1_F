-- phase 4 part 3: run the statistics load and check it
set serveroutput on

begin
load_pkg.load_stats;
commit;
end;
/

-- check: expected 12708 rows, 193 countries, 12708 populations and 12515 birth rates
select count(*) as stat_rows, count(distinct country_id) as countries, count(population) as populations, count(birth_rate) as birth_rates from country_stats;

-- check: the load report, expected read 34655 = loaded 25223 + rejected 9432
select run_id, source_name, rows_read, rows_loaded, rows_rejected from load_report order by run_id;

-- check: the rejected values of this load, expected 4752 and 4680
select source_name, reason, count(*) as rejected from load_rejects
where run_id = (select max(run_id) from load_report)
group by source_name, reason order by source_name;

-- check: rwanda, expected 2000 = 8213931 and 42.112, 2024 = 14256567 and 28.062, 2025 has no birth rate
select cs.year, cs.population, cs.birth_rate
from country_stats cs
join countries c on c.country_id = cs.country_id
where c.iso3 = 'RWA' and cs.year in (2000, 2024, 2025)
order by cs.year;

-- check: the countries without statistics, expected cook islands and niue
select name from countries
where country_id not in (select country_id from country_stats)
order by name;
