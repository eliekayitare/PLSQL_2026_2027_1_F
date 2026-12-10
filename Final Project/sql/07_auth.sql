-- 07_auth.sql
-- run as owner. pkg_auth handles who can log in and what they are allowed to do:
-- password hashing, login, the active and role checks the other packages rely on,
-- self registration of residents, and the admin-only user management actions.
create or replace package pkg_auth as
  function hash_password(p_email varchar2, p_password varchar2) return varchar2;
  function login(p_email varchar2, p_password varchar2) return number;
  procedure check_active(p_user_id number);
  function get_role(p_user_id number) return varchar2;
  function get_name(p_user_id number) return varchar2;
  procedure check_role(p_user_id number, p_role1 varchar2, p_role2 varchar2 default null);
  procedure register_resident(p_full_name varchar2, p_email varchar2, p_password varchar2);
  procedure set_user_active(p_admin_id number, p_user_id number, p_active varchar2);
  procedure set_user_role(p_admin_id number, p_user_id number, p_role_name varchar2);
end pkg_auth;
/

create or replace package body pkg_auth as

  -- hashes the password mixed with the email, so the stored value is never the raw
  -- password and two users with the same password still get different hashes.
  function hash_password(p_email varchar2, p_password varchar2) return varchar2 is
    v_hash varchar2(64);
  begin
    select rawtohex(standard_hash(p_password || lower(p_email), 'SHA256'))
    into v_hash
    from dual;
    return v_hash;
  end hash_password;

  -- checks the email and password, then refuses inactive accounts. returns the user id.
  function login(p_email varchar2, p_password varchar2) return number is
    v_user_id number;
    v_active  char(1);
  begin
    begin
      select user_id, is_active
      into v_user_id, v_active
      from app_user
      where lower(email) = lower(p_email)
        and password_hash = hash_password(p_email, p_password);
    exception
      when no_data_found then
        pkg_err.raise_error(-20003, 'Wrong email or password.');
    end;
    if v_active = 'N' then
      pkg_err.raise_error(-20001, 'Your account is inactive. You cannot do any action.');
    end if;
    return v_user_id;
  end login;

  procedure check_active(p_user_id number) is
    v_active char(1);
  begin
    begin
      select is_active into v_active from app_user where user_id = p_user_id;
    exception
      when no_data_found then
        pkg_err.raise_error(-20018, 'User not found.');
    end;
    if v_active = 'N' then
      pkg_err.raise_error(-20001, 'Your account is inactive. You cannot do any action.');
    end if;
  end check_active;

  function get_role(p_user_id number) return varchar2 is
    v_role varchar2(20);
  begin
    select r.role_name
    into v_role
    from app_user u
    join app_role r on u.role_id = r.role_id
    where u.user_id = p_user_id;
    return v_role;
  exception
    when no_data_found then
      pkg_err.raise_error(-20018, 'User not found.');
  end get_role;

  function get_name(p_user_id number) return varchar2 is
    v_name varchar2(100);
  begin
    select full_name into v_name from app_user where user_id = p_user_id;
    return v_name;
  exception
    when no_data_found then
      pkg_err.raise_error(-20018, 'User not found.');
  end get_name;

  -- the gate the action packages call first: confirms the user is active and has one
  -- of the allowed roles, otherwise raises "not allowed". this is where roles are enforced.
  procedure check_role(p_user_id number, p_role1 varchar2, p_role2 varchar2 default null) is
    v_role varchar2(20);
  begin
    check_active(p_user_id);
    v_role := get_role(p_user_id);
    if v_role = p_role1 or (p_role2 is not null and v_role = p_role2) then
      return;
    end if;
    if p_role2 is null then
      pkg_err.raise_error(-20002,
        'You are not allowed to do this action. Allowed roles: ' || p_role1 || '.');
    else
      pkg_err.raise_error(-20002,
        'You are not allowed to do this action. Allowed roles: ' || p_role1 || ', ' || p_role2 || '.');
    end if;
  end check_role;

  -- lets a new person sign up from the login page; always as a resident.
  procedure register_resident(p_full_name varchar2, p_email varchar2, p_password varchar2) is
    v_role_id number;
  begin
    select role_id into v_role_id from app_role where role_name = 'RESIDENT';
    insert into app_user (full_name, email, password_hash, role_id, is_active)
    values (p_full_name, p_email, hash_password(p_email, p_password), v_role_id, 'Y');
  exception
    when dup_val_on_index then
      pkg_err.raise_error(-20004, 'This email is already registered.');
  end register_resident;

  -- admin-only: activate or deactivate an account. set_user tells the audit trigger who did it.
  procedure set_user_active(p_admin_id number, p_user_id number, p_active varchar2) is
  begin
    check_role(p_admin_id, 'ADMIN');
    pkg_ctx.set_user(p_admin_id);
    update app_user set is_active = p_active where user_id = p_user_id;
    if sql%rowcount = 0 then
      pkg_err.raise_error(-20018, 'User not found.');
    end if;
  end set_user_active;

  procedure set_user_role(p_admin_id number, p_user_id number, p_role_name varchar2) is
    v_role_id number;
  begin
    check_role(p_admin_id, 'ADMIN');
    pkg_ctx.set_user(p_admin_id);
    begin
      select role_id into v_role_id from app_role where role_name = p_role_name;
    exception
      when no_data_found then
        pkg_err.raise_error(-20017, 'Role not found.');
    end;
    update app_user set role_id = v_role_id where user_id = p_user_id;
    if sql%rowcount = 0 then
      pkg_err.raise_error(-20018, 'User not found.');
    end if;
  end set_user_role;

end pkg_auth;
/


-- quick manual check that hashing works.
select pkg_auth.hash_password('a@b.com','x') from dual;