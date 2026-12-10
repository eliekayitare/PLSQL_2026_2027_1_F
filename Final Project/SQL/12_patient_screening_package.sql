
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
  select count(*) into l_count from user_triggers where trigger_name like 'TRG\_%' escape '\' and status = 'ENABLED';
  if l_count < 14 then
    raise_application_error(-20003, 'the business rule triggers were not found - run 10_business_rule_triggers.sql first');
  end if;
end;
/

create or replace package ncd_patient_pkg as
  procedure require_patient_access (p_patient_id in number);

  function register_patient (
    p_full_name     in varchar2,
    p_sex           in varchar2,
    p_date_of_birth in date,
    p_phone         in varchar2,
    p_district_id   in number
  ) return number;

  procedure update_patient (
    p_patient_id  in number,
    p_full_name   in varchar2,
    p_phone       in varchar2,
    p_district_id in number
  );

  function record_screening (
    p_patient_id     in number,
    p_bmi            in number,
    p_systolic_bp    in number,
    p_diastolic_bp   in number,
    p_high_chol      in number default null,
    p_smoker         in number default null,
    p_phys_activity  in number default null,
    p_gen_health     in number default null,
    p_notes          in varchar2 default null,
    p_screening_date in date default null
  ) return number;

  function list_patients (p_search in varchar2 default null) return sys_refcursor;

  function get_patient (p_patient_id in number) return sys_refcursor;

  function get_screenings (p_patient_id in number) return sys_refcursor;
end ncd_patient_pkg;
/

show errors

create or replace package body ncd_patient_pkg as

  procedure require_patient_access (p_patient_id in number) is
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    if not ncd_security_pkg.can_view_patient(p_patient_id) then
      raise_application_error(-20303, 'patient not found or not registered at your health centre');
    end if;
  end require_patient_access;

  function register_patient (
    p_full_name     in varchar2,
    p_sex           in varchar2,
    p_date_of_birth in date,
    p_phone         in varchar2,
    p_district_id   in number
  ) return number is
    l_centre number;
    l_id     number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_register_patient);
    l_centre := ncd_security_pkg.current_centre_id;
    if l_centre is null then
      raise_application_error(-20301, 'the logged-in user has no health centre');
    end if;
    if trim(p_full_name) is null then
      raise_application_error(-20302, 'the full name is required');
    end if;

    insert into patients (full_name, sex, date_of_birth, phone, district_id, registered_centre_id)
    values (trim(p_full_name), upper(p_sex), p_date_of_birth, trim(p_phone), p_district_id, l_centre)
    returning patient_id into l_id;
    return l_id;
  end register_patient;

  procedure update_patient (
    p_patient_id  in number,
    p_full_name   in varchar2,
    p_phone       in varchar2,
    p_district_id in number
  ) is
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_register_patient);
    require_patient_access(p_patient_id);

    update patients
       set full_name   = nvl(trim(p_full_name), full_name),
           phone       = nvl(trim(p_phone), phone),
           district_id = nvl(p_district_id, district_id)
     where patient_id = p_patient_id;
  end update_patient;

  function record_screening (
    p_patient_id     in number,
    p_bmi            in number,
    p_systolic_bp    in number,
    p_diastolic_bp   in number,
    p_high_chol      in number,
    p_smoker         in number,
    p_phys_activity  in number,
    p_gen_health     in number,
    p_notes          in varchar2,
    p_screening_date in date
  ) return number is
    l_centre number;
    l_id     number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_record_screening);
    require_patient_access(p_patient_id);
    l_centre := ncd_security_pkg.current_centre_id;
    if l_centre is null then
      raise_application_error(-20301, 'the logged-in user has no health centre');
    end if;

    insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp,
                            high_chol, smoker, phys_activity, gen_health, notes)
    values (p_patient_id, l_centre, ncd_security_pkg.current_user_id, nvl(trunc(p_screening_date), trunc(sysdate)),
            p_bmi, p_systolic_bp, p_diastolic_bp, p_high_chol, p_smoker, p_phys_activity, p_gen_health, p_notes)
    returning screening_id into l_id;
    return l_id;
  end record_screening;

  function list_patients (p_search in varchar2) return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for
      select patient_id, full_name, sex, date_of_birth, phone, registered_at
        from patients
       where registered_centre_id = l_centre
         and (p_search is null or lower(full_name) like '%' || lower(p_search) || '%')
       order by full_name;
    return l_cursor;
  end list_patients;

  function get_patient (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    require_patient_access(p_patient_id);
    open l_cursor for
      select p.patient_id, p.full_name, p.sex, p.date_of_birth, p.phone, p.registered_at,
             d.district_name, h.centre_name
        from patients p
        join districts d on d.district_id = p.district_id
        join health_centres h on h.centre_id = p.registered_centre_id
       where p.patient_id = p_patient_id;
    return l_cursor;
  end get_patient;

  function get_screenings (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    require_patient_access(p_patient_id);
    open l_cursor for
      select s.screening_id, s.screening_date, s.bmi, s.systolic_bp, s.diastolic_bp,
             s.high_chol, s.smoker, s.phys_activity, s.gen_health, s.notes,
             u.full_name as screened_by_name
        from screenings s
        join app_users u on u.user_id = s.screened_by
       where s.patient_id = p_patient_id
       order by s.screening_date desc, s.screening_id desc;
    return l_cursor;
  end get_screenings;

end ncd_patient_pkg;
/

show errors

create or replace package ncd_reference_pkg as

  function add_district (p_district_name in varchar2, p_province in varchar2) return number;

  function add_health_centre (p_centre_name in varchar2, p_district_id in number, p_centre_type in varchar2) return number;

  procedure set_config (p_key in varchar2, p_value in varchar2, p_description in varchar2 default null);
end ncd_reference_pkg;
/

show errors

create or replace package body ncd_reference_pkg as

  function add_district (p_district_name in varchar2, p_province in varchar2) return number is
    l_id number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_manage_reference_data);
    if trim(p_district_name) is null then
      raise_application_error(-20302, 'the district name is required');
    end if;

    insert into districts (district_name, province)
    values (trim(p_district_name), trim(p_province))
    returning district_id into l_id;

    ncd_trg_support_pkg.audit('DISTRICTS', to_char(l_id), 'INSERT', null,
                              'district=' || trim(p_district_name) || '; province=' || trim(p_province), null);
    return l_id;
  end add_district;

  function add_health_centre (p_centre_name in varchar2, p_district_id in number, p_centre_type in varchar2) return number is
    l_id number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_manage_reference_data);
    if trim(p_centre_name) is null then
      raise_application_error(-20302, 'the health centre name is required');
    end if;

    insert into health_centres (centre_name, district_id, centre_type)
    values (trim(p_centre_name), p_district_id, trim(p_centre_type))
    returning centre_id into l_id;

    ncd_trg_support_pkg.audit('HEALTH_CENTRES', to_char(l_id), 'INSERT', null,
                              'centre=' || trim(p_centre_name) || '; district_id=' || p_district_id, null);
    return l_id;
  end add_health_centre;

  procedure set_config (p_key in varchar2, p_value in varchar2, p_description in varchar2) is
    l_old   system_config.config_value%type;
    l_found number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_manage_reference_data);
    if trim(p_key) is null then
      raise_application_error(-20302, 'the setting key is required');
    end if;
    if trim(p_value) is null then
      raise_application_error(-20317, 'the setting value is required');
    end if;

    select count(*) into l_found from system_config where config_key = trim(p_key);
    if l_found = 0 then
      insert into system_config (config_key, config_value, description, updated_by)
      values (trim(p_key), trim(p_value), p_description, ncd_security_pkg.current_user_id);
      ncd_trg_support_pkg.audit('SYSTEM_CONFIG', trim(p_key), 'INSERT', null, 'value=' || trim(p_value), null);
    else
      select config_value into l_old from system_config where config_key = trim(p_key);
      update system_config
         set config_value = trim(p_value),
             description  = nvl(p_description, description),
             updated_by   = ncd_security_pkg.current_user_id,
             updated_at   = systimestamp
       where config_key = trim(p_key);
      ncd_trg_support_pkg.audit('SYSTEM_CONFIG', trim(p_key), 'UPDATE', 'value=' || l_old, 'value=' || trim(p_value), null);
    end if;
  end set_config;

end ncd_reference_pkg;
/

show errors

column object_name format a20
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('NCD_PATIENT_PKG', 'NCD_REFERENCE_PKG')
 order by object_name, object_type;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_p         number;
  l_x         number;
  l_c         number;
  l_district  number;
  l_new_dist  number;
  l_phone     varchar2(20);

  procedure line (p_text in varchar2) is
  begin
    dbms_output.put_line(p_text);
  end line;

  procedure heading (p_title in varchar2) is
  begin
    line(chr(10) || p_title);
    line(rpad('test', 70) || rpad('expected', 10) || rpad('actual', 10) || 'result');
    line(rpad('-', 98, '-'));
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
    line(rpad(p_label, 70) || rpad(p_expected, 10) || rpad(p_actual, 10) || l_result);
  end result_row;

  procedure try_sql (p_label in varchar2, p_sql in varchar2, p_expected in varchar2) is
    l_actual varchar2(20);
  begin
    begin
      execute immediate p_sql;
      l_actual := 'OK';
    exception
      when others then
        l_actual := to_char(sqlcode);
    end;
    result_row(p_label, p_expected, l_actual);
  end try_sql;

  procedure try_func (p_label in varchar2, p_block in varchar2, p_expected in varchar2, p_result out number) is
    l_actual varchar2(20);
  begin
    p_result := null;
    begin
      execute immediate p_block using out p_result;
      l_actual := 'OK';
    exception
      when others then
        l_actual := to_char(sqlcode);
        p_result := null;
    end;
    result_row(p_label, p_expected, l_actual);
  end try_func;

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
  procedure cleanup is
  begin
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Pkg Test%');
    delete from patients where full_name like 'Pkg Test%';
    delete from health_centres where centre_name = 'Pkg Test Centre';
    delete from districts where district_name = 'Pkg Test District';
    commit;
  end cleanup;
begin
  cleanup;
  select district_id into l_district from districts where district_name = 'Gasabo';

  heading('PATIENT REGISTRATION');
  login_as('nurse@ncdcare.test');
  try_func('nurse registers an adult patient',
    'begin :1 := ncd_patient_pkg.register_patient(''Pkg Test Patient'', ''F'', add_months(trunc(sysdate), -360), ''0780000001'', '
    || l_district || '); end;', 'OK', l_p);
  try_func('nurse registers a patient aged 17 (age rule)',
    'begin :1 := ncd_patient_pkg.register_patient(''Pkg Test Minor'', ''F'', add_months(trunc(sysdate), -204), ''0780000002'', '
    || l_district || '); end;', '-20201', l_x);
  try_func('nurse registers a patient without a name',
    'begin :1 := ncd_patient_pkg.register_patient(''  '', ''F'', add_months(trunc(sysdate), -360), ''0780000003'', '
    || l_district || '); end;', '-20302', l_x);
  try_func('nurse registers a second patient with the same phone',
    'begin :1 := ncd_patient_pkg.register_patient(''Pkg Test Twin'', ''M'', add_months(trunc(sysdate), -400), ''0780000001'', '
    || l_district || '); end;', '-1', l_x);
  login_as('doctor@ncdcare.test');
  try_func('doctor tries to register a patient',
    'begin :1 := ncd_patient_pkg.register_patient(''Pkg Test Doctor'', ''F'', add_months(trunc(sysdate), -360), null, '
    || l_district || '); end;', '-20104', l_x);
  login_as('admin@ncdcare.test');
  try_func('admin tries to register a patient',
    'begin :1 := ncd_patient_pkg.register_patient(''Pkg Test Admin'', ''F'', add_months(trunc(sysdate), -360), null, '
    || l_district || '); end;', '-20104', l_x);

  heading('SCREENINGS');
  login_as('nurse@ncdcare.test');
  try_func('nurse records a screening',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_p || ', 28, 130, 85, 0, 1, 1, 3, ''first visit''); end;', 'OK', l_x);
  try_func('a second screening on the same day is refused',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_p || ', 29, 131, 86); end;', '-1', l_x);
  try_func('a bmi of 80 is refused',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_p || ', 80, 130, 85, p_screening_date => trunc(sysdate) - 1); end;',
    '-2290', l_x);
  login_as('doctor@ncdcare.test');
  try_func('doctor of the same health centre records a screening',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_p || ', 27, 125, 82, p_screening_date => trunc(sysdate) - 2); end;',
    'OK', l_x);
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre records a screening',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_p || ', 27, 125, 82, p_screening_date => trunc(sysdate) - 3); end;',
    '-20303', l_x);
  login_as('manager@ncdcare.test');
  try_func('district manager records a screening',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_p || ', 27, 125, 82, p_screening_date => trunc(sysdate) - 3); end;',
    '-20104', l_x);

  heading('READING AND CHANGING PATIENTS');
  login_as('nurse@ncdcare.test');
  try_func('nurse lists the patients of the own centre (rows found)',
    'declare c sys_refcursor; a number; b varchar2(100); s varchar2(1); d date; p varchar2(20); r timestamp; n number := 0; '
    || 'begin c := ncd_patient_pkg.list_patients(''Pkg Test''); loop fetch c into a, b, s, d, p, r; exit when c%notfound; '
    || 'n := n + 1; end loop; close c; :1 := n; end;', 'OK', l_c);
  result_row('  the nurse sees exactly the one test patient', '1', to_char(l_c));
  login_as('doctor@ncdcare.test');
  try_sql('doctor of the same centre reads the patient',
    'declare c sys_refcursor; begin c := ncd_patient_pkg.get_patient(' || l_p || '); close c; end;', 'OK');
  try_sql('doctor of the same centre reads the screenings',
    'declare c sys_refcursor; begin c := ncd_patient_pkg.get_screenings(' || l_p || '); close c; end;', 'OK');
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another centre reads the patient',
    'declare c sys_refcursor; begin c := ncd_patient_pkg.get_patient(' || l_p || '); close c; end;', '-20303');
  try_func('doctor of another centre lists patients (rows found)',
    'declare c sys_refcursor; a number; b varchar2(100); s varchar2(1); d date; p varchar2(20); r timestamp; n number := 0; '
    || 'begin c := ncd_patient_pkg.list_patients(''Pkg Test''); loop fetch c into a, b, s, d, p, r; exit when c%notfound; '
    || 'n := n + 1; end loop; close c; :1 := n; end;', 'OK', l_c);
  result_row('  the other centre sees none of them', '0', to_char(l_c));
  login_as('manager@ncdcare.test');
  try_sql('district manager lists patients',
    'declare c sys_refcursor; begin c := ncd_patient_pkg.list_patients; close c; end;', '-20104');
  login_as('doctor@ncdcare.test');
  try_sql('doctor changes a phone number',
    'begin ncd_patient_pkg.update_patient(' || l_p || ', null, ''0780000009'', null); end;', '-20104');
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another centre changes a phone number',
    'begin ncd_patient_pkg.update_patient(' || l_p || ', null, ''0780000009'', null); end;', '-20104');
  login_as('nurse@ncdcare.test');
  try_sql('nurse changes a phone number',
    'begin ncd_patient_pkg.update_patient(' || l_p || ', null, ''0780000009'', null); end;', 'OK');
  select phone into l_phone from patients where patient_id = l_p;
  result_row('  the new phone number is stored', '0780000009', l_phone);

  heading('REFERENCE DATA (ADMIN ONLY)');
  login_as('admin@ncdcare.test');
  try_func('admin adds a district',
    'begin :1 := ncd_reference_pkg.add_district(''Pkg Test District'', ''Test Province''); end;', 'OK', l_new_dist);
  try_func('admin adds a health centre',
    'begin :1 := ncd_reference_pkg.add_health_centre(''Pkg Test Centre'', ' || l_new_dist || ', ''Health Centre''); end;', 'OK', l_x);
  try_func('admin adds the same health centre again',
    'begin :1 := ncd_reference_pkg.add_health_centre(''Pkg Test Centre'', ' || l_new_dist || ', ''Health Centre''); end;', '-1', l_x);
  try_sql('admin sets a system setting to its current value',
    'begin ncd_reference_pkg.set_config(''bmi_max'', ''70''); end;', 'OK');
  try_sql('admin sets a setting without a value',
    'begin ncd_reference_pkg.set_config(''bmi_max'', null); end;', '-20317');
  login_as('nurse@ncdcare.test');
  try_func('nurse adds a district',
    'begin :1 := ncd_reference_pkg.add_district(''Pkg Test District 2'', ''Test Province''); end;', '-20104', l_x);
  try_sql('nurse changes a system setting',
    'begin ncd_reference_pkg.set_config(''bmi_max'', ''80''); end;', '-20104');
  login_as('doctor@ncdcare.test');
  try_sql('doctor changes a system setting',
    'begin ncd_reference_pkg.set_config(''bmi_max'', ''80''); end;', '-20104');

  cleanup;
  ncd_security_pkg.logout;
  line(chr(10) || rpad('=', 98, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback;
    cleanup;
    ncd_security_pkg.logout;
    raise;
end;
/
