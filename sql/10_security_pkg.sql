-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Implement role-based access control

set serveroutput on;
set define off;

prompt === CREATING SECURITY PACKAGE SPECIFICATION ===

create or replace package security_pkg as

    procedure login(
        p_username varchar2,
        p_password varchar2
    );

    procedure logout;

    function current_user_id return number;

    function current_role return varchar2;

    procedure require_access(
        p_action varchar2
    );

end security_pkg;
/

show errors;

prompt === CREATING SECURITY PACKAGE BODY ===

create or replace package body security_pkg as

    -- Private session variable

    g_user_id number;

    -- Authenticate an application user

    procedure login(
        p_username varchar2,
        p_password varchar2
    ) is
        v_status users.status%type;
        v_hash users.password_hash%type;
        v_entered_hash varchar2(255);
    begin
        g_user_id := null;

        select user_id, status, password_hash
        into g_user_id, v_status, v_hash
        from users
        where username = p_username;

        select rawtohex(standard_hash(p_password, 'SHA256'))
        into v_entered_hash
        from dual;

        if p_password is null
           or v_entered_hash <> v_hash then
            raise_application_error(-20301, 'Invalid login credentials');
        end if;

        if v_status <> 'Active' then
            raise_application_error(-20302, 'User account is inactive');
        end if;

        dbms_output.put_line('Login successful: ' || p_username);

    exception
        when no_data_found then
            g_user_id := null;
            raise_application_error(-20301, 'Invalid login credentials');

        when others then
            g_user_id := null;
            raise;
    end login;


    -- End the application session

    procedure logout is
    begin
        g_user_id := null;
        dbms_output.put_line('Logout successful');
    end logout;


    -- Verify current authenticated user

    function current_user_id return number is
        v_status users.status%type;
    begin
        if g_user_id is null then
            raise_application_error(-20303, 'Login required');
        end if;

        select status into v_status
        from users
        where user_id = g_user_id;

        if v_status <> 'Active' then
            g_user_id := null;
            raise_application_error(-20302, 'User account is inactive');
        end if;

        return g_user_id;

    exception
        when no_data_found then
            g_user_id := null;
            raise_application_error(-20303, 'Login required');
    end current_user_id;


    -- Retrieve the authenticated user's role

    function current_role return varchar2 is
        v_role roles.role_name%type;
        v_user_id number;
    begin
        v_user_id := current_user_id;

        select r.role_name
        into v_role
        from users u
        join roles r on u.role_id = r.role_id
        where u.user_id = v_user_id;

        return v_role;
    end current_role;


    -- Enforce role-based permissions

    procedure require_access(
        p_action varchar2
    ) is
        v_role varchar2(50);
        v_action varchar2(100);
    begin
        v_role := current_role;
        v_action := upper(trim(p_action));

        if v_action in (
            'VIEW_REPORTS',
            'VIEW_PRODUCTION',
            'VIEW_PREDICTIONS'
        ) and v_role in ('Farmer', 'Officer', 'Admin') then
            return;

        elsif v_action in (
            'REVIEW_ALERTS',
            'UPDATE_PRODUCTION'
        ) and v_role in ('Officer', 'Admin') then
            return;

        elsif v_action in (
            'MANAGE_USERS',
            'MANAGE_REFERENCE',
            'VIEW_AUDIT'
        ) and v_role = 'Admin' then
            return;

        else
            raise_application_error(
                -20304,
                'Access denied for role: ' || v_role
            );
        end if;
    end require_access;

end security_pkg;
/

show errors;

prompt === SECURITY PACKAGE VERIFICATION ===

column object_name format a25;
column object_type format a20;
column status format a10;

select object_name, object_type, status
from user_objects
where object_name = 'SECURITY_PKG'
order by object_type;

prompt === SECURITY PACKAGE COMPILATION COMPLETE ===

set define on;
