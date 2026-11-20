-- phase 6: security package, run as vaxgap
-- the login checks the password hash and the active flag, and require_role is called by every action

create or replace package security_pkg as
-- error codes of the security checks
c_err_not_logged_in constant pls_integer := -20301;
c_err_bad_login constant pls_integer := -20302;
c_err_inactive constant pls_integer := -20303;
c_err_forbidden constant pls_integer := -20304;

-- log in with a username and a password
procedure login (p_username varchar2, p_password varchar2);
-- log out
procedure logout;
-- who is logged in now
function current_user_id return number;
function current_username return varchar2;
function current_role return varchar2;
-- stop with an error unless the person is logged in, active, and has one of the roles, for example 'NURSE,ADMIN'
procedure require_role (p_roles varchar2);
end security_pkg;
/

create or replace package body security_pkg as

-- the person logged in, kept only in the memory of this session
v_user_id number;
v_username varchar2(30);
v_role varchar2(10);

-- private: stop with a code and a text
procedure raise_error (p_code pls_integer, p_text varchar2) is
begin
raise_application_error(p_code, p_text);
end raise_error;

procedure logout is
begin
v_user_id := null;
v_username := null;
v_role := null;
end logout;

procedure login (p_username varchar2, p_password varchar2) is
v_id number;
v_hash varchar2(64);
v_typed_hash varchar2(64);
v_user_role varchar2(10);
v_active char(1);
begin
-- nobody stays logged in while a new login is tried
logout;
begin
select user_id, password_hash, role, is_active
into v_id, v_hash, v_user_role, v_active
from app_users
where username = p_username;
exception
when no_data_found then
-- the same message for a wrong name and a wrong password
raise_error(c_err_bad_login, 'wrong username or password');
end;
-- the hash of the password that was typed, standard_hash works only inside a select
select lower(rawtohex(standard_hash(p_password, 'SHA256'))) into v_typed_hash from dual;
if v_hash <> v_typed_hash then
raise_error(c_err_bad_login, 'wrong username or password');
end if;
if v_active = 'N' then
raise_error(c_err_inactive, 'this account is inactive');
end if;
v_user_id := v_id;
v_username := p_username;
v_role := v_user_role;
end login;

function current_user_id return number is
begin
return v_user_id;
end current_user_id;

function current_username return varchar2 is
begin
return v_username;
end current_username;

function current_role return varchar2 is
begin
return v_role;
end current_role;

procedure require_role (p_roles varchar2) is
v_active char(1);
begin
if v_user_id is null then
raise_error(c_err_not_logged_in, 'please log in first');
end if;
-- the role and the active flag are read again, so a change counts at once
begin
select role, is_active into v_role, v_active
from app_users
where user_id = v_user_id;
exception
when no_data_found then
logout;
raise_error(c_err_not_logged_in, 'please log in first');
end;
if v_active = 'N' then
logout;
raise_error(c_err_inactive, 'this account is inactive');
end if;
if instr(',' || p_roles || ',', ',' || v_role || ',') = 0 then
raise_error(c_err_forbidden, 'the role ' || v_role || ' cannot do this, allowed: ' || p_roles);
end if;
end require_role;

end security_pkg;
/
show errors
