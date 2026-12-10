set verify off
set serveroutput on size unlimited
set linesize 200

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_old  varchar2(20);
  l_dist number;
  l_pid  number;

  procedure line (p_text in varchar2) is begin dbms_output.put_line(p_text); end line;

  procedure login_as (p_email in varchar2) is
    l_dummy number;
  begin
    ncd_security_pkg.logout;
    l_dummy := ncd_security_pkg.login(p_email, c_pwd);
  end login_as;

  procedure try_register (p_label in varchar2, p_phone in varchar2) is
    l_id number;
  begin
    l_id := ncd_patient_pkg.register_patient('Rule Demo Patient', 'F', add_months(trunc(sysdate), -12 * 19), p_phone, l_dist);
    line(rpad(p_label, 62) || 'accepted (patient ' || l_id || ')');
  exception
    when others then
      line(rpad(p_label, 62) || sqlerrm);
  end try_register;

  procedure cleanup is
  begin
    delete from patients where full_name = 'Rule Demo Patient';
    commit;
  end cleanup;
begin
  cleanup;
  select district_id into l_dist from districts where district_name = 'Gasabo';
  select config_value into l_old from system_config where config_key = 'min_patient_age';
  line('setting min_patient_age is now ' || l_old);

  login_as('nurse@ncdcare.test');
  try_register('1. nurse registers a 19 year old, minimum age ' || l_old, '0788000881');
  cleanup;

  login_as('admin@ncdcare.test');
  ncd_reference_pkg.set_config('min_patient_age', '21');
  line('2. admin changed min_patient_age to 21');

  login_as('nurse@ncdcare.test');
  try_register('3. nurse registers a 19 year old, minimum age 21', '0788000882');

  login_as('admin@ncdcare.test');
  ncd_reference_pkg.set_config('min_patient_age', l_old);
  line('4. admin put min_patient_age back to ' || l_old);
  ncd_security_pkg.logout;
  cleanup;
exception
  when others then
    rollback;
    begin
      login_as('admin@ncdcare.test');
      ncd_reference_pkg.set_config('min_patient_age', l_old);
    exception when others then null; end;
    ncd_security_pkg.logout;
    cleanup;
    raise;
end;
/

column table_name format a14
column new_value  format a10
select to_char(logged_at, 'HH24:MI:SS') as logged, action, record_id, old_value, new_value
  from (select * from audit_log where table_name = 'SYSTEM_CONFIG' and record_id = 'min_patient_age' order by log_id desc)
 where rownum <= 2
 order by logged_at;
