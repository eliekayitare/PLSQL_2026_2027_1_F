-- =====================================================
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- File: 16_integration_tests.sql
-- Purpose: Final system integration and verification
-- =====================================================

set serveroutput on size unlimited;
set define off;

prompt === RECOMPILING DATA LOADING PACKAGE ===

alter package data_load_pkg compile body;

show errors package body data_load_pkg;


-- =====================================================
-- TEST 1: DATABASE OBJECT VALIDITY
-- =====================================================

prompt === TEST 1: DATABASE OBJECT VALIDITY ===

select object_type,
       count(*) as total_objects,
       count(case when status = 'VALID' then 1 end)
           as valid_objects,
       count(case when status = 'INVALID' then 1 end)
           as invalid_objects
from user_objects
where object_type in (
    'TABLE',
    'VIEW',
    'PACKAGE',
    'PACKAGE BODY',
    'TRIGGER'
)
group by object_type
order by object_type;

select object_name, object_type, status
from user_objects
where status = 'INVALID';

select name, type, line, position, text
from user_errors
order by name, sequence;


-- =====================================================
-- TEST 2: DATABASE RELATIONSHIPS AND CONSTRAINTS
-- =====================================================

prompt === TEST 2: DATABASE CONSTRAINTS ===

select constraint_type,
       count(*) as total_constraints,
       count(case when status = 'ENABLED' then 1 end)
           as enabled_constraints
from user_constraints
group by constraint_type
order by constraint_type;

prompt === FOREIGN KEY VERIFICATION ===

select table_name,
       constraint_name,
       status
from user_constraints
where constraint_type = 'R'
order by table_name;

prompt === DISABLED OR UNVALIDATED CONSTRAINTS ===

select table_name, constraint_name, status, validated
from user_constraints
where status <> 'ENABLED'
or validated <> 'VALIDATED';


-- =====================================================
-- TEST 3: RAW AND CLEANED DATA RECONCILIATION
-- =====================================================

prompt === TEST 3: DATA RECONCILIATION ===

select survey_year,
       total_records,
       accepted_records,
       rejected_records,
       total_records -
           accepted_records -
           rejected_records as difference
from vw_data_quality
order by survey_year;

declare
    v_raw number;
    v_accepted number;
    v_rejected number;
    v_logged_accepted number;
    v_logged_rejected number;
begin

    select
        (select count(*) from stg_production_2022) +
        (select count(*) from stg_production_2024)
    into v_raw
    from dual;

    select count(*) into v_accepted
    from production_records;

    select count(*) into v_rejected
    from rejected_records;

    select sum(accepted_records),
           sum(rejected_records)
    into v_logged_accepted,
         v_logged_rejected
    from data_load_log;

    dbms_output.put_line('Raw records: ' || v_raw);
    dbms_output.put_line('Accepted records: ' || v_accepted);
    dbms_output.put_line('Rejected records: ' || v_rejected);

    if v_raw = v_accepted + v_rejected
       and v_accepted = v_logged_accepted
       and v_rejected = v_logged_rejected then

        dbms_output.put_line(
            'PASS: All raw records accounted for'
        );

    else

        raise_application_error(
            -20999, 'FAIL: Data reconciliation mismatch'
        );

    end if;

end;
/


-- =====================================================
-- TEST 4: RELATED RECORD CONSISTENCY
-- =====================================================

prompt === TEST 4: RELATED RECORD CONSISTENCY ===

select count(*) as missing_usage_records
from production_records p
where not exists (
    select 1
    from production_usage u
    where u.production_id = p.production_id
);

select count(*) as missing_loss_records
from production_records p
where not exists (
    select 1
    from post_harvest_losses l
    where l.production_id = p.production_id
);

select count(*) as inconsistent_seasons
from production_records p
join plots pl on p.plot_id = pl.plot_id
join farmers f on pl.farmer_id = f.farmer_id
where p.season_id <> f.season_id;

select season_id,
       source_record_id,
       count(*) as duplicate_records
from production_records
group by season_id, source_record_id
having count(*) > 1;


-- =====================================================
-- TEST 5: AGRICULTURAL BUSINESS RULES
-- =====================================================

prompt === TEST 5: AGRICULTURAL BUSINESS RULES ===

select count(*) as negative_production_records
from production_records
where harvested_kg < 0
or remaining_kg < 0
or total_harvest_kg < 0
or crop_total_production_kg < 0;

select count(*) as invalid_loss_percentages
from post_harvest_losses
where loss_percentage < 0
or loss_percentage > 100;

select count(*) as excessive_loss_records
from post_harvest_losses l
join production_records p
on l.production_id = p.production_id
where l.total_post_harvest_loss_kg >
      p.crop_total_production_kg;

select count(*) as excessive_usage_records
from production_usage u
join production_records p
on u.production_id = p.production_id
where
    nvl(u.sold_kg, 0) +
    nvl(u.consumption_kg, 0) +
    nvl(u.wage_kg, 0) +
    nvl(u.rent_kg, 0) +
    nvl(u.gift_kg, 0) +
    nvl(u.exchanged_kg, 0) +
    nvl(u.seed_kg, 0) +
    nvl(u.fodder_kg, 0) +
    nvl(u.other_usage_kg, 0)
    > p.crop_total_production_kg;


-- =====================================================
-- TEST 6: AUTHENTICATION AND ROLE SECURITY
-- =====================================================

prompt === TEST 6A: INVALID LOGIN ===

begin

    security_pkg.logout;

    begin

        security_pkg.login('farmer01', 'WrongPassword');

        raise_application_error(
            -20999, 'FAIL: Invalid login accepted'
        );

    exception
        when others then

            if sqlcode <> -20301 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Invalid credentials rejected'
            );

    end;

    security_pkg.logout;

end;
/


prompt === TEST 6B: INACTIVE ACCOUNT ===

begin

    begin

        security_pkg.login('inactive01', 'Inactive123');

        raise_application_error(
            -20999, 'FAIL: Inactive account accepted'
        );

    exception
        when others then

            if sqlcode <> -20302 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Inactive account rejected'
            );

    end;

    security_pkg.logout;

end;
/


prompt === TEST 6C: FARMER UPDATE RESTRICTION ===

declare
    v_id number;
begin

    select min(production_id)
    into v_id
    from production_records;

    security_pkg.login('farmer01', 'Farmer123');

    savepoint farmer_test;

    begin

        app_pkg.update_harvest(v_id, 100, 50);

        raise_application_error(
            -20999, 'FAIL: Farmer updated production'
        );

    exception
        when others then

            if sqlcode <> -20304 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Farmer cannot update production'
            );

    end;

    rollback to farmer_test;

    security_pkg.logout;

exception
    when others then
        rollback;
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 6D: OFFICER ADMIN RESTRICTION ===

begin

    security_pkg.login('officer01', 'Officer123');

    begin

        app_pkg.show_users;

        raise_application_error(
            -20999, 'FAIL: Officer accessed administration'
        );

    exception
        when others then

            if sqlcode <> -20304 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Officer cannot manage users'
            );

    end;

    security_pkg.logout;

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 6E: ADMIN ACCOUNT MANAGEMENT ===

declare
    v_user_id number;
    v_status varchar2(10);
begin

    security_pkg.login('admin01', 'Admin123');

    select user_id
    into v_user_id
    from users
    where username = 'farmer01';

    savepoint admin_test;

    app_pkg.change_user_status(
        v_user_id,
        'Inactive'
    );

    select status
    into v_status
    from users
    where user_id = v_user_id;

    if v_status = 'Inactive' then

        dbms_output.put_line(
            'PASS: Administrator can manage user status'
        );

    else

        raise_application_error(
            -20999, 'FAIL: User status not changed'
        );

    end if;

    rollback to admin_test;

    security_pkg.logout;

exception
    when others then
        rollback;
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 6F: UNAUTHENTICATED ACCESS ===

begin

    security_pkg.logout;

    begin

        app_pkg.show_dashboard;

        raise_application_error(
            -20999, 'FAIL: Unauthenticated access accepted'
        );

    exception
        when others then

            if sqlcode <> -20303 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Authentication required'
            );

    end;

end;
/


-- =====================================================
-- TEST 7: AUTOMATIC TRIGGER INTEGRATION
-- =====================================================

prompt === TEST 7A: AUTOMATIC VALIDATION ===

declare
    v_id number;
begin

    select min(production_id)
    into v_id
    from production_records;

    savepoint trigger_test;

    begin

        update production_records
        set harvested_kg = -500
        where production_id = v_id;

        raise_application_error(
            -20999, 'FAIL: Negative production accepted'
        );

    exception
        when others then

            if sqlcode <> -20501 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Trigger rejected negative production'
            );

    end;

    rollback to trigger_test;

end;
/


prompt === TEST 7B: AUTOMATIC ALERT INTEGRATION ===

declare
    v_loss_id number;
    v_quantity number;
    v_percentage number;
    v_alerts number;
begin

    select min(l.loss_id)
    into v_loss_id
    from post_harvest_losses l
    join production_records p
    on l.production_id = p.production_id
    where p.crop_total_production_kg > 0
    and l.loss_percentage = 0
    and not exists (
        select 1
        from loss_alerts a
        where a.loss_id = l.loss_id
    );

    select p.crop_total_production_kg
    into v_quantity
    from production_records p
    join post_harvest_losses l
    on p.production_id = l.production_id
    where l.loss_id = v_loss_id;

    security_pkg.login('officer01', 'Officer123');

    savepoint alert_test;

    update post_harvest_losses
    set transport_loss_kg = 0,
        storage_loss_kg = v_quantity * 0.25,
        processing_loss_kg = 0,
        packaging_loss_kg = 0,
        sales_loss_kg = 0
    where loss_id = v_loss_id;

    select loss_percentage
    into v_percentage
    from post_harvest_losses
    where loss_id = v_loss_id;

    select count(*)
    into v_alerts
    from loss_alerts
    where loss_id = v_loss_id
    and alert_status = 'Pending';

    dbms_output.put_line(
        'Calculated percentage: ' || v_percentage || '%'
    );

    if v_percentage = 25 and v_alerts = 1 then

        dbms_output.put_line(
            'PASS: Automatic loss alert generated'
        );

    else

        raise_application_error(
            -20999, 'FAIL: Automatic alert generation'
        );

    end if;

    rollback to alert_test;

    security_pkg.logout;

exception
    when others then
        rollback;
        security_pkg.logout;
        raise;
end;
/


-- =====================================================
-- TEST 8: AUDIT HISTORY INTEGRATION
-- =====================================================

prompt === TEST 8: AUTOMATIC AUDIT HISTORY ===

declare
    v_id number;
    v_before number;
    v_after number;
    v_actor number;
    v_matching number;
begin

    select min(production_id)
    into v_id
    from production_records;

    security_pkg.login('officer01', 'Officer123');

    v_actor := security_pkg.current_user_id;

    savepoint audit_test;

    select count(*)
    into v_before
    from audit_log;

    app_pkg.update_harvest(v_id, 100, 50);

    select count(*)
    into v_after
    from audit_log;

    select count(*)
    into v_matching
    from audit_log
    where audit_id = (
        select max(audit_id)
        from audit_log
    )
    and user_id = v_actor
    and performed_by = 'officer01'
    and action_type = 'UPDATE'
    and table_name = 'PRODUCTION_RECORDS'
    and old_value is not null
    and new_value is not null
    and action_date is not null;

    if v_after = v_before + 1
       and v_matching = 1 then

        dbms_output.put_line(
            'PASS: Audit history automatically recorded'
        );

        dbms_output.put_line(
            'PASS: Correct application user identified'
        );

    else

        raise_application_error(
            -20999, 'FAIL: Audit history mismatch'
        );

    end if;

    rollback to audit_test;

    security_pkg.logout;

exception
    when others then
        rollback;
        security_pkg.logout;
        raise;
end;
/


-- =====================================================
-- TEST 9: ANALYTICAL VIEWS
-- =====================================================

prompt === TEST 9: ANALYTICAL VIEW VERIFICATION ===

select count(*) as total_views
from user_views;

select count(*) as read_only_views
from user_views
where read_only = 'Y';

select count(*) as invalid_views
from user_objects
where object_type = 'VIEW'
and status <> 'VALID';

select *
from vw_season_comparison
order by survey_year;

select survey_year,
       loss_severity,
       count(*) as total_records
from vw_post_harvest_losses
group by survey_year, loss_severity
order by survey_year, total_records desc;


-- =====================================================
-- TEST 10: PREDICTION INTEGRATION
-- =====================================================

prompt === TEST 10: PREDICTION VERIFICATION ===

select *
from vw_model_performance
order by rmse;

select method_name,
       count(*) as total_predictions
from predictions
group by method_name;

select count(*) as recommended_predictions
from vw_recommended_predictions;

select count(*) as invalid_predictions
from predictions
where predicted_quantity_kg is null
or predicted_quantity_kg < 0;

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

begin

    security_pkg.login('admin01', 'Admin123');

    dbms_output.put_line(
        'Recommended model: ' ||
        prediction_pkg.best_model
    );

    security_pkg.logout;

end;
/


-- =====================================================
-- TEST 11: HIGH-LOSS ALERT COVERAGE
-- =====================================================

prompt === TEST 11: ALERT COVERAGE ===

select count(*) as high_loss_records
from post_harvest_losses
where loss_percentage >= 20;

select count(*) as missing_alerts
from post_harvest_losses l
where l.loss_percentage >= 20
and not exists (
    select 1
    from loss_alerts a
    where a.loss_id = l.loss_id
);

select alert_status,
       count(*) as total_alerts
from loss_alerts
group by alert_status;


-- =====================================================
-- OUTSTANDING DATA QUALITY DIAGNOSTICS
-- =====================================================

prompt === COMBINED USAGE AND LOSS DIAGNOSTIC ===

select count(*) as comparable_records,
       count(
           case when
               nvl(u.sold_kg, 0) +
               nvl(u.consumption_kg, 0) +
               nvl(u.wage_kg, 0) +
               nvl(u.rent_kg, 0) +
               nvl(u.gift_kg, 0) +
               nvl(u.exchanged_kg, 0) +
               nvl(u.seed_kg, 0) +
               nvl(u.fodder_kg, 0) +
               nvl(u.other_usage_kg, 0) +
               l.total_post_harvest_loss_kg
               > p.crop_total_production_kg
           then 1 end
       ) as combined_excess_records
from production_records p
join production_usage u
on p.production_id = u.production_id
join post_harvest_losses l
on p.production_id = l.production_id
where p.crop_total_production_kg is not null
and l.total_post_harvest_loss_kg is not null;


prompt === PRODUCTIVITY DATA AVAILABILITY ===

select survey_year,
       count(*) as total_records,
       count(crop_area_sqm) as available_crop_area,
       count(calculated_productivity_kg_ha)
           as available_productivity
from vw_crop_productivity
group by survey_year
order by survey_year;


prompt === REPEATED FARMER-CROP RECORDS ===

select survey_year,
       count(*) as repeated_farmer_crop_groups
from (
    select survey_year, farmer_id, crop_id
    from vw_production_details
    group by survey_year, farmer_id, crop_id
    having count(*) > 1
)
group by survey_year
order by survey_year;


-- =====================================================
-- FINAL DATABASE BASELINE
-- =====================================================

prompt === FINAL DATABASE BASELINE ===

select 'Raw staging 2022' as description,
       count(*) as total_records
from stg_production_2022

union all

select 'Raw staging 2024', count(*)
from stg_production_2024

union all

select 'Production records', count(*)
from production_records

union all

select 'Rejected records', count(*)
from rejected_records

union all

select 'Farmers', count(*)
from farmers

union all

select 'Plots', count(*)
from plots

union all

select 'Crops', count(*)
from crops

union all

select 'Districts', count(*)
from districts

union all

select 'Production usage', count(*)
from production_usage

union all

select 'Post-harvest losses', count(*)
from post_harvest_losses

union all

select 'Loss alerts', count(*)
from loss_alerts

union all

select 'Audit records', count(*)
from audit_log

union all

select 'Predictions', count(*)
from predictions

union all

select 'System users', count(*)
from users;


-- =====================================================
-- AUTOMATED BASELINE ASSERTIONS
-- =====================================================

prompt === FINAL AUTOMATED BASELINE ASSERTIONS ===

declare

    v_failed number := 0;
    v_count number;

    procedure check_result(
        p_label varchar2,
        p_actual number,
        p_expected number
    ) is
    begin

        if p_actual = p_expected then

            dbms_output.put_line(
                'PASS: ' || p_label || ' = ' || p_actual
            );

        else

            v_failed := v_failed + 1;

            dbms_output.put_line(
                'FAIL: ' || p_label ||
                ' | Expected: ' || p_expected ||
                ' | Actual: ' || p_actual
            );

        end if;

       end;

begin

    select count(*) into v_count
    from user_tables;

    check_result('Database tables', v_count, 21);

    select count(*) into v_count
    from user_views;

    check_result('Analytical views', v_count, 16);

    select count(*) into v_count
    from user_objects
    where object_type = 'PACKAGE'
    and status = 'VALID';

    check_result('Valid packages', v_count, 6);

    select count(*) into v_count
    from user_objects
    where object_type = 'PACKAGE BODY'
    and status = 'VALID';

    check_result('Valid package bodies', v_count, 6);

    select count(*) into v_count
    from user_triggers
    where status = 'ENABLED';

    check_result('Enabled triggers', v_count, 7);

    select count(*) into v_count
    from user_objects
    where status = 'INVALID';

    check_result('Invalid objects', v_count, 0);

    select count(*) into v_count
    from production_records;

    check_result('Production records', v_count, 71465);

    select count(*) into v_count
    from rejected_records;

    check_result('Rejected records', v_count, 124);

    select count(*) into v_count
    from farmers;

    check_result('Farmers', v_count, 28458);

    select count(*) into v_count
    from plots;

    check_result('Plots', v_count, 34100);

    select count(*) into v_count
    from loss_alerts;

    check_result('Loss alerts', v_count, 91);

    select count(*) into v_count
    from loss_alerts
    where alert_status = 'Pending';

    check_result('Pending alerts', v_count, 91);

    select count(*) into v_count
    from audit_log;

    check_result('Audit records', v_count, 91);

    select count(*) into v_count
    from predictions;

    check_result('Predictions', v_count, 1812);

    select count(*) into v_count
    from vw_recommended_predictions;

    check_result('Recommended predictions', v_count, 906);

    select count(*) into v_count
    from users
    where status = 'Active';

    check_result('Active users', v_count, 3);

    select count(*) into v_count
    from users
    where status = 'Inactive';

    check_result('Inactive users', v_count, 1);

    dbms_output.put_line(
        '=========================================='
    );

    dbms_output.put_line(
        'Failed baseline assertions: ' || v_failed
    );

    if v_failed = 0 then

        dbms_output.put_line(
            'PASS: ALL BASELINE ASSERTIONS SUCCESSFUL'
        );

    else

        raise_application_error(
            -20999, 'One or more baseline assertions failed'
        );

    end if;

end;
/


prompt === AGRISCOPE RWANDA INTEGRATION SCRIPT FINISHED ===

set define on;
