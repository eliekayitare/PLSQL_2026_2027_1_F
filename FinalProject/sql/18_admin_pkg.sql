-- phase 11: actions only the admin can do, run as vaxgap

create or replace package admin_pkg as
-- change a threshold, for example TARGET_COVERAGE
procedure set_threshold (p_code varchar2, p_value number);
-- create an account, a nurse needs a centre, a parent also gets a guardian record
function create_user (p_username varchar2, p_full_name varchar2, p_password varchar2, p_role varchar2, p_centre_id number default null) return number;
-- activate or deactivate an account, p_active is Y or N
procedure set_user_active (p_username varchar2, p_active char);
end admin_pkg;
/

create or replace package body admin_pkg as

c_err_not_found constant number := -20411;
c_err_bad_value constant number := -20412;
c_err_bad_user constant number := -20413;
c_err_self constant number := -20414;

procedure set_threshold (p_code varchar2, p_value number) is
v_count number;
begin
security_pkg.require_role('ADMIN');
select count(*) into v_count from thresholds where code = upper(p_code);
if v_count = 0 then
raise_application_error(c_err_not_found, 'threshold ' || p_code || ' does not exist');
end if;
if p_value is null or p_value < 0 then
raise_application_error(c_err_bad_value, 'a threshold must be a number of 0 or more');
end if;
if upper(p_code) = 'TARGET_COVERAGE' and p_value > 100 then
raise_application_error(c_err_bad_value, 'the target coverage cannot be more than 100 percent');
end if;
-- the history and the stamp are done by the triggers
update thresholds set value = p_value where code = upper(p_code);
end set_threshold;

function create_user (p_username varchar2, p_full_name varchar2, p_password varchar2, p_role varchar2, p_centre_id number default null) return number is
v_hash varchar2(64);
v_id number;
v_count number;
begin
security_pkg.require_role('ADMIN');
if p_role not in ('NURSE', 'OFFICER', 'ADMIN', 'PARENT') then
raise_application_error(c_err_bad_user, 'the role must be NURSE, OFFICER, ADMIN or PARENT');
end if;
if p_password is null or length(p_password) < 8 then
raise_application_error(c_err_bad_user, 'the password must have at least 8 characters');
end if;
if p_role = 'NURSE' then
select count(*) into v_count from health_centres where centre_id = p_centre_id;
if v_count = 0 then
raise_application_error(c_err_bad_user, 'a nurse needs an existing health centre');
end if;
end if;
select count(*) into v_count from app_users where username = p_username;
if v_count > 0 then
raise_application_error(c_err_bad_user, 'the username ' || p_username || ' is already used');
end if;
select lower(rawtohex(standard_hash(p_password, 'SHA256'))) into v_hash from dual;
insert into app_users (username, full_name, password_hash, role, centre_id)
values (p_username, p_full_name, v_hash, p_role, case when p_role = 'NURSE' then p_centre_id end)
returning user_id into v_id;
if p_role = 'PARENT' then
insert into guardians (user_id) values (v_id);
end if;
return v_id;
end create_user;

procedure set_user_active (p_username varchar2, p_active char) is
v_count number;
begin
security_pkg.require_role('ADMIN');
if p_active not in ('Y', 'N') then
raise_application_error(c_err_bad_value, 'active must be Y or N');
end if;
if p_username = security_pkg.current_username then
raise_application_error(c_err_self, 'you cannot change your own account');
end if;
update app_users set is_active = p_active where username = p_username;
if sql%rowcount = 0 then
raise_application_error(c_err_not_found, 'user ' || p_username || ' does not exist');
end if;
end set_user_active;

end admin_pkg;
/
show errors
