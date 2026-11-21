-- phase 12: the views for the charts, the prediction and the ask your system part, run as vaxgap
-- the views never show the name of a child

create or replace view v_coverage_history as
select c.name as country, c.iso3, v.code as vaccine, cv.year, cv.coverage_pct
from coverage cv
join countries c on c.country_id = cv.country_id
join vaccines v on v.vaccine_id = cv.vaccine_id;

-- dtp3 coverage with the population and the births, and the children estimated not vaccinated
create or replace view v_dtp3_gap as
select c.name as country, c.iso3, cv.year, cv.coverage_pct as dtp3_coverage,
s.population, s.birth_rate,
round(s.population * s.birth_rate / 1000) as estimated_births,
round(s.population * s.birth_rate / 1000 * (100 - cv.coverage_pct) / 100) as estimated_unvaccinated
from coverage cv
join countries c on c.country_id = cv.country_id
join vaccines v on v.vaccine_id = cv.vaccine_id and v.code = 'DTP3'
join country_stats s on s.country_id = cv.country_id and s.year = cv.year
where s.population is not null and s.birth_rate is not null;

-- only the latest year of each country
create or replace view v_latest_gap as
select country, iso3, year, dtp3_coverage, population, estimated_births, estimated_unvaccinated
from (select g.*, row_number() over (partition by iso3 order by year desc) as rn from v_dtp3_gap g)
where rn = 1;

-- the open alerts, the dose alerts are left out because they name a child
create or replace view v_open_alerts as
select a.alert_id, a.alert_type, c.name as country, v.code as vaccine, a.message, a.created_at
from alerts a
left join countries c on c.country_id = a.country_id
left join vaccines v on v.vaccine_id = a.vaccine_id
where a.status = 'OPEN' and a.alert_type <> 'DOSE_OVERDUE';

-- the overdue doses of each health centre and vaccine
create or replace view v_overdue_by_centre as
select h.name as centre, h.district, v.code as vaccine, count(*) as overdue_doses
from child_doses d
join children ch on ch.child_id = d.child_id
join health_centres h on h.centre_id = ch.centre_id
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where d.status = 'OVERDUE'
group by h.name, h.district, v.code;

-- check: the rows of each view
select 'v_coverage_history' as view_name, count(*) as total from v_coverage_history
union all select 'v_dtp3_gap', count(*) from v_dtp3_gap
union all select 'v_latest_gap', count(*) from v_latest_gap
union all select 'v_open_alerts', count(*) from v_open_alerts
union all select 'v_overdue_by_centre', count(*) from v_overdue_by_centre;

-- check: the 5 countries with the most children not vaccinated in their latest year
select country, year, dtp3_coverage, estimated_unvaccinated
from v_latest_gap order by estimated_unvaccinated desc fetch first 5 rows only;
