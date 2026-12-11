-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Automatic business rules and audit history

set serveroutput on;
set define off;

prompt === TRIGGER 1: PRODUCTION VALIDATION ===

create or replace trigger trg_production_validate
for insert or update on production_records
compound trigger

    type t_ids is table of number index by pls_integer;
    g_ids t_ids;

    before each row is
        v_usage number;
        v_loss number;
    begin

        if :new.harvested_kg < 0
           or :new.remaining_kg < 0
           or :new.total_harvest_kg < 0
           or :new.crop_total_production_kg < 0 then

            raise_application_error(
                -20501, 'Production quantities cannot be negative'
            );

        end if;

        if inserting or updating('HARVESTED_KG')
           or updating('REMAINING_KG')
           or updating('TOTAL_HARVEST_KG') then

            if :new.harvested_kg is not null
               and :new.remaining_kg is not null then

                if :new.total_harvest_kg is null
                   or abs(:new.total_harvest_kg -
                   (:new.harvested_kg + :new.remaining_kg)) > 0.000001 then

                    raise_application_error(
                        -20502, 'Inconsistent total harvest quantity'
                    );

                end if;
            end if;
        end if;

        if updating('CROP_TOTAL_PRODUCTION_KG') then

            select nvl(sum(
                nvl(sold_kg, 0) +
                nvl(consumption_kg, 0) +
                nvl(wage_kg, 0) +
                nvl(rent_kg, 0) +
                nvl(gift_kg, 0) +
                nvl(exchanged_kg, 0) +
                nvl(seed_kg, 0) +
                nvl(fodder_kg, 0) +
                nvl(other_usage_kg, 0)
            ), 0)
            into v_usage
            from production_usage
            where production_id = :old.production_id;

            select nvl(sum(total_post_harvest_loss_kg), 0)
            into v_loss
            from post_harvest_losses
            where production_id = :old.production_id;

            if :new.crop_total_production_kg < v_usage
               or :new.crop_total_production_kg < v_loss then

                raise_application_error(
                    -20503, 'Production cannot be below existing usage or losses'
                );

            end if;

            g_ids(g_ids.count + 1) := :new.production_id;

        end if;

    end before each row;

    after statement is
    begin

        if g_ids.count > 0 then

            for i in 1 .. g_ids.count loop

                update post_harvest_losses
                set loss_percentage = loss_percentage
                where production_id = g_ids(i);

            end loop;

        end if;

    end after statement;

end trg_production_validate;
/

show errors;


prompt === TRIGGER 2: PRODUCTION USAGE VALIDATION ===

create or replace trigger trg_usage_validate
before insert or update on production_usage
for each row

declare
    v_production number;
    v_usage number;
begin

    select crop_total_production_kg
    into v_production
    from production_records
    where production_id = :new.production_id
    for update;

    v_usage :=
        nvl(:new.sold_kg, 0) +
        nvl(:new.consumption_kg, 0) +
        nvl(:new.wage_kg, 0) +
        nvl(:new.rent_kg, 0) +
        nvl(:new.gift_kg, 0) +
        nvl(:new.exchanged_kg, 0) +
        nvl(:new.seed_kg, 0) +
        nvl(:new.fodder_kg, 0) +
        nvl(:new.other_usage_kg, 0);

    if v_production is not null
       and v_usage > v_production then

        raise_application_error(
            -20504, 'Production usage exceeds available production'
        );

    end if;

exception
    when no_data_found then
        raise_application_error(
            -20505, 'Production record does not exist'
        );

end;
/

show errors;


prompt === TRIGGER 3: POST-HARVEST LOSS VALIDATION ===

create or replace trigger trg_loss_validate
before insert or update on post_harvest_losses
for each row

declare
    v_production number;
begin

    if :new.transport_loss_kg < 0
       or :new.storage_loss_kg < 0
       or :new.processing_loss_kg < 0
       or :new.packaging_loss_kg < 0
       or :new.sales_loss_kg < 0
       or :new.total_post_harvest_loss_kg < 0 then

        raise_application_error(
            -20506, 'Post-harvest losses cannot be negative'
        );

    end if;

    select crop_total_production_kg
    into v_production
    from production_records
    where production_id = :new.production_id
    for update;

    if inserting or updating('TRANSPORT_LOSS_KG')
       or updating('STORAGE_LOSS_KG')
       or updating('PROCESSING_LOSS_KG')
       or updating('PACKAGING_LOSS_KG')
       or updating('SALES_LOSS_KG') then

        if :new.transport_loss_kg is null
           and :new.storage_loss_kg is null
           and :new.processing_loss_kg is null
           and :new.packaging_loss_kg is null
           and :new.sales_loss_kg is null then

            :new.total_post_harvest_loss_kg := null;

        else

            :new.total_post_harvest_loss_kg :=
                nvl(:new.transport_loss_kg, 0) +
                nvl(:new.storage_loss_kg, 0) +
                nvl(:new.processing_loss_kg, 0) +
                nvl(:new.packaging_loss_kg, 0) +
                nvl(:new.sales_loss_kg, 0);

        end if;

    end if;

    if v_production is not null
       and :new.total_post_harvest_loss_kg > v_production then

        raise_application_error(
            -20507, 'Post-harvest losses exceed crop production'
        );

    end if;

    if v_production > 0
       and :new.total_post_harvest_loss_kg is not null then

        :new.loss_percentage := round(
            :new.total_post_harvest_loss_kg /
            v_production * 100, 2
        );

    else

        :new.loss_percentage := null;

    end if;

exception
    when no_data_found then
        raise_application_error(
            -20505, 'Production record does not exist'
        );

end;
/

show errors;


prompt === TRIGGER 4: AUTOMATIC HIGH-LOSS ALERTS ===

create or replace trigger trg_loss_alert
after insert or update on post_harvest_losses
for each row

begin

    if :new.loss_percentage >= 20 then

        merge into loss_alerts a
        using (
            select :new.loss_id as loss_id
            from dual
        ) s
        on (a.loss_id = s.loss_id)

        when not matched then
            insert (
                loss_id,
                alert_message,
                alert_status
            )
            values (
                s.loss_id,
                'High post-harvest loss detected: ' ||
                :new.loss_percentage || '%',
                'Pending'
            );

        if updating then

            if :old.loss_percentage is null
               or :old.loss_percentage < 20 then

                update loss_alerts
                set alert_status = 'Pending',
                    alert_message =
                        'High post-harvest loss detected: ' ||
                        :new.loss_percentage || '%'
                where loss_id = :new.loss_id;

            end if;

        end if;

    elsif :new.loss_percentage < 20 then

        update loss_alerts
        set alert_status = 'Resolved'
        where loss_id = :new.loss_id
        and alert_status <> 'Resolved';

    end if;

end;
/

show errors;


prompt === BUSINESS TRIGGER VERIFICATION ===

column trigger_name format a30;
column table_name format a25;
column status format a10;

select trigger_name, table_name, status
from user_triggers
order by trigger_name;

prompt === TRIGGER COMPILATION ERRORS ===

select name, type, line, position, text
from user_errors
where type = 'TRIGGER'
order by name, sequence;

prompt === BUSINESS TRIGGERS CREATED ===

set define on;


set serveroutput on;
set define off;

prompt === TRIGGER 5: PRODUCTION AUDIT ===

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
            v_performed_by := sys_context('USERENV', 'SESSION_USER');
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
            'Harvested kg: ' || nvl(to_char(:old.harvested_kg), 'NULL') ||
            ', Remaining kg: ' || nvl(to_char(:old.remaining_kg), 'NULL') ||
            ', Total harvest kg: ' || nvl(to_char(:old.total_harvest_kg), 'NULL') ||
            ', Crop production kg: ' ||
            nvl(to_char(:old.crop_total_production_kg), 'NULL');
    end if;

    if inserting or updating then
        v_new_value :=
            'Harvested kg: ' || nvl(to_char(:new.harvested_kg), 'NULL') ||
            ', Remaining kg: ' || nvl(to_char(:new.remaining_kg), 'NULL') ||
            ', Total harvest kg: ' || nvl(to_char(:new.total_harvest_kg), 'NULL') ||
            ', Crop production kg: ' ||
            nvl(to_char(:new.crop_total_production_kg), 'NULL');
    end if;

    insert into audit_log (
        user_id, action_type, table_name,
        record_id, old_value, new_value, performed_by
    )
    values (
        v_user_id, v_action, 'PRODUCTION_RECORDS',
        to_char(v_record_id), v_old_value,
        v_new_value, v_performed_by
    );

end;
/

show errors;


prompt === TRIGGER 6: USER ACCOUNT AUDIT ===

create or replace trigger trg_user_audit
after insert or update or delete on users
for each row

declare
    v_user_id number;
    v_action varchar2(50);
    v_record_id number;
    v_old_value varchar2(4000);
    v_new_value varchar2(4000);
    v_performed_by varchar2(100);
begin

    -- Do not query USERS from its own row-level trigger.

    v_user_id := null;
    v_performed_by := sys_context('USERENV', 'SESSION_USER');

    if inserting then
        v_action := 'INSERT';
        v_record_id := :new.user_id;

    elsif updating then
        v_action := 'UPDATE';
        v_record_id := :new.user_id;

    else
        v_action := 'DELETE';
        v_record_id := :old.user_id;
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
        user_id, action_type, table_name,
        record_id, old_value, new_value, performed_by
    )
    values (
        v_user_id, v_action, 'USERS',
        to_char(v_record_id), v_old_value,
        v_new_value, v_performed_by
    );

end;
/

show errors;


prompt === TRIGGER 7: LOSS ALERT AUDIT ===

create or replace trigger trg_alert_audit
after insert or update or delete on loss_alerts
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
            v_performed_by := sys_context('USERENV', 'SESSION_USER');
    end;

    if inserting then
        v_action := 'INSERT';
        v_record_id := :new.alert_id;

    elsif updating then
        v_action := 'UPDATE';
        v_record_id := :new.alert_id;

    else
        v_action := 'DELETE';
        v_record_id := :old.alert_id;
    end if;

    if updating or deleting then
        v_old_value :=
            'Status: ' || :old.alert_status ||
            ', Message: ' || :old.alert_message;
    end if;

    if inserting or updating then
        v_new_value :=
            'Status: ' || :new.alert_status ||
            ', Message: ' || :new.alert_message;
    end if;

    insert into audit_log (
        user_id, action_type, table_name,
        record_id, old_value, new_value, performed_by
    )
    values (
        v_user_id, v_action, 'LOSS_ALERTS',
        to_char(v_record_id), v_old_value,
        v_new_value, v_performed_by
    );

end;
/

show errors;


prompt === ALL TRIGGERS VERIFICATION ===

column trigger_name format a30;
column table_name format a25;
column status format a10;

select trigger_name, table_name, status
from user_triggers
order by trigger_name;

prompt === TRIGGER VALIDITY VERIFICATION ===

select object_name, status
from user_objects
where object_type = 'TRIGGER'
order by object_name;

prompt === TRIGGER COMPILATION ERRORS ===

select name, type, line, position, text
from user_errors
where type = 'TRIGGER'
order by name, sequence;

prompt === TOTAL ENABLED TRIGGERS ===

select count(*) as enabled_triggers
from user_triggers
where status = 'ENABLED';

prompt === AUDIT TRIGGERS CREATED ===

set define on;


prompt === POPULATING EXISTING HIGH-LOSS ALERTS ===

merge into loss_alerts a
using (
    select loss_id, loss_percentage
    from post_harvest_losses
    where loss_percentage >= 20
) l
on (a.loss_id = l.loss_id)
when not matched then
    insert (
        loss_id,
        alert_message,
        alert_status
    )
    values (
        l.loss_id,
        'High post-harvest loss detected: ' ||
        l.loss_percentage || '%',
        'Pending'
    );

prompt === LOSS ALERT VERIFICATION ===

select count(*) as total_alerts
from loss_alerts;

select alert_status, count(*) as total_records
from loss_alerts
group by alert_status;

prompt === AUTOMATIC AUDIT VERIFICATION ===

select table_name, action_type, count(*) as total_actions
from audit_log
group by table_name, action_type
order by table_name, action_type;

prompt === HIGH-LOSS ALERT COVERAGE ===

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

prompt === INITIAL LOSS ALERT POPULATION COMPLETE ===


commit;


set serveroutput on;

prompt === TEST 1: NEGATIVE PRODUCTION ===

declare
    v_id number;
begin
    select min(production_id) into v_id
    from production_records;

    savepoint test_1;

    begin
        update production_records
        set harvested_kg = -100
        where production_id = v_id;

        dbms_output.put_line('FAIL: Negative production accepted');
    exception
        when others then
            if sqlcode <> -20501 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback to test_1;
end;
/

prompt === TEST 2: INCONSISTENT HARVEST TOTAL ===

declare
    v_id number;
begin
    select min(production_id) into v_id
    from production_records;

    savepoint test_2;

    begin
        update production_records
        set harvested_kg = 100,
            remaining_kg = 50,
            total_harvest_kg = 500
        where production_id = v_id;

        dbms_output.put_line('FAIL: Inconsistent harvest accepted');
    exception
        when others then
            if sqlcode <> -20502 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback to test_2;
end;
/

prompt === TEST 3: EXCESSIVE PRODUCTION USAGE ===

declare
    v_id number;
    v_quantity number;
begin
    select min(production_id) into v_id
    from production_records
    where crop_total_production_kg > 0;

    select crop_total_production_kg into v_quantity
    from production_records
    where production_id = v_id;

    savepoint test_3;

    begin
        update production_usage
        set sold_kg = v_quantity + 100
        where production_id = v_id;

        dbms_output.put_line('FAIL: Excessive usage accepted');
    exception
        when others then
            if sqlcode <> -20504 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback to test_3;
end;
/

prompt === TEST 4: NEGATIVE POST-HARVEST LOSS ===

declare
    v_id number;
begin
    select min(loss_id) into v_id
    from post_harvest_losses;

    savepoint test_4;

    begin
        update post_harvest_losses
        set storage_loss_kg = -50
        where loss_id = v_id;

        dbms_output.put_line('FAIL: Negative loss accepted');
    exception
        when others then
            if sqlcode <> -20506 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback to test_4;
end;
/

prompt === TEST 5: EXCESSIVE POST-HARVEST LOSS ===

declare
    v_id number;
    v_quantity number;
begin
    select min(p.production_id) into v_id
    from production_records p
    join post_harvest_losses l
    on p.production_id = l.production_id
    where p.crop_total_production_kg > 0;

    select crop_total_production_kg into v_quantity
    from production_records
    where production_id = v_id;

    savepoint test_5;

    begin
        update post_harvest_losses
        set storage_loss_kg = v_quantity + 100
        where production_id = v_id;

        dbms_output.put_line('FAIL: Excessive loss accepted');
    exception
        when others then
            if sqlcode <> -20507 then
                raise;
            end if;
            dbms_output.put_line('PASS: ' || sqlerrm);
    end;

    rollback to test_5;
end;
/

prompt === AUTOMATIC VALIDATION TESTS COMPLETE ===


set serveroutput on;

prompt === TEST 6: AUTOMATIC HIGH-LOSS ALERT ===

declare
    v_loss_id number;
    v_quantity number;
    v_percentage number;
    v_alerts number;
    v_status varchar2(20);
begin
    select min(l.loss_id)
    into v_loss_id
    from post_harvest_losses l
    join production_records p
        on l.production_id = p.production_id
    where p.crop_total_production_kg > 0
    and l.loss_percentage = 0
    and not exists (
        select 1 from loss_alerts a
        where a.loss_id = l.loss_id
    );

    select p.crop_total_production_kg
    into v_quantity
    from production_records p
    join post_harvest_losses l
        on p.production_id = l.production_id
    where l.loss_id = v_loss_id;

    security_pkg.login('officer01', 'Officer123');

    savepoint before_alert_test;

    update post_harvest_losses
    set transport_loss_kg = 0,
        storage_loss_kg = v_quantity * 0.30,
        processing_loss_kg = 0,
        packaging_loss_kg = 0,
        sales_loss_kg = 0
    where loss_id = v_loss_id;

    select loss_percentage into v_percentage
    from post_harvest_losses
    where loss_id = v_loss_id;

    dbms_output.put_line(
        'Calculated loss percentage: ' || v_percentage || '%'
    );

    select count(*) into v_alerts
    from loss_alerts
    where loss_id = v_loss_id
    and alert_status = 'Pending';

    if v_alerts = 1 and v_percentage = 30 then
        dbms_output.put_line('PASS: High-loss alert created automatically');
    else
        raise_application_error(-20999, 'Alert generation failed');
    end if;

    update post_harvest_losses
    set storage_loss_kg = v_quantity * 0.05
    where loss_id = v_loss_id;

    select alert_status into v_status
    from loss_alerts
    where loss_id = v_loss_id;

    if v_status = 'Resolved' then
        dbms_output.put_line('PASS: Alert resolved automatically');
    else
        raise_application_error(-20999, 'Alert resolution failed');
    end if;

    rollback to before_alert_test;

    dbms_output.put_line('Original loss data restored');

    security_pkg.logout;
exception
    when others then
        rollback;
        security_pkg.logout;
        raise;
end;
/

prompt === TEST 7: AUTOMATIC PRODUCTION AUDIT ===

declare
    v_id number;
    v_before number;
    v_after number;
begin
    select min(production_id) into v_id
    from production_records;

    security_pkg.login('officer01', 'Officer123');

    savepoint before_audit_test;

    select count(*) into v_before
    from audit_log;

    business_rules_pkg.update_harvest(v_id, 100, 50);

    select count(*) into v_after
    from audit_log;

    if v_after = v_before + 1 then
        dbms_output.put_line('PASS: Audit record generated automatically');
    else
        raise_application_error(-20999, 'Audit generation failed');
    end if;

    for r in (
        select action_type, table_name,
               performed_by, action_date,
               dbms_lob.substr(old_value, 300, 1) as old_data,
               dbms_lob.substr(new_value, 300, 1) as new_data
        from audit_log
        where audit_id = (select max(audit_id) from audit_log)
    ) loop
        dbms_output.put_line('Action: ' || r.action_type);
        dbms_output.put_line('Table: ' || r.table_name);
        dbms_output.put_line('Performed by: ' || r.performed_by);
        dbms_output.put_line('Date: ' || to_char(
            r.action_date, 'YYYY-MM-DD HH24:MI:SS'));
        dbms_output.put_line('Old values: ' || r.old_data);
        dbms_output.put_line('New values: ' || r.new_data);
    end loop;

    rollback to before_audit_test;

    dbms_output.put_line('Original production data restored');

    security_pkg.logout;
exception
    when others then
        rollback;
        security_pkg.logout;
        raise;
end;
/

prompt === FINAL BASELINE VERIFICATION ===

select count(*) as total_production_records
from production_records;

select count(*) as total_alerts
from loss_alerts;

select count(*) as total_audit_records
from audit_log;

select alert_status, count(*) as total_records
from loss_alerts
group by alert_status;

prompt === AUTOMATIC ALERT AND AUDIT TESTING COMPLETE ===
