set verify off
set serveroutput on size unlimited
set linesize 200
set timing on

declare
  l_count number;
begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
  select count(*) into l_count from roles;
  if l_count < 4 then
    raise_application_error(-20002, 'roles not found - run 07_seed_reference_data.sql first');
  end if;
end;
/

create or replace package ncd_security_pkg as

  c_manage_users          constant varchar2(30) := 'MANAGE_USERS';
  c_assign_roles          constant varchar2(30) := 'ASSIGN_ROLES';
  c_manage_reference_data constant varchar2(30) := 'MANAGE_REFERENCE_DATA';
  c_read_audit            constant varchar2(30) := 'READ_AUDIT';
  c_register_patient      constant varchar2(30) := 'REGISTER_PATIENT';
  c_record_screening      constant varchar2(30) := 'RECORD_SCREENING';
  c_schedule_followup     constant varchar2(30) := 'SCHEDULE_FOLLOWUP';
  c_view_centre_patients  constant varchar2(30) := 'VIEW_CENTRE_PATIENTS';
  c_diagnose              constant varchar2(30) := 'DIAGNOSE';
  c_create_care_plan      constant varchar2(30) := 'CREATE_CARE_PLAN';
  c_approve_referral      constant varchar2(30) := 'APPROVE_REFERRAL';
  c_close_followup        constant varchar2(30) := 'CLOSE_FOLLOWUP';
  c_view_aggregates       constant varchar2(30) := 'VIEW_AGGREGATES';

  function hash_password (p_password in varchar2) return varchar2;

  procedure check_password_policy (p_password in varchar2);

  function login (p_email in varchar2, p_password in varchar2) return number;

  procedure logout;

  function current_user_id return number;
  function current_centre_id return number;

  function role_has_permission (p_role_name in varchar2, p_permission in varchar2) return boolean;

  function has_permission (p_permission in varchar2) return boolean;

  procedure require_permission (p_permission in varchar2);


  function can_view_patient (p_patient_id in number) return boolean;

  function create_user (
    p_full_name in varchar2,
    p_email     in varchar2,
    p_password  in varchar2,
    p_role_name in varchar2,
    p_centre_id in number default null
  ) return number;

  procedure set_user_active (p_user_id in number, p_active in varchar2);

  procedure assign_role (p_user_id in number, p_role_name in varchar2);
  procedure revoke_role (p_user_id in number, p_role_name in varchar2);

  procedure change_password (p_old_password in varchar2, p_new_password in varchar2);

  procedure reset_password (p_user_id in number, p_new_password in varchar2);
end ncd_security_pkg;
/

show errors

create or replace package body ncd_security_pkg as

  function sha256_hex (p_text in varchar2) return varchar2 is
    l_hash varchar2(64);
  begin
    select rawtohex(standard_hash(p_text, 'SHA256')) into l_hash from dual;
    return l_hash;
  end sha256_hex;

  function password_matches (p_stored in varchar2, p_password in varchar2) return boolean is
    l_pos number := instr(p_stored, ':');
  begin
    if l_pos = 0 then
      return false;
    end if;
    return sha256_hex(substr(p_stored, 1, l_pos - 1) || p_password) = substr(p_stored, l_pos + 1);
  end password_matches;

  procedure audit (
    p_table_name in varchar2,
    p_record_id  in varchar2,
    p_action     in varchar2,
    p_old_value  in varchar2,
    p_new_value  in varchar2
  ) is
    l_id   varchar2(64) := sys_context('userenv', 'client_identifier');
    l_user number;
  begin
    if l_id is not null then
      l_user := to_number(l_id);
    end if;
    insert into audit_log (user_id, table_name, record_id, action, old_value, new_value)
    values (l_user, p_table_name, p_record_id, p_action, p_old_value, p_new_value);
  end audit;

  function hash_password (p_password in varchar2) return varchar2 is
    l_salt varchar2(32) := rawtohex(sys_guid());
  begin
    return l_salt || ':' || sha256_hex(l_salt || p_password);
  end hash_password;

  procedure check_password_policy (p_password in varchar2) is
  begin
    if p_password is null
       or length(p_password) < 8
       or not regexp_like(p_password, '[A-Z]')
       or not regexp_like(p_password, '[a-z]')
       or not regexp_like(p_password, '[0-9]') then
      raise_application_error(-20105,
        'password must have at least 8 characters, with an upper-case letter, a lower-case letter and a digit');
    end if;
  end check_password_policy;

  function login (p_email in varchar2, p_password in varchar2) return number is
    l_user app_users%rowtype;
  begin
    begin
      select * into l_user from app_users where lower(email) = lower(trim(p_email));
    exception
      when no_data_found then
        raise_application_error(-20101, 'invalid email or password');
    end;

    if not password_matches(l_user.password_hash, p_password) then
      raise_application_error(-20101, 'invalid email or password');
    end if;

    if l_user.is_active <> 'Y' then
      raise_application_error(-20102, 'account is inactive');
    end if;

    dbms_session.set_identifier(to_char(l_user.user_id));
    return l_user.user_id;
  end login;

  procedure logout is
  begin
    dbms_session.clear_identifier;
  end logout;

  function current_user_id return number is
    l_id varchar2(64) := sys_context('userenv', 'client_identifier');
  begin
    if l_id is null then
      raise_application_error(-20103, 'not logged in');
    end if;
    return to_number(l_id);
  end current_user_id;

  function current_centre_id return number is
    l_centre number;
  begin
    select centre_id into l_centre from app_users where user_id = current_user_id;
    return l_centre;
  end current_centre_id;

  function role_has_permission (p_role_name in varchar2, p_permission in varchar2) return boolean is
  begin
    if p_role_name = 'Admin' then
      return p_permission in (c_manage_users, c_assign_roles, c_manage_reference_data, c_read_audit);
    elsif p_role_name = 'Nurse' then
      return p_permission in (c_register_patient, c_record_screening, c_schedule_followup, c_view_centre_patients);
    elsif p_role_name = 'Doctor' then
      return p_permission in (c_record_screening, c_diagnose, c_create_care_plan, c_approve_referral, c_close_followup, c_view_centre_patients);
    elsif p_role_name = 'District Health Manager' then
      return p_permission = c_view_aggregates;
    end if;
    return false;
  end role_has_permission;

  function has_permission (p_permission in varchar2) return boolean is
    l_user_id number := current_user_id;
  begin
    for r in (select ro.role_name
                from user_roles ur
                join roles ro     on ro.role_id = ur.role_id
                join app_users u  on u.user_id = ur.user_id
               where ur.user_id = l_user_id
                 and u.is_active = 'Y') loop
      if role_has_permission(r.role_name, p_permission) then
        return true;
      end if;
    end loop;
    return false;
  end has_permission;

  procedure require_permission (p_permission in varchar2) is
  begin
    if not has_permission(p_permission) then
      raise_application_error(-20104, 'permission denied: ' || p_permission);
    end if;
  end require_permission;

  function can_view_patient (p_patient_id in number) return boolean is
    l_patient_centre number;
    l_user_centre    number;
  begin
    if not has_permission(c_view_centre_patients) then
      return false;
    end if;

    select registered_centre_id into l_patient_centre from patients where patient_id = p_patient_id;
    l_user_centre := current_centre_id;
    return l_user_centre is not null and l_patient_centre = l_user_centre;
  exception
    when no_data_found then
      return false;
  end can_view_patient;

  function create_user (
    p_full_name in varchar2,
    p_email     in varchar2,
    p_password  in varchar2,
    p_role_name in varchar2,
    p_centre_id in number
  ) return number is
    l_email   varchar2(120) := lower(trim(p_email));
    l_role_id roles.role_id%type;
    l_user_id app_users.user_id%type;
    l_count   number;
  begin
    require_permission(c_manage_users);

    if trim(p_full_name) is null then
      raise_application_error(-20114, 'full name is required');
    end if;
    if l_email is null or not regexp_like(l_email, '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$') then
      raise_application_error(-20106, 'invalid email address');
    end if;
    check_password_policy(p_password);

    begin
      select role_id into l_role_id from roles where role_name = p_role_name;
    exception
      when no_data_found then
        raise_application_error(-20108, 'unknown role: ' || p_role_name);
    end;

    select count(*) into l_count from app_users where lower(email) = l_email;
    if l_count > 0 then
      raise_application_error(-20107, 'email already used: ' || l_email);
    end if;

    insert into app_users (full_name, email, password_hash, centre_id)
    values (trim(p_full_name), l_email, hash_password(p_password), p_centre_id)
    returning user_id into l_user_id;

    insert into user_roles (user_id, role_id) values (l_user_id, l_role_id);

    audit('APP_USERS', to_char(l_user_id), 'INSERT', null, 'email=' || l_email || '; role=' || p_role_name);
    return l_user_id;
  end create_user;

  procedure set_user_active (p_user_id in number, p_active in varchar2) is
    l_old app_users.is_active%type;
  begin
    require_permission(c_manage_users);

    if p_active not in ('Y', 'N') then
      raise_application_error(-20115, 'active flag must be Y or N');
    end if;

    begin
      select is_active into l_old from app_users where user_id = p_user_id;
    exception
      when no_data_found then
        raise_application_error(-20109, 'unknown user: ' || p_user_id);
    end;

    if p_user_id = current_user_id and p_active = 'N' then
      raise_application_error(-20110, 'an admin cannot deactivate the own account');
    end if;

    update app_users set is_active = p_active where user_id = p_user_id;
    audit('APP_USERS', to_char(p_user_id), 'UPDATE', 'is_active=' || l_old, 'is_active=' || p_active);
  end set_user_active;

  procedure assign_role (p_user_id in number, p_role_name in varchar2) is
    l_role_id roles.role_id%type;
    l_count   number;
  begin
    require_permission(c_assign_roles);

    begin
      select role_id into l_role_id from roles where role_name = p_role_name;
    exception
      when no_data_found then
        raise_application_error(-20108, 'unknown role: ' || p_role_name);
    end;

    select count(*) into l_count from app_users where user_id = p_user_id;
    if l_count = 0 then
      raise_application_error(-20109, 'unknown user: ' || p_user_id);
    end if;

    select count(*) into l_count from user_roles where user_id = p_user_id and role_id = l_role_id;
    if l_count > 0 then
      raise_application_error(-20112, 'user ' || p_user_id || ' already has the role ' || p_role_name);
    end if;

    insert into user_roles (user_id, role_id) values (p_user_id, l_role_id);
    audit('USER_ROLES', p_user_id || '/' || l_role_id, 'INSERT', null,
          'user ' || p_user_id || ' gets ' || p_role_name);
  end assign_role;

  procedure revoke_role (p_user_id in number, p_role_name in varchar2) is
    l_role_id roles.role_id%type;
  begin
    require_permission(c_assign_roles);

    begin
      select role_id into l_role_id from roles where role_name = p_role_name;
    exception
      when no_data_found then
        raise_application_error(-20108, 'unknown role: ' || p_role_name);
    end;

    delete from user_roles where user_id = p_user_id and role_id = l_role_id;
    if sql%rowcount = 0 then
      raise_application_error(-20113, 'user ' || p_user_id || ' does not have the role ' || p_role_name);
    end if;

    audit('USER_ROLES', p_user_id || '/' || l_role_id, 'DELETE',
          'user ' || p_user_id || ' had ' || p_role_name, null);
  end revoke_role;

  procedure change_password (p_old_password in varchar2, p_new_password in varchar2) is
    l_user_id number := current_user_id;
    l_hash    app_users.password_hash%type;
  begin
    select password_hash into l_hash from app_users where user_id = l_user_id;
    if not password_matches(l_hash, p_old_password) then
      raise_application_error(-20111, 'the old password is wrong');
    end if;

    check_password_policy(p_new_password);
    update app_users set password_hash = hash_password(p_new_password) where user_id = l_user_id;
    audit('APP_USERS', to_char(l_user_id), 'UPDATE', null, 'password changed');
  end change_password;

  procedure reset_password (p_user_id in number, p_new_password in varchar2) is
  begin
    require_permission(c_manage_users);
    check_password_policy(p_new_password);

    update app_users set password_hash = hash_password(p_new_password) where user_id = p_user_id;
    if sql%rowcount = 0 then
      raise_application_error(-20109, 'unknown user: ' || p_user_id);
    end if;

    audit('APP_USERS', to_char(p_user_id), 'UPDATE', null, 'password reset by an admin');
  end reset_password;

end ncd_security_pkg;
/

show errors

column object_name format a20
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name = 'NCD_SECURITY_PKG'
 order by object_type;

declare
  l_updated number;
begin
  update app_users
     set password_hash = ncd_security_pkg.hash_password('Ncd@2026')
   where email like '%@ncdcare.test'
     and password_hash not like '%:%';
  l_updated := sql%rowcount;
  commit;
  dbms_output.put_line(l_updated || ' test user password(s) moved to the salted format');
end;
/

declare
  l_perms sys.odcivarchar2list := sys.odcivarchar2list(
    ncd_security_pkg.c_manage_users, ncd_security_pkg.c_assign_roles, ncd_security_pkg.c_manage_reference_data,
    ncd_security_pkg.c_read_audit, ncd_security_pkg.c_register_patient, ncd_security_pkg.c_record_screening,
    ncd_security_pkg.c_schedule_followup, ncd_security_pkg.c_view_centre_patients, ncd_security_pkg.c_diagnose,
    ncd_security_pkg.c_create_care_plan, ncd_security_pkg.c_approve_referral, ncd_security_pkg.c_close_followup,
    ncd_security_pkg.c_view_aggregates);
  l_line varchar2(1000);
begin
  for r in (select role_name from roles order by role_id) loop
    l_line := null;
    for i in 1 .. l_perms.count loop
      if ncd_security_pkg.role_has_permission(r.role_name, l_perms(i)) then
        l_line := l_line || lower(l_perms(i)) || ', ';
      end if;
    end loop;
    dbms_output.put_line(rpad(r.role_name, 24) || rtrim(l_line, ', '));
  end loop;
end;
/

declare
  c_tmp_email constant varchar2(60) := 'tmp.user@ncdcare.test';
  c_demo      constant varchar2(20) := 'Ncd@2026';
  l_pass      number := 0;
  l_fail      number := 0;
  l_user      number;
  l_tmp       number;
  l_patient   number;
  l_centre    number;
  l_ok        boolean;

  procedure report (p_name in varchar2, p_ok in boolean) is
  begin
    if p_ok then
      l_pass := l_pass + 1;
      dbms_output.put_line('PASS  ' || p_name);
    else
      l_fail := l_fail + 1;
      dbms_output.put_line('FAIL  ' || p_name);
    end if;
  end report;

  procedure cleanup is
  begin
    delete from user_roles where user_id in (select user_id from app_users where email = c_tmp_email);
    delete from app_users where email = c_tmp_email;
    delete from patients where full_name = 'Security Test Patient';
    commit;
  end cleanup;

  procedure login_as (p_email in varchar2) is
    l_dummy number;
  begin
    ncd_security_pkg.logout;
    l_dummy := ncd_security_pkg.login(p_email, c_demo);
  end login_as;

  procedure expect_login_error (p_name in varchar2, p_email in varchar2, p_password in varchar2, p_code in number) is
    l_dummy number;
    l_hit   boolean := false;
  begin
    ncd_security_pkg.logout;
    begin
      l_dummy := ncd_security_pkg.login(p_email, p_password);
    exception
      when others then
        l_hit := (sqlcode = p_code);
    end;
    report(p_name, l_hit);
  end expect_login_error;
begin
  cleanup;
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';

  ncd_security_pkg.logout;
  l_user := ncd_security_pkg.login('admin@ncdcare.test', c_demo);
  report('admin logs in with the right password', l_user is not null);
  expect_login_error('wrong password is refused (-20101)', 'admin@ncdcare.test', 'Wrong#Pass1', -20101);
  expect_login_error('unknown email is refused with the same message (-20101)', 'nobody@ncdcare.test', c_demo, -20101);

  login_as('admin@ncdcare.test');
  report('admin may manage users', ncd_security_pkg.has_permission(ncd_security_pkg.c_manage_users));
  report('admin may read the audit history', ncd_security_pkg.has_permission(ncd_security_pkg.c_read_audit));
  report('admin may not register patients', not ncd_security_pkg.has_permission(ncd_security_pkg.c_register_patient));

  l_ok := false;
  begin
    l_tmp := ncd_security_pkg.create_user('Weak User', c_tmp_email, 'abc', 'Nurse', l_centre);
  exception
    when others then
      l_ok := (sqlcode = -20105);
  end;
  report('a weak password is refused (-20105)', l_ok);

  l_tmp := ncd_security_pkg.create_user('Temporary User', c_tmp_email, 'Strong#Pass1', 'Nurse', l_centre);
  report('admin creates a user with a strong password', l_tmp is not null);

  l_ok := false;
  begin
    ncd_security_pkg.set_user_active(ncd_security_pkg.current_user_id, 'N');
  exception
    when others then
      l_ok := (sqlcode = -20110);
  end;
  report('an admin cannot deactivate the own account (-20110)', l_ok);

  ncd_security_pkg.set_user_active(l_tmp, 'N');
  expect_login_error('a deactivated user cannot log in (-20102)', c_tmp_email, 'Strong#Pass1', -20102);

  login_as('nurse@ncdcare.test');
  report('nurse may register patients', ncd_security_pkg.has_permission(ncd_security_pkg.c_register_patient));
  report('nurse may record screenings', ncd_security_pkg.has_permission(ncd_security_pkg.c_record_screening));
  report('nurse may not diagnose', not ncd_security_pkg.has_permission(ncd_security_pkg.c_diagnose));
  l_ok := false;
  begin
    l_tmp := ncd_security_pkg.create_user('Not Allowed', 'not.allowed@ncdcare.test', 'Strong#Pass1', 'Nurse', l_centre);
  exception
    when others then
      l_ok := (sqlcode = -20104);
  end;
  report('nurse cannot create users (-20104)', l_ok);

  login_as('doctor@ncdcare.test');
  report('doctor may diagnose', ncd_security_pkg.has_permission(ncd_security_pkg.c_diagnose));
  report('doctor may approve referrals', ncd_security_pkg.has_permission(ncd_security_pkg.c_approve_referral));
  report('doctor may not register patients', not ncd_security_pkg.has_permission(ncd_security_pkg.c_register_patient));
  report('doctor may not manage users', not ncd_security_pkg.has_permission(ncd_security_pkg.c_manage_users));

  login_as('manager@ncdcare.test');
  report('district manager may view aggregated reports', ncd_security_pkg.has_permission(ncd_security_pkg.c_view_aggregates));
  report('district manager may not see individual patients', not ncd_security_pkg.has_permission(ncd_security_pkg.c_view_centre_patients));
  report('district manager may not diagnose', not ncd_security_pkg.has_permission(ncd_security_pkg.c_diagnose));

  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Security Test Patient', 'F', date '1980-01-01',
          (select district_id from districts where district_name = 'Gasabo'), l_centre)
  returning patient_id into l_patient;

  login_as('nurse@ncdcare.test');
  report('nurse sees a patient of the own centre', ncd_security_pkg.can_view_patient(l_patient));
  login_as('doctor@ncdcare.test');
  report('doctor sees a patient of the own centre', ncd_security_pkg.can_view_patient(l_patient));
  login_as('doctor2@ncdcare.test');
  report('doctor of another centre cannot see the patient', not ncd_security_pkg.can_view_patient(l_patient));
  login_as('manager@ncdcare.test');
  report('district manager cannot see the patient', not ncd_security_pkg.can_view_patient(l_patient));
  login_as('admin@ncdcare.test');
  report('admin cannot see the patient', not ncd_security_pkg.can_view_patient(l_patient));

  login_as('nurse@ncdcare.test');
  l_ok := false;
  begin
    ncd_security_pkg.change_password('Wrong#Pass1', 'Better#Pass2');
  exception
    when others then
      l_ok := (sqlcode = -20111);
  end;
  report('changing a password with a wrong old password is refused (-20111)', l_ok);

  ncd_security_pkg.change_password(c_demo, 'Better#Pass2');
  expect_login_error('the old password stops working after a change (-20101)', 'nurse@ncdcare.test', c_demo, -20101);
  ncd_security_pkg.logout;
  l_user := ncd_security_pkg.login('nurse@ncdcare.test', 'Better#Pass2');
  report('the new password works', l_user is not null);
  ncd_security_pkg.change_password('Better#Pass2', c_demo);

  ncd_security_pkg.logout;
  l_ok := false;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_register_patient);
  exception
    when others then
      l_ok := (sqlcode = -20103);
  end;
  report('nobody logged in: any action is refused (-20103)', l_ok);

  cleanup;
  dbms_output.put_line('----');
  dbms_output.put_line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback;
    cleanup;
    ncd_security_pkg.logout;
    raise;
end;
/

column table_name format a14
column action     format a8
column new_value  format a60
select log_id, user_id, table_name, record_id, action, new_value
  from audit_log
 order by log_id;
