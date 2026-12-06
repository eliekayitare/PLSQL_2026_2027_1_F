-- 07_security_package.sql

-- check_access(username, permission) asks three questions:
--   1. does the user exist?                   no -> ora-20001
--   2. is the account active?                 no -> ora-20002
--   3. does the user's role have permission?  no -> ora-20003
-- if all three are ok, it remembers the user for the audit history.

create or replace package pkg_security as
   
    e_user_not_found exception;
    e_user_inactive  exception;
    e_no_permission  exception;
    pragma exception_init(e_user_not_found, -20001);
    pragma exception_init(e_user_inactive,  -20002);
    pragma exception_init(e_no_permission,  -20003);

    procedure check_access(p_username in varchar2, p_permission in varchar2);
    function current_user_name return varchar2;
end pkg_security;
/

create or replace package body pkg_security as

   
    g_current_user varchar2(100);

    procedure check_access(p_username in varchar2, p_permission in varchar2) is
        v_user_id number;
        v_active  char(1);
        v_count   number;
    begin
        -- 1. does the user exist?
        begin
            select user_id, is_active
            into v_user_id, v_active
            from app_users
            where username = p_username;
        exception
            when no_data_found then
                raise_application_error(-20001,
                    'user "' || p_username || '" does not exist.');
        end;

        -- 2. is the account active?
        if v_active <> 'Y' then
            raise_application_error(-20002,
                'user "' || p_username || '" is inactive and cannot do any action.');
        end if;

        -- 3. does the role of this user have the permission?
        select count(*)
        into v_count
        from user_roles ur
        join role_permissions rp on rp.role_id = ur.role_id
        where ur.user_id = v_user_id
          and rp.permission_code = p_permission;

        if v_count = 0 then
            raise_application_error(-20003,
                'user "' || p_username || '" is not allowed to do "' || p_permission || '".');
        end if;

        -- all good: remember who is working
        g_current_user := p_username;
    end check_access;

    -- the application user, or the database user if nobody was checked
    function current_user_name return varchar2 is
    begin
        return nvl(g_current_user, user);
    end current_user_name;

end pkg_security;
/

-- ---------------------------------------------------------------
-- tests: each one prints ok or the error message
-- ---------------------------------------------------------------
set serveroutput on

begin
    pkg_security.check_access('admin_laure', 'manage_users');
    dbms_output.put_line('test 1 ok: admin_laure may manage users');
exception
    when others then dbms_output.put_line('test 1 error: ' || sqlerrm);
end;
/

begin
    pkg_security.check_access('analyst_grace', 'run_forecast');
    dbms_output.put_line('test 2 ok: analyst_grace may run forecasts');
exception
    when others then dbms_output.put_line('test 2 error: ' || sqlerrm);
end;
/

begin
    pkg_security.check_access('manager_david', 'manage_users');
    dbms_output.put_line('test 3 ok: manager_david may manage users');
exception
    when others then dbms_output.put_line('test 3 error: ' || sqlerrm);
end;
/

begin
    pkg_security.check_access('old_analyst', 'view_sales_reports');
    dbms_output.put_line('test 4 ok: old_analyst may view sales reports');
exception
    when others then dbms_output.put_line('test 4 error: ' || sqlerrm);
end;
/

begin
    pkg_security.check_access('nobody', 'view_sales_reports');
    dbms_output.put_line('test 5 ok: nobody may view sales reports');
exception
    when others then dbms_output.put_line('test 5 error: ' || sqlerrm);
end;
/