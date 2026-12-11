
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Part E: Main loading package (append after utility tests)
-- Raw staging tables are never modified.
-- Run this script section to compile only; loading is a separate step.
set serveroutput on;
set define off;

prompt === CREATING DATA LOAD PACKAGE ===

create or replace package data_load_pkg as
    procedure load_year(p_year number);
end data_load_pkg;
/
show errors;

create or replace package body data_load_pkg as

    -- Expected data validation failures use application errors.
    function nonnegative(p_value varchar2, p_field varchar2) return number is
        v number;
    begin
        v := data_cleaning_pkg.clean_number(p_value);
        if v < 0 then
            raise_application_error(-20210, 'Negative ' || p_field);
        end if;
        return v;
    end;

    function positive_integer(p_value varchar2, p_field varchar2) return number is
        v number;
    begin
        v := data_cleaning_pkg.clean_number(p_value);
        if v is null or v <= 0 or v <> trunc(v) then
            raise_application_error(-20211, 'Invalid ' || p_field);
        end if;
        return v;
    end;

    function farmer_type_name(p_year number, p_type varchar2) return varchar2 is
        v varchar2(4000) := lower(regexp_replace(trim(p_type), '[[:space:]]+', ' '));
    begin
        if (p_year = 2022 and v = '1') or
           (p_year = 2024 and v = 'small scale farmer as individual') then
            return 'Small-scale individual farmer';
        elsif (p_year = 2022 and v = '2') or
              (p_year = 2024 and v = 'small scale farmer as coperative/company/association,') then
            return 'Small-scale cooperative/company/association';
        elsif (p_year = 2022 and v = '3') or
              (p_year = 2024 and v = 'large scale farmer as individual') then
            return 'Large-scale individual farmer';
        elsif (p_year = 2022 and v = '4') or
              (p_year = 2024 and v = 'large scale farmer as coperative/company/association') then
            return 'Large-scale cooperative/company/association';
        else
            raise_application_error(-20212, 'Invalid farmer type');
        end if;
    end;

    procedure load_year(p_year number) is
        cursor raw_rows is
        select q.*,
               min(trim(farmer_type)) over (partition by survey_year, trim(district), trim(segment_code), trim(farmer_code)) as min_farmer_type,
               max(trim(farmer_type)) over (partition by survey_year, trim(district), trim(segment_code), trim(farmer_code)) as max_farmer_type
        from (
        select 2022 as survey_year, rowidtochar(rowid) as raw_rowid,
               id as source_id,
               s1q1 as province,
               s1q2 as district,
               segment_id as segment_code,
               s1q6 as farmer_code,
               s1q7 as farmer_type,
               s2q1 as plot_no,
               s2q2 as plot_area,
               s2q4 as crop,
               cropcategory as category,
               s2q19_1 as unit_code,
               s2q19_3 as harvested,
               s2q20_2 as remaining,
               s2q21 as total_harvest,
               plot_weight,
               s2q23 as crop_total,
               s2q24 as transformed_kg,
               s2q25 as sold_kg,
               s2q27 as selling_price_rwf,
               s2q28 as consumption_kg,
               s2q29 as wage_kg,
               s2q30 as rent_kg,
               s2q31 as gift_kg,
               s2q32 as exchanged_kg,
               s2q33 as seed_kg,
               s2q34 as fodder_kg,
               s2q35 as stored_kg,
               s2q39 as other_usage_kg,
               s2q45 as transport_loss_kg,
               s2q46 as storage_loss_kg,
               s2q47 as processing_loss_kg,
               s2q48 as packaging_loss_kg,
               s2q49 as sales_loss_kg
        from stg_production_2022
        where p_year = 2022
        union all
        select 2024 as survey_year, rowidtochar(rowid) as raw_rowid,
               id as source_id,
               s1q1 as province,
               s1q2 as district,
               segment_id as segment_code,
               s1q6 as farmer_code,
               s1q7 as farmer_type,
               s2q1 as plot_no,
               s2q2 as plot_area,
               s2q4 as crop,
               cropcategory as category,
               s2q19_1 as unit_code,
               s2q19_3 as harvested,
               s2q20_2 as remaining,
               s2q21 as total_harvest,
               plot_weight,
               s2q22 as crop_total,
               s2q25 as transformed_kg,
               s2q26 as sold_kg,
               s2q28 as selling_price_rwf,
               s2q29 as consumption_kg,
               s2q30 as wage_kg,
               s2q31 as rent_kg,
               s2q32 as gift_kg,
               s2q33 as exchanged_kg,
               s2q34 as seed_kg,
               s2q35 as fodder_kg,
               s2q36 as stored_kg,
               s2q40 as other_usage_kg,
               s2q46 as transport_loss_kg,
               s2q47 as storage_loss_kg,
               s2q48 as processing_loss_kg,
               s2q49 as packaging_loss_kg,
               s2q50 as sales_loss_kg
        from stg_production_2024
        where p_year = 2024
        ) q;

        type raw_batch_type is table of raw_rows%rowtype;
        v_rows raw_batch_type;
        type text_list is table of varchar2(1000) index by pls_integer;
        type clob_list is table of clob index by pls_integer;
        v_reject_ids text_list;
        v_reject_reasons text_list;
        v_reject_raw clob_list;
        v_reject_count pls_integer := 0;
        v_total number;
        v_accepted number := 0;
        v_rejected number := 0;
        v_load_id number;
        v_season number;
        v_existing number;
        v_source_file varchar2(255);
        v_id number;
        v_district number;
        v_province number;
        v_expected_province number;
        v_category number;
        v_crop_category number;
        v_crop number;
        v_unit number;
        v_farmer number;
        v_plot number;
        v_production number;
        v_plot_no number;
        v_area number;
        v_harvested number;
        v_remaining number;
        v_harvest number;
        v_crop_total number;
        v_weight number;
        v_type varchar2(100);
        v_old_type varchar2(100);
        v_old_area number;
        v_error varchar2(1000);
        v_error_code number;
        v_loss_total number;
        v_loss_pct number;
        v_transformed_kg number;
        v_sold_kg number;
        v_selling_price_rwf number;
        v_consumption_kg number;
        v_wage_kg number;
        v_rent_kg number;
        v_gift_kg number;
        v_exchanged_kg number;
        v_seed_kg number;
        v_fodder_kg number;
        v_stored_kg number;
        v_other_usage_kg number;
        v_transport_loss_kg number;
        v_storage_loss_kg number;
        v_processing_loss_kg number;
        v_packaging_loss_kg number;
        v_sales_loss_kg number;

        procedure flush_rejections is
        begin
            if v_reject_count > 0 then
                forall j in 1 .. v_reject_count
                    insert into rejected_records
                        (load_id, source_record_id, rejection_reason, raw_data)
                    values (v_load_id, v_reject_ids(j), v_reject_reasons(j), v_reject_raw(j));
                v_reject_ids.delete;
                v_reject_reasons.delete;
                v_reject_raw.delete;
                v_reject_count := 0;
            end if;
        end;
    begin
        savepoint load_start;
        if p_year is null or p_year not in (2022, 2024) then
            raise_application_error(-20202, 'Unsupported survey year');
        end if;
        v_season := data_cleaning_pkg.get_season_id(p_year);

        -- Guard against loading the same season twice.
        select count(*) into v_existing from data_load_log
        where season_id = v_season and load_status in ('Running', 'Completed');
        if v_existing > 0 then
            raise_application_error(-20220, 'Survey already loaded or loading');
        end if;
        select count(*) into v_existing from production_records where season_id = v_season;
        if v_existing > 0 then
            raise_application_error(-20220, 'Production records already exist for survey');
        end if;

        if p_year = 2022 then
            select count(*) into v_total from stg_production_2022;
            v_source_file := 'rwa_sas_seasonb_crop_production.csv';
        else
            select count(*) into v_total from stg_production_2024;
            v_source_file := 'sas_2024_seasonB_production.csv';
        end if;

        insert into data_load_log (season_id, source_file, total_records, load_status)
        values (v_season, v_source_file, v_total, 'Running')
        returning load_id into v_load_id;

        open raw_rows;
        loop
            fetch raw_rows bulk collect into v_rows limit 500;
            exit when v_rows.count = 0;

            for i in 1 .. v_rows.count loop
                savepoint row_start;
                begin
                    v_id := positive_integer(v_rows(i).source_id, 'record ID');
                    v_district := data_cleaning_pkg.get_district_id(p_year, v_rows(i).district);
                    select province_id into v_province from districts where district_id = v_district;
                    if p_year = 2022 then
                        v_expected_province := positive_integer(v_rows(i).province, 'province');
                    else
                        v_expected_province := case lower(trim(v_rows(i).province))
                            when 'kigali' then 1 when 'south' then 2 when 'west' then 3
                            when 'north' then 4 when 'east' then 5 else null end;
                    end if;
                    if v_expected_province is null or v_expected_province <> v_province then
                        raise_application_error(-20213, 'Province and district mismatch');
                    end if;
                    if trim(v_rows(i).segment_code) is null or trim(v_rows(i).farmer_code) is null
                       or length(trim(v_rows(i).segment_code)) > 50
                       or length(trim(v_rows(i).farmer_code)) > 50 then
                        raise_application_error(-20214, 'Invalid farmer or segment identifier');
                    end if;
                    v_type := farmer_type_name(p_year, v_rows(i).farmer_type);

                    -- Detect conflicting types before accepting any row for the key.
                    if v_rows(i).min_farmer_type <> v_rows(i).max_farmer_type then
                        raise_application_error(-20215, 'Conflicting farmer type for the same source identifier');
                    end if;

                    v_plot_no := positive_integer(v_rows(i).plot_no, 'plot number');
                    v_area := nonnegative(v_rows(i).plot_area, 'plot area');
                    if v_area is null then
                        raise_application_error(-20216, 'Missing plot area');
                    end if;
                    v_crop := data_cleaning_pkg.get_crop_id(p_year, v_rows(i).crop);
                    select category_id into v_crop_category from crops where crop_id = v_crop;
                    if p_year = 2022 then
                        v_category := positive_integer(v_rows(i).category, 'crop category');
                    else
                        select max(category_id) into v_category from crop_categories
                        where upper(category_name) = upper(trim(v_rows(i).category));
                    end if;
                    if v_category is null or v_category <> v_crop_category then
                        raise_application_error(-20217, 'Crop category mismatch');
                    end if;
                    v_unit := data_cleaning_pkg.get_unit_id(p_year, v_rows(i).unit_code);
                    v_harvested := nonnegative(v_rows(i).harvested, 'harvested quantity');
                    v_remaining := nonnegative(v_rows(i).remaining, 'remaining quantity');
                    v_harvest := nonnegative(v_rows(i).total_harvest, 'total harvest');
                    v_crop_total := nonnegative(v_rows(i).crop_total, 'reported crop total');
                    v_weight := data_cleaning_pkg.clean_number(v_rows(i).plot_weight);
                    if v_weight is not null and v_weight <= 0 then
                        raise_application_error(-20218, 'Invalid plot weight');
                    end if;
                    v_transformed_kg := nonnegative(v_rows(i).transformed_kg, 'transformed kg');
                    v_sold_kg := nonnegative(v_rows(i).sold_kg, 'sold kg');
                    v_selling_price_rwf := nonnegative(v_rows(i).selling_price_rwf, 'selling price rwf');
                    v_consumption_kg := nonnegative(v_rows(i).consumption_kg, 'consumption kg');
                    v_wage_kg := nonnegative(v_rows(i).wage_kg, 'wage kg');
                    v_rent_kg := nonnegative(v_rows(i).rent_kg, 'rent kg');
                    v_gift_kg := nonnegative(v_rows(i).gift_kg, 'gift kg');
                    v_exchanged_kg := nonnegative(v_rows(i).exchanged_kg, 'exchanged kg');
                    v_seed_kg := nonnegative(v_rows(i).seed_kg, 'seed kg');
                    v_fodder_kg := nonnegative(v_rows(i).fodder_kg, 'fodder kg');
                    v_stored_kg := nonnegative(v_rows(i).stored_kg, 'stored kg');
                    v_other_usage_kg := nonnegative(v_rows(i).other_usage_kg, 'other usage kg');
                    v_transport_loss_kg := nonnegative(v_rows(i).transport_loss_kg, 'transport loss kg');
                    v_storage_loss_kg := nonnegative(v_rows(i).storage_loss_kg, 'storage loss kg');
                    v_processing_loss_kg := nonnegative(v_rows(i).processing_loss_kg, 'processing loss kg');
                    v_packaging_loss_kg := nonnegative(v_rows(i).packaging_loss_kg, 'packaging loss kg');
                    v_sales_loss_kg := nonnegative(v_rows(i).sales_loss_kg, 'sales loss kg');

                    -- Total loss is known only when all five components are present.
                    v_loss_total := v_transport_loss_kg + v_storage_loss_kg +
                                    v_processing_loss_kg + v_packaging_loss_kg + v_sales_loss_kg;
                    -- Loss/usage questions may be at farmer-crop level, unlike plot harvest.
                    -- Do not calculate percentages until the denominator/grain is verified.
                    v_loss_pct := null;

                    begin
                        select farmer_id, farmer_type into v_farmer, v_old_type
                        from farmers where season_id = v_season and district_id = v_district
                        and segment_id = trim(v_rows(i).segment_code)
                        and source_farmer_id = trim(v_rows(i).farmer_code);
                        if v_old_type is null or v_old_type <> v_type then
                            raise_application_error(-20215, 'Conflicting farmer type');
                        end if;
                    exception
                        when no_data_found then
                            insert into farmers (source_farmer_id, segment_id, district_id, season_id, farmer_type)
                            values (trim(v_rows(i).farmer_code), trim(v_rows(i).segment_code), v_district, v_season, v_type)
                            returning farmer_id into v_farmer;
                    end;

                    begin
                        select plot_id, plot_area_sqm into v_plot, v_old_area from plots
                        where farmer_id = v_farmer and plot_number = v_plot_no;
                        if v_old_area is null or v_old_area <> v_area then
                            raise_application_error(-20219, 'Conflicting plot area');
                        end if;
                    exception
                        when no_data_found then
                            insert into plots (farmer_id, plot_number, plot_area_sqm)
                            values (v_farmer, v_plot_no, v_area)
                            returning plot_id into v_plot;
                    end;

                    select count(*) into v_existing from production_records
                    where season_id = v_season and source_record_id = v_id;
                    if v_existing > 0 then
                        raise_application_error(-20209, 'Duplicate production source record');
                    end if;

                    insert into production_records
                        (source_record_id, plot_id, crop_id, season_id, unit_id,
                         harvested_kg, remaining_kg, total_harvest_kg, plot_weight)
                    values (v_id, v_plot, v_crop, v_season, v_unit,
                            v_harvested, v_remaining, v_harvest, v_weight)
                    returning production_id into v_production;

                    -- Preserve reported usage and loss observations without assuming
                    -- that repeated farmer-crop totals are additive across plots.
                    insert into production_usage
                        (production_id, transformed_kg, sold_kg, selling_price_rwf, consumption_kg, wage_kg, rent_kg, gift_kg, exchanged_kg, seed_kg, fodder_kg, stored_kg, other_usage_kg)
                    values (v_production, v_transformed_kg, v_sold_kg, v_selling_price_rwf, v_consumption_kg, v_wage_kg, v_rent_kg, v_gift_kg, v_exchanged_kg, v_seed_kg, v_fodder_kg, v_stored_kg, v_other_usage_kg);

                    insert into post_harvest_losses
                        (production_id, transport_loss_kg, storage_loss_kg, processing_loss_kg,
                         packaging_loss_kg, sales_loss_kg, total_post_harvest_loss_kg, loss_percentage)
                    values (v_production, v_transport_loss_kg, v_storage_loss_kg, v_processing_loss_kg,
                            v_packaging_loss_kg, v_sales_loss_kg, v_loss_total, v_loss_pct);
                    v_accepted := v_accepted + 1;

                exception
                    when others then
                        v_error_code := sqlcode;
                        v_error := substr(sqlerrm, 1, 1000);
                        rollback to row_start;
                        -- Only known validation errors are rejected; unexpected errors abort the load.
                        if v_error_code between -20219 and -20201 then
                            v_reject_count := v_reject_count + 1;
                            v_reject_ids(v_reject_count) := substr(v_rows(i).source_id, 1, 100);
                            v_reject_reasons(v_reject_count) := v_error;
                            if p_year = 2022 then
                                select json_object(s.* returning clob) into v_reject_raw(v_reject_count)
                                from stg_production_2022 s where s.rowid = chartorowid(v_rows(i).raw_rowid);
                            else
                                select json_object(s.* returning clob) into v_reject_raw(v_reject_count)
                                from stg_production_2024 s where s.rowid = chartorowid(v_rows(i).raw_rowid);
                            end if;
                            v_rejected := v_rejected + 1;
                        else
                            raise;
                        end if;
                end;
            end loop;
            flush_rejections;
        end loop;
        close raw_rows;

        if v_accepted + v_rejected <> v_total then
            raise_application_error(-20221, 'Load reconciliation failed');
        end if;
        update data_load_log set accepted_records = v_accepted,
            rejected_records = v_rejected, load_status = 'Completed', completed_at = systimestamp
        where load_id = v_load_id;
        dbms_output.put_line('Survey year: ' || p_year);
        dbms_output.put_line('Total: ' || v_total || ' | Accepted: ' || v_accepted || ' | Rejected: ' || v_rejected);
        -- The caller commits or rolls back after checking results.
    exception
        when others then
            if raw_rows%isopen then close raw_rows; end if;
            rollback to load_start;
            raise;
    end load_year;
end data_load_pkg;
/
show errors;

prompt === VERIFYING CLEANING AND LOADING PACKAGES ===
column object_name format a25;
column object_type format a20;
column status format a10;
select object_name, object_type, status from user_objects
where object_name in ('DATA_CLEANING_PKG', 'DATA_LOAD_PKG')
order by object_name, object_type;

select name, type, line, position, text from user_errors
where name in ('DATA_CLEANING_PKG', 'DATA_LOAD_PKG') order by name, type, sequence;

prompt === DATA LOAD PACKAGE COMPILATION COMPLETE ===
set define on;

