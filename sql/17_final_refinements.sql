-- =====================================================
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- File: 17_final_refinements.sql
-- Purpose: Final database refinements and diagnostics
-- =====================================================

set serveroutput on size unlimited;
set define off;

alter session set nls_numeric_characters = '.,';

-- =====================================================
-- PART 1: COMBINED USAGE AND LOSS INVESTIGATION
-- =====================================================

prompt === COMBINED USAGE AND LOSS INVESTIGATION ===

with quantity_check as (
    select
        p.production_id,
        p.source_record_id,
        p.survey_year,
        p.district_name,
        p.crop_name,
        p.crop_total_production_kg as production_kg,
        nvl(u.sold_kg, 0) +
        nvl(u.consumption_kg, 0) +
        nvl(u.wage_kg, 0) +
        nvl(u.rent_kg, 0) +
        nvl(u.gift_kg, 0) +
        nvl(u.exchanged_kg, 0) +
        nvl(u.seed_kg, 0) +
        nvl(u.fodder_kg, 0) +
        nvl(u.other_usage_kg, 0) as usage_kg,
        l.total_post_harvest_loss_kg as loss_kg
    from vw_production_details p
    join production_usage u
        on p.production_id = u.production_id
    join post_harvest_losses l
        on p.production_id = l.production_id
)
select
    production_id,
    source_record_id,
    survey_year,
    district_name,
    crop_name,
    production_kg,
    usage_kg,
    loss_kg,
    round(
        usage_kg + loss_kg - production_kg, 4
    ) as excess_kg
from quantity_check
where usage_kg + loss_kg > production_kg
order by excess_kg desc;


-- =====================================================
-- PART 2: PRODUCTIVITY SOURCE INVESTIGATION
-- =====================================================

prompt === AVAILABLE PRODUCTIVITY SOURCE COLUMNS ===

select table_name,
       column_name,
       data_type
from user_tab_columns
where table_name in (
    'STG_PRODUCTION_2022',
    'STG_PRODUCTION_2024'
)
and (
    column_name like '%AREA%'
    or column_name like '%YIELD%'
    or column_name like '%WEIGHT%'
)
order by table_name, column_id;


prompt === 2022 HARVESTED AREA AND YIELD AVAILABILITY ===

select
    count(*) as total_records,

    count(
        to_number(harv_area default null on conversion error)
    ) as available_area,

    count(
        case when
            to_number(
                harv_area default null on conversion error
            ) > 0
        then 1 end
    ) as positive_area,

    count(
        to_number(yield default null on conversion error)
    ) as available_yield,

    count(
        case when
            to_number(
                yield default null on conversion error
            ) > 0
        then 1 end
    ) as positive_yield

from stg_production_2022;


prompt === 2022 HARVESTED AREA AND YIELD SAMPLE ===

select
    id,
    s2q2 as plot_area,
    s2q21 as seasonal_harvest,
    harv_area,
    yield
from stg_production_2022
where to_number(
    harv_area default null on conversion error
) > 0
and to_number(
    yield default null on conversion error
) > 0
fetch first 15 rows only;


prompt === 2022 HARVESTED AREA RANGE ===

select
    min(
        to_number(harv_area default null on conversion error)
    ) as minimum_area,

    max(
        to_number(harv_area default null on conversion error)
    ) as maximum_area,

    round(avg(
        to_number(harv_area default null on conversion error)
    ), 4) as average_area

from stg_production_2022;


-- =====================================================
-- PART 3: REPEATED FARMER-CROP QUANTITIES
-- =====================================================

prompt === REPEATED FARMER-CROP QUANTITY INVESTIGATION ===

select
    survey_year,
    count(*) as repeated_groups,

    count(
        case when distinct_quantities = 1
        and available_quantities = total_records
        then 1 end
    ) as identical_quantities,

    count(
        case when distinct_quantities > 1
        then 1 end
    ) as different_quantities,

    count(
        case when available_quantities < total_records
        then 1 end
    ) as groups_with_missing_values

from (
    select
        survey_year,
        farmer_id,
        crop_id,
        count(*) as total_records,

        count(crop_total_production_kg)
            as available_quantities,

        count(distinct crop_total_production_kg)
            as distinct_quantities

    from vw_production_details

    group by survey_year,
             farmer_id,
             crop_id

    having count(*) > 1
)
group by survey_year
order by survey_year;


-- =====================================================
-- PART 4: IMPROVED USER ACCOUNT AUDIT
-- =====================================================

prompt === IMPROVING USER ACCOUNT AUDIT ATTRIBUTION ===

create or replace trigger trg_user_audit
for insert or update or delete on users
compound trigger

    g_user_id number;
    g_performed_by varchar2(100);

    before statement is
    begin

        begin

            g_user_id := security_pkg.current_user_id;

            select username
            into g_performed_by
            from users
            where user_id = g_user_id;

        exception
            when others then

                if sqlcode not in (-20302, -20303) then
                    raise;
                end if;

                g_user_id := null;

                g_performed_by :=
                    sys_context('USERENV', 'SESSION_USER');

        end;

    end before statement;


    after each row is

        v_action varchar2(50);
        v_record_id number;
        v_old_value varchar2(4000);
        v_new_value varchar2(4000);
        v_actor_id number;

    begin

        v_actor_id := g_user_id;

        if inserting then

            v_action := 'INSERT';
            v_record_id := :new.user_id;

        elsif updating then

            v_action := 'UPDATE';
            v_record_id := :new.user_id;

        else

            v_action := 'DELETE';
            v_record_id := :old.user_id;

            if v_actor_id = :old.user_id then
                v_actor_id := null;
            end if;

        end if;


        if updating or deleting then

            v_old_value :=
                'Username: ' || :old.username ||
                ', Role ID: ' || :old.role_id ||
                ', Status: ' || :old.status;

        end if;


        if inserting or updating then

            v_new_value :=
                'Username: ' || :new.username ||
                ', Role ID: ' || :new.role_id ||
                ', Status: ' || :new.status;

        end if;


        insert into audit_log (
            user_id,
            action_type,
            table_name,
            record_id,
            old_value,
            new_value,
            performed_by
        )
        values (
            v_actor_id,
            v_action,
            'USERS',
            to_char(v_record_id),
            v_old_value,
            v_new_value,
            g_performed_by
        );

    end after each row;

end trg_user_audit;
/

show errors;


-- =====================================================
-- PART 5: APPLICATION ADMINISTRATOR AUDIT TEST
-- =====================================================

prompt === TEST: ADMINISTRATOR AUDIT ATTRIBUTION ===

declare

    v_farmer_id number;
    v_admin_id number;
    v_matching number;
    v_before number;
    v_after number;

begin

    security_pkg.login('admin01', 'Admin123');

    v_admin_id := security_pkg.current_user_id;

    select user_id
    into v_farmer_id
    from users
    where username = 'farmer01';

    select count(*)
    into v_before
    from audit_log;

    savepoint admin_audit_test;

    app_pkg.change_user_status(
        v_farmer_id,
        'Inactive'
    );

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
    and table_name = 'USERS'
    and action_type = 'UPDATE'
    and user_id = v_admin_id
    and performed_by = 'admin01'
    and record_id = to_char(v_farmer_id);

    if v_after = v_before + 1
    and v_matching = 1 then

        dbms_output.put_line(
            'PASS: Administrator audit generated'
        );

        dbms_output.put_line(
            'PASS: Correct administrator identified'
        );

    else

        raise_application_error(
            -20999, 'Administrator audit attribution failed'
        );

    end if;


    for r in (
        select
            action_type,
            table_name,
            performed_by,
            dbms_lob.substr(old_value, 300, 1)
                as old_data,
            dbms_lob.substr(new_value, 300, 1)
                as new_data
        from audit_log
        where audit_id = (
            select max(audit_id)
            from audit_log
        )
    ) loop

        dbms_output.put_line(
            'Action: ' || r.action_type
        );

        dbms_output.put_line(
            'Table: ' || r.table_name
        );

        dbms_output.put_line(
            'Performed by: ' || r.performed_by
        );

        dbms_output.put_line(
            'Old values: ' || r.old_data
        );

        dbms_output.put_line(
            'New values: ' || r.new_data
        );

    end loop;

    rollback to admin_audit_test;

    dbms_output.put_line(
        'Original user status restored'
    );

    security_pkg.logout;

exception
    when others then
        rollback;
        security_pkg.logout;
        raise;

end;
/


-- =====================================================
-- PART 6: FINAL OBJECT VERIFICATION
-- =====================================================

prompt === DATABASE OBJECT VALIDITY ===

select object_type,
       count(*) as total_objects,
       count(
           case when status = 'INVALID'
           then 1 end
       ) as invalid_objects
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


prompt === COMPILATION ERRORS ===

select name, type, line, position, text
from user_errors
order by name, sequence;


prompt === INVALID DATABASE OBJECTS ===

select object_name,
       object_type,
       status
from user_objects
where status = 'INVALID';


prompt === FINAL USER STATUS VERIFICATION ===

select username,
       status
from users
order by user_id;


prompt === BASELINE VERIFICATION ===

select 'Production records' as description,
       count(*) as total_records
from production_records

union all

select 'Rejected records', count(*)
from rejected_records

union all

select 'Loss alerts', count(*)
from loss_alerts

union all

select 'Audit records', count(*)
from audit_log

union all

select 'Predictions', count(*)
from predictions;


prompt === FINAL REFINEMENT DIAGNOSTICS COMPLETE ===

set define on;


set serveroutput on size unlimited;

alter session set nls_numeric_characters = '.,';

prompt === VALIDATING PRODUCTIVITY MEASUREMENTS ===

with source_data as (
    select
        to_number(id default null on conversion error)
            as source_id,
        to_number(s2q21 default null on conversion error)
            as harvest_kg,
        to_number(harv_area default null on conversion error)
            as area_ha,
        to_number(yield default null on conversion error)
            as reported_yield
    from stg_production_2022
)
select
    count(*) as comparable_records,
    count(case when
        abs(harvest_kg / nullif(area_ha, 0) - reported_yield)
        <= greatest(0.01, reported_yield * 0.0001)
        then 1 end
    ) as matching_records,
    count(case when
        abs(harvest_kg / nullif(area_ha, 0) - reported_yield)
        > greatest(0.01, reported_yield * 0.0001)
        then 1 end
    ) as different_records
from source_data
where area_ha > 0
and harvest_kg is not null
and reported_yield >= 0;


prompt === RECOVERING 2022 CROP PRODUCTIVITY ===

merge into production_records p
using (
    select
        to_number(id default null on conversion error)
            as source_id,
        to_number(s2q21 default null on conversion error)
            as harvest_kg,
        to_number(harv_area default null on conversion error)
            as area_ha,
        to_number(yield default null on conversion error)
            as reported_yield
    from stg_production_2022
) s
on (
    p.source_record_id = s.source_id
    and p.season_id = 1
)
when matched then update set
    p.crop_area_sqm = s.area_ha * 10000,
    p.productivity_kg_ha = s.reported_yield
where s.area_ha > 0
and s.reported_yield >= 0
and abs(p.total_harvest_kg - s.harvest_kg) <= 0.0001
and abs(
    s.harvest_kg / nullif(s.area_ha, 0) - s.reported_yield
) <= greatest(0.01, s.reported_yield * 0.0001);


prompt === PRODUCTIVITY RECOVERY VERIFICATION ===

select survey_year,
       count(*) as total_records,
       count(crop_area_sqm) as available_crop_area,
       count(calculated_productivity_kg_ha)
           as available_productivity
from vw_crop_productivity
group by survey_year
order by survey_year;


prompt === TOP CROPS BY AVERAGE RECORD PRODUCTIVITY ===

select crop_name,
       count(calculated_productivity_kg_ha)
           as available_records,
       round(avg(calculated_productivity_kg_ha), 2)
           as average_yield_kg_ha
from vw_crop_productivity
where survey_year = 2022
and calculated_productivity_kg_ha is not null
group by crop_name
having count(calculated_productivity_kg_ha) >= 30
order by average_yield_kg_ha desc
fetch first 10 rows only;


prompt === PRODUCTIVITY VALIDATION ===

select count(*) as invalid_productivity
from production_records
where productivity_kg_ha < 0
or crop_area_sqm < 0;


prompt === AUDIT RECORD VERIFICATION ===

select table_name,
       action_type,
       count(*) as total_records
from audit_log
group by table_name, action_type
order by table_name, action_type;


prompt === PRODUCTIVITY RECOVERY COMPLETE ===

commit;
