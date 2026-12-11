-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Enforce agricultural business rules

set serveroutput on;

prompt === CREATING BUSINESS RULES PACKAGE ===

create or replace package business_rules_pkg as

    procedure update_harvest(
        p_production_id number,
        p_harvested_kg number,
        p_remaining_kg number
    );

    procedure review_alert(
        p_alert_id number,
        p_status varchar2
    );

    procedure change_user_status(
        p_user_id number,
        p_status varchar2
    );

end business_rules_pkg;
/

show errors;

prompt === CREATING BUSINESS RULES PACKAGE BODY ===

create or replace package body business_rules_pkg as

    -- Update agricultural harvest quantities

    procedure update_harvest(
        p_production_id number,
        p_harvested_kg number,
        p_remaining_kg number
    ) is
        v_total number;
    begin
        security_pkg.require_access('UPDATE_PRODUCTION');

        if p_harvested_kg < 0 or p_remaining_kg < 0 then
            raise_application_error(
                -20401, 'Harvest quantities cannot be negative'
            );
        end if;

        if p_harvested_kg is null
           or p_remaining_kg is null then

            v_total := null;

        else

            v_total := p_harvested_kg + p_remaining_kg;

        end if;

        update production_records
        set harvested_kg = p_harvested_kg,
            remaining_kg = p_remaining_kg,
            total_harvest_kg = v_total,
            productivity_kg_ha = null
        where production_id = p_production_id;

        if sql%rowcount = 0 then
            raise_application_error(
                -20402, 'Production record not found'
            );
        end if;

        dbms_output.put_line('Harvest updated successfully');

    end update_harvest;


    -- Review agricultural loss alerts

    procedure review_alert(
        p_alert_id number,
        p_status varchar2
    ) is
    begin
        security_pkg.require_access('REVIEW_ALERTS');

        if p_status is null
           or p_status not in ('Pending', 'Reviewed', 'Resolved') then

            raise_application_error(
                -20403, 'Invalid alert status'
            );

        end if;

        update loss_alerts
        set alert_status = p_status
        where alert_id = p_alert_id;

        if sql%rowcount = 0 then
            raise_application_error(
                -20404, 'Loss alert not found'
            );
        end if;

        dbms_output.put_line('Loss alert updated successfully');

    end review_alert;


    -- Change application user account status

    procedure change_user_status(
        p_user_id number,
        p_status varchar2
    ) is
    begin
        security_pkg.require_access('MANAGE_USERS');

        if p_status is null
           or p_status not in ('Active', 'Inactive') then

            raise_application_error(
                -20405, 'Invalid user account status'
            );

        end if;

        if p_user_id = security_pkg.current_user_id
           and p_status = 'Inactive' then

            raise_application_error(
                -20406, 'Cannot deactivate your own account'
            );

        end if;

        update users
        set status = p_status
        where user_id = p_user_id;

        if sql%rowcount = 0 then
            raise_application_error(
                -20407, 'User account not found'
            );
        end if;

        dbms_output.put_line('User status updated successfully');

    end change_user_status;

end business_rules_pkg;
/

show errors;

prompt === BUSINESS RULES PACKAGE VERIFICATION ===

column object_name format a25;
column object_type format a20;
column status format a10;

select object_name, object_type, status
from user_objects
where object_name = 'BUSINESS_RULES_PKG'
order by object_type;

prompt === BUSINESS RULES PACKAGE COMPILATION COMPLETE ===


set serveroutput on;

prompt === TEST 1: UNAUTHORIZED FARMER UPDATE ===

declare
    v_id number;
begin
    select min(production_id) into v_id
    from production_records;

    security_pkg.login('farmer01', 'Farmer123');

    begin
        business_rules_pkg.update_harvest(v_id, 100, 50);
        dbms_output.put_line('FAIL: Farmer update permitted');
    exception
        when others then
            if sqlcode <> -20304 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback;
    security_pkg.logout;
end;
/

prompt === TEST 2: NEGATIVE HARVEST QUANTITY ===

declare
    v_id number;
begin
    select min(production_id) into v_id
    from production_records;

    security_pkg.login('officer01', 'Officer123');

    begin
        business_rules_pkg.update_harvest(v_id, -100, 50);
        dbms_output.put_line('FAIL: Negative harvest accepted');
    exception
        when others then
            if sqlcode <> -20401 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback;
    security_pkg.logout;
end;
/

prompt === TEST 3: VALID HARVEST UPDATE ===

declare
    v_id number;
    v_total number;
begin
    select min(production_id) into v_id
    from production_records;

    security_pkg.login('officer01', 'Officer123');

    savepoint before_harvest_update;

    business_rules_pkg.update_harvest(v_id, 100, 50);

    select total_harvest_kg into v_total
    from production_records
    where production_id = v_id;

    if v_total = 150 then
        dbms_output.put_line('PASS: Total harvest = ' || v_total || ' kg');
    else
        raise_application_error(-20999, 'Unexpected harvest total');
    end if;

    rollback to before_harvest_update;

    dbms_output.put_line('Original agricultural data restored');

    security_pkg.logout;
end;
/

prompt === TEST 4: INVALID PRODUCTION RECORD ===

begin
    security_pkg.login('officer01', 'Officer123');

    begin
        business_rules_pkg.update_harvest(-1, 100, 50);
        dbms_output.put_line('FAIL: Invalid record accepted');
    exception
        when others then
            if sqlcode <> -20402 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    security_pkg.logout;
end;
/

prompt === TEST 5: UNAUTHORIZED USER MANAGEMENT ===

declare
    v_user_id number;
begin
    select user_id into v_user_id
    from users
    where username = 'farmer01';

    security_pkg.login('officer01', 'Officer123');

    begin
        business_rules_pkg.change_user_status(v_user_id, 'Inactive');
        dbms_output.put_line('FAIL: Officer managed user account');
    exception
        when others then
            if sqlcode <> -20304 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback;
    security_pkg.logout;
end;
/

prompt === TEST 6: ADMINISTRATOR SELF-DEACTIVATION ===

begin
    security_pkg.login('admin01', 'Admin123');

    begin
        business_rules_pkg.change_user_status(
            security_pkg.current_user_id, 'Inactive'
        );
        dbms_output.put_line('FAIL: Self-deactivation permitted');
    exception
        when others then
            if sqlcode <> -20406 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback;
    security_pkg.logout;
end;
/

prompt === TEST 7: VALID ADMINISTRATOR OPERATION ===

declare
    v_user_id number;
    v_status varchar2(10);
begin
    security_pkg.login('admin01', 'Admin123');

    select user_id into v_user_id
    from users
    where username = 'farmer01';

    savepoint before_status_update;

    business_rules_pkg.change_user_status(v_user_id, 'Inactive');

    select status into v_status
    from users
    where user_id = v_user_id;

    if v_status = 'Inactive' then
        dbms_output.put_line('PASS: Admin changed user status');
    else
        raise_application_error(-20999, 'Unexpected user status');
    end if;

    rollback to before_status_update;

    dbms_output.put_line('Original user status restored');

    security_pkg.logout;
end;
/

prompt === FINAL BASELINE VERIFICATION ===

select count(*) as total_production_records
from production_records;

select username, status
from users
order by username;

prompt === BUSINESS RULES TESTING COMPLETE ===



prompt === ADDING CROP-LEVEL PRODUCTION COLUMN ===

alter table production_records
add crop_total_production_kg number;

alter table production_records
add constraint chk_crop_total_production
check (crop_total_production_kg >= 0);

alter session set nls_numeric_characters = '.,';

prompt === POPULATING 2022 CROP PRODUCTION ===

update production_records p
set crop_total_production_kg = (
    select to_number(s.s2q23 default null on conversion error)
    from stg_production_2022 s
    where to_number(s.id default null on conversion error)
          = p.source_record_id
)
where season_id = (
    select season_id
    from agricultural_seasons
    where survey_year = 2022
    and season_name = 'B'
);

prompt === POPULATING 2024 CROP PRODUCTION ===

update production_records p
set crop_total_production_kg = (
    select to_number(s.s2q22 default null on conversion error)
    from stg_production_2024 s
    where to_number(s.id default null on conversion error)
          = p.source_record_id
)
where season_id = (
    select season_id
    from agricultural_seasons
    where survey_year = 2024
    and season_name = 'B'
);

prompt === CROP PRODUCTION VERIFICATION ===

select count(*) as total_records,
       count(crop_total_production_kg) as available_quantities,
       count(*) - count(crop_total_production_kg) as missing_quantities
from production_records;

prompt === POST-HARVEST LOSS VALIDATION ===

select count(*) as excessive_losses
from production_records p
join post_harvest_losses l
on p.production_id = l.production_id
where l.total_post_harvest_loss_kg >
      p.crop_total_production_kg;

prompt === CROP PRODUCTION UPDATE COMPLETE ===


prompt === CALCULATING POST-HARVEST LOSS PERCENTAGES ===

merge into post_harvest_losses l
using (
    select production_id, crop_total_production_kg
    from production_records
) p
on (l.production_id = p.production_id)
when matched then
    update set l.loss_percentage =
        case
            when p.crop_total_production_kg > 0
            and l.total_post_harvest_loss_kg is not null
            then round(
                l.total_post_harvest_loss_kg /
                p.crop_total_production_kg * 100, 2
            )
            else null
        end;

prompt === LOSS PERCENTAGE VERIFICATION ===

select count(*) as total_records,
       count(loss_percentage) as calculated_percentages,
       count(*) - count(loss_percentage) as undefined_percentages,
       min(loss_percentage) as minimum_percentage,
       max(loss_percentage) as maximum_percentage
from post_harvest_losses;

prompt === INVALID LOSS PERCENTAGES ===

select count(*) as invalid_percentages
from post_harvest_losses
where loss_percentage < 0
or loss_percentage > 100;

prompt === LOSS SEVERITY DISTRIBUTION ===

select case
           when loss_percentage is null then 'Unavailable'
           when loss_percentage = 0 then 'No loss'
           when loss_percentage < 10 then 'Low'
           when loss_percentage < 20 then 'Moderate'
           else 'High'
       end as loss_severity,
       count(*) as total_records
from post_harvest_losses
group by case
           when loss_percentage is null then 'Unavailable'
           when loss_percentage = 0 then 'No loss'
           when loss_percentage < 10 then 'Low'
           when loss_percentage < 20 then 'Moderate'
           else 'High'
         end
order by total_records desc;

prompt === LOSS PERCENTAGE CALCULATION COMPLETE ===

commit;


