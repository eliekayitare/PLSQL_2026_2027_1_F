-- 10_audit_triggers.sql
-- run in the retail_proj connection with f5 (run script).
-- creates three history triggers that write into audit_log:
-- who did it (the application user), what changed, and when.
-- passwords are never written to the history.

-- history 1: users created, changed (for example deactivated) or deleted
create or replace trigger trg_audit_app_users
after insert or update or delete on app_users
for each row
declare
    v_action  varchar2(10);
    v_details varchar2(100);
    v_old     varchar2(200);
    v_new     varchar2(200);
begin
    if inserting then
        v_action := 'insert';
        v_details := 'user created';
    elsif updating then
        v_action := 'update';
        v_details := 'user changed';
    else
        v_action := 'delete';
        v_details := 'user deleted';
    end if;

    if not inserting then
        v_old := 'username=' || :old.username || ', active=' || :old.is_active;
    end if;
    if not deleting then
        v_new := 'username=' || :new.username || ', active=' || :new.is_active;
    end if;

    insert into audit_log (username, action_performed, table_affected, action_date,
                           details, key_value, old_value, new_value)
    values (pkg_security.current_user_name, v_action, 'app_users', systimestamp,
            v_details, to_char(coalesce(:new.user_id, :old.user_id)), v_old, v_new);
end;
/

-- history 2: a role is assigned to a user, changed or removed
create or replace trigger trg_audit_user_roles
after insert or update or delete on user_roles
for each row
declare
    v_action   varchar2(10);
    v_details  varchar2(100);
    v_old_role varchar2(50);
    v_new_role varchar2(50);
    v_old      varchar2(200);
    v_new      varchar2(200);
begin
    if inserting then
        v_action := 'insert';
        v_details := 'role assigned';
    elsif updating then
        v_action := 'update';
        v_details := 'role changed';
    else
        v_action := 'delete';
        v_details := 'role removed';
    end if;

    if not inserting then
        select role_name into v_old_role from app_roles where role_id = :old.role_id;
        v_old := 'role=' || v_old_role;
    end if;
    if not deleting then
        select role_name into v_new_role from app_roles where role_id = :new.role_id;
        v_new := 'role=' || v_new_role;
    end if;

    insert into audit_log (username, action_performed, table_affected, action_date,
                           details, key_value, old_value, new_value)
    values (pkg_security.current_user_name, v_action, 'user_roles', systimestamp,
            v_details, to_char(coalesce(:new.user_id, :old.user_id)), v_old, v_new);
end;
/

-- history 3: a decision on an alert (its status changes)
create or replace trigger trg_audit_alerts
after update of status on alerts
for each row
begin
    insert into audit_log (username, action_performed, table_affected, action_date,
                           details, key_value, old_value, new_value)
    values (pkg_security.current_user_name, 'update', 'alerts', systimestamp,
            'alert decision', to_char(:new.alert_id),
            'status=' || :old.status, 'status=' || :new.status);
end;
/

-- ---------------------------------------------------------------
-- tests: each one shows the last history row, then undoes the change
-- ---------------------------------------------------------------
set serveroutput on

-- test 1: admin_laure deactivates analyst_grace
begin
    pkg_security.check_access('admin_laure', 'manage_users');
    update app_users set is_active = 'N' where username = 'analyst_grace';

    for x in (select * from audit_log order by audit_id desc fetch first 1 rows only) loop
        dbms_output.put_line('test 1: ' || x.username || ' | ' || x.action_performed || ' | ' ||
                             x.table_affected || ' | ' || x.details);
        dbms_output.put_line('         old: ' || x.old_value);
        dbms_output.put_line('         new: ' || x.new_value);
    end loop;
    rollback;
end;
/

-- test 2: admin_laure changes the role of analyst_grace
begin
    pkg_security.check_access('admin_laure', 'manage_users');
    update user_roles
    set role_id = (select role_id from app_roles where role_name = 'SALES_MANAGER')
    where user_id = (select user_id from app_users where username = 'analyst_grace');

    for x in (select * from audit_log order by audit_id desc fetch first 1 rows only) loop
        dbms_output.put_line('test 2: ' || x.username || ' | ' || x.action_performed || ' | ' ||
                             x.table_affected || ' | ' || x.details);
        dbms_output.put_line('         old: ' || x.old_value);
        dbms_output.put_line('         new: ' || x.new_value);
    end loop;
    rollback;
end;
/

-- test 3: analyst_grace closes an alert
begin
    pkg_security.check_access('analyst_grace', 'view_forecasts');
    insert into alerts (alert_type, message) values ('test', 'test alert');
    update alerts set status = 'closed' where alert_type = 'test';

    for x in (select * from audit_log order by audit_id desc fetch first 1 rows only) loop
        dbms_output.put_line('test 3: ' || x.username || ' | ' || x.action_performed || ' | ' ||
                             x.table_affected || ' | ' || x.details);
        dbms_output.put_line('         old: ' || x.old_value);
        dbms_output.put_line('         new: ' || x.new_value);
    end loop;
    rollback;
end;
/

-- check: the tests were undone, so the history, alerts and users are unchanged
select (select count(*) from audit_log) as history_rows,
       (select count(*) from alerts)    as alerts,
       (select count(*) from app_users where is_active = 'Y') as active_users
from dual;