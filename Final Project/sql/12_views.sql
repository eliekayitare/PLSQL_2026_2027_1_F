-- 12_views.sql
-- run as owner. read-only views. the v_ai_* views are the only things the ai user is
-- allowed to see (safe, joined, no logins or hashes). the v_q* views each answer one
-- business question and feed the charts and notebook. v_load_report sums up the cleaning.

-- v_ai_* : the four views exposed to the ask-the-data ai user.
create or replace view v_ai_readings as
select r.station_id, s.station_name, c.city_name as city, st.state_name as state,
       r.reading_date, r.pm25, r.pm10, r.nitric_oxide, r.no2, r.nox, r.nh3, r.co, r.so2,
       r.o3, r.benzene, r.toluene, r.xylene, r.aqi, r.aqi_bucket
from reading r
join station s on r.station_id = s.station_id
join city c on s.city_id = c.city_id
join state st on c.state_id = st.state_id;

create or replace view v_ai_stations as
select s.station_id, s.station_name, c.city_name as city, st.state_name as state,
       s.status, s.last_reading_date
from station s
join city c on s.city_id = c.city_id
join state st on c.state_id = st.state_id;

create or replace view v_ai_alerts as
select a.alert_id, a.station_id, s.station_name, c.city_name as city,
       a.alert_date, a.pm25_value, a.limit_value, a.status
from alert a
join station s on a.station_id = s.station_id
join city c on s.city_id = c.city_id;

create or replace view v_ai_forecast as
select f.station_id, s.station_name, c.city_name as city,
       f.forecast_date, f.predicted_pm25, f.method
from forecast f
join station s on f.station_id = s.station_id
join city c on s.city_id = c.city_id;

-- question 1: which cities and stations have the worst average air.
create or replace view v_q1_city_avg as
select c.city_name as city, st.state_name as state,
       round(avg(r.pm25), 2) as avg_pm25,
       round(avg(r.aqi), 2) as avg_aqi,
       count(*) as readings
from reading r
join station s on r.station_id = s.station_id
join city c on s.city_id = c.city_id
join state st on c.state_id = st.state_id
group by c.city_name, st.state_name;

create or replace view v_q1_station_avg as
select s.station_id, s.station_name, c.city_name as city,
       round(avg(r.pm25), 2) as avg_pm25,
       count(*) as readings
from reading r
join station s on r.station_id = s.station_id
join city c on s.city_id = c.city_id
group by s.station_id, s.station_name, c.city_name;

-- question 2: how pm2.5 moves through the months of the year.
create or replace view v_q2_monthly as
select extract(year from reading_date) as year,
       extract(month from reading_date) as month,
       round(avg(pm25), 2) as avg_pm25
from reading
group by extract(year from reading_date), extract(month from reading_date);

-- question 3: how many days each city went over the limit (and alerts per city).
create or replace view v_q3_days_over_limit as
select c.city_name as city,
       extract(year from r.reading_date) as year,
       count(*) as days_over_limit
from reading r
join station s on r.station_id = s.station_id
join city c on s.city_id = c.city_id
where r.pm25 > (select threshold_value from threshold where threshold_code = 'PM25_DAILY_LIMIT')
group by c.city_name, extract(year from r.reading_date);

create or replace view v_q3_alerts as
select c.city_name as city, count(*) as alerts_created
from alert a
join station s on a.station_id = s.station_id
join city c on s.city_id = c.city_id
group by c.city_name;

-- question 4: the year-by-year trend for each city.
create or replace view v_q4_city_year as
select c.city_name as city,
       extract(year from r.reading_date) as year,
       round(avg(r.pm25), 2) as avg_pm25
from reading r
join station s on r.station_id = s.station_id
join city c on s.city_id = c.city_id
group by c.city_name, extract(year from r.reading_date);

-- question 5: data quality per station (how much pm2.5 is missing or was rejected).
create or replace view v_q5_data_quality as
select s.station_id, s.station_name, c.city_name as city,
       count(r.reading_id) as readings,
       count(case when r.pm25 is null then 1 end) as missing_pm25,
       round(100 * count(case when r.pm25 is null then 1 end)
             / nullif(count(r.reading_id), 0), 2) as pct_missing_pm25,
       (select count(*) from rejected_row rr
        where rr.source_file = 'station_day.csv' and rr.station_id_raw = s.station_id) as rejected_rows
from station s
left join reading r on r.station_id = s.station_id
join city c on s.city_id = c.city_id
group by s.station_id, s.station_name, c.city_name;

-- question 6: the 7 day forecast with a flag for days predicted over the limit.
create or replace view v_q6_forecast as
select f.station_id, s.station_name, f.forecast_date, f.predicted_pm25,
       (select threshold_value from threshold where threshold_code = 'PM25_DAILY_LIMIT') as limit_value,
       case when f.predicted_pm25 >
                 (select threshold_value from threshold where threshold_code = 'PM25_DAILY_LIMIT')
            then 'Y' else 'N' end as over_limit
from forecast f
join station s on f.station_id = s.station_id;

-- the data-cleaning summary: rows read, loaded and rejected for each source file.
create or replace view v_load_report as
select 'stations.csv rows read' as item, to_char(count(*)) as value from stg_station
union all
select 'stations.csv rows loaded', to_char(count(*)) from station
union all
select 'stations.csv rows rejected', to_char(count(*)) from rejected_row where source_file = 'stations.csv'
union all
select 'station_day.csv rows read', to_char(count(*)) from stg_station_day
union all
select 'station_day.csv rows loaded', to_char(count(*)) from reading
union all
select 'station_day.csv rows rejected', to_char(count(*)) from rejected_row where source_file = 'station_day.csv'
union all
select 'rejected [' || source_file || '] ' || reason, to_char(count(*))
from rejected_row
group by source_file, reason;