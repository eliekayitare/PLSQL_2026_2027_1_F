-- =====================================================
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- File: 19_final_business_rules.sql
-- Purpose: Final business rules and audit improvements
-- =====================================================

set serveroutput on size unlimited;
set pagesize 100;
set linesize 200;

show user;

prompt === COMBINED USAGE AND LOSS ANALYSIS ===

with allocation as (
    select p.production_id,
           p.source_record_id,
           s.survey_year,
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

           nvl(l.total_post_harvest_loss_kg, 0) as loss_kg

    from production_records p
    join agricultural_seasons s
        on p.season_id = s.season_id
    join production_usage u
        on p.production_id = u.production_id
    join post_harvest_losses l
        on p.production_id = l.production_id
)

select production_id,
       source_record_id,
       survey_year,
       production_kg,
       round(usage_kg, 6) as usage_kg,
       round(loss_kg, 6) as loss_kg,
       round(usage_kg + loss_kg - production_kg, 6)
           as excess_kg
from allocation
where production_kg is not null
and usage_kg + loss_kg > production_kg + 0.000001
order by excess_kg desc;

prompt === PRODUCTIVITY BASELINE ===

select s.survey_year,
       count(*) as total_records,
       count(p.crop_area_sqm) as available_area,
       count(p.productivity_kg_ha) as available_productivity
from production_records p
join agricultural_seasons s
    on p.season_id = s.season_id
group by s.survey_year
order by s.survey_year;

prompt === AUDIT BASELINE ===

select action_type, count(*) as total_actions
from audit_log
group by action_type
order by action_type;

prompt === DIAGNOSTIC ANALYSIS COMPLETE ===



-- =====================================================
-- IMPROVED PRODUCTION AUDIT TRIGGER
-- Records quantities, crop area and productivity
-- =====================================================

create or replace trigger trg_production_audit
after insert or update or delete on production_records
for each row

declare
    v_user_id number;
    v_action varchar2(50);
    v_record_id number;
    v_old_value varchar2(4000);
    v_new_value varchar2(4000);
    v_performed_by varchar2(100);

begin

    begin

        v_user_id := security_pkg.current_user_id;

        select username into v_performed_by
        from users
        where user_id = v_user_id;

    exception
        when others then

            if sqlcode not in (-20302, -20303) then
                raise;
            end if;

            v_user_id := null;
            v_performed_by :=
                sys_context('USERENV', 'SESSION_USER');

    end;

    if inserting then

        v_action := 'INSERT';
        v_record_id := :new.production_id;

    elsif updating then

        v_action := 'UPDATE';
        v_record_id := :new.production_id;

    else

        v_action := 'DELETE';
        v_record_id := :old.production_id;

    end if;

    if updating or deleting then

        v_old_value :=
            'Harvested kg: ' ||
            nvl(to_char(:old.harvested_kg), 'NULL') ||

            ', Remaining kg: ' ||
            nvl(to_char(:old.remaining_kg), 'NULL') ||

            ', Total harvest kg: ' ||
            nvl(to_char(:old.total_harvest_kg), 'NULL') ||

            ', Crop production kg: ' ||
            nvl(to_char(:old.crop_total_production_kg), 'NULL') ||

            ', Plot ID: ' ||
            nvl(to_char(:old.plot_id), 'NULL') ||

            ', Crop ID: ' ||
            nvl(to_char(:old.crop_id), 'NULL') ||

            ', Season ID: ' ||
            nvl(to_char(:old.season_id), 'NULL') ||

            ', Unit ID: ' ||
            nvl(to_char(:old.unit_id), 'NULL') ||

            ', Crop area sqm: ' ||
            nvl(to_char(:old.crop_area_sqm), 'NULL') ||

            ', Productivity kg/ha: ' ||
            nvl(to_char(:old.productivity_kg_ha), 'NULL') ||

            ', Plot weight: ' ||
            nvl(to_char(:old.plot_weight), 'NULL');

    end if;

    if inserting or updating then

        v_new_value :=
            'Harvested kg: ' ||
            nvl(to_char(:new.harvested_kg), 'NULL') ||

            ', Remaining kg: ' ||
            nvl(to_char(:new.remaining_kg), 'NULL') ||

            ', Total harvest kg: ' ||
            nvl(to_char(:new.total_harvest_kg), 'NULL') ||

            ', Crop production kg: ' ||
            nvl(to_char(:new.crop_total_production_kg), 'NULL') ||

            ', Plot ID: ' ||
            nvl(to_char(:new.plot_id), 'NULL') ||

            ', Crop ID: ' ||
            nvl(to_char(:new.crop_id), 'NULL') ||

            ', Season ID: ' ||
            nvl(to_char(:new.season_id), 'NULL') ||

            ', Unit ID: ' ||
            nvl(to_char(:new.unit_id), 'NULL') ||

            ', Crop area sqm: ' ||
            nvl(to_char(:new.crop_area_sqm), 'NULL') ||

            ', Productivity kg/ha: ' ||
            nvl(to_char(:new.productivity_kg_ha), 'NULL') ||

            ', Plot weight: ' ||
            nvl(to_char(:new.plot_weight), 'NULL');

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
        v_user_id,
        v_action,
        'PRODUCTION_RECORDS',
        to_char(v_record_id),
        v_old_value,
        v_new_value,
        v_performed_by
    );

end;
/

show errors trigger trg_production_audit;

prompt === IMPROVED AUDIT TRIGGER VERIFICATION ===

select object_name, object_type, status
from user_objects
where object_name = 'TRG_PRODUCTION_AUDIT';

-- =====================================================
-- TEST IMPROVED PRODUCTIVITY AUDIT
-- =====================================================

prompt === PRODUCTIVITY AUDIT TEST ===

declare

    v_id number;
    v_audit_id number;
    v_old_area number;
    v_old_productivity number;
    v_new_area number;
    v_new_productivity number;
    v_count number;

begin

    savepoint audit_test;

    select min(production_id)
    into v_id
    from production_records
    where crop_area_sqm > 0
    and productivity_kg_ha > 0;

    select crop_area_sqm, productivity_kg_ha
    into v_old_area, v_old_productivity
    from production_records
    where production_id = v_id;

    select nvl(max(audit_id), 0)
    into v_audit_id
    from audit_log;

    update production_records
    set crop_area_sqm = crop_area_sqm * 2,
        productivity_kg_ha = productivity_kg_ha / 2
    where production_id = v_id;

    select crop_area_sqm, productivity_kg_ha
    into v_new_area, v_new_productivity
    from production_records
    where production_id = v_id;

    dbms_output.put_line(
        'Production ID: ' || v_id
    );

    dbms_output.put_line(
        'Original crop area: ' || v_old_area
    );

    dbms_output.put_line(
        'Updated crop area: ' || v_new_area
    );

    dbms_output.put_line(
        'Original productivity: ' || v_old_productivity
    );

    dbms_output.put_line(
        'Updated productivity: ' || v_new_productivity
    );

    select count(*)
    into v_count
    from audit_log
    where audit_id > v_audit_id
    and table_name = 'PRODUCTION_RECORDS'
    and record_id = to_char(v_id)
    and action_type = 'UPDATE'
    and dbms_lob.instr(old_value, 'Crop area sqm:') > 0
    and dbms_lob.instr(new_value, 'Crop area sqm:') > 0
    and dbms_lob.instr(old_value, 'Productivity kg/ha:') > 0
    and dbms_lob.instr(new_value, 'Productivity kg/ha:') > 0;

    if v_count = 1 then

        dbms_output.put_line(
            'PASS: Productivity and crop area audit recorded'
        );

    else

        raise_application_error(
            -20701, 'Productivity audit test failed'
        );

    end if;

    for r in (
        select performed_by, action_date,
               old_value, new_value
        from audit_log
        where audit_id > v_audit_id
        and record_id = to_char(v_id)
        and table_name = 'PRODUCTION_RECORDS'
    ) loop

        dbms_output.put_line(
            'Performed by: ' || r.performed_by
        );

        dbms_output.put_line(
            'Action date: ' ||
            to_char(r.action_date, 'YYYY-MM-DD HH24:MI:SS')
        );

        dbms_output.put_line(
            'Old values: ' ||
            dbms_lob.substr(r.old_value, 4000, 1)
        );

        dbms_output.put_line(
            'New values: ' ||
            dbms_lob.substr(r.new_value, 4000, 1)
        );

    end loop;

    rollback to audit_test;

    dbms_output.put_line(
        'Test changes rolled back successfully'
    );

exception
    when others then
        rollback to audit_test;
        raise;

end;
/

prompt === FINAL AUDIT BASELINE ===

select count(*) as total_audit_records
from audit_log;

prompt === INVALID OBJECTS ===

select object_name, object_type, status
from user_objects
where status = 'INVALID';

prompt === AUDIT REFINEMENT COMPLETE ===




-- =====================================================
-- COMBINED ALLOCATION DATA QUALITY WARNINGS
-- Preserves original survey records
-- =====================================================

create or replace view vw_allocation_warnings as

select
    p.production_id,
    p.source_record_id,
    s.survey_year,
    d.district_name,
    c.crop_name,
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

    nvl(l.total_post_harvest_loss_kg, 0) as loss_kg,

    round(
        nvl(u.sold_kg, 0) +
        nvl(u.consumption_kg, 0) +
        nvl(u.wage_kg, 0) +
        nvl(u.rent_kg, 0) +
        nvl(u.gift_kg, 0) +
        nvl(u.exchanged_kg, 0) +
        nvl(u.seed_kg, 0) +
        nvl(u.fodder_kg, 0) +
        nvl(u.other_usage_kg, 0) +
        nvl(l.total_post_harvest_loss_kg, 0) -
        p.crop_total_production_kg, 6
    ) as excess_kg,

    'Combined allocation requires review' as warning_message

from production_records p

join agricultural_seasons s
    on p.season_id = s.season_id

join crops c
    on p.crop_id = c.crop_id

join plots pl
    on p.plot_id = pl.plot_id

join farmers f
    on pl.farmer_id = f.farmer_id

join districts d
    on f.district_id = d.district_id

join production_usage u
    on p.production_id = u.production_id

join post_harvest_losses l
    on p.production_id = l.production_id

where p.crop_total_production_kg is not null

and (
    nvl(u.sold_kg, 0) +
    nvl(u.consumption_kg, 0) +
    nvl(u.wage_kg, 0) +
    nvl(u.rent_kg, 0) +
    nvl(u.gift_kg, 0) +
    nvl(u.exchanged_kg, 0) +
    nvl(u.seed_kg, 0) +
    nvl(u.fodder_kg, 0) +
    nvl(u.other_usage_kg, 0) +
    nvl(l.total_post_harvest_loss_kg, 0)
) > p.crop_total_production_kg + 0.000001

with read only;

prompt === ALLOCATION WARNING VERIFICATION ===

select production_id,
       survey_year,
       district_name,
       crop_name,
       production_kg,
       usage_kg,
       loss_kg,
       excess_kg
from vw_allocation_warnings
order by excess_kg desc;

select count(*) as allocation_warnings
from vw_allocation_warnings;

-- =====================================================
-- FINAL DATABASE VERIFICATION
-- =====================================================

prompt === FINAL DATABASE OBJECTS ===

select object_type, count(*) as total_objects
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

prompt === FINAL DATA VERIFICATION ===

select count(*) as production_records
from production_records;

select count(*) as rejected_records
from rejected_records;

select count(*) as audit_records
from audit_log;

select count(*) as loss_alerts
from loss_alerts;

select count(*) as predictions
from predictions;

prompt === ENABLED TRIGGERS ===

select trigger_name, status
from user_triggers
order by trigger_name;

prompt === INVALID OBJECTS ===

select object_name, object_type, status
from user_objects
where status = 'INVALID';

prompt === PHASE 19 COMPLETE ===
