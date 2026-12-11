-- =====================================================
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- File: 14_prediction_pkg.sql
-- Purpose: Agricultural prediction and model comparison
-- =====================================================

set serveroutput on;
set define off;

prompt === CREATING PREDICTION INPUT VIEW ===

create or replace view vw_prediction_input as
select
    survey_year,
    season_name,
    district_id,
    crop_id,
    crop_name,
    count(total_harvest_kg) as available_records,
    sum(total_harvest_kg) as sample_harvest_kg
from vw_production_details
where total_harvest_kg is not null
group by survey_year, season_name,
         district_id, crop_id, crop_name
with read only;


prompt === CREATING MODEL EVALUATION VIEW ===

create or replace view vw_model_evaluation as
with historical_data as (
    select district_id,
           crop_id,
           sample_harvest_kg
    from vw_prediction_input
    where survey_year = 2022
    and season_name = 'B'
),
actual_data as (
    select district_id,
           crop_id,
           sample_harvest_kg
    from vw_prediction_input
    where survey_year = 2024
    and season_name = 'B'
),
crop_means as (
    select crop_id,
           avg(sample_harvest_kg) as mean_harvest
    from historical_data
    group by crop_id
)
select
    a.district_id,
    a.crop_id,
    a.sample_harvest_kg as actual_quantity_kg,
    'Historical Persistence' as method_name,
    h.sample_harvest_kg as predicted_quantity_kg,
    abs(a.sample_harvest_kg -
        h.sample_harvest_kg) as absolute_error,
    power(a.sample_harvest_kg -
          h.sample_harvest_kg, 2) as squared_error
from actual_data a
join historical_data h
on a.crop_id = h.crop_id
and a.district_id = h.district_id

union all

select
    a.district_id,
    a.crop_id,
    a.sample_harvest_kg,
    'Crop Mean',
    m.mean_harvest,
    abs(a.sample_harvest_kg - m.mean_harvest),
    power(a.sample_harvest_kg - m.mean_harvest, 2)
from actual_data a
join historical_data h
on a.crop_id = h.crop_id
and a.district_id = h.district_id
join crop_means m
on a.crop_id = m.crop_id

with read only;


prompt === CREATING MODEL PERFORMANCE VIEW ===

create or replace view vw_model_performance as
select
    method_name,
    count(*) as evaluated_records,
    round(avg(absolute_error), 2) as mae,
    round(sqrt(avg(squared_error)), 2) as rmse
from vw_model_evaluation
group by method_name
with read only;


prompt === MODEL COMPARISON ===

select *
from vw_model_performance
order by rmse;


-- =====================================================
-- PREDICTION PACKAGE SPECIFICATION
-- =====================================================

prompt === CREATING PREDICTION PACKAGE SPECIFICATION ===

create or replace package prediction_pkg as

    procedure generate_predictions(
        p_prediction_year in number default 2026
    );

    procedure print_model_comparison;

    function best_model return varchar2;

end prediction_pkg;
/

show errors;


-- =====================================================
-- PREDICTION PACKAGE BODY
-- =====================================================

prompt === CREATING PREDICTION PACKAGE BODY ===

create or replace package body prediction_pkg as

    function best_model return varchar2 is
        v_method varchar2(100);
    begin

        security_pkg.require_access('VIEW_PREDICTIONS');

        select method_name
        into v_method
        from (
            select method_name
            from vw_model_performance
            order by rmse, mae, method_name
        )
        where rownum = 1;

        return v_method;

    exception
        when no_data_found then
            raise_application_error(
                -20601, 'Model evaluation results unavailable'
            );

    end best_model;


    procedure print_model_comparison is
    begin

        security_pkg.require_access('VIEW_PREDICTIONS');

        dbms_output.put_line('=== MODEL PERFORMANCE ===');

        for r in (
            select method_name,
                   evaluated_records,
                   mae,
                   rmse
            from vw_model_performance
            order by rmse
        ) loop

            dbms_output.put_line(
                'Method: ' || r.method_name
            );

            dbms_output.put_line(
                'Evaluated records: ' || r.evaluated_records
            );

            dbms_output.put_line('MAE: ' || r.mae);
            dbms_output.put_line('RMSE: ' || r.rmse);
            dbms_output.put_line('-------------------------');

        end loop;

        dbms_output.put_line(
            'Best performing model: ' || best_model
        );

    end print_model_comparison;


    procedure generate_predictions(
        p_prediction_year in number default 2026
    ) is

        v_count number;
        v_models number;

    begin

        security_pkg.require_access('VIEW_PREDICTIONS');

        if security_pkg.current_role <> 'Admin' then

            raise_application_error(
                -20602, 'Only administrators can generate predictions'
            );

        end if;

        if p_prediction_year is null
           or p_prediction_year <> 2026 then

            raise_application_error(
                -20603, 'Supported prediction year is 2026'
            );

        end if;

        select count(*)
        into v_models
        from vw_model_performance;

        if v_models <> 2 then

            raise_application_error(
                -20604, 'Both prediction methods must be evaluated'
            );

        end if;

        savepoint prediction_start;

        begin

            delete from predictions
            where prediction_year = p_prediction_year
            and season_name = 'B'
            and method_name in (
                'Historical Persistence',
                'Crop Mean'
            );

            insert into predictions (
                crop_id,
                district_id,
                prediction_year,
                season_name,
                method_name,
                predicted_quantity_kg,
                mae,
                rmse
            )
            with latest_data as (
                select crop_id,
                       district_id,
                       sample_harvest_kg
                from vw_prediction_input
                where survey_year = 2024
                and season_name = 'B'
            ),
            crop_means as (
                select crop_id,
                       avg(sample_harvest_kg) as mean_harvest
                from latest_data
                group by crop_id
            )
            select
                l.crop_id,
                l.district_id,
                p_prediction_year,
                'B',
                'Historical Persistence',
                round(l.sample_harvest_kg, 2),
                m.mae,
                m.rmse
            from latest_data l
            join vw_model_performance m
            on m.method_name = 'Historical Persistence'

            union all

            select
                l.crop_id,
                l.district_id,
                p_prediction_year,
                'B',
                'Crop Mean',
                round(c.mean_harvest, 2),
                m.mae,
                m.rmse
            from latest_data l
            join crop_means c
            on l.crop_id = c.crop_id
            join vw_model_performance m
            on m.method_name = 'Crop Mean';

            v_count := sql%rowcount;

            dbms_output.put_line(
                'Predictions generated: ' || v_count
            );

            dbms_output.put_line(
                'Prediction year: ' || p_prediction_year
            );

            dbms_output.put_line(
                'Recommended method: ' || best_model
            );

        exception
            when others then
                rollback to prediction_start;
                raise;
        end;

    end generate_predictions;

end prediction_pkg;
/

show errors;


-- =====================================================
-- PREFERRED MODEL PREDICTION VIEW
-- =====================================================

prompt === CREATING RECOMMENDED PREDICTIONS VIEW ===

create or replace view vw_recommended_predictions as
select
    p.prediction_id,
    p.crop_name,
    p.district_name,
    p.prediction_year,
    p.season_name,
    p.method_name,
    p.predicted_quantity_kg,
    p.mae,
    p.rmse
from vw_prediction_results p
where p.method_name = (
    select method_name
    from (
        select method_name
        from vw_model_performance
        order by rmse, mae, method_name
    )
    where rownum = 1
)
with read only;


-- =====================================================
-- SECURITY AND FUNCTIONAL TESTING
-- =====================================================

prompt === TEST 1: FARMER GENERATION RESTRICTION ===

begin

    security_pkg.login('farmer01', 'Farmer123');

    begin

        prediction_pkg.generate_predictions(2026);

        raise_application_error(
            -20999, 'FAIL: Farmer generated predictions'
        );

    exception
        when others then

            if sqlcode <> -20602 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Farmer cannot generate predictions'
            );

    end;

    security_pkg.logout;

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 2: ADMIN MODEL COMPARISON ===

begin

    security_pkg.login('admin01', 'Admin123');

    prediction_pkg.print_model_comparison;

    security_pkg.logout;

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 3: ADMIN PREDICTION GENERATION ===

begin

    security_pkg.login('admin01', 'Admin123');

    prediction_pkg.generate_predictions(2026);

    security_pkg.logout;

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 4: FARMER CAN VIEW PREDICTIONS ===

begin

    security_pkg.login('farmer01', 'Farmer123');

    prediction_pkg.print_model_comparison;

    dbms_output.put_line(
        'PASS: Farmer can view model performance'
    );

    security_pkg.logout;

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


-- =====================================================
-- FINAL VERIFICATION
-- =====================================================

prompt === MODEL PERFORMANCE RESULTS ===

column method_name format a30;

select method_name,
       evaluated_records,
       mae,
       rmse
from vw_model_performance
order by rmse;


prompt === PREDICTION COVERAGE ===

select prediction_year,
       method_name,
       count(*) as total_predictions,
       count(distinct crop_id) as total_crops,
       count(distinct district_id) as total_districts
from predictions
group by prediction_year, method_name
order by prediction_year, method_name;


prompt === SAMPLE RECOMMENDED PREDICTIONS ===

column crop_name format a25;
column district_name format a20;

select crop_name,
       district_name,
       prediction_year,
       method_name,
       predicted_quantity_kg
from vw_recommended_predictions
order by predicted_quantity_kg desc
fetch first 10 rows only;


prompt === TOTAL PREDICTIONS ===

select count(*) as total_predictions
from predictions;


prompt === RECOMMENDED PREDICTIONS ===

select count(*) as recommended_predictions
from vw_recommended_predictions;


prompt === INVALID PREDICTIONS ===

select count(*) as invalid_predictions
from predictions
where predicted_quantity_kg < 0
or predicted_quantity_kg is null;


prompt === DUPLICATE PREDICTIONS ===

select crop_id,
       district_id,
       prediction_year,
       season_name,
       method_name,
       count(*) as duplicate_count
from predictions
group by crop_id,
         district_id,
         prediction_year,
         season_name,
         method_name
having count(*) > 1;


prompt === PREDICTION OBJECT VALIDITY ===

column object_name format a35;
column object_type format a20;

select object_name, object_type, status
from user_objects
where object_name in (
    'PREDICTION_PKG',
    'VW_PREDICTION_INPUT',
    'VW_MODEL_EVALUATION',
    'VW_MODEL_PERFORMANCE',
    'VW_RECOMMENDED_PREDICTIONS'
)
order by object_type, object_name;


prompt === COMPILATION ERRORS ===

select name, type, line, position, text
from user_errors
where name = 'PREDICTION_PKG'
order by type, sequence;


prompt === PREDICTION IMPLEMENTATION COMPLETE ===

set define on;

commit;
