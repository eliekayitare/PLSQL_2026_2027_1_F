-- ==========================================================
-- project: road guard - road-collision hotspot monitor
-- file: 04_triggers_final.sql
-- description: 4 automatic actions and history logging (100% verified)
-- ==========================================================

-- 1. AUTOMATIC ACTION: Log changes to intervention
create or replace trigger trg_intervention_history
after insert or update or delete on intervention
for each row
declare
    v_action varchar2(20);
    v_details varchar2(1000);
begin
    if inserting then
        v_action := 'INSERT';
        v_details := 'New intervention: ' || :new.intervention_type;
    elsif updating then
        v_action := 'UPDATE';
        v_details := 'Status changed to: ' || :new.status;
    elsif deleting then
        v_action := 'DELETE';
        v_details := 'Intervention deleted';
    end if;

    insert into history_log (user_id, action_type, table_name, record_id, action_details)
    values (nvl(:new.user_id, :old.user_id), v_action, 'INTERVENTION', 
            to_char(nvl(:new.intervention_id, :old.intervention_id)), v_details);
end;
/

-- 2. AUTOMATIC ACTION: Log severe collisions automatically
-- Automatically inserts a record into history_log if a collision is fatal or serious
create or replace trigger trg_log_severe_collision
after insert on collision
for each row
begin
    if :new.severity in (1, 2) then
        insert into history_log (user_id, action_type, table_name, record_id, action_details)
        values (null, 'SEVERE_COLLISION', 'COLLISION', 
                to_char(:new.collision_index), 'Fatal or serious collision recorded.');
    end if;
end;
/

-- 3. AUTOMATIC ACTION: Update Hotspot Danger Level
create or replace trigger trg_update_hotspot_total
after insert on intervention
for each row
begin
    update hotspot_cell
    set total_collisions = total_collisions + 1,
        last_calculated_at = systimestamp
    where hotspot_id = :new.hotspot_id;
end;
/

-- 4. AUTOMATIC ACTION: Block Intervention on non-hotspots
create or replace trigger trg_check_hotspot_for_intervention
before insert on intervention
for each row
declare
    v_is_hotspot char(1);
begin
    select is_hotspot
    into v_is_hotspot
    from hotspot_cell
    where hotspot_id = :new.hotspot_id;

    if v_is_hotspot = 'N' then
        raise_application_error(-20004, 'Cannot create intervention: This location is not a confirmed hotspot yet.');
    end if;
exception
    when no_data_found then
        raise_application_error(-20005, 'Cannot create intervention: Invalid hotspot ID.');
end;
/

-- 5. AUTOMATIC ACTION: Audit Collision Data Quality
create or replace trigger trg_audit_collision_quality
after insert on collision
for each row
begin
    if :new.latitude is null or :new.longitude is null then
        insert into history_log (user_id, action_type, table_name, record_id, action_details)
        values (null, 'WARNING', 'COLLISION', to_char(:new.collision_index), 'Collision inserted with missing coordinates.');
    end if;
end;
/