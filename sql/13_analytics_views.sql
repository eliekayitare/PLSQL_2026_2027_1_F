-- =====================================================
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- File: 13_analytics_views.sql
-- Purpose: Agricultural analytics and reporting
-- =====================================================

set serveroutput on;
set define off;

prompt === VIEW 1: PRODUCTION DETAILS ===

create or replace view vw_production_details as
select
    p.production_id,
    p.source_record_id,
    s.survey_year,
    s.season_name,
    pr.province_name,
    d.district_id,
    d.district_name,
    f.farmer_id,
    f.farmer_type,
    pl.plot_id,
    pl.plot_number,
    c.crop_id,
    c.crop_name,
    cc.category_name,
    m.unit_name,
    pl.plot_area_sqm,
    p.crop_area_sqm,
    p.harvested_kg,
    p.remaining_kg,
    p.total_harvest_kg,
    p.crop_total_production_kg,
    p.productivity_kg_ha,
    p.plot_weight
from production_records p
join agricultural_seasons s on p.season_id = s.season_id
join plots pl on p.plot_id = pl.plot_id
join farmers f on pl.farmer_id = f.farmer_id
join districts d on f.district_id = d.district_id
join provinces pr on d.province_id = pr.province_id
join crops c on p.crop_id = c.crop_id
join crop_categories cc on c.category_id = cc.category_id
left join measurement_units m on p.unit_id = m.unit_id
with read only;


prompt === VIEW 2: DISTRICT PRODUCTION ===

create or replace view vw_district_production as
select
    survey_year,
    season_name,
    province_name,
    district_id,
    district_name,
    count(*) as production_records,
    count(distinct farmer_id) as total_farmers,
    count(distinct plot_id) as total_plots,
    count(distinct crop_id) as total_crops,
    count(total_harvest_kg) as available_records,
    round(sum(total_harvest_kg), 2) as sample_harvest_kg,
    round(avg(total_harvest_kg), 2) as average_harvest_kg
from vw_production_details
group by survey_year, season_name,
         province_name, district_id, district_name
with read only;


prompt === VIEW 3: CROP PRODUCTION ===

create or replace view vw_crop_production as
select
    survey_year,
    season_name,
    crop_id,
    crop_name,
    category_name,
    count(*) as production_records,
    count(distinct farmer_id) as total_farmers,
    count(distinct district_id) as total_districts,
    count(total_harvest_kg) as available_records,
    round(sum(total_harvest_kg), 2) as sample_harvest_kg,
    round(avg(total_harvest_kg), 2) as average_harvest_kg
from vw_production_details
group by survey_year, season_name,
         crop_id, crop_name, category_name
with read only;


prompt === VIEW 4: SEASON COMPARISON ===

create or replace view vw_season_comparison as
select
    s.survey_year,
    s.season_name,
    count(*) as production_records,
    count(distinct pl.farmer_id) as total_farmers,
    count(distinct p.plot_id) as total_plots,
    count(distinct p.crop_id) as total_crops,
    count(distinct f.district_id) as total_districts,
    count(p.total_harvest_kg) as available_records,
    count(*) - count(p.total_harvest_kg) as missing_records,
    round(sum(p.total_harvest_kg), 2) as sample_harvest_kg,
    round(avg(p.total_harvest_kg), 2) as average_harvest_kg
from production_records p
join agricultural_seasons s on p.season_id = s.season_id
join plots pl on p.plot_id = pl.plot_id
join farmers f on pl.farmer_id = f.farmer_id
group by s.survey_year, s.season_name
with read only;


prompt === VIEW 5: POST-HARVEST LOSS DETAILS ===

create or replace view vw_post_harvest_losses as
select
    l.loss_id,
    p.production_id,
    p.survey_year,
    p.season_name,
    p.province_name,
    p.district_name,
    p.crop_name,
    p.category_name,
    p.farmer_id,
    p.crop_total_production_kg,
    l.transport_loss_kg,
    l.storage_loss_kg,
    l.processing_loss_kg,
    l.packaging_loss_kg,
    l.sales_loss_kg,
    l.total_post_harvest_loss_kg,
    l.loss_percentage,
    case
        when l.loss_percentage is null then 'Unavailable'
        when l.loss_percentage = 0 then 'No loss'
        when l.loss_percentage < 10 then 'Low'
        when l.loss_percentage < 20 then 'Moderate'
        else 'High'
    end as loss_severity
from post_harvest_losses l
join vw_production_details p
on l.production_id = p.production_id
with read only;


prompt === VIEW 6: LOSS SUMMARY ===

create or replace view vw_loss_summary as
select
    survey_year,
    season_name,
    district_name,
    crop_name,
    count(*) as total_records,
    count(loss_percentage) as available_percentages,
    count(case when loss_percentage >= 20 then 1 end)
        as high_loss_records,
    round(avg(loss_percentage), 2)
        as average_record_loss_pct,
    round(max(loss_percentage), 2)
        as maximum_loss_percentage
from vw_post_harvest_losses
group by survey_year, season_name,
         district_name, crop_name
with read only;


prompt === VIEW 7: PRODUCTION USAGE ===

create or replace view vw_production_usage as
select
    u.usage_id,
    p.production_id,
    p.survey_year,
    p.season_name,
    p.province_name,
    p.district_name,
    p.crop_name,
    p.farmer_id,
    p.crop_total_production_kg,
    u.transformed_kg,
    u.sold_kg,
    u.consumption_kg,
    u.wage_kg,
    u.rent_kg,
    u.gift_kg,
    u.exchanged_kg,
    u.seed_kg,
    u.fodder_kg,
    u.stored_kg,
    u.other_usage_kg,
    u.selling_price_rwf,
    case
        when p.crop_total_production_kg > 0
        then round(
            u.sold_kg / p.crop_total_production_kg * 100, 2
        )
    end as sold_percentage,
    case
        when p.crop_total_production_kg > 0
        then round(
            u.consumption_kg /
            p.crop_total_production_kg * 100, 2
        )
    end as consumption_percentage
from production_usage u
join vw_production_details p
on u.production_id = p.production_id
with read only;


prompt === VIEW 8: CROP PRODUCTIVITY ===

create or replace view vw_crop_productivity as
select
    production_id,
    survey_year,
    season_name,
    province_name,
    district_name,
    crop_id,
    crop_name,
    crop_area_sqm,
    total_harvest_kg,
    case
        when crop_area_sqm > 0
        and total_harvest_kg is not null
        then round(
            total_harvest_kg /
            (crop_area_sqm / 10000), 2
        )
    end as calculated_productivity_kg_ha,
    case
        when crop_area_sqm > 0
        and total_harvest_kg is not null
        then 'Available'
        else 'Unavailable'
    end as productivity_status
from vw_production_details
with read only;


prompt === VIEW 9: HIGH-LOSS ALERTS ===

create or replace view vw_high_loss_alerts as
select
    a.alert_id,
    l.loss_id,
    l.survey_year,
    l.season_name,
    l.province_name,
    l.district_name,
    l.crop_name,
    l.crop_total_production_kg,
    l.total_post_harvest_loss_kg,
    l.loss_percentage,
    a.alert_message,
    a.alert_status,
    a.created_at
from loss_alerts a
join vw_post_harvest_losses l
on a.loss_id = l.loss_id
with read only;


prompt === VIEW 10: DATA QUALITY ===

create or replace view vw_data_quality as
select
    s.survey_year,
    s.season_name,
    l.total_records,
    l.accepted_records,
    l.rejected_records,
    round(
        l.accepted_records /
        nullif(l.total_records, 0) * 100, 2
    ) as acceptance_percentage,
    round(
        l.rejected_records /
        nullif(l.total_records, 0) * 100, 2
    ) as rejection_percentage,
    l.load_status
from data_load_log l
join agricultural_seasons s
on l.season_id = s.season_id
with read only;


prompt === VIEW 11: REJECTED RECORD SUMMARY ===

create or replace view vw_rejected_summary as
select
    s.survey_year,
    r.rejection_reason,
    count(*) as rejected_records
from rejected_records r
join data_load_log l on r.load_id = l.load_id
join agricultural_seasons s on l.season_id = s.season_id
group by s.survey_year, r.rejection_reason
with read only;


prompt === VIEW 12: PREDICTION RESULTS ===

create or replace view vw_prediction_results as
select
    p.prediction_id,
    c.crop_name,
    d.district_name,
    p.prediction_year,
    p.season_name,
    p.method_name,
    p.predicted_quantity_kg,
    p.mae,
    p.rmse,
    p.created_at
from predictions p
join crops c on p.crop_id = c.crop_id
left join districts d on p.district_id = d.district_id
with read only;


-- =====================================================
-- ANALYTICAL REPORTS AND VERIFICATION
-- =====================================================

prompt === ANALYSIS 1: SEASON COMPARISON ===

select *
from vw_season_comparison
order by survey_year;


prompt === ANALYSIS 2: TOP 10 DISTRICTS IN 2024 ===

select district_name,
       total_farmers,
       sample_harvest_kg
from vw_district_production
where survey_year = 2024
and sample_harvest_kg is not null
order by sample_harvest_kg desc
fetch first 10 rows only;


prompt === ANALYSIS 3: TOP 10 CROPS IN 2024 ===

select crop_name,
       production_records,
       sample_harvest_kg
from vw_crop_production
where survey_year = 2024
and sample_harvest_kg is not null
order by sample_harvest_kg desc
fetch first 10 rows only;


prompt === ANALYSIS 4: LOSS SEVERITY ===

select survey_year,
       loss_severity,
       count(*) as total_records
from vw_post_harvest_losses
group by survey_year, loss_severity
order by survey_year, total_records desc;


prompt === ANALYSIS 5: DISTRICTS WITH HIGH LOSSES ===

select district_name,
       count(*) as high_loss_records,
       round(avg(loss_percentage), 2) as average_loss
from vw_post_harvest_losses
where loss_percentage >= 20
group by district_name
order by high_loss_records desc
fetch first 10 rows only;


prompt === ANALYSIS 6: PRODUCTION USAGE AVAILABILITY ===

select survey_year,
       count(sold_percentage) as sold_records,
       round(avg(sold_percentage), 2) as average_sold_pct,
       count(consumption_percentage) as consumption_records,
       round(avg(consumption_percentage), 2)
           as average_consumption_pct
from vw_production_usage
group by survey_year
order by survey_year;


prompt === ANALYSIS 7: PRODUCTIVITY AVAILABILITY ===

select survey_year,
       productivity_status,
       count(*) as total_records
from vw_crop_productivity
group by survey_year, productivity_status
order by survey_year, productivity_status;


prompt === ANALYSIS 8: ALERT STATUS ===

select survey_year,
       alert_status,
       count(*) as total_alerts
from vw_high_loss_alerts
group by survey_year, alert_status
order by survey_year;


prompt === ANALYSIS 9: DATA QUALITY ===

select *
from vw_data_quality
order by survey_year;


prompt === ANALYSIS 10: REJECTED RECORDS ===

column rejection_reason format a80;

select *
from vw_rejected_summary
order by survey_year;


-- =====================================================
-- FINAL VERIFICATION
-- =====================================================

prompt === ANALYTICAL VIEW RECORD COUNTS ===

select 'Production details' as view_description,
       count(*) as total_records
from vw_production_details

union all

select 'District production', count(*)
from vw_district_production

union all

select 'Crop production', count(*)
from vw_crop_production

union all

select 'Season comparison', count(*)
from vw_season_comparison

union all

select 'Post-harvest losses', count(*)
from vw_post_harvest_losses

union all

select 'Loss summary', count(*)
from vw_loss_summary

union all

select 'Production usage', count(*)
from vw_production_usage

union all

select 'Crop productivity', count(*)
from vw_crop_productivity

union all

select 'High-loss alerts', count(*)
from vw_high_loss_alerts

union all

select 'Data quality', count(*)
from vw_data_quality

union all

select 'Rejected summary', count(*)
from vw_rejected_summary

union all

select 'Prediction results', count(*)
from vw_prediction_results;


prompt === VIEW COMPILATION STATUS ===

column object_name format a35;
column status format a10;

select object_name, status
from user_objects
where object_type = 'VIEW'
order by object_name;


prompt === TOTAL ANALYTICAL VIEWS ===

select count(*) as total_views
from user_views;


prompt === INVALID ANALYTICAL VIEWS ===

select count(*) as invalid_views
from user_objects
where object_type = 'VIEW'
and status <> 'VALID';


prompt === VIEW COMPILATION ERRORS ===

select name, line, position, text
from user_errors
where type = 'VIEW'
order by name, sequence;


prompt === READ-ONLY VIEW VERIFICATION ===

select view_name, read_only
from user_views
order by view_name;


prompt === ANALYTICS IMPLEMENTATION COMPLETE ===

set define on;
