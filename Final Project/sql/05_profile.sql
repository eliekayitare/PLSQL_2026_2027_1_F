-- 05_profile.sql
-- run as owner after staging. these are read-only exploration queries used to
-- understand the raw data before writing the cleaning rules. they do not change
-- anything; they just show the problems (nulls, duplicates, outliers, bad dates)
-- that pkg_load is then written to handle.

-- how many raw rows are in each staging table.
select 'stg_station' as table_name, count(*) as rows_count from stg_station
union all
select 'stg_station_day', count(*) from stg_station_day;

-- what station status values appear (shows the messy casing we later normalise).
select status, count(*) as rows_count
from stg_station
group by status
order by status;

-- stations missing a name, city or state.
select station_id, station_name, city, state
from stg_station
where trim(station_name) is null or trim(city) is null or trim(state) is null;

-- station ids that appear more than once.
select station_id, count(*) as times
from stg_station
group by station_id
having count(*) > 1;

-- how many nulls each pollutant column has.
select 'pm25' as pollutant, count(*) as nulls from stg_station_day where pm25 is null
union all select 'pm10', count(*) from stg_station_day where pm10 is null
union all select 'nitric_oxide', count(*) from stg_station_day where nitric_oxide is null
union all select 'no2', count(*) from stg_station_day where no2 is null
union all select 'nox', count(*) from stg_station_day where nox is null
union all select 'nh3', count(*) from stg_station_day where nh3 is null
union all select 'co', count(*) from stg_station_day where co is null
union all select 'so2', count(*) from stg_station_day where so2 is null
union all select 'o3', count(*) from stg_station_day where o3 is null
union all select 'benzene', count(*) from stg_station_day where benzene is null
union all select 'toluene', count(*) from stg_station_day where toluene is null
union all select 'xylene', count(*) from stg_station_day where xylene is null
union all select 'aqi', count(*) from stg_station_day where aqi is null;

-- lowest and highest value per pollutant (shows the outliers we later cap).
select 'pm25' as pollutant,
  min(to_number(pm25 default null on conversion error)) as min_value,
  max(to_number(pm25 default null on conversion error)) as max_value
from stg_station_day
union all select 'pm10',
  min(to_number(pm10 default null on conversion error)),
  max(to_number(pm10 default null on conversion error)) from stg_station_day
union all select 'nitric_oxide',
  min(to_number(nitric_oxide default null on conversion error)),
  max(to_number(nitric_oxide default null on conversion error)) from stg_station_day
union all select 'no2',
  min(to_number(no2 default null on conversion error)),
  max(to_number(no2 default null on conversion error)) from stg_station_day
union all select 'nox',
  min(to_number(nox default null on conversion error)),
  max(to_number(nox default null on conversion error)) from stg_station_day
union all select 'nh3',
  min(to_number(nh3 default null on conversion error)),
  max(to_number(nh3 default null on conversion error)) from stg_station_day
union all select 'co',
  min(to_number(co default null on conversion error)),
  max(to_number(co default null on conversion error)) from stg_station_day
union all select 'so2',
  min(to_number(so2 default null on conversion error)),
  max(to_number(so2 default null on conversion error)) from stg_station_day
union all select 'o3',
  min(to_number(o3 default null on conversion error)),
  max(to_number(o3 default null on conversion error)) from stg_station_day
union all select 'benzene',
  min(to_number(benzene default null on conversion error)),
  max(to_number(benzene default null on conversion error)) from stg_station_day
union all select 'toluene',
  min(to_number(toluene default null on conversion error)),
  max(to_number(toluene default null on conversion error)) from stg_station_day
union all select 'xylene',
  min(to_number(xylene default null on conversion error)),
  max(to_number(xylene default null on conversion error)) from stg_station_day
union all select 'aqi',
  min(to_number(aqi default null on conversion error)),
  max(to_number(aqi default null on conversion error)) from stg_station_day;

-- negative values per pollutant (impossible, so later rejected).
select 'pm25' as pollutant, count(*) as negatives from stg_station_day where to_number(pm25 default null on conversion error) < 0
union all select 'pm10', count(*) from stg_station_day where to_number(pm10 default null on conversion error) < 0
union all select 'nitric_oxide', count(*) from stg_station_day where to_number(nitric_oxide default null on conversion error) < 0
union all select 'no2', count(*) from stg_station_day where to_number(no2 default null on conversion error) < 0
union all select 'nox', count(*) from stg_station_day where to_number(nox default null on conversion error) < 0
union all select 'nh3', count(*) from stg_station_day where to_number(nh3 default null on conversion error) < 0
union all select 'co', count(*) from stg_station_day where to_number(co default null on conversion error) < 0
union all select 'so2', count(*) from stg_station_day where to_number(so2 default null on conversion error) < 0
union all select 'o3', count(*) from stg_station_day where to_number(o3 default null on conversion error) < 0
union all select 'benzene', count(*) from stg_station_day where to_number(benzene default null on conversion error) < 0
union all select 'toluene', count(*) from stg_station_day where to_number(toluene default null on conversion error) < 0
union all select 'xylene', count(*) from stg_station_day where to_number(xylene default null on conversion error) < 0;

-- zero values per pollutant (kept as real readings, not treated as errors).
select 'pm25' as pollutant, count(*) as zeros from stg_station_day where to_number(pm25 default null on conversion error) = 0
union all select 'pm10', count(*) from stg_station_day where to_number(pm10 default null on conversion error) = 0
union all select 'nitric_oxide', count(*) from stg_station_day where to_number(nitric_oxide default null on conversion error) = 0
union all select 'no2', count(*) from stg_station_day where to_number(no2 default null on conversion error) = 0
union all select 'nox', count(*) from stg_station_day where to_number(nox default null on conversion error) = 0
union all select 'nh3', count(*) from stg_station_day where to_number(nh3 default null on conversion error) = 0
union all select 'co', count(*) from stg_station_day where to_number(co default null on conversion error) = 0
union all select 'so2', count(*) from stg_station_day where to_number(so2 default null on conversion error) = 0
union all select 'o3', count(*) from stg_station_day where to_number(o3 default null on conversion error) = 0
union all select 'benzene', count(*) from stg_station_day where to_number(benzene default null on conversion error) = 0
union all select 'toluene', count(*) from stg_station_day where to_number(toluene default null on conversion error) = 0
union all select 'xylene', count(*) from stg_station_day where to_number(xylene default null on conversion error) = 0;

-- rows where every pollutant is empty (nothing to store, so later rejected).
select count(*) as all_pollutants_empty
from stg_station_day
where pm25 is null and pm10 is null and nitric_oxide is null and no2 is null
  and nox is null and nh3 is null and co is null and so2 is null and o3 is null
  and benzene is null and toluene is null and xylene is null;

-- rows whose date text is not a valid YYYY-MM-DD date.
select count(*) as bad_dates
from stg_station_day
where validate_conversion(day_text as date, 'YYYY-MM-DD') = 0;

-- same station and day appearing more than once (duplicate readings).
select station_id, day_text, count(*) as times
from stg_station_day
group by station_id, day_text
having count(*) > 1;

-- reading rows whose station id is not in the stations file (orphans).
select distinct d.station_id
from stg_station_day d
where d.station_id is not null
  and not exists (select 1 from stg_station s where s.station_id = d.station_id);