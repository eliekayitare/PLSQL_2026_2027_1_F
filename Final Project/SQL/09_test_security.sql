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
  select count(*) into l_count from user_objects
   where object_name = 'NCD_SECURITY_PKG' and object_type = 'PACKAGE BODY' and status = 'VALID';
  if l_count = 0 then
    raise_application_error(-20002, 'ncd_security_pkg not found or invalid - run 08_security_package.sql first');
  end if;
end;
/

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  c_tmp  constant varchar2(60) := 'sec.test@ncdcare.test';

  l_pass      number := 0;
  l_fail      number := 0;
  l_mismatch  number := 0;
  l_nurse     number;
  l_manager   number;
  l_centre    number;
  l_district  number;
  l_tmp       number;
  l_patient   number;
  l_row       varchar2(200);
  l_cell      varchar2(20);
  l_has       boolean;
  l_should    boolean;
  l_res       varchar2(20);

  l_perms sys.odcivarchar2list := sys.odcivarchar2list(
    ncd_security_pkg.c_manage_users, ncd_security_pkg.c_assign_roles, ncd_security_pkg.c_manage_reference_data,
    ncd_security_pkg.c_read_audit, ncd_security_pkg.c_register_patient, ncd_security_pkg.c_record_screening,
    ncd_security_pkg.c_schedule_followup, ncd_security_pkg.c_view_centre_patients, ncd_security_pkg.c_diagnose,
    ncd_security_pkg.c_create_care_plan, ncd_security_pkg.c_approve_referral, ncd_security_pkg.c_close_followup,
    ncd_security_pkg.c_view_aggregates);

  l_emails sys.odcivarchar2list := sys.odcivarchar2list(
    'admin@ncdcare.test', 'nurse@ncdcare.test', 'doctor@ncdcare.test', 'manager@ncdcare.test');

  l_expected sys.odcivarchar2list := sys.odcivarchar2list(
    'MANAGE_USERS,ASSIGN_ROLES,MANAGE_REFERENCE_DATA,READ_AUDIT',
    'REGISTER_PATIENT,RECORD_SCREENING,SCHEDULE_FOLLOWUP,VIEW_CENTRE_PATIENTS',
    'DIAGNOSE,CREATE_CARE_PLAN,APPROVE_REFERRAL,CLOSE_FOLLOWUP,VIEW_CENTRE_PATIENTS',
    'VIEW_AGGREGATES');

  procedure line (p_text in varchar2) is
  begin
    dbms_output.put_line(p_text);
  end line;

  procedure heading (p_title in varchar2) is
  begin
    line(chr(10) || p_title);
    line(rpad('test', 62) || rpad('expected', 10) || rpad('actual', 10) || 'result');
    line(rpad('-', 90, '-'));
  end heading;

  procedure result_row (p_label in varchar2, p_expected in varchar2, p_actual in varchar2) is
    l_result varchar2(4);
  begin
    if p_expected = p_actual then
      l_pass := l_pass + 1;
      l_result := 'PASS';
    else
      l_fail := l_fail + 1;
      l_result := 'FAIL';
    end if;
    line(rpad(p_label, 62) || rpad(p_expected, 10) || rpad(p_actual, 10) || l_result);
  end result_row;

  function run (p_block in varchar2) return varchar2 is
  begin
    execute immediate p_block;
    return 'OK';
  exception
    when others then
      return to_char(sqlcode);
  end run;

  function login_code (p_email in varchar2, p_pwd in varchar2) return varchar2 is
    l_dummy number;
  begin
    ncd_security_pkg.logout;
    l_dummy := ncd_security_pkg.login(p_email, p_pwd);
    return 'OK';
  exception
    when others then
      return to_char(sqlcode);
  end login_code;

  procedure login_as (p_email in varchar2) is
  begin
    if login_code(p_email, c_pwd) <> 'OK' then
      raise_application_error(-20999, 'test login failed for ' || p_email || ' - was 07_seed_reference_data.sql run?');
    end if;
  end login_as;

  procedure act (p_actor in varchar2, p_label in varchar2, p_block in varchar2, p_expected in varchar2) is
  begin
    if p_actor is null then
      ncd_security_pkg.logout;
    else
      login_as(p_actor);
    end if;
    result_row(p_label, p_expected, run(p_block));
  end act;

  procedure see (p_email in varchar2, p_label in varchar2, p_expected in varchar2) is
  begin
    login_as(p_email);
    result_row(p_label, p_expected,
               case when ncd_security_pkg.can_view_patient(l_patient) then 'yes' else 'no' end);
  end see;

  procedure pw (p_pwd in varchar2, p_expected in varchar2) is
  begin
    begin
      ncd_security_pkg.check_password_policy(p_pwd);
      l_res := 'OK';
    exception
      when others then
        l_res := to_char(sqlcode);
    end;
    result_row('password: ' || nvl(p_pwd, '(empty)'), p_expected, l_res);
  end pw;

  procedure cleanup is
  begin
    delete from user_roles where user_id in (select user_id from app_users where email = c_tmp);
    delete from app_users where email = c_tmp;
    delete from patients where full_name = 'Security Test Patient 2';
    commit;
  end cleanup;
begin
  cleanup;
  select user_id into l_nurse   from app_users where email = 'nurse@ncdcare.test';
  select user_id into l_manager from app_users where email = 'manager@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  heading('1. LOGIN');
  result_row('admin logs in with the right password', 'OK', login_code('admin@ncdcare.test', c_pwd));
  result_row('wrong password is refused', '-20101', login_code('admin@ncdcare.test', 'Wrong#Pass1'));
  result_row('unknown email is refused with the same error', '-20101', login_code('nobody@ncdcare.test', c_pwd));
  result_row('empty password is refused', '-20101', login_code('admin@ncdcare.test', ''));

  login_as('admin@ncdcare.test');
  l_tmp := ncd_security_pkg.create_user('Security Test User', c_tmp, 'Strong#Pass1', 'Nurse', l_centre);
  ncd_security_pkg.set_user_active(l_tmp, 'N');
  result_row('a deactivated account cannot log in', '-20102', login_code(c_tmp, 'Strong#Pass1'));

  line(chr(10) || '2. PERMISSIONS (yes = allowed, - = not allowed, ! = differs from the proposal)');
  line(rpad('permission', 26) || rpad('Admin', 10) || rpad('Nurse', 10) || rpad('Doctor', 10) || 'District Manager');
  line(rpad('-', 90, '-'));
  for i in 1 .. l_perms.count loop
    l_row := rpad(lower(l_perms(i)), 26);
    for j in 1 .. l_emails.count loop
      login_as(l_emails(j));
      l_has    := ncd_security_pkg.has_permission(l_perms(i));
      l_should := instr(',' || l_expected(j) || ',', ',' || l_perms(i) || ',') > 0;
      l_cell   := case when l_has then 'yes' else '-' end;
      if l_has <> l_should then
        l_cell := l_cell || '!';
        l_mismatch := l_mismatch + 1;
      end if;
      l_row := l_row || rpad(l_cell, 10);
    end loop;
    line(l_row);
  end loop;
  line(rpad('-', 90, '-'));
  line(rpad('cells that differ from the proposal', 62) || rpad('0', 10) || rpad(to_char(l_mismatch), 10)
       || case when l_mismatch = 0 then 'PASS' else 'FAIL' end);
  if l_mismatch = 0 then l_pass := l_pass + 1; else l_fail := l_fail + 1; end if;

  heading('3. ACTIONS (OK = allowed, -20104 = permission denied, -20103 = not logged in)');
  act('nurse@ncdcare.test', 'nurse tries to create a user',
      'declare x number; begin x := ncd_security_pkg.create_user(''Deny Test'', ''deny.test@ncdcare.test'', ''Strong#Pass1'', ''Nurse'', null); end;',
      '-20104');
  act('nurse@ncdcare.test', 'nurse tries to deactivate a user',
      'begin ncd_security_pkg.set_user_active(' || l_manager || ', ''N''); end;', '-20104');
  act('nurse@ncdcare.test', 'nurse tries to give herself the Admin role',
      'begin ncd_security_pkg.assign_role(' || l_nurse || ', ''Admin''); end;', '-20104');
  act('doctor@ncdcare.test', 'doctor tries to create a user',
      'declare x number; begin x := ncd_security_pkg.create_user(''Deny Test'', ''deny.test@ncdcare.test'', ''Strong#Pass1'', ''Nurse'', null); end;',
      '-20104');
  act('doctor@ncdcare.test', 'doctor tries to reset the password of a nurse',
      'begin ncd_security_pkg.reset_password(' || l_nurse || ', ''Strong#Pass1''); end;', '-20104');
  act('manager@ncdcare.test', 'district manager tries to create a user',
      'declare x number; begin x := ncd_security_pkg.create_user(''Deny Test'', ''deny.test@ncdcare.test'', ''Strong#Pass1'', ''Nurse'', null); end;',
      '-20104');
  act('manager@ncdcare.test', 'district manager tries to give a role',
      'begin ncd_security_pkg.assign_role(' || l_manager || ', ''Admin''); end;', '-20104');
  act(null, 'nobody is logged in and tries to register a patient',
      'begin ncd_security_pkg.require_permission(''REGISTER_PATIENT''); end;', '-20103');
  act('admin@ncdcare.test', 'admin activates a user',
      'begin ncd_security_pkg.set_user_active(' || l_tmp || ', ''Y''); end;', 'OK');
  act('admin@ncdcare.test', 'admin resets a password',
      'begin ncd_security_pkg.reset_password(' || l_tmp || ', ''Better#Pass2''); end;', 'OK');
  act('admin@ncdcare.test', 'admin gives the Doctor role',
      'begin ncd_security_pkg.assign_role(' || l_tmp || ', ''Doctor''); end;', 'OK');
  act('admin@ncdcare.test', 'admin removes the Doctor role',
      'begin ncd_security_pkg.revoke_role(' || l_tmp || ', ''Doctor''); end;', 'OK');
  act('admin@ncdcare.test', 'admin gives a role that does not exist',
      'begin ncd_security_pkg.assign_role(' || l_tmp || ', ''Pilot''); end;', '-20108');

  heading('4. PATIENT ACCESS (a patient registered at Gasabo Health Centre)');
  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Security Test Patient 2', 'M', date '1975-05-05', l_district, l_centre)
  returning patient_id into l_patient;
  see('nurse@ncdcare.test',   'nurse of Gasabo Health Centre sees the patient', 'yes');
  see('doctor@ncdcare.test',  'doctor of Gasabo Health Centre sees the patient', 'yes');
  see('doctor2@ncdcare.test', 'doctor of Kicukiro Health Centre does not', 'no');
  see('manager@ncdcare.test', 'district manager does not see individual patients', 'no');
  see('admin@ncdcare.test',   'admin does not see individual patients', 'no');

  heading('5. PASSWORD POLICY (8+ characters, upper-case, lower-case and a digit)');
  pw('short1A', '-20105');
  pw('alllowercase1', '-20105');
  pw('ALLUPPERCASE1', '-20105');
  pw('NoDigitsHere', '-20105');
  pw(null, '-20105');
  pw('Abcdefg1', 'OK');
  pw('Strong#Pass1', 'OK');

  cleanup;
  ncd_security_pkg.logout;
  line(chr(10) || rpad('=', 90, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback;
    cleanup;
    ncd_security_pkg.logout;
    raise;
end;
/

column table_name format a12
column action     format a8
column new_value  format a54
select log_id, user_id, table_name, record_id, action, new_value
  from (select log_id, user_id, table_name, record_id, action, new_value
          from audit_log
         where table_name in ('APP_USERS', 'USER_ROLES')
         order by log_id desc
         fetch first 6 rows only)
 order by log_id;
