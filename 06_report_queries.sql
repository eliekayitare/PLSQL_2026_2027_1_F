-- ==========================================================
-- project: road guard - road-collision hotspot monitor
-- file: 06_report_queries.sql
-- description: queries to answer the 5 proposal questions
-- ==========================================================

-- QUESTION 1: Which police forces have the highest rate of fatal and serious collisions?
-- This will be used for a bar chart.
select 
    p.police_force_name, 
    count(c.collision_index) as total_severe_collisions
from collision c
join police_force p on c.police_force_id = p.police_force_id
where c.severity in (1, 2) -- 1=fatal, 2=serious
group by p.police_force_name
order by total_severe_collisions desc;

-- QUESTION 2: At which hours and days of the week do the most serious collisions happen?
-- This will be used for a heatmap or line chart.
select 
    to_char(c.collision_date, 'Day') as day_of_week,
    extract(hour from to_timestamp(c.collision_time, 'HH24:MI')) as hour_of_day,
    count(c.collision_index) as total_collisions
from collision c
where c.severity in (1, 2)
group by to_char(c.collision_date, 'Day'), extract(hour from to_timestamp(c.collision_time, 'HH24:MI'))
order by total_collisions desc;

-- QUESTION 3: How do road type and speed limit relate to collision severity?
-- This will be used for a grouped bar chart.
select 
    r.road_type_name,
    c.speed_limit,
    count(c.collision_index) as total_collisions,
    sum(case when c.severity in (1, 2) then 1 else 0 end) as severe_collisions
from collision c
join road_type r on c.road_type_id = r.road_type_id
group by r.road_type_name, c.speed_limit
order by c.speed_limit desc;

-- QUESTION 4: How do weather and light conditions change the risk of serious collisions?
-- This will be used for a pie chart or stacked bar chart.
select 
    c.weather_conditions,
    c.light_conditions,
    count(c.collision_index) as total_collisions,
    round((count(c.collision_index) / (select count(*) from collision)) * 100, 2) as percentage
from collision c
where c.severity in (1, 2)
group by c.weather_conditions, c.light_conditions
order by total_collisions desc;

-- QUESTION 5: Which grid cells are the current hotspots, and which have an open intervention?
-- This will be used for a map or table.
select 
    h.grid_cell_code,
    h.serious_fatal_collisions,
    i.intervention_type,
    i.status
from hotspot_cell h
left join intervention i on h.hotspot_id = i.hotspot_id
where h.is_hotspot = 'Y'
order by h.serious_fatal_collisions desc;